// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/tls/handshake_client_test.go
module tls

import bytes
import context
import crypto.ecdsa
import crypto.elliptic
import crypto.rand
import crypto.rsa
import crypto.tls.internal.fips140tls
import crypto.x509
import crypto.x509.pkix
import encoding.base64
import encoding.hex
import encoding.pem
import errors
import fmt
import internal.byteorder
import io
import math.big
import net
import os
import os.exec
import path.filepath
import reflect
import runtime
import strconv
import strings
import testing
import time

// OpensslInputEvent enumerates possible inputs that can be sent to an `openssl
// s_client` process.
type OpensslInputEvent = integer

// OPENSSL_RENEGOTIATE causes OpenSSL to request a renegotiation of the
// connection.
const OPENSSL_RENEGOTIATE: OpensslInputEvent = 0

// opensslSendBanner causes OpenSSL to send the contents of
// opensslSentinel on the connection.
const OPENSSL_SEND_SENTINEL: OpensslInputEvent = 1

// OPENSSL_KEY_UPDATE causes OpenSSL to send a key update message to the
// client and request one back.
const OPENSSL_KEY_UPDATE: OpensslInputEvent = 2

const OPENSSL_SENTINEL = "SENTINEL\n"

type OpensslInput = Channel<OpensslInputEvent>

export function (i: OpensslInput).read(buf: [byte]) -> (integer, Error) {
    for event in i {
        when event is {
            OPENSSL_RENEGOTIATE => {
                return (buf.copy_from("R\n" as [byte]), nil)
            }
            OPENSSL_KEY_UPDATE => {
                return (buf.copy_from("K\n" as [byte]), nil)
            }
            OPENSSL_SEND_SENTINEL => {
                return (buf.copy_from(OPENSSL_SENTINEL as [byte]), nil)
            }
            _ => {
                panic("unknown event")
            }
        }
    }
    return (0, io::eof)
}

// OpensslOutputSink is an io.Writer that receives the stdout and stderr from an
// `openssl` process and sends a value to handshakeComplete or readKeyUpdate
// when certain messages are seen.
struct OpensslOutputSink {
    handshake_complete: Channel<struct {}>,
    read_key_update: Channel<struct {}>,
    all: [byte],
    line: [byte],
}

function new_openssl_output_sink() -> &OpensslOutputSink {
    return &OpensslOutputSink {
        handshake_complete: Channel<struct {}>::new(),
        read_key_update: Channel<struct {}>::new(),
        all: nil,
        line: nil,
    }
}

// OPENSSL_END_OF_HANDSHAKE is a message that the “openssl s_server” tool will
// print when a handshake completes if run with “-state”.
const OPENSSL_END_OF_HANDSHAKE = "SSL_accept:SSLv3/TLS write finished"

// OPENSSL_READ_KEY_UPDATE is a message that the “openssl s_server” tool will
// print when a KeyUpdate message is received if run with “-state”.
const OPENSSL_READ_KEY_UPDATE = "SSL_accept:TLSv1.3 read client key update"

export function (mutable o: &OpensslOutputSink).write(data: [byte]) -> (integer, Error) {
    o.line = o.line.extend(data)
    o.all = o.all.extend(data)
    loop {
        let (line, next, ok) = bytes::cut(o.line, "\n" as [byte])
        if not ok {
            break
        }
        if bytes::equal(OPENSSL_END_OF_HANDSHAKE as [byte], line) {
            o.handshake_complete.send(struct {})
        }
        if bytes::equal(OPENSSL_READ_KEY_UPDATE as [byte], line) {
            o.read_key_update.send(struct {})
        }
        o.line = next
    }
    return (data.length(), nil)
}

export function (o: &OpensslOutputSink).string() -> string {
    return o.all as string
}

// ClientTest represents a test of the TLS client handshake against a reference
// implementation.
struct ClientTest {
    name: string,
    args: [string],
    config: &Config,
    server_cert: &Certificate,
    extensions: [[byte]],
    validate: (ConnectionState) -> Error,
    num_renegotiations: integer,
    renegotiation_expected_to_fail: integer,
    check_renegotiation_error: (integer, Error) -> Error,
    send_key_update: boolean,
}

let mutable server_command: [string] = nil

// ClientTest.conn_from_command starts the reference server process, connects to it and
// returns a recordingConn for the connection. The stdin return value is an
// opensslInput for the stdin of the child process. It must be closed before
// Waiting for child.
function (test: &ClientTest).conn_from_command() -> (&RecordingConn, &exec::Cmd, OpensslInput, &OpensslOutputSink, Error) {
    let mutable stdin: OpensslInput = nil
    let mutable err: Error = nil
    let mutable cert = &test_ecdsap256_cert
    if test.server_cert != nil {
        cert = test.server_cert
    }
    let cert_path = temp_file(cert.certificate[0] as string)
    defer os::remove(cert_path)
    let mutable der_bytes: [byte] = nil
    (der_bytes, err) = x509::marshal_pkcs8_private_key(cert.private_key)
    if err != nil {
        panic(err)
    }
    let mutable pem_out = bytes::Buffer {}
    pem::encode(&pem_out, &pem::Block { type: "PRIVATE KEY", bytes: der_bytes })
    let key_path = temp_file(pem_out.string())
    defer os::remove(key_path)
    let mutable command: [string] = nil
    command = command.extend(server_command)
    command = command.extend(test.args)
    command = command.appending_all(["-cert", cert_path, "-certform", "DER", "-key", key_path])
    // SERVER_PORT contains the port that OpenSSL will listen on. OpenSSL
    // can't take "0" as an argument here so we have to pick a number and
    // hope that it's not in use on the machine. Since this only occurs
    // when -update is given and thus when there's a human watching the
    // test, this isn't too bad.
    const SERVER_PORT = 24323
    command = command.appending_all(["-accept", strconv::itoa(SERVER_PORT)])
    if test.extensions.length() > 0 {
        let mutable server_info = bytes::Buffer {}
        for ext in test.extensions {
            pem::encode(&server_info, &pem::Block { type: fmt::sprintf("SERVERINFO FOR EXTENSION %d", byteorder::be_uint16(ext)), bytes: ext })
        }
        let server_info_path = temp_file(server_info.string())
        defer os::remove(server_info_path)
        command = command.appending_all(["-serverinfo", server_info_path])
    }
    if test.num_renegotiations > 0 or test.send_key_update {
        let mutable found = false
        for flag in command[1..] {
            if flag == "-state" {
                found = true
                break
            }
        }
        if not found {
            panic("-state flag missing to OpenSSL, you need this if testing renegotiation or KeyUpdate")
        }
    }
    let mutable cmd = exec::command(command[0], command[1..]...)
    stdin = Channel<OpensslInputEvent>::new() as OpensslInput
    cmd.stdin = stdin
    let out = new_openssl_output_sink()
    cmd.stdout = out
    cmd.stderr = out
    {
        let err = cmd.start()
        if err != nil {
            return (nil, nil, nil, nil, err)
        }
    }
    let mutable tcp_conn: net::Conn = nil
    {
        let mutable i = 0 as uint
        while i < 5 {
            (tcp_conn, err) = net::dial_tcp("tcp", nil, &net::TCPAddr { ip: net::i_pv4(127, 0, 0, 1), port: SERVER_PORT })
            if err == nil {
                break
            }
            time::sleep((1 << i) * 5 * time::MILLISECOND)
            i += 1
        }
    }
    if err != nil {
        stdin.close()
        cmd.process.kill()
        err = fmt::errorf("error connecting to the OpenSSL server: %v (%v)\n\n%s", err, cmd.wait(), out)
        return (nil, nil, nil, nil, err)
    }
    let record = &RecordingConn { conn: tcp_conn }
    return (record, cmd, stdin, out, nil)
}

function (test: &ClientTest).data_path() -> string {
    return filepath::join("testdata", "Client-" + test.name)
}

function (mutable test: &ClientTest).load_data() -> ([[byte]], Error) {
    let mutable err: Error = nil
    let mutable in: &os::File = nil
    (in, err) = os::open(test.data_path())
    if err != nil {
        return (nil, err)
    }
    defer in.close()
    return parse_test_data(in)
}

function (mutable test: &ClientTest).run(mutable t: &testing::T, write: boolean) {
    let mutable client_conn: net::Conn = nil
    let mutable recording_conn: &RecordingConn = nil
    let mutable child_process: &exec::Cmd = nil
    let mutable stdin: OpensslInput = nil
    let mutable stdout: &OpensslOutputSink = nil
    if write {
        let mutable err: Error = nil
        (recording_conn, child_process, stdin, stdout, err) = test.conn_from_command()
        if err != nil {
            t.common.fatalf("Failed to start subcommand: %s", err)
        }
        client_conn = recording_conn
        defer function() {
            if t.common.failed() {
                t.common.logf("OpenSSL output:\n\n%s", stdout.all)
            }
        }()
    } else {
        let (flows, err) = test.load_data()
        if err != nil {
            t.common.fatalf("failed to load data from %s: %v", test.data_path(), err)
        }
        client_conn = &ReplayingConn { t: t, flows: flows, reading: false }
    }
    let mutable config = test.config
    if config == nil {
        config = test_config_client
    }
    config = config.clone()
    let mutable client = client(client_conn, config)
    defer client.close()
    {
        let (_, err) = client.write("hello\n" as [byte])
        if err != nil {
            t.common.errorf("Client.Write failed: %s", err)
            return
        }
    }
    {
        let mutable i = 1
        while i <= test.num_renegotiations {
            if i == 1 and write {
                stdout.handshake_complete.receive()
            }
            if write {
                stdin.send(OPENSSL_RENEGOTIATE)
            }
            let signal_chan = Channel<struct {}>::new()
            concurrently { function() {
                defer signal_chan.close()
                let mutable buf = ([byte])::with_length(256)
                let (n, mutable err) = client.read(buf)
                if test.check_renegotiation_error != nil {
                    let new_err = test.check_renegotiation_error(i, err)
                    if err != nil and new_err == nil {
                        return
                    }
                    err = new_err
                }
                if err != nil {
                    t.common.errorf("Client.Read failed after renegotiation #%d: %s", i, err)
                    return
                }
                buf = buf[..<n]
                if not bytes::equal(OPENSSL_SENTINEL as [byte], buf) {
                    t.common.errorf("Client.Read returned %q, but wanted %q", buf as string, OPENSSL_SENTINEL)
                }
                {
                    let expected = i + 1
                    if client.handshakes != expected {
                        t.common.errorf("client should have recorded %d handshakes, but believes that %d have occurred", expected, client.handshakes)
                    }
                }
            }() }
            if write and test.renegotiation_expected_to_fail != i {
                stdout.handshake_complete.receive()
                stdin.send(OPENSSL_SEND_SENTINEL)
            }
            signal_chan.receive()
            i += 1
        }
    }
    if test.send_key_update {
        if write {
            stdout.handshake_complete.receive()
            stdin.send(OPENSSL_KEY_UPDATE)
        }
        let done_read = Channel<struct {}>::new()
        concurrently { function() {
            defer done_read.close()
            let mutable buf = ([byte])::with_length(256)
            let (n, err) = client.read(buf)
            if err != nil {
                t.common.errorf("Client.Read failed after KeyUpdate: %s", err)
                return
            }
            buf = buf[..<n]
            if not bytes::equal(OPENSSL_SENTINEL as [byte], buf) {
                t.common.errorf("Client.Read returned %q, but wanted %q", buf as string, OPENSSL_SENTINEL)
            }
        }() }
        if write {
            stdout.read_key_update.receive()
            stdin.send(OPENSSL_SEND_SENTINEL)
        }
        done_read.receive()
        {
            let (_, err) = client.write("hello again\n" as [byte])
            if err != nil {
                t.common.errorf("Client.Write failed: %s", err)
                return
            }
        }
    }
    if test.validate != nil {
        {
            let err = test.validate(client.connection_state())
            if err != nil {
                t.common.errorf("validate callback returned error: %s", err)
            }
        }
    }
    if write and test.renegotiation_expected_to_fail == 0 {
        {
            let err = peek_error(client)
            if err != nil {
                t.common.errorf("final Read returned an error: %s", err)
            }
        }
    }
    if write {
        client.close()
        recording_conn.conn.close()
        stdin.close()
        {
            let err = child_process.wait()
            if err != nil {
                t.common.errorf("OpenSSL exited with error: %s", err)
            }
        }
        if t.common.failed() {
            t.common.logf("OpenSSL output:\n\n%s", stdout.all)
            return
        }
        if recording_conn.flows.length() < 3 {
            t.common.fatalf("Client connection didn't work")
        }
        let path = test.data_path()
        let (mutable out, err) = os::open_file(path, os::O_WRONLY | os::O_CREATE | os::O_TRUNC, 0o644)
        if err != nil {
            t.common.fatalf("Failed to create output file: %s", err)
        }
        defer out.close()
        recording_conn.write_to(out)
        t.common.logf("Wrote %s\n", path)
    }
}

// peek_error does a read with a short timeout to check if the next read would
// cause an error, for example if there is an alert waiting on the wire.
function peek_error(conn: net::Conn) -> Error {
    conn.set_read_deadline(time::now().add(100 * time::MILLISECOND))
    {
        let (n, err) = conn.read(([byte])::with_length(1))
        if n != 0 {
            return errors::new("unexpectedly read data")
        } else if err != nil {
            {
                let (net_err, ok) = try_as<net::ErrorValue>(err)
                if not ok or not net_err.timeout() {
                    return err
                }
            }
        }
    }
    return nil
}

function run_client_test_for_version(t: &testing::T, mutable template: &ClientTest, version: string, option: string) {
    let mutable test = *template
    if template.config != nil {
        test.config = template.config.clone()
    }
    test.name = version + "-" + test.name
    test.args = [option].extend(test.args)
    run_test_and_update_if_needed(t, version, test.run)
}

function run_client_test_tls10(t: &testing::T, mutable template: &ClientTest) {
    if template.config == nil {
        template.config = test_config_client.clone()
    }
    if template.config.min_version == 0 {
        template.config.min_version = VERSION_TLS10
    }
    run_client_test_for_version(t, template, "TLSv10", "-tls1")
}

function run_client_test_tls11(t: &testing::T, mutable template: &ClientTest) {
    if template.config == nil {
        template.config = test_config_client.clone()
    }
    if template.config.min_version == 0 {
        template.config.min_version = VERSION_TLS11
    }
    run_client_test_for_version(t, template, "TLSv11", "-tls1_1")
}

function run_client_test_tls12(t: &testing::T, template: &ClientTest) {
    run_client_test_for_version(t, template, "TLSv12", "-tls1_2")
}

function run_client_test_tls13(t: &testing::T, template: &ClientTest) {
    run_client_test_for_version(t, template, "TLSv13", "-tls1_3")
}

export function test_handshake_client_rsarc4(t: &testing::T) {
    let mutable config = test_config_client.clone()
    config.cipher_suites = [TLS_RSA_WITH_RC4_128_SHA]
    let test = &ClientTest {
        name: "RSA-RC4",
        args: ["-cipher", "RC4-SHA"],
        server_cert: &test_rsa2048_cert,
        config: config,
        validate: check_cipher_suite(TLS_RSA_WITH_RC4_128_SHA),
    }
    run_client_test_tls10(t, test)
    run_client_test_tls11(t, test)
    run_client_test_tls12(t, test)
}

export function test_handshake_client_rsaaes128_gcm(t: &testing::T) {
    let mutable config = test_config_client.clone()
    config.cipher_suites = [TLS_RSA_WITH_AES_128_GCM_SHA256]
    let test = &ClientTest {
        name: "AES128-GCM-SHA256",
        args: ["-cipher", "AES128-GCM-SHA256"],
        server_cert: &test_rsa2048_cert,
        config: config,
        validate: check_cipher_suite(TLS_RSA_WITH_AES_128_GCM_SHA256),
    }
    run_client_test_tls12(t, test)
}

export function test_handshake_client_rsaaes256_gcm(t: &testing::T) {
    let mutable config = test_config_client.clone()
    config.cipher_suites = [TLS_RSA_WITH_AES_256_GCM_SHA384]
    let test = &ClientTest {
        name: "AES256-GCM-SHA384",
        args: ["-cipher", "AES256-GCM-SHA384"],
        server_cert: &test_rsa2048_cert,
        config: config,
        validate: check_cipher_suite(TLS_RSA_WITH_AES_256_GCM_SHA384),
    }
    run_client_test_tls12(t, test)
}

export function test_handshake_client_ecdhersaaes(t: &testing::T) {
    let test = &ClientTest {
        name: "ECDHE-RSA-AES",
        args: ["-cipher", "ECDHE-RSA-AES128-SHA"],
        server_cert: &test_rsa2048_cert,
        validate: check_cipher_suite(TLS_ECDHE_RSA_WITH_AES_128_CBC_SHA),
    }
    run_client_test_tls10(t, test)
    run_client_test_tls11(t, test)
    run_client_test_tls12(t, test)
}

export function test_handshake_client_ecdheecdsaaes(t: &testing::T) {
    let test = &ClientTest { name: "ECDHE-ECDSA-AES", args: ["-cipher", "ECDHE-ECDSA-AES128-SHA"], validate: check_cipher_suite(TLS_ECDHE_ECDSA_WITH_AES_128_CBC_SHA) }
    run_client_test_tls10(t, test)
    run_client_test_tls11(t, test)
    run_client_test_tls12(t, test)
}

export function test_handshake_client_ecdheecdsaaesgcm(t: &testing::T) {
    let test = &ClientTest { name: "ECDHE-ECDSA-AES-GCM", args: ["-cipher", "ECDHE-ECDSA-AES128-GCM-SHA256"], validate: check_cipher_suite(TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256) }
    run_client_test_tls12(t, test)
}

export function test_handshake_client_aes256_gcmsha384(t: &testing::T) {
    let test = &ClientTest { name: "ECDHE-ECDSA-AES256-GCM-SHA384", args: ["-cipher", "ECDHE-ECDSA-AES256-GCM-SHA384"], validate: check_cipher_suite(TLS_ECDHE_ECDSA_WITH_AES_256_GCM_SHA384) }
    run_client_test_tls12(t, test)
}

export function test_handshake_client_aes128_cbcsha256(t: &testing::T) {
    let mutable config = test_config_client.clone()
    config.cipher_suites = [TLS_RSA_WITH_AES_128_CBC_SHA256]
    let test = &ClientTest {
        name: "AES128-SHA256",
        args: ["-cipher", "AES128-SHA256"],
        server_cert: &test_rsa2048_cert,
        config: config,
        validate: check_cipher_suite(TLS_RSA_WITH_AES_128_CBC_SHA256),
    }
    run_client_test_tls12(t, test)
}

export function test_handshake_client_ecdhersaaes128_cbcsha256(t: &testing::T) {
    let mutable config = test_config_client.clone()
    config.cipher_suites = [TLS_ECDHE_RSA_WITH_AES_128_CBC_SHA256]
    let test = &ClientTest {
        name: "ECDHE-RSA-AES128-SHA256",
        args: ["-cipher", "ECDHE-RSA-AES128-SHA256"],
        server_cert: &test_rsa2048_cert,
        config: config,
        validate: check_cipher_suite(TLS_ECDHE_RSA_WITH_AES_128_CBC_SHA256),
    }
    run_client_test_tls12(t, test)
}

export function test_handshake_client_ecdheecdsaaes128_cbcsha256(t: &testing::T) {
    let mutable config = test_config_client.clone()
    config.cipher_suites = [TLS_ECDHE_ECDSA_WITH_AES_128_CBC_SHA256]
    let test = &ClientTest {
        name: "ECDHE-ECDSA-AES128-SHA256",
        args: ["-cipher", "ECDHE-ECDSA-AES128-SHA256"],
        config: config,
        validate: check_cipher_suite(TLS_ECDHE_ECDSA_WITH_AES_128_CBC_SHA256),
    }
    run_client_test_tls12(t, test)
}

export function test_handshake_client_x25519(t: &testing::T) {
    let test = &ClientTest { name: "X25519-ECDHE", args: ["-curves", "X25519"], validate: check_curve_id(X25519) }
    run_client_test_tls12(t, test)
    run_client_test_tls13(t, test)
}

export function test_handshake_client_p256(t: &testing::T) {
    let test = &ClientTest { name: "P256-ECDHE", args: ["-curves", "P-256"], validate: check_curve_id(CURVE_P256) }
    run_client_test_tls12(t, test)
    run_client_test_tls13(t, test)
}

export function test_handshake_client_hello_retry_request(t: &testing::T) {
    let mutable config = test_config_client.clone()
    config.curve_preferences = [X25519, CURVE_P256]
    let test = &ClientTest {
        name: "HelloRetryRequest",
        args: ["-curves", "P-256"],
        config: config,
        validate: function(cs: ConnectionState) -> Error {
            if not cs.hello_retry_request {
                return errors::new("expected HelloRetryRequest")
            }
            return nil
        },
    }
    run_client_test_tls13(t, test)
}

export function test_handshake_client_ecdhersa_cha_cha20(t: &testing::T) {
    let test = &ClientTest {
        name: "ECDHE-RSA-CHACHA20-POLY1305",
        args: ["-cipher", "ECDHE-RSA-CHACHA20-POLY1305"],
        server_cert: &test_rsa2048_cert,
        validate: check_cipher_suite(TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305_SHA256),
    }
    run_client_test_tls12(t, test)
}

export function test_handshake_client_ecdheecdsa_cha_cha20(t: &testing::T) {
    let test = &ClientTest { name: "ECDHE-ECDSA-CHACHA20-POLY1305", args: ["-cipher", "ECDHE-ECDSA-CHACHA20-POLY1305"], validate: check_cipher_suite(TLS_ECDHE_ECDSA_WITH_CHACHA20_POLY1305_SHA256) }
    run_client_test_tls12(t, test)
}

export function test_handshake_client_aes128_sha256(t: &testing::T) {
    let test = &ClientTest { name: "AES128-SHA256", args: ["-ciphersuites", "TLS_AES_128_GCM_SHA256"], validate: check_cipher_suite(TLS_AES_128_GCM_SHA256) }
    run_client_test_tls13(t, test)
}

export function test_handshake_client_aes256_sha384(t: &testing::T) {
    let test = &ClientTest { name: "AES256-SHA384", args: ["-ciphersuites", "TLS_AES_256_GCM_SHA384"], validate: check_cipher_suite(TLS_AES_256_GCM_SHA384) }
    run_client_test_tls13(t, test)
}

export function test_handshake_client_chacha20_sha256(t: &testing::T) {
    let test = &ClientTest { name: "CHACHA20-SHA256", args: ["-ciphersuites", "TLS_CHACHA20_POLY1305_SHA256"], validate: check_cipher_suite(TLS_CHACHA20_POLY1305_SHA256) }
    run_client_test_tls13(t, test)
}

function check_peer_certificate_type(expected: x509::PublicKeyAlgorithm) -> (ConnectionState) -> Error {
    return function(cs: ConnectionState) -> Error {
        if cs.peer_certificates.length() == 0 {
            return errors::new("no peer certificates")
        }
        if cs.peer_certificates[0].public_key_algorithm != expected {
            return fmt::errorf("peer certificate public key algorithm is %v, but expected %v", cs.peer_certificates[0].public_key_algorithm, expected)
        }
        return nil
    }
}

export function test_handshake_client_rsatls13(t: &testing::T) {
    let test = &ClientTest { name: "RSA", server_cert: &test_rsa2048_cert, validate: check_peer_certificate_type(x509::RSA) }
    run_client_test_tls13(t, test)
}

export function test_handshake_client_ecdsatls13(t: &testing::T) {
    let test = &ClientTest { name: "ECDSA", validate: check_peer_certificate_type(x509::ECDSA) }
    run_client_test_tls13(t, test)
}

export function test_handshake_client_ed25519(t: &testing::T) {
    let test = &ClientTest { name: "Ed25519", server_cert: &test_ed25519_cert, validate: check_peer_certificate_type(x509::ED25519) }
    run_client_test_tls12(t, test)
    run_client_test_tls13(t, test)
}

export function test_handshake_client_cert_ed25519(t: &testing::T) {
    let mutable test = &ClientTest { name: "ClientCert-Ed25519-Ed25519", args: ["-Verify", "1", "-client_sigalgs", "ed25519"], server_cert: &test_ed25519_cert }
    run_client_test_tls12(t, test)
    run_client_test_tls13(t, test)
    test = &ClientTest { name: "ClientCert-Ed25519-RSA-ECDHE", args: ["-Verify", "1", "-client_sigalgs", "ed25519"], server_cert: &test_rsa2048_cert }
    run_client_test_tls12(t, test)
    run_client_test_tls13(t, test)
    let mutable config = test_config_client.clone()
    config.cipher_suites = [TLS_RSA_WITH_AES_128_CBC_SHA256]
    test = &ClientTest {
        name: "ClientCert-Ed25519-RSA",
        args: ["-Verify", "1", "-client_sigalgs", "ed25519", "-cipher", "AES128-SHA256"],
        server_cert: &test_rsa2048_cert,
        config: config,
        validate: check_cipher_suite(TLS_RSA_WITH_AES_128_CBC_SHA256),
    }
    run_client_test_tls12(t, test)
}

export function test_handshake_client_cert_rsa(t: &testing::T) {
    let mutable config = test_config_client.clone()
    config.certificates = [test_client_rsa2048_cert]
    let mutable test = &ClientTest { name: "ClientCert-RSA-RSA-ECDHE", args: ["-Verify", "1"], config: config, server_cert: &test_rsa2048_cert }
    run_client_test_tls10(t, test)
    run_client_test_tls12(t, test)
    run_client_test_tls13(t, test)
    test = &ClientTest { name: "ClientCert-RSA-ECDSA", args: ["-Verify", "1"], config: config }
    run_client_test_tls10(t, test)
    run_client_test_tls12(t, test)
    run_client_test_tls13(t, test)
    config.cipher_suites = [TLS_RSA_WITH_AES_128_CBC_SHA]
    test = &ClientTest {
        name: "ClientCert-RSA-RSA",
        args: ["-cipher", "AES128", "-Verify", "1"],
        config: config,
        server_cert: &test_rsa2048_cert,
        validate: check_cipher_suite(TLS_RSA_WITH_AES_128_CBC_SHA),
    }
    run_client_test_tls10(t, test)
    run_client_test_tls12(t, test)
}

export function test_handshake_client_cert_ecdsa(t: &testing::T) {
    let mutable config = test_config_client.clone()
    config.certificates = [test_client_ecdsap256_cert]
    let mutable test = &ClientTest { name: "ClientCert-ECDSA-ECDSA", args: ["-Verify", "1"], config: config }
    run_client_test_tls10(t, test)
    run_client_test_tls12(t, test)
    run_client_test_tls13(t, test)
    test = &ClientTest {
        name: "ClientCert-ECDSA-RSA-ECDHE",
        args: ["-Verify", "1"],
        config: config,
        server_cert: &test_rsa2048_cert,
    }
    run_client_test_tls10(t, test)
    run_client_test_tls12(t, test)
    run_client_test_tls13(t, test)
    config.cipher_suites = [TLS_RSA_WITH_AES_128_CBC_SHA]
    test = &ClientTest {
        name: "ClientCert-ECDSA-RSA",
        args: ["-cipher", "AES128", "-Verify", "1"],
        config: config,
        server_cert: &test_rsa2048_cert,
        validate: check_cipher_suite(TLS_RSA_WITH_AES_128_CBC_SHA),
    }
    run_client_test_tls10(t, test)
    run_client_test_tls12(t, test)
}

// test_handshake_client_cert_rsapss tests rsa_pss_rsae_sha256 signatures from both
// client and server certificates. It also serves from both sides a certificate
// signed itself with RSA-PSS, mostly to check that crypto/x509 chain validation
// works.
export function test_handshake_client_cert_rsapss(t: &testing::T) {
    let mutable config = test_config_client.clone()
    config.certificates = [test_client_rsapss_cert]
    let test = &ClientTest {
        name: "ClientCert-RSA-RSAPSS",
        args: ["-Verify", "1", "-client_sigalgs", "rsa_pss_rsae_sha256", "-sigalgs", "rsa_pss_rsae_sha256"],
        config: config,
        server_cert: &test_rsapss_cert,
        validate: function(cs: ConnectionState) -> Error {
            if cs.peer_certificates[0].signature_algorithm != x509::SHA512_WITH_RSAPSS {
                return fmt::errorf("peer certificate signature algorithm is %v, but expected %v", cs.peer_certificates[0].signature_algorithm, x509::SHA512_WITH_RSAPSS)
            }
            return nil
        },
    }
    run_client_test_tls12(t, test)
    run_client_test_tls13(t, test)
}

export function test_handshake_client_cert_rsapkcs1v15(t: &testing::T) {
    let test = &ClientTest { name: "ClientCert-RSA-RSAPKCS1v15", args: ["-Verify", "1", "-client_sigalgs", "rsa_pkcs1_sha256", "-sigalgs", "rsa_pkcs1_sha256"], server_cert: &test_rsa2048_cert }
    run_client_test_tls12(t, test)
}

export function test_client_key_update(t: &testing::T) {
    let test = &ClientTest { name: "KeyUpdate", args: ["-state"], send_key_update: true }
    run_client_test_tls13(t, test)
}

export function test_resumption(mutable t: &testing::T) {
    t.run("TLSv12", function(t: &testing::T) {
        test_resumption_inner(t, VERSION_TLS12)
    })
    t.run("TLSv13", function(t: &testing::T) {
        test_resumption_inner(t, VERSION_TLS13)
    })
}

function test_resumption_inner(mutable t: &testing::T, version: uint16) {
    if testing::short() {
        t.common.skip("skipping in -short mode")
    }
    let test_certificates: [Certificate] = [test_rsa2048_cert]
    let mutable server_config = &Config {
        max_version: version,
        cipher_suites: [TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256, TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384],
        certificates: test_certificates,
        time: test_time,
    }
    let mutable client_config = &Config {
        max_version: version,
        cipher_suites: [TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256],
        client_session_cache: new_lru_client_session_cache(32),
        root_c_as: test_root_cert_pool,
        server_name: "test.golang.example",
        time: test_time,
    }
    let test_resume_state = function(test: string, did_resume: boolean) {
        t.common.helper()
        let (_, hs, err) = test_handshake(t, client_config, server_config)
        if err != nil {
            t.common.fatalf("%s: handshake failed: %s", test, err)
        }
        if hs.did_resume != did_resume {
            t.common.fatalf("%s resumed: %v, expected: %v", test, hs.did_resume, did_resume)
        }
        if did_resume and (hs.peer_certificates == nil or hs.verified_chains == nil) {
            t.common.fatalf("expected non-nil certificates after resumption. Got peerCertificates: %#v, verifiedCertificates: %#v", hs.peer_certificates, hs.verified_chains)
        }
        {
            let got = hs.server_name
            let want = client_config.server_name
            if got != want {
                t.common.errorf("%s: server name %s, want %s", test, got, want)
            }
        }
    }
    let get_ticket = function() -> [byte] {
        return (assert_as<&LruSessionCacheEntry>((assert_as<&LruSessionCache>(client_config.client_session_cache)).q.front().value)).state.session.ticket
    }
    let delete_ticket = function() {
        let ticket_key = (assert_as<&LruSessionCacheEntry>((assert_as<&LruSessionCache>(client_config.client_session_cache)).q.front().value)).session_key
        client_config.client_session_cache.put(ticket_key, nil)
    }
    let corrupt_ticket = function() {
        (assert_as<&LruSessionCacheEntry>((assert_as<&LruSessionCache>(client_config.client_session_cache)).q.front().value)).state.session.secret[0] ^= 0xff
    }
    let random_key = function() -> [byte; 32] {
        let k: [byte; 32] = ([byte; 32])::zero()
        {
            let (_, err) = io::read_full(server_config.rand(), k[..])
            if err != nil {
                t.common.fatalf("Failed to read new SessionTicketKey: %s", err)
            }
        }
        return k
    }
    test_resume_state("Handshake", false)
    let mutable ticket = get_ticket()
    test_resume_state("Resume", true)
    if bytes::equal(ticket, get_ticket()) {
        t.common.fatal("ticket didn't change after resumption")
    }
    ticket = get_ticket()
    server_config.time = function() -> time::Time {
        return test_time().add(24 * time::HOUR + time::MINUTE)
    }
    test_resume_state("ResumeWithOldTicket", true)
    if bytes::equal(ticket, get_ticket()) {
        t.common.fatal("old first ticket matches the fresh one")
    }
    ticket = get_ticket()
    server_config.time = function() -> time::Time {
        return test_time().add(24 * 8 * time::HOUR + time::MINUTE)
    }
    test_resume_state("ResumeWithExpiredTicket", false)
    if bytes::equal(ticket, get_ticket()) {
        t.common.fatal("expired first ticket matches the fresh one")
    }
    server_config.time = test_time
    let key1 = random_key()
    server_config.set_session_ticket_keys([key1])
    test_resume_state("InvalidSessionTicketKey", false)
    test_resume_state("ResumeAfterInvalidSessionTicketKey", true)
    let key2 = random_key()
    server_config.set_session_ticket_keys([key2, key1])
    ticket = get_ticket()
    test_resume_state("KeyChange", true)
    if bytes::equal(ticket, get_ticket()) {
        t.common.fatal("new ticket wasn't included while resuming")
    }
    test_resume_state("KeyChangeFinish", true)
    server_config.time = function() -> time::Time {
        return test_time().add(24 * time::HOUR + time::MINUTE)
    }
    test_resume_state("OldSessionTicket", true)
    ticket = get_ticket()
    server_config.time = function() -> time::Time {
        return test_time().add(24 * 8 * time::HOUR + 2 * time::MINUTE)
    }
    test_resume_state("ExpiredSessionTicket", false)
    if bytes::equal(ticket, get_ticket()) {
        t.common.fatal("new ticket wasn't provided after old ticket expired")
    }
    let mutable d = 0 * time::HOUR
    server_config.time = function() -> time::Time {
        return test_time().add(d)
    }
    delete_ticket()
    test_resume_state("GetFreshSessionTicket", false)
    {
        let mutable i = 0
        while i < 13 {
            d += 12 * time::HOUR
            test_resume_state("OldSessionTicket", true)
            i += 1
        }
    }
    d += 12 * time::HOUR + time::MINUTE
    if version == VERSION_TLS13 {
        test_resume_state("ExpiredSessionTicket", true)
    } else {
        test_resume_state("ExpiredSessionTicket", false)
    }
    if bytes::equal(ticket, get_ticket()) {
        t.common.fatal("new ticket wasn't provided after old ticket expired")
    }
    server_config = &Config {
        max_version: version,
        cipher_suites: [TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256, TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384],
        certificates: test_certificates,
        time: test_time,
    }
    server_config.set_session_ticket_keys([key2])
    test_resume_state("FreshConfig", true)
    if version != VERSION_TLS13 {
        client_config.cipher_suites = [TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384]
        test_resume_state("DifferentCipherSuite", false)
        test_resume_state("DifferentCipherSuiteRecovers", true)
    }
    delete_ticket()
    test_resume_state("WithoutSessionTicket", false)
    if version == VERSION_TLS13 {
        delete_ticket()
        server_config = &Config {
            curve_preferences: [CURVE_P521, CURVE_P384, CURVE_P256],
            max_version: version,
            certificates: test_certificates,
            time: test_time,
        }
        test_resume_state("InitialHandshake", false)
        test_resume_state("WithHelloRetryRequest", true)
        server_config = &Config {
            max_version: version,
            cipher_suites: [TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256, TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384],
            certificates: test_certificates,
            time: test_time,
        }
    }
    delete_ticket()
    server_config.client_c_as = test_client_root_cert_pool
    server_config.client_auth = REQUIRE_AND_VERIFY_CLIENT_CERT
    client_config.certificates = [test_client_rsa2048_cert]
    test_resume_state("InitialHandshake", false)
    test_resume_state("WithClientCertificates", true)
    server_config.client_auth = NO_CLIENT_CERT
    test_resume_state("FetchTicketToCorrupt", false)
    corrupt_ticket()
    let (_, _, err) = test_handshake(t, client_config, server_config)
    if err == nil {
        t.common.fatalf("handshake did not fail with a corrupted client secret")
    }
    test_resume_state("AfterHandshakeFailure", false)
    client_config.client_session_cache = nil
    test_resume_state("WithoutSessionCache", false)
    client_config.client_session_cache = &SerializingClientCache { t: t }
    test_resume_state("BeforeSerializingCache", false)
    test_resume_state("WithSerializingCache", true)
}

struct SerializingClientCache {
    t: &testing::T,
    ticket: [byte],
    state: [byte],
}

export function (mutable c: &SerializingClientCache).get(session_key: string) -> (&ClientSessionState, boolean) {
    if c.ticket == nil {
        return (nil, false)
    }
    let (state, mutable err) = parse_session_state(c.state)
    if err != nil {
        c.t.common.error(err)
        return (nil, false)
    }
    let mutable cs: &ClientSessionState = nil
    (cs, err) = new_resumption_state(c.ticket, state)
    if err != nil {
        c.t.common.error(err)
        return (nil, false)
    }
    return (cs, true)
}

export function (mutable c: &SerializingClientCache).put(session_key: string, mutable cs: &ClientSessionState) {
    if cs == nil {
        (c.ticket, c.state) = (nil, nil)
        return
    }
    let (ticket, mutable state, mutable err) = cs.resumption_state()
    if err != nil {
        c.t.common.error(err)
        return
    }
    let mutable state_bytes: [byte] = nil
    (state_bytes, err) = state.bytes()
    if err != nil {
        c.t.common.error(err)
        return
    }
    (c.ticket, c.state) = (ticket, state_bytes)
}

export function test_lru_client_session_cache(mutable t: &testing::T) {
    let cache = new_lru_client_session_cache(4)
    let mutable cs = ([ClientSessionState])::with_length(6)
    let keys = ["0", "1", "2", "3", "4", "5", "6"]
    {
        let mutable i = 0
        while i < 4 {
            cache.put(keys[i], &cs[i])
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < 4 {
            {
                let (s, ok) = cache.get(keys[i])
                if not ok or s != &cs[i] {
                    t.common.fatalf("session cache failed lookup for added key: %s", keys[i])
                }
            }
            i += 1
        }
    }
    {
        let mutable i = 4
        while i < 6 {
            cache.put(keys[i], &cs[i])
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < 2 {
            {
                let (s, ok) = cache.get(keys[i])
                if ok or s != nil {
                    t.common.fatalf("session cache should have evicted key: %s", keys[i])
                }
            }
            i += 1
        }
    }
    cache.get(keys[2])
    cache.put(keys[0], &cs[0])
    {
        let (s, ok) = cache.get(keys[3])
        if ok or s != nil {
            t.common.fatalf("session cache should have evicted key 3")
        }
    }
    cache.put(keys[0], &cs[3])
    {
        let (s, ok) = cache.get(keys[0])
        if not ok or s != &cs[3] {
            t.common.fatalf("session cache failed update for key 0")
        }
    }
    cache.put(keys[0], nil)
    {
        let (_, ok) = cache.get(keys[0])
        if ok {
            t.common.fatalf("session cache failed to delete key 0")
        }
    }
    cache.put(keys[2], nil)
    {
        let (_, ok) = cache.get(keys[2])
        if ok {
            t.common.fatalf("session cache failed to delete key 4")
        }
    }
    {
        let mutable i = 4
        while i < 6 {
            {
                let (s, ok) = cache.get(keys[i])
                if not ok or s != &cs[i] {
                    t.common.fatalf("session cache should not have deleted key: %s", keys[i])
                }
            }
            i += 1
        }
    }
}

export function test_key_log_tls12(mutable t: &testing::T) {
    let mutable server_buf = bytes::Buffer {}
    let mutable client_buf = bytes::Buffer {}
    let mutable client_config = test_config_client.clone()
    client_config.key_log_writer = &client_buf
    client_config.max_version = VERSION_TLS12
    let mutable server_config = test_config_server.clone()
    server_config.key_log_writer = &server_buf
    server_config.max_version = VERSION_TLS12
    let (c, s) = local_pipe(t)
    let done = Channel<boolean>::new()
    concurrently { function() {
        defer done.close()
        {
            let err = server(s, server_config).handshake()
            if err != nil {
                t.common.errorf("server: %s", err)
                return
            }
        }
        s.close()
    }() }
    {
        let err = client(c, client_config).handshake()
        if err != nil {
            t.common.fatalf("client: %s", err)
        }
    }
    c.close()
    done.receive()
    let check_keylog_line = function(side: string, logged_line: string) {
        if logged_line.length() == 0 {
            t.common.fatalf("%s: no keylog line was produced", side)
        }
        let (mutable rest, mutable ok) = strings::cut_suffix(logged_line, "\n")
        if not ok {
            t.common.fatalf("%s: keylog line is missing trailing newline: %q", side, logged_line)
        }
        let mutable label: string = ""
        (label, rest, ok) = strings::cut(rest, " ")
        if not ok or label != "CLIENT_RANDOM" {
            t.common.fatalf("%s: keylog line has incorrect label: %q", side, logged_line)
        }
        let mutable client_random: string = ""
        let mutable master_secret: string = ""
        (client_random, master_secret, ok) = strings::cut(rest, " ")
        if not ok {
            t.common.fatalf("%s: keylog line is missing master secret: %q", side, logged_line)
        }
        {
            let (b, err) = hex::decode_string(client_random)
            if err != nil or b.length() != 32 {
                t.common.fatalf("%s: keylog line has invalid client random: %q", side, logged_line)
            }
        }
        {
            let (b, err) = hex::decode_string(master_secret)
            if err != nil or b.length() != 48 {
                t.common.fatalf("%s: keylog line has invalid master secret: %q", side, logged_line)
            }
        }
    }
    check_keylog_line("client", client_buf.string())
    check_keylog_line("server", server_buf.string())
}

export function test_key_log_tls13(mutable t: &testing::T) {
    let mutable server_buf = bytes::Buffer {}
    let mutable client_buf = bytes::Buffer {}
    let mutable client_config = test_config_client.clone()
    client_config.key_log_writer = &client_buf
    let mutable server_config = test_config_server.clone()
    server_config.key_log_writer = &server_buf
    let (c, s) = local_pipe(t)
    let done = Channel<boolean>::new()
    concurrently { function() {
        defer done.close()
        {
            let err = server(s, server_config).handshake()
            if err != nil {
                t.common.errorf("server: %s", err)
                return
            }
        }
        s.close()
    }() }
    {
        let err = client(c, client_config).handshake()
        if err != nil {
            t.common.fatalf("client: %s", err)
        }
    }
    c.close()
    done.receive()
    let check_keylog_lines = function(side: string, mutable logged_lines: string) {
        logged_lines = strings::trim_space(logged_lines)
        let lines = strings::split(logged_lines, "\n")
        if lines.length() != 4 {
            t.common.errorf("Expected the %s to log 4 lines, got %d", side, lines.length())
        }
    }
    check_keylog_lines("client", client_buf.string())
    check_keylog_lines("server", server_buf.string())
}

export function test_handshake_client_alpn_match(t: &testing::T) {
    let mutable config = test_config_client.clone()
    config.next_protos = ["proto2", "proto1"]
    let test = &ClientTest {
        name: "ALPN",
        args: ["-alpn", "proto1,proto2"],
        config: config,
        validate: check_negotiated_protocol("proto1"),
    }
    run_client_test_tls12(t, test)
    run_client_test_tls13(t, test)
}

export function test_server_selecting_unconfigured_application_protocol(mutable t: &testing::T) {
    let (c, s) = local_pipe(t)
    let err_chan = Channel<Error>::new(1)
    concurrently { function() {
        let mutable client = client(c, &Config { server_name: "foo", cipher_suites: [TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256], next_protos: ["http", "something-else"] })
        err_chan.send(client.handshake())
    }() }
    let header: [byte; 5] = ([byte; 5])::zero()
    {
        let (_, err) = io::read_full(s, header[..])
        if err != nil {
            t.common.fatal(err)
        }
    }
    let record_len = ((header[3] as integer) << 8) | (header[4] as integer)
    let record = ([byte])::with_length(record_len)
    {
        let (_, err) = io::read_full(s, record)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let server_hello = &ServerHelloMsg {
        vers: VERSION_TLS12,
        random: ([byte])::with_length(32),
        cipher_suite: TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256,
        alpn_protocol: "how-about-this",
    }
    let server_hello_bytes = must_marshal(t, server_hello)
    s.write([
        RECORD_TYPE_HANDSHAKE as byte, (VERSION_TLS12 >> 8) as byte,
        (VERSION_TLS12 & 0xff) as byte, (server_hello_bytes.length() >> 8) as byte,
        server_hello_bytes.length() as byte
    ])
    s.write(server_hello_bytes)
    s.close()
    {
        let err = err_chan.receive()
        if not strings::contains(err.error(), "server selected unadvertised ALPN protocol") {
            t.common.fatalf("Expected error about unconfigured ALPN protocol but got %q", err)
        }
    }
}

// SCTS_BASE64 contains data from `openssl s_client -serverinfo 18 -connect ritter.vg:443`
const SCTS_BASE64 = "ABIBaQFnAHUApLkJkLQYWBSHuxOizGdwCjw1mAT5G9+443fNDsgN3BAAAAFHl5nuFgAABAMARjBEAiAcS4JdlW5nW9sElUv2zvQyPoZ6ejKrGGB03gjaBZFMLwIgc1Qbbn+hsH0RvObzhS+XZhr3iuQQJY8S9G85D9KeGPAAdgBo9pj4H2SCvjqM7rkoHUz8cVFdZ5PURNEKZ6y7T0/7xAAAAUeX4bVwAAAEAwBHMEUCIDIhFDgG2HIuADBkGuLobU5a4dlCHoJLliWJ1SYT05z6AiEAjxIoZFFPRNWMGGIjskOTMwXzQ1Wh2e7NxXE1kd1J0QsAdgDuS723dc5guuFCaR+r4Z5mow9+X7By2IMAxHuJeqj9ywAAAUhcZIqHAAAEAwBHMEUCICmJ1rBT09LpkbzxtUC+Hi7nXLR0J+2PmwLp+sJMuqK+AiEAr0NkUnEVKVhAkccIFpYDqHOlZaBsuEhWWrYpg2RtKp0="

export function test_handshake_client_sc_ts(mutable t: &testing::T) {
    let (scts, err) = base64::std_encoding.decode_string(SCTS_BASE64)
    if err != nil {
        t.common.fatal(err)
    }
    let test = &ClientTest { name: "SCT", extensions: [scts], validate: function(state: ConnectionState) -> Error {
        let expected_sc_ts: [[byte]] = [scts[8..<125], scts[127..<245], scts[247..]]
        {
            let n = state.signed_certificate_timestamps.length()
            if n != expected_sc_ts.length() {
                return fmt::errorf("Got %d scts, wanted %d", n, expected_sc_ts.length())
            }
        }
        for (i, expected) in expected_sc_ts {
            {
                let sct = state.signed_certificate_timestamps[i]
                if not bytes::equal(sct, expected) {
                    return fmt::errorf("SCT #%d contained %x, expected %x", i, sct, expected)
                }
            }
        }
        return nil
    } }
    run_client_test_tls12(t, test)
}

export function test_renegotiation_rejected(t: &testing::T) {
    let test = &ClientTest {
        name: "RenegotiationRejected",
        args: ["-state"],
        num_renegotiations: 1,
        renegotiation_expected_to_fail: 1,
        check_renegotiation_error: function(renegotiation_num: integer, err: Error) -> Error {
            if err == nil {
                return errors::new("expected error from renegotiation but got nil")
            }
            if not strings::contains(err.error(), "no renegotiation") {
                return fmt::errorf("expected renegotiation to be rejected but got %q", err)
            }
            return nil
        },
    }
    run_client_test_tls12(t, test)
}

export function test_renegotiate_once(t: &testing::T) {
    let mutable config = test_config_client.clone()
    config.renegotiation = RENEGOTIATE_ONCE_AS_CLIENT
    let test = &ClientTest { name: "RenegotiateOnce", args: ["-state"], config: config, num_renegotiations: 1 }
    run_client_test_tls12(t, test)
}

export function test_renegotiate_twice(t: &testing::T) {
    let mutable config = test_config_client.clone()
    config.renegotiation = RENEGOTIATE_FREELY_AS_CLIENT
    let test = &ClientTest { name: "RenegotiateTwice", args: ["-state"], config: config, num_renegotiations: 2 }
    run_client_test_tls12(t, test)
}

export function test_renegotiate_twice_rejected(t: &testing::T) {
    let mutable config = test_config_client.clone()
    config.renegotiation = RENEGOTIATE_ONCE_AS_CLIENT
    let test = &ClientTest {
        name: "RenegotiateTwiceRejected",
        args: ["-state"],
        config: config,
        num_renegotiations: 2,
        renegotiation_expected_to_fail: 2,
        check_renegotiation_error: function(renegotiation_num: integer, err: Error) -> Error {
            if renegotiation_num == 1 {
                return err
            }
            if err == nil {
                return errors::new("expected error from renegotiation but got nil")
            }
            if not strings::contains(err.error(), "no renegotiation") {
                return fmt::errorf("expected renegotiation to be rejected but got %q", err)
            }
            return nil
        },
    }
    run_client_test_tls12(t, test)
}

export function test_handshake_client_export_keying_material(t: &testing::T) {
    let test = &ClientTest { name: "ExportKeyingMaterial", validate: function(mutable state: ConnectionState) -> Error {
        {
            let (km, err) = state.export_keying_material("test", nil, 42)
            if err != nil {
                return fmt::errorf("ExportKeyingMaterial failed: %v", err)
            } else if km.length() != 42 {
                return fmt::errorf("Got %d bytes from ExportKeyingMaterial, wanted %d", km.length(), 42)
            }
        }
        return nil
    } }
    run_client_test_tls10(t, test)
    run_client_test_tls12(t, test)
    run_client_test_tls13(t, test)
}

let hostname_in_sni_tests: [struct { in: string, out: string }] = [
    struct { in: string, out: string } { in: "", out: "" },
    struct { in: string, out: string } { in: "localhost", out: "localhost" },
    struct { in: string, out: string } { in: "foo, bar, baz and qux", out: "foo, bar, baz and qux" },
    struct { in: string, out: string } { in: "golang.org", out: "golang.org" },
    struct { in: string, out: string } { in: "golang.org.", out: "golang.org" },
    struct { in: string, out: string } { in: "1.2.3.4", out: "" },
    struct { in: string, out: string } { in: "::1", out: "" },
    struct { in: string, out: string } { in: "::1%lo0", out: "" },
    struct { in: string, out: string } { in: "[::1]", out: "" },
    struct { in: string, out: string } { in: "[::1%lo0]", out: "" }
]

export function test_hostname_in_sni(mutable t: &testing::T) {
    for tt in hostname_in_sni_tests {
        let (c, s) = local_pipe(t)
        concurrently { function(host: string) {
            client(c, &Config { server_name: host, insecure_skip_verify: true }).handshake()
        }(tt.in) }
        let header: [byte; 5] = ([byte; 5])::zero()
        {
            let (_, err) = io::read_full(s, header[..])
            if err != nil {
                t.common.fatal(err)
            }
        }
        let record_len = ((header[3] as integer) << 8) | (header[4] as integer)
        let record = ([byte])::with_length(record_len)
        {
            let (_, err) = io::read_full(s, record[..])
            if err != nil {
                t.common.fatal(err)
            }
        }
        c.close()
        s.close()
        let mutable m = ClientHelloMsg {}
        if not m.unmarshal(record) {
            t.common.errorf("unmarshaling ClientHello for %q failed", tt.in)
            continue
        }
        if tt.in != tt.out and m.server_name == tt.in {
            t.common.errorf("prohibited %q found in ClientHello: %x", tt.in, record)
        }
        if m.server_name != tt.out {
            t.common.errorf("expected %q not found in ClientHello: %x", tt.out, record)
        }
    }
}

export function test_server_selecting_unconfigured_cipher_suite(mutable t: &testing::T) {
    let (c, s) = local_pipe(t)
    let err_chan = Channel<Error>::new(1)
    concurrently { function() {
        let mutable client = client(c, &Config { server_name: "foo", cipher_suites: [TLS_RSA_WITH_AES_128_GCM_SHA256] })
        err_chan.send(client.handshake())
    }() }
    let header: [byte; 5] = ([byte; 5])::zero()
    {
        let (_, err) = io::read_full(s, header[..])
        if err != nil {
            t.common.fatal(err)
        }
    }
    let record_len = ((header[3] as integer) << 8) | (header[4] as integer)
    let record = ([byte])::with_length(record_len)
    {
        let (_, err) = io::read_full(s, record)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let server_hello = &ServerHelloMsg { vers: VERSION_TLS12, random: ([byte])::with_length(32), cipher_suite: TLS_RSA_WITH_AES_256_GCM_SHA384 }
    let server_hello_bytes = must_marshal(t, server_hello)
    s.write([
        RECORD_TYPE_HANDSHAKE as byte, (VERSION_TLS12 >> 8) as byte,
        (VERSION_TLS12 & 0xff) as byte, (server_hello_bytes.length() >> 8) as byte,
        server_hello_bytes.length() as byte
    ])
    s.write(server_hello_bytes)
    s.close()
    {
        let err = err_chan.receive()
        if not strings::contains(err.error(), "unconfigured cipher") {
            t.common.fatalf("Expected error about unconfigured cipher suite but got %q", err)
        }
    }
}

export function test_verify_connection(mutable t: &testing::T) {
    t.run("TLSv12", function(t: &testing::T) {
        test_verify_connection_inner(t, VERSION_TLS12)
    })
    t.run("TLSv13", function(t: &testing::T) {
        test_verify_connection_inner(t, VERSION_TLS13)
    })
}

function test_verify_connection_inner(mutable t: &testing::T, version: uint16) {
    let check_fields = function(c: ConnectionState, called: &integer, error_type: string) -> Error {
        if c.version != version {
            return fmt::errorf("%s: got Version %v, want %v", error_type, c.version, version)
        }
        if c.handshake_complete {
            return fmt::errorf("%s: got HandshakeComplete, want false", error_type)
        }
        if c.server_name != "test.golang.example" {
            return fmt::errorf("%s: got ServerName %s, want %s", error_type, c.server_name, "test.golang.example")
        }
        if c.negotiated_protocol != "protocol1" {
            return fmt::errorf("%s: got NegotiatedProtocol %s, want %s", error_type, c.negotiated_protocol, "protocol1")
        }
        if c.cipher_suite == 0 {
            return fmt::errorf("%s: got CipherSuite 0, want non-zero", error_type)
        }
        let mutable want_did_resume = false
        if *called == 2 {
            want_did_resume = true
        }
        if c.did_resume != want_did_resume {
            return fmt::errorf("%s: got DidResume %t, want %t", error_type, c.did_resume, want_did_resume)
        }
        return nil
    }
    let tests: [struct { name: string, configure_server: (&Config, &integer) -> unit, configure_client: (&Config, &integer) -> unit }] = [struct { name: string, configure_server: (&Config, &integer) -> unit, configure_client: (&Config, &integer) -> unit } { name: "RequireAndVerifyClientCert", configure_server: function(mutable config: &Config, mutable called: &integer) {
        config.client_auth = REQUIRE_AND_VERIFY_CLIENT_CERT
        config.verify_connection = function(c: ConnectionState) -> Error {
            *called += 1
            {
                let l = c.peer_certificates.length()
                if l != 1 {
                    return fmt::errorf("server: got len(PeerCertificates) = %d, wanted 1", l)
                }
            }
            if c.verified_chains.length() == 0 {
                return fmt::errorf("server: got len(VerifiedChains) = 0, wanted non-zero")
            }
            return check_fields(c, called, "server")
        }
    }, configure_client: function(mutable config: &Config, mutable called: &integer) {
        config.verify_connection = function(c: ConnectionState) -> Error {
            *called += 1
            {
                let l = c.peer_certificates.length()
                if l != 1 {
                    return fmt::errorf("client: got len(PeerCertificates) = %d, wanted 1", l)
                }
            }
            if c.verified_chains.length() == 0 {
                return fmt::errorf("client: got len(VerifiedChains) = 0, wanted non-zero")
            }
            if c.did_resume {
                return nil
            }
            if c.ocsp_response.length() == 0 {
                return fmt::errorf("client: got len(OCSPResponse) = 0, wanted non-zero")
            }
            if c.signed_certificate_timestamps.length() == 0 {
                return fmt::errorf("client: got len(SignedCertificateTimestamps) = 0, wanted non-zero")
            }
            return check_fields(c, called, "client")
        }
    } }, struct { name: string, configure_server: (&Config, &integer) -> unit, configure_client: (&Config, &integer) -> unit } { name: "InsecureSkipVerify", configure_server: function(mutable config: &Config, mutable called: &integer) {
        config.client_auth = REQUIRE_ANY_CLIENT_CERT
        config.insecure_skip_verify = true
        config.verify_connection = function(c: ConnectionState) -> Error {
            *called += 1
            {
                let l = c.peer_certificates.length()
                if l != 1 {
                    return fmt::errorf("server: got len(PeerCertificates) = %d, wanted 1", l)
                }
            }
            if c.verified_chains != nil {
                return fmt::errorf("server: got Verified Chains %v, want nil", c.verified_chains)
            }
            return check_fields(c, called, "server")
        }
    }, configure_client: function(mutable config: &Config, mutable called: &integer) {
        config.insecure_skip_verify = true
        config.verify_connection = function(c: ConnectionState) -> Error {
            *called += 1
            {
                let l = c.peer_certificates.length()
                if l != 1 {
                    return fmt::errorf("client: got len(PeerCertificates) = %d, wanted 1", l)
                }
            }
            if c.verified_chains != nil {
                return fmt::errorf("server: got Verified Chains %v, want nil", c.verified_chains)
            }
            if c.did_resume {
                return nil
            }
            if c.ocsp_response.length() == 0 {
                return fmt::errorf("client: got len(OCSPResponse) = 0, wanted non-zero")
            }
            if c.signed_certificate_timestamps.length() == 0 {
                return fmt::errorf("client: got len(SignedCertificateTimestamps) = 0, wanted non-zero")
            }
            return check_fields(c, called, "client")
        }
    } }, struct { name: string, configure_server: (&Config, &integer) -> unit, configure_client: (&Config, &integer) -> unit } { name: "NoClientCert", configure_server: function(mutable config: &Config, mutable called: &integer) {
        config.client_auth = NO_CLIENT_CERT
        config.verify_connection = function(c: ConnectionState) -> Error {
            *called += 1
            return check_fields(c, called, "server")
        }
    }, configure_client: function(mutable config: &Config, mutable called: &integer) {
        config.verify_connection = function(c: ConnectionState) -> Error {
            *called += 1
            return check_fields(c, called, "client")
        }
    } }, struct { name: string, configure_server: (&Config, &integer) -> unit, configure_client: (&Config, &integer) -> unit } { name: "RequestClientCert", configure_server: function(mutable config: &Config, mutable called: &integer) {
        config.client_auth = REQUEST_CLIENT_CERT
        config.verify_connection = function(c: ConnectionState) -> Error {
            *called += 1
            return check_fields(c, called, "server")
        }
    }, configure_client: function(mutable config: &Config, mutable called: &integer) {
        config.certificates = nil
        config.verify_connection = function(c: ConnectionState) -> Error {
            *called += 1
            {
                let l = c.peer_certificates.length()
                if l != 1 {
                    return fmt::errorf("client: got len(PeerCertificates) = %d, wanted 1", l)
                }
            }
            if c.verified_chains.length() == 0 {
                return fmt::errorf("client: got len(VerifiedChains) = 0, wanted non-zero")
            }
            if c.did_resume {
                return nil
            }
            if c.ocsp_response.length() == 0 {
                return fmt::errorf("client: got len(OCSPResponse) = 0, wanted non-zero")
            }
            if c.signed_certificate_timestamps.length() == 0 {
                return fmt::errorf("client: got len(SignedCertificateTimestamps) = 0, wanted non-zero")
            }
            return check_fields(c, called, "client")
        }
    } }]
    for test in tests {
        let mutable server_called: integer = 0
        let mutable client_called: integer = 0
        let mutable server_config = &Config {
            max_version: version,
            certificates: [test_rsa2048_cert],
            time: test_time,
            client_c_as: test_client_root_cert_pool,
            next_protos: ["protocol1"],
        }
        server_config.certificates[0].signed_certificate_timestamps = ["dummy sct 1" as [byte], "dummy sct 2" as [byte]]
        server_config.certificates[0].ocsp_staple = "dummy ocsp" as [byte]
        test.configure_server(server_config, &server_called)
        let client_config = &Config {
            max_version: version,
            client_session_cache: new_lru_client_session_cache(32),
            root_c_as: test_root_cert_pool,
            server_name: "test.golang.example",
            certificates: [test_client_rsa2048_cert],
            time: test_time,
            next_protos: ["protocol1"],
        }
        test.configure_client(client_config, &client_called)
        let test_handshake_state = function(name: string, did_resume: boolean) {
            let (_, hs, err) = test_handshake(t, client_config, server_config)
            if err != nil {
                t.common.fatalf("%s: handshake failed: %s", name, err)
            }
            if hs.did_resume != did_resume {
                t.common.errorf("%s: resumed: %v, expected: %v", name, hs.did_resume, did_resume)
            }
            let mutable want_called = 1
            if did_resume {
                want_called = 2
            }
            if client_called != want_called {
                t.common.errorf("%s: expected client VerifyConnection called %d times, did %d times", name, want_called, client_called)
            }
            if server_called != want_called {
                t.common.errorf("%s: expected server VerifyConnection called %d times, did %d times", name, want_called, server_called)
            }
        }
        test_handshake_state(fmt::sprintf("%s-FullHandshake", test.name), false)
        test_handshake_state(fmt::sprintf("%s-Resumption", test.name), true)
    }
}

export function test_verify_peer_certificate(mutable t: &testing::T) {
    t.run("TLSv12", function(t: &testing::T) {
        test_verify_peer_certificate_inner(t, VERSION_TLS12)
    })
    t.run("TLSv13", function(t: &testing::T) {
        test_verify_peer_certificate_inner(t, VERSION_TLS13)
    })
}

function test_verify_peer_certificate_inner(t: &testing::T, version: uint16) {
    let sentinel_err = errors::new("TestVerifyPeerCertificate")
    let verify_peer_certificate_callback = function(mutable called: &boolean, raw_certs: [[byte]], validated_chains: [[&x509::Certificate]]) -> Error {
        {
            let l = raw_certs.length()
            if l != 1 {
                return fmt::errorf("got len(rawCerts) = %d, wanted 1", l)
            }
        }
        if validated_chains.length() == 0 {
            return errors::new("got len(validatedChains) = 0, wanted non-zero")
        }
        *called = true
        return nil
    }
    let verify_connection_callback = function(mutable called: &boolean, is_client: boolean, c: ConnectionState) -> Error {
        {
            let l = c.peer_certificates.length()
            if l != 1 {
                return fmt::errorf("got len(PeerCertificates) = %d, wanted 1", l)
            }
        }
        if c.verified_chains.length() == 0 {
            return fmt::errorf("got len(VerifiedChains) = 0, wanted non-zero")
        }
        if is_client and c.ocsp_response.length() == 0 {
            return fmt::errorf("got len(OCSPResponse) = 0, wanted non-zero")
        }
        *called = true
        return nil
    }
    let tests: [struct { configure_server: (&Config, &boolean) -> unit, configure_client: (&Config, &boolean) -> unit, validate: (&testing::T, integer, boolean, boolean, Error, Error) -> unit }] = [struct { configure_server: (&Config, &boolean) -> unit, configure_client: (&Config, &boolean) -> unit, validate: (&testing::T, integer, boolean, boolean, Error, Error) -> unit } { configure_server: function(mutable config: &Config, called: &boolean) {
        config.insecure_skip_verify = false
        config.verify_peer_certificate = function(raw_certs: [[byte]], validated_chains: [[&x509::Certificate]]) -> Error {
            return verify_peer_certificate_callback(called, raw_certs, validated_chains)
        }
    }, configure_client: function(mutable config: &Config, called: &boolean) {
        config.insecure_skip_verify = false
        config.verify_peer_certificate = function(raw_certs: [[byte]], validated_chains: [[&x509::Certificate]]) -> Error {
            return verify_peer_certificate_callback(called, raw_certs, validated_chains)
        }
    }, validate: function(mutable t: &testing::T, test_no: integer, client_called: boolean, server_called: boolean, client_err: Error, server_err: Error) {
        if client_err != nil {
            t.common.errorf("test[%d]: client handshake failed: %v", test_no, client_err)
        }
        if server_err != nil {
            t.common.errorf("test[%d]: server handshake failed: %v", test_no, server_err)
        }
        if not client_called {
            t.common.errorf("test[%d]: client did not call callback", test_no)
        }
        if not server_called {
            t.common.errorf("test[%d]: server did not call callback", test_no)
        }
    } }, struct { configure_server: (&Config, &boolean) -> unit, configure_client: (&Config, &boolean) -> unit, validate: (&testing::T, integer, boolean, boolean, Error, Error) -> unit } { configure_server: function(mutable config: &Config, called: &boolean) {
        config.insecure_skip_verify = false
        config.verify_peer_certificate = function(raw_certs: [[byte]], validated_chains: [[&x509::Certificate]]) -> Error {
            return sentinel_err
        }
    }, configure_client: function(mutable config: &Config, called: &boolean) {
        config.verify_peer_certificate = nil
    }, validate: function(mutable t: &testing::T, test_no: integer, client_called: boolean, server_called: boolean, client_err: Error, server_err: Error) {
        if server_err != sentinel_err {
            t.common.errorf("#%d: got server error %v, wanted sentinelErr", test_no, server_err)
        }
    } }, struct { configure_server: (&Config, &boolean) -> unit, configure_client: (&Config, &boolean) -> unit, validate: (&testing::T, integer, boolean, boolean, Error, Error) -> unit } { configure_server: function(mutable config: &Config, called: &boolean) {
        config.insecure_skip_verify = false
    }, configure_client: function(mutable config: &Config, called: &boolean) {
        config.verify_peer_certificate = function(raw_certs: [[byte]], validated_chains: [[&x509::Certificate]]) -> Error {
            return sentinel_err
        }
    }, validate: function(mutable t: &testing::T, test_no: integer, client_called: boolean, server_called: boolean, client_err: Error, server_err: Error) {
        if client_err != sentinel_err {
            t.common.errorf("#%d: got client error %v, wanted sentinelErr", test_no, client_err)
        }
    } }, struct { configure_server: (&Config, &boolean) -> unit, configure_client: (&Config, &boolean) -> unit, validate: (&testing::T, integer, boolean, boolean, Error, Error) -> unit } { configure_server: function(mutable config: &Config, called: &boolean) {
        config.insecure_skip_verify = false
    }, configure_client: function(mutable config: &Config, mutable called: &boolean) {
        config.insecure_skip_verify = true
        config.verify_peer_certificate = function(raw_certs: [[byte]], validated_chains: [[&x509::Certificate]]) -> Error {
            {
                let l = raw_certs.length()
                if l != 1 {
                    return fmt::errorf("got len(rawCerts) = %d, wanted 1", l)
                }
            }
            {
                let l = validated_chains.length()
                if l != 0 {
                    return fmt::errorf("got len(validatedChains) = %d, wanted zero", l)
                }
            }
            *called = true
            return nil
        }
    }, validate: function(mutable t: &testing::T, test_no: integer, client_called: boolean, server_called: boolean, client_err: Error, server_err: Error) {
        if client_err != nil {
            t.common.errorf("test[%d]: client handshake failed: %v", test_no, client_err)
        }
        if server_err != nil {
            t.common.errorf("test[%d]: server handshake failed: %v", test_no, server_err)
        }
        if not client_called {
            t.common.errorf("test[%d]: client did not call callback", test_no)
        }
    } }, struct { configure_server: (&Config, &boolean) -> unit, configure_client: (&Config, &boolean) -> unit, validate: (&testing::T, integer, boolean, boolean, Error, Error) -> unit } { configure_server: function(mutable config: &Config, called: &boolean) {
        config.insecure_skip_verify = false
        config.verify_connection = function(c: ConnectionState) -> Error {
            return verify_connection_callback(called, false, c)
        }
    }, configure_client: function(mutable config: &Config, called: &boolean) {
        config.insecure_skip_verify = false
        config.verify_connection = function(c: ConnectionState) -> Error {
            return verify_connection_callback(called, true, c)
        }
    }, validate: function(mutable t: &testing::T, test_no: integer, client_called: boolean, server_called: boolean, client_err: Error, server_err: Error) {
        if client_err != nil {
            t.common.errorf("test[%d]: client handshake failed: %v", test_no, client_err)
        }
        if server_err != nil {
            t.common.errorf("test[%d]: server handshake failed: %v", test_no, server_err)
        }
        if not client_called {
            t.common.errorf("test[%d]: client did not call callback", test_no)
        }
        if not server_called {
            t.common.errorf("test[%d]: server did not call callback", test_no)
        }
    } }, struct { configure_server: (&Config, &boolean) -> unit, configure_client: (&Config, &boolean) -> unit, validate: (&testing::T, integer, boolean, boolean, Error, Error) -> unit } { configure_server: function(mutable config: &Config, called: &boolean) {
        config.insecure_skip_verify = false
        config.verify_connection = function(c: ConnectionState) -> Error {
            return sentinel_err
        }
    }, configure_client: function(mutable config: &Config, called: &boolean) {
        config.insecure_skip_verify = false
        config.verify_connection = nil
    }, validate: function(mutable t: &testing::T, test_no: integer, client_called: boolean, server_called: boolean, client_err: Error, server_err: Error) {
        if server_err != sentinel_err {
            t.common.errorf("#%d: got server error %v, wanted sentinelErr", test_no, server_err)
        }
    } }, struct { configure_server: (&Config, &boolean) -> unit, configure_client: (&Config, &boolean) -> unit, validate: (&testing::T, integer, boolean, boolean, Error, Error) -> unit } { configure_server: function(mutable config: &Config, called: &boolean) {
        config.insecure_skip_verify = false
        config.verify_connection = nil
    }, configure_client: function(mutable config: &Config, called: &boolean) {
        config.insecure_skip_verify = false
        config.verify_connection = function(c: ConnectionState) -> Error {
            return sentinel_err
        }
    }, validate: function(mutable t: &testing::T, test_no: integer, client_called: boolean, server_called: boolean, client_err: Error, server_err: Error) {
        if client_err != sentinel_err {
            t.common.errorf("#%d: got client error %v, wanted sentinelErr", test_no, client_err)
        }
    } }, struct { configure_server: (&Config, &boolean) -> unit, configure_client: (&Config, &boolean) -> unit, validate: (&testing::T, integer, boolean, boolean, Error, Error) -> unit } { configure_server: function(mutable config: &Config, called: &boolean) {
        config.insecure_skip_verify = false
        config.verify_peer_certificate = function(raw_certs: [[byte]], validated_chains: [[&x509::Certificate]]) -> Error {
            return verify_peer_certificate_callback(called, raw_certs, validated_chains)
        }
        config.verify_connection = function(c: ConnectionState) -> Error {
            return sentinel_err
        }
    }, configure_client: function(mutable config: &Config, called: &boolean) {
        config.insecure_skip_verify = false
        config.verify_peer_certificate = nil
        config.verify_connection = nil
    }, validate: function(mutable t: &testing::T, test_no: integer, client_called: boolean, server_called: boolean, client_err: Error, server_err: Error) {
        if server_err != sentinel_err {
            t.common.errorf("#%d: got server error %v, wanted sentinelErr", test_no, server_err)
        }
        if not server_called {
            t.common.errorf("test[%d]: server did not call callback", test_no)
        }
    } }, struct { configure_server: (&Config, &boolean) -> unit, configure_client: (&Config, &boolean) -> unit, validate: (&testing::T, integer, boolean, boolean, Error, Error) -> unit } { configure_server: function(mutable config: &Config, called: &boolean) {
        config.insecure_skip_verify = false
        config.verify_peer_certificate = nil
        config.verify_connection = nil
    }, configure_client: function(mutable config: &Config, called: &boolean) {
        config.insecure_skip_verify = false
        config.verify_peer_certificate = function(raw_certs: [[byte]], validated_chains: [[&x509::Certificate]]) -> Error {
            return verify_peer_certificate_callback(called, raw_certs, validated_chains)
        }
        config.verify_connection = function(c: ConnectionState) -> Error {
            return sentinel_err
        }
    }, validate: function(mutable t: &testing::T, test_no: integer, client_called: boolean, server_called: boolean, client_err: Error, server_err: Error) {
        if client_err != sentinel_err {
            t.common.errorf("#%d: got client error %v, wanted sentinelErr", test_no, client_err)
        }
        if not client_called {
            t.common.errorf("test[%d]: client did not call callback", test_no)
        }
    } }]
    for (i, test) in tests {
        let (c, s) = local_pipe(t)
        let done = Channel<Error>::new()
        let mutable client_called: boolean = false
        let mutable server_called: boolean = false
        concurrently { function() {
            let mutable config = test_config_server.clone()
            config.client_auth = REQUIRE_AND_VERIFY_CLIENT_CERT
            config.max_version = version
            config.certificates = [test_rsa2048_cert]
            config.certificates[0].signed_certificate_timestamps = ["dummy sct 1" as [byte], "dummy sct 2" as [byte]]
            config.certificates[0].ocsp_staple = "dummy ocsp" as [byte]
            test.configure_server(config, &server_called)
            let err = server(s, config).handshake()
            s.close()
            done.send(err)
        }() }
        let mutable config = test_config_client.clone()
        config.certificates = [test_client_rsa2048_cert]
        config.max_version = version
        test.configure_client(config, &client_called)
        let client_err = client(c, config).handshake()
        c.close()
        let server_err = done.receive()
        test.validate(t, i, client_called, server_called, client_err, server_err)
    }
}

// BrokenConn wraps a net.Conn and causes all Writes after a certain number to
// fail with brokenConnErr.
struct BrokenConn {
    export conn: net::Conn,
    break_after: integer,
    num_writes: integer,
}

export function (self_recv: BrokenConn).close() -> Error {
    return self_recv.conn.close()
}

export function (self_recv: BrokenConn).local_addr() -> net::Addr {
    return self_recv.conn.local_addr()
}

export function (self_recv: BrokenConn).read(b: [byte]) -> (integer, Error) {
    return self_recv.conn.read(b)
}

export function (self_recv: BrokenConn).remote_addr() -> net::Addr {
    return self_recv.conn.remote_addr()
}

export function (self_recv: BrokenConn).set_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_deadline(t)
}

export function (self_recv: BrokenConn).set_read_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_read_deadline(t)
}

export function (self_recv: BrokenConn).set_write_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_write_deadline(t)
}

// broken_conn_err is the error that brokenConn returns once exhausted.
let broken_conn_err = errors::new("too many writes to brokenConn")

export function (mutable b: &BrokenConn).write(data: [byte]) -> (integer, Error) {
    if b.num_writes >= b.break_after {
        return (0, broken_conn_err)
    }
    b.num_writes += 1
    return b.conn.write(data)
}

export function test_failed_write(mutable t: &testing::T) {
    for break_after in [0, 1] {
        let (c, s) = local_pipe(t)
        let done = Channel<boolean>::new()
        concurrently { function() {
            server(s, test_config_server.clone()).handshake()
            s.close()
            done.send(true)
        }() }
        let broken_c = &BrokenConn { conn: c, break_after: break_after }
        let err = client(broken_c, test_config_client.clone()).handshake()
        if err != broken_conn_err {
            t.common.errorf("#%d: expected error from brokenConn but got %q", break_after, err)
        }
        broken_c.conn.close()
        done.receive()
    }
}

// WriteCountingConn wraps a net.Conn and counts the number of Write calls.
struct WriteCountingConn {
    export conn: net::Conn,
    num_writes: integer,
}

export function (self_recv: WriteCountingConn).close() -> Error {
    return self_recv.conn.close()
}

export function (self_recv: WriteCountingConn).local_addr() -> net::Addr {
    return self_recv.conn.local_addr()
}

export function (self_recv: WriteCountingConn).read(b: [byte]) -> (integer, Error) {
    return self_recv.conn.read(b)
}

export function (self_recv: WriteCountingConn).remote_addr() -> net::Addr {
    return self_recv.conn.remote_addr()
}

export function (self_recv: WriteCountingConn).set_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_deadline(t)
}

export function (self_recv: WriteCountingConn).set_read_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_read_deadline(t)
}

export function (self_recv: WriteCountingConn).set_write_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_write_deadline(t)
}

export function (mutable wcc: &WriteCountingConn).write(data: [byte]) -> (integer, Error) {
    wcc.num_writes += 1
    return wcc.conn.write(data)
}

export function test_buffering(mutable t: &testing::T) {
    t.run("TLSv12", function(t: &testing::T) {
        test_buffering_inner(t, VERSION_TLS12)
    })
    t.run("TLSv13", function(t: &testing::T) {
        test_buffering_inner(t, VERSION_TLS13)
    })
}

function test_buffering_inner(mutable t: &testing::T, version: uint16) {
    let (c, s) = local_pipe(t)
    let done = Channel<boolean>::new()
    let client_wcc = &WriteCountingConn { conn: c }
    let server_wcc = &WriteCountingConn { conn: s }
    concurrently { function() {
        let mutable config = test_config_server.clone()
        config.max_version = version
        server(server_wcc, config).handshake()
        server_wcc.conn.close()
        done.send(true)
    }() }
    let err = client(client_wcc, test_config_client.clone()).handshake()
    if err != nil {
        t.common.fatal(err)
    }
    client_wcc.conn.close()
    done.receive()
    let mutable expected_client: integer = 0
    let mutable expected_server: integer = 0
    if version == VERSION_TLS13 {
        expected_client = 2
        expected_server = 1
    } else {
        expected_client = 2
        expected_server = 2
    }
    {
        let n = client_wcc.num_writes
        if n != expected_client {
            t.common.errorf("expected client handshake to complete with %d writes, but saw %d", expected_client, n)
        }
    }
    {
        let n = server_wcc.num_writes
        if n != expected_server {
            t.common.errorf("expected server handshake to complete with %d writes, but saw %d", expected_server, n)
        }
    }
}

export function test_alert_flushing(mutable t: &testing::T) {
    let (c, s) = local_pipe(t)
    let done = Channel<boolean>::new()
    let client_wcc = &WriteCountingConn { conn: c }
    let server_wcc = &WriteCountingConn { conn: s }
    let mutable server_config = test_config_server.clone()
    let mutable broken_key = rsa::PrivateKey { public_key: test_rsa2048_key.public_key }
    broken_key.d = big::new_int(42)
    server_config.certificates = [Certificate { certificate: test_rsa2048_cert.certificate, private_key: &broken_key }]
    concurrently { function() {
        server(server_wcc, server_config).handshake()
        server_wcc.conn.close()
        done.send(true)
    }() }
    let err = client(client_wcc, test_config_client.clone()).handshake()
    if err == nil {
        t.common.fatal("client unexpectedly returned no error")
    }
    const EXPECTED_ERROR = "remote error: tls: internal error"
    {
        let e = err.error()
        if not strings::contains(e, EXPECTED_ERROR) {
            t.common.fatalf("expected to find %q in error but error was %q", EXPECTED_ERROR, e)
        }
    }
    client_wcc.conn.close()
    done.receive()
    {
        let n = server_wcc.num_writes
        if n != 1 {
            t.common.errorf("expected server handshake to complete with one write, but saw %d", n)
        }
    }
}

export function test_handshake_race(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("skipping in -short mode")
    }
    t.parallel()
    {
        let mutable i = 0
        while i < 32 {
            let (c, s) = local_pipe(t)
            concurrently { function() {
                let mutable server = server(s, test_config_server.clone())
                {
                    let err = server.handshake()
                    if err != nil {
                        panic(err)
                    }
                }
                let request: [byte; 1] = ([byte; 1])::zero()
                {
                    let (n, err) = server.read(request[..])
                    if err != nil or n != 1 {
                        panic(err)
                    }
                }
                server.write(request[..])
                server.close()
            }() }
            let start_write = Channel<struct {}>::new()
            let start_read = Channel<struct {}>::new()
            let read_done = Channel<struct {}>::new(1)
            let mutable client = client(c, test_config_client.clone())
            concurrently { function() {
                start_write.receive()
                let request: [byte; 1] = ([byte; 1])::zero()
                client.write(request[..])
            }() }
            concurrently { function() {
                start_read.receive()
                let reply: [byte; 1] = ([byte; 1])::zero()
                {
                    let (_, err) = io::read_full(client, reply[..])
                    if err != nil {
                        panic(err)
                    }
                }
                c.close()
                read_done.send(struct {})
            }() }
            if i & 1 == 1 {
                start_write.send(struct {})
                start_read.send(struct {})
            } else {
                start_read.send(struct {})
                start_write.send(struct {})
            }
            read_done.receive()
            i += 1
        }
    }
}

let get_client_certificate_tests: [struct { setup: (&Config, &Config) -> unit, expected_client_error: string, verify: (&testing::T, integer, &ConnectionState) -> unit }] = [struct { setup: (&Config, &Config) -> unit, expected_client_error: string, verify: (&testing::T, integer, &ConnectionState) -> unit } { setup: function(mutable client_config: &Config, mutable server_config: &Config) {
    server_config.client_c_as = nil
    client_config.get_client_certificate = function(cri: &CertificateRequestInfo) -> (&Certificate, Error) {
        if cri.signature_schemes.length() == 0 {
            panic("empty SignatureSchemes")
        }
        if cri.acceptable_c_as.length() != 0 {
            panic("AcceptableCAs should have been empty")
        }
        return (&Certificate {}, nil)
    }
}, expected_client_error: "", verify: function(mutable t: &testing::T, test_num: integer, cs: &ConnectionState) {
    {
        let l = cs.peer_certificates.length()
        if l != 0 {
            t.common.errorf("#%d: expected no certificates but got %d", test_num, l)
        }
    }
} }, struct { setup: (&Config, &Config) -> unit, expected_client_error: string, verify: (&testing::T, integer, &ConnectionState) -> unit } { setup: function(mutable client_config: &Config, server_config: &Config) {
    client_config.max_version = VERSION_TLS11
    client_config.get_client_certificate = function(cri: &CertificateRequestInfo) -> (&Certificate, Error) {
        if cri.signature_schemes.length() == 0 {
            panic("empty SignatureSchemes")
        }
        return (&Certificate {}, nil)
    }
}, expected_client_error: "", verify: function(mutable t: &testing::T, test_num: integer, cs: &ConnectionState) {
    {
        let l = cs.peer_certificates.length()
        if l != 0 {
            t.common.errorf("#%d: expected no certificates but got %d", test_num, l)
        }
    }
} }, struct { setup: (&Config, &Config) -> unit, expected_client_error: string, verify: (&testing::T, integer, &ConnectionState) -> unit } { setup: function(mutable client_config: &Config, server_config: &Config) {
    client_config.get_client_certificate = function(cri: &CertificateRequestInfo) -> (&Certificate, Error) {
        return (nil, errors::new("GetClientCertificate"))
    }
}, expected_client_error: "GetClientCertificate", verify: function(t: &testing::T, test_num: integer, cs: &ConnectionState) {
} }, struct { setup: (&Config, &Config) -> unit, expected_client_error: string, verify: (&testing::T, integer, &ConnectionState) -> unit } { setup: function(mutable client_config: &Config, server_config: &Config) {
    client_config.get_client_certificate = function(cri: &CertificateRequestInfo) -> (&Certificate, Error) {
        if cri.acceptable_c_as.length() == 0 {
            panic("empty AcceptableCAs")
        }
        let cert = &test_client_rsa2048_cert
        return (cert, nil)
    }
}, expected_client_error: "", verify: function(mutable t: &testing::T, test_num: integer, cs: &ConnectionState) {
    if cs.verified_chains.length() == 0 {
        t.common.errorf("#%d: expected some verified chains, but found none", test_num)
    }
} }]

export function test_get_client_certificate(mutable t: &testing::T) {
    t.run("TLSv12", function(t: &testing::T) {
        test_get_client_certificate_inner(t, VERSION_TLS12)
    })
    t.run("TLSv13", function(t: &testing::T) {
        test_get_client_certificate_inner(t, VERSION_TLS13)
    })
}

function test_get_client_certificate_inner(mutable t: &testing::T, version: uint16) {
    for (i, test) in get_client_certificate_tests {
        let mutable server_config = test_config_server.clone()
        server_config.certificates = [test_rsa2048_cert]
        server_config.client_auth = VERIFY_CLIENT_CERT_IF_GIVEN
        server_config.min_version = VERSION_TLS10
        server_config.max_version = version
        let mutable client_config = test_config_client.clone()
        client_config.certificates = [test_client_rsa2048_cert]
        client_config.min_version = VERSION_TLS10
        client_config.max_version = version
        test.setup(client_config, server_config)
        if fips140tls::required() and client_config.max_version == VERSION_TLS11 {
            t.common.logf("skipping test %d for FIPS mode", i)
            continue
        }
        struct ServerResult {
            cs: ConnectionState,
            err: Error,
        }
        let (c, s) = local_pipe(t)
        let done = Channel<ServerResult>::new()
        concurrently { function() {
            defer s.close()
            let mutable server = server(s, server_config)
            let err = server.handshake()
            let mutable cs = ConnectionState {}
            if err == nil {
                cs = server.connection_state()
            }
            done.send(ServerResult { cs: cs, err: err })
        }() }
        let client_err = client(c, client_config).handshake()
        c.close()
        let mutable result = done.receive()
        if client_err != nil {
            if test.expected_client_error.length() == 0 {
                t.common.errorf("#%d: client error: %v", i, client_err)
            } else {
                {
                    let got = client_err.error()
                    if got != test.expected_client_error {
                        t.common.errorf("#%d: expected client error %q, but got %q", i, test.expected_client_error, got)
                    } else {
                        test.verify(t, i, &result.cs)
                    }
                }
            }
        } else if test.expected_client_error.length() > 0 {
            t.common.errorf("#%d: expected client error %q, but got no error", i, test.expected_client_error)
        } else {
            {
                let err = result.err
                if err != nil {
                    t.common.errorf("#%d: server error: %v", i, err)
                } else {
                    test.verify(t, i, &result.cs)
                }
            }
        }
    }
}

export function test_rsapss_key_error(mutable t: &testing::T) {
    let (b, _) = pem::decode("\n-----BEGIN CERTIFICATE-----\nMIIDZTCCAhygAwIBAgIUCF2x0FyTgZG0CC9QTDjGWkB5vgEwPgYJKoZIhvcNAQEK\nMDGgDTALBglghkgBZQMEAgGhGjAYBgkqhkiG9w0BAQgwCwYJYIZIAWUDBAIBogQC\nAgDeMBIxEDAOBgNVBAMMB1JTQS1QU1MwHhcNMTgwNjI3MjI0NDM2WhcNMTgwNzI3\nMjI0NDM2WjASMRAwDgYDVQQDDAdSU0EtUFNTMIIBIDALBgkqhkiG9w0BAQoDggEP\nADCCAQoCggEBANxDm0f76JdI06YzsjB3AmmjIYkwUEGxePlafmIASFjDZl/elD0Z\n/a7xLX468b0qGxLS5al7XCcEprSdsDR6DF5L520+pCbpfLyPOjuOvGmk9KzVX4x5\nb05YXYuXdsQ0Kjxcx2i3jjCday6scIhMJVgBZxTEyMj1thPQM14SHzKCd/m6HmCL\nQmswpH2yMAAcBRWzRpp/vdH5DeOJEB3aelq7094no731mrLUCHRiZ1htq8BDB3ou\nczwqgwspbqZ4dnMXl2MvfySQ5wJUxQwILbiuAKO2lVVPUbFXHE9pgtznNoPvKwQT\nJNcX8ee8WIZc2SEGzofjk3NpjR+2ADB2u3sCAwEAAaNTMFEwHQYDVR0OBBYEFNEz\nAdyJ2f+fU+vSCS6QzohnOnprMB8GA1UdIwQYMBaAFNEzAdyJ2f+fU+vSCS6Qzohn\nOnprMA8GA1UdEwEB/wQFMAMBAf8wPgYJKoZIhvcNAQEKMDGgDTALBglghkgBZQME\nAgGhGjAYBgkqhkiG9w0BAQgwCwYJYIZIAWUDBAIBogQCAgDeA4IBAQCjEdrR5aab\nsZmCwrMeKidXgfkmWvfuLDE+TCbaqDZp7BMWcMQXT9O0UoUT5kqgKj2ARm2pEW0Z\nH3Z1vj3bbds72qcDIJXp+l0fekyLGeCrX/CbgnMZXEP7+/+P416p34ChR1Wz4dU1\nKD3gdsUuTKKeMUog3plxlxQDhRQmiL25ygH1LmjLd6dtIt0GVRGr8lj3euVeprqZ\nbZ3Uq5eLfsn8oPgfC57gpO6yiN+UURRTlK3bgYvLh4VWB3XXk9UaQZ7Mq1tpXjoD\nHYFybkWzibkZp4WRo+Fa28rirH+/wHt0vfeN7UCceURZEx4JaxIIfe4ku7uDRhJi\nRwBA9Xk1KBNF\n-----END CERTIFICATE-----" as [byte])
    if b == nil {
        t.common.fatal("Failed to decode certificate")
    }
    let (cert, err) = x509::parse_certificate(b.bytes)
    if err != nil {
        return
    }
    {
        let (_, ok) = try_as<&rsa::PublicKey>(cert.public_key)
        if ok {
            t.common.error("A RSASSA-PSS certificate was parsed like a PKCS#1 v1.5 one, and it will be mistakenly used with rsa_pss_rsae_* signature algorithms")
        }
    }
}

export function test_close_client_connection_on_idle_server(mutable t: &testing::T) {
    let (client_conn, server_conn) = local_pipe(t)
    let mutable client = client(client_conn, test_config_client.clone())
    concurrently { function() {
        let b: [byte; 1] = ([byte; 1])::zero()
        server_conn.read(b[..])
        client.close()
    }() }
    client.set_write_deadline(time::now().add(time::MINUTE))
    let err = client.handshake()
    if err != nil {
        {
            let (err, ok) = try_as<net::ErrorValue>(err)
            if ok and err.timeout() {
                t.common.errorf("Expected a closed network connection error but got '%s'", err.error())
            }
        }
    } else {
        t.common.errorf("Error expected, but no error returned")
    }
}

function test_downgrade_canary_inner(t: &testing::T, client_version: uint16, server_version: uint16) -> Error {
    defer function() {
        testing_only_force_downgrade_canary = false
    }()
    testing_only_force_downgrade_canary = true
    let mutable client_config = test_config_client.clone()
    client_config.min_version = VERSION_TLS10
    client_config.max_version = client_version
    let mutable server_config = test_config_server.clone()
    server_config.min_version = VERSION_TLS10
    server_config.max_version = server_version
    let (_, _, err) = test_handshake(t, client_config, server_config)
    return err
}

export function test_downgrade_canary(mutable t: &testing::T) {
    {
        let err = test_downgrade_canary_inner(t, VERSION_TLS13, VERSION_TLS12)
        if err == nil {
            t.common.errorf("downgrade from TLS 1.3 to TLS 1.2 was not detected")
        }
    }
    if testing::short() {
        t.common.skip("skipping the rest of the checks in short mode")
    }
    {
        let err = test_downgrade_canary_inner(t, VERSION_TLS13, VERSION_TLS11)
        if err == nil {
            t.common.errorf("downgrade from TLS 1.3 to TLS 1.1 was not detected")
        }
    }
    {
        let err = test_downgrade_canary_inner(t, VERSION_TLS13, VERSION_TLS10)
        if err == nil {
            t.common.errorf("downgrade from TLS 1.3 to TLS 1.0 was not detected")
        }
    }
    {
        let err = test_downgrade_canary_inner(t, VERSION_TLS12, VERSION_TLS11)
        if err == nil {
            t.common.errorf("downgrade from TLS 1.2 to TLS 1.1 was not detected")
        }
    }
    {
        let err = test_downgrade_canary_inner(t, VERSION_TLS12, VERSION_TLS10)
        if err == nil {
            t.common.errorf("downgrade from TLS 1.2 to TLS 1.0 was not detected")
        }
    }
    {
        let err = test_downgrade_canary_inner(t, VERSION_TLS13, VERSION_TLS13)
        if err != nil {
            t.common.errorf("server unexpectedly sent downgrade canary for TLS 1.3")
        }
    }
    {
        let err = test_downgrade_canary_inner(t, VERSION_TLS12, VERSION_TLS12)
        if err != nil {
            t.common.errorf("client didn't ignore expected TLS 1.2 canary")
        }
    }
    if not fips140tls::required() {
        {
            let err = test_downgrade_canary_inner(t, VERSION_TLS11, VERSION_TLS11)
            if err != nil {
                t.common.errorf("client unexpectedly reacted to a canary in TLS 1.1")
            }
        }
        {
            let err = test_downgrade_canary_inner(t, VERSION_TLS10, VERSION_TLS10)
            if err != nil {
                t.common.errorf("client unexpectedly reacted to a canary in TLS 1.0")
            }
        }
    } else {
        t.common.logf("skipping TLS 1.1 and TLS 1.0 downgrade canary checks in FIPS mode")
    }
}

export function test_resumption_keeps_ocsp_and_sct(mutable t: &testing::T) {
    t.run("TLSv12", function(t: &testing::T) {
        test_resumption_keeps_ocsp_and_sct_inner(t, VERSION_TLS12)
    })
    t.run("TLSv13", function(t: &testing::T) {
        test_resumption_keeps_ocsp_and_sct_inner(t, VERSION_TLS13)
    })
}

function test_resumption_keeps_ocsp_and_sct_inner(mutable t: &testing::T, ver: uint16) {
    let client_config = &Config {
        max_version: ver,
        client_session_cache: new_lru_client_session_cache(32),
        server_name: "test.golang.example",
        root_c_as: test_root_cert_pool,
        time: test_time,
    }
    let mutable server_config = test_config_server.clone()
    server_config.certificates = [test_rsa2048_cert]
    server_config.max_version = ver
    server_config.certificates[0].ocsp_staple = [1, 2, 3]
    server_config.certificates[0].signed_certificate_timestamps = [[4, 5, 6]]
    let (_, mutable ccs, mutable err) = test_handshake(t, client_config, server_config)
    if err != nil {
        t.common.fatalf("handshake failed: %s", err)
    }
    if not bytes::equal(ccs.ocsp_response, server_config.certificates[0].ocsp_staple) {
        t.common.errorf("client ConnectionState contained unexpected OCSPResponse: wanted %v, got %v", server_config.certificates[0].ocsp_staple, ccs.ocsp_response)
    }
    if not reflect::deep_equal(ccs.signed_certificate_timestamps, server_config.certificates[0].signed_certificate_timestamps) {
        t.common.errorf("client ConnectionState contained unexpected SignedCertificateTimestamps: wanted %v, got %v", server_config.certificates[0].signed_certificate_timestamps, ccs.signed_certificate_timestamps)
    }
    let old_sc_ts = server_config.certificates[0].signed_certificate_timestamps
    server_config.certificates[0].signed_certificate_timestamps = nil
    (_, ccs, err) = test_handshake(t, client_config, server_config)
    if err != nil {
        t.common.fatalf("handshake failed: %s", err)
    }
    if not ccs.did_resume {
        t.common.fatalf("expected session to be resumed")
    }
    if not bytes::equal(ccs.ocsp_response, server_config.certificates[0].ocsp_staple) {
        t.common.errorf("client ConnectionState contained unexpected OCSPResponse after resumption: wanted %v, got %v", server_config.certificates[0].ocsp_staple, ccs.ocsp_response)
    }
    if not reflect::deep_equal(ccs.signed_certificate_timestamps, old_sc_ts) {
        t.common.errorf("client ConnectionState contained unexpected SignedCertificateTimestamps after resumption: wanted %v, got %v", old_sc_ts, ccs.signed_certificate_timestamps)
    }
    if ver == VERSION_TLS13 {
        return
    }
    server_config.certificates[0].signed_certificate_timestamps = [[7, 8, 9]]
    (_, ccs, err) = test_handshake(t, client_config, server_config)
    if err != nil {
        t.common.fatalf("handshake failed: %s", err)
    }
    if not ccs.did_resume {
        t.common.fatalf("expected session to be resumed")
    }
    if not reflect::deep_equal(ccs.signed_certificate_timestamps, server_config.certificates[0].signed_certificate_timestamps) {
        t.common.errorf("client ConnectionState contained unexpected SignedCertificateTimestamps after resumption: wanted %v, got %v", server_config.certificates[0].signed_certificate_timestamps, ccs.signed_certificate_timestamps)
    }
}

// test_client_handshake_context_cancellation tests that canceling
// the context given to the client side conn.HandshakeContext
// interrupts the in-progress handshake.
export function test_client_handshake_context_cancellation(mutable t: &testing::T) {
    let (c, s) = local_pipe(t)
    let (ctx, cancel) = context::with_cancel(context::background())
    let unblock_server = Channel<struct {}>::new()
    defer unblock_server.close()
    concurrently { function() {
        cancel()
        unblock_server.receive()
        _ = s.close()
    }() }
    let mutable cli = client(c, test_config_client.clone())
    let mutable err = cli.handshake_context(ctx)
    if err == nil {
        t.common.fatal("Client handshake did not error when the context was canceled")
    }
    if err != context::canceled {
        t.common.errorf("Unexpected client handshake error: %v", err)
    }
    if runtime::GOOS == "js" or runtime::GOOS == "wasip1" {
        t.common.skip("conn.Close does not error as expected when called multiple times on GOOS=js or GOOS=wasip1")
    }
    err = cli.close()
    if err == nil {
        t.common.error("Client connection was not closed when the context was canceled")
    }
}

// test_tls13_only_client_hello_cipher_suite tests that when a client states that
// it only supports TLS 1.3, it correctly advertises only TLS 1.3 ciphers.
export function test_tls13_only_client_hello_cipher_suite(mutable t: &testing::T) {
    let tls13_tests: [struct { name: string, ciphers: [uint16] }] = [
        struct { name: string, ciphers: [uint16] } { name: "nil", ciphers: nil },
        struct { name: string, ciphers: [uint16] } { name: "empty", ciphers: [] },
        struct { name: string, ciphers: [uint16] } { name: "some TLS 1.2 cipher", ciphers: [TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256] },
        struct { name: string, ciphers: [uint16] } { name: "some TLS 1.3 cipher", ciphers: [TLS_AES_128_GCM_SHA256] },
        struct { name: string, ciphers: [uint16] } { name: "some TLS 1.2 and 1.3 ciphers", ciphers: [TLS_ECDHE_ECDSA_WITH_AES_256_GCM_SHA384, TLS_AES_256_GCM_SHA384] }
    ]
    for tt in tls13_tests {
        t.run(tt.name, function(mutable t: &testing::T) {
            t.parallel()
            test_tls13_only_client_hello_cipher_suite_inner(t, tt.ciphers)
        })
    }
}

function test_tls13_only_client_hello_cipher_suite_inner(mutable t: &testing::T, ciphers: [uint16]) {
    let server_config = &Config { certificates: test_config_server.certificates, get_config_for_client: function(chi: &ClientHelloInfo) -> (&Config, Error) {
        let mutable expected_ciphersuites = default_cipher_suites_tls13_no_aes
        if fips140tls::required() {
            expected_ciphersuites = allowed_cipher_suites_tls13_fips
        }
        if chi.cipher_suites.length() != expected_ciphersuites.length() {
            t.common.errorf("only TLS 1.3 suites should be advertised, got=%x", chi.cipher_suites)
        } else {
            for i in 0..<expected_ciphersuites.length() {
                {
                    let want = expected_ciphersuites[i]
                    let got = chi.cipher_suites[i]
                    if want != got {
                        t.common.errorf("cipher at index %d does not match, want=%x, got=%x", i, want, got)
                    }
                }
            }
        }
        return (nil, nil)
    } }
    let client_config = &Config { min_version: VERSION_TLS13, cipher_suites: ciphers, insecure_skip_verify: true }
    {
        let (_, _, err) = test_handshake(t, client_config, server_config)
        if err != nil {
            t.common.fatalf("handshake failed: %s", err)
        }
    }
}

// DiscardConn wraps a net.Conn but discards all writes, but reports that they happened.
struct DiscardConn {
    export conn: net::Conn,
}

export function (self_recv: DiscardConn).close() -> Error {
    return self_recv.conn.close()
}

export function (self_recv: DiscardConn).local_addr() -> net::Addr {
    return self_recv.conn.local_addr()
}

export function (self_recv: DiscardConn).read(b: [byte]) -> (integer, Error) {
    return self_recv.conn.read(b)
}

export function (self_recv: DiscardConn).remote_addr() -> net::Addr {
    return self_recv.conn.remote_addr()
}

export function (self_recv: DiscardConn).set_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_deadline(t)
}

export function (self_recv: DiscardConn).set_read_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_read_deadline(t)
}

export function (self_recv: DiscardConn).set_write_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_write_deadline(t)
}

export function (dc: &DiscardConn).write(data: [byte]) -> (integer, Error) {
    return (data.length(), nil)
}

export function test_handshake_rsa_too_big(mutable t: &testing::T) {
    // LARGE_RSA_KEY_CERT_PEM contains a 8193 bit RSA key
    const LARGE_RSA_KEY_CERT_PEM = "-----BEGIN CERTIFICATE-----\nMIIInjCCBIWgAwIBAgIBAjANBgkqhkiG9w0BAQsFADASMRAwDgYDVQQDEwd0ZXN0\naW5nMB4XDTIzMDYwNzIxMjMzNloXDTIzMDYwNzIzMjMzNlowEjEQMA4GA1UEAxMH\ndGVzdGluZzCCBCIwDQYJKoZIhvcNAQEBBQADggQPADCCBAoCggQBAWdHsf6Rh2Ca\nn2SQwn4t4OQrOjbLLdGE1pM6TBKKrHUFy62uEL8atNjlcfXIsa4aEu3xNGiqxqur\nZectlkZbm0FkaaQ1Wr9oikDY3KfjuaXdPdO/XC/h8AKNxlDOylyXwUSK/CuYb+1j\ngy8yF5QFvVfwW/xwTlHmhUeSkVSQPosfQ6yXNNsmMzkd+ZPWLrfq4R+wiNtwYGu0\nWSBcI/M9o8/vrNLnIppoiBJJ13j9CR1ToEAzOFh9wwRWLY10oZhoh1ONN1KQURx4\nqedzvvP2DSjZbUccdvl2rBGvZpzfOiFdm1FCnxB0c72Cqx+GTHXBFf8bsa7KHky9\nsNO1GUanbq17WoDNgwbY6H51bfShqv0CErxatwWox3we4EcAmFHPVTCYL1oWVMGo\na3Eth91NZj+b/nGhF9lhHKGzXSv9brmLLkfvM1jA6XhNhA7BQ5Vz67lj2j3XfXdh\nt/BU5pBXbL4Ut4mIhT1YnKXAjX2/LF5RHQTE8Vwkx5JAEKZyUEGOReD/B+7GOrLp\nHduMT9vZAc5aR2k9I8qq1zBAzsL69lyQNAPaDYd1BIAjUety9gAYaSQffCgAgpRO\nGt+DYvxS+7AT/yEd5h74MU2AH7KrAkbXOtlwupiGwhMVTstncDJWXMJqbBhyHPF8\n3UmZH0hbL4PYmzSj9LDWQQXI2tv6vrCpfts3Cqhqxz9vRpgY7t1Wu6l/r+KxYYz3\n1pcGpPvRmPh0DJm7cPTiXqPnZcPt+ulSaSdlxmd19OnvG5awp0fXhxryZVwuiT8G\nVDkhyARrxYrdjlINsZJZbQjO0t8ketXAELJOnbFXXzeCOosyOHkLwsqOO96AVJA8\n45ZVL5m95ClGy0RSrjVIkXsxTAMVG6SPAqKwk6vmTdRGuSPS4rhgckPVDHmccmuq\ndfnT2YkX+wB2/M3oCgU+s30fAHGkbGZ0pCdNbFYFZLiH0iiMbTDl/0L/z7IdK0nH\nGLHVE7apPraKC6xl6rPWsD2iSfrmtIPQa0+rqbIVvKP5JdfJ8J4alI+OxFw/znQe\nV0/Rez0j22Fe119LZFFSXhRv+ZSvcq20xDwh00mzcumPWpYuCVPozA18yIhC9tNn\nALHndz0tDseIdy9vC71jQWy9iwri3ueN0DekMMF8JGzI1Z6BAFzgyAx3DkHtwHg7\nB7qD0jPG5hJ5+yt323fYgJsuEAYoZ8/jzZ01pkX8bt+UsVN0DGnSGsI2ktnIIk3J\nl+8krjmUy6EaW79nITwoOqaeHOIp8m3UkjEcoKOYrzHRKqRy+A09rY+m/cAQaafW\n4xp0Zv7qZPLwnu0jsqB4jD8Ll9yPB02ndsoV6U5PeHzTkVhPml19jKUAwFfs7TJg\nkXy+/xFhYVUCAwEAATANBgkqhkiG9w0BAQsFAAOCBAIAAQnZY77pMNeypfpba2WK\naDasT7dk2JqP0eukJCVPTN24Zca+xJNPdzuBATm/8SdZK9lddIbjSnWRsKvTnO2r\n/rYdlPf3jM5uuJtb8+Uwwe1s+gszelGS9G/lzzq+ehWicRIq2PFcs8o3iQMfENiv\nqILJ+xjcrvms5ZPDNahWkfRx3KCg8Q+/at2n5p7XYjMPYiLKHnDC+RE2b1qT20IZ\nFhuK/fTWLmKbfYFNNga6GC4qcaZJ7x0pbm4SDTYp0tkhzcHzwKhidfNB5J2vNz6l\nUr6wiYwamFTLqcOwWo7rdvI+sSn05WQBv0QZlzFX+OAu0l7WQ7yU+noOxBhjvHds\n14+r9qcQZg2q9kG+evopYZqYXRUNNlZKo9MRBXhfrISulFAc5lRFQIXMXnglvAu+\nIpz2gomEAOcOPNNVldhKAU94GAMJd/KfN0ZP7gX3YvPzuYU6XDhag5RTohXLm18w\n5AF+ES3DOQ6ixu3DTf0D+6qrDuK+prdX8ivcdTQVNOQ+MIZeGSc6NWWOTaMGJ3lg\naZIxJUGdo6E7GBGiC1YTjgFKFbHzek1LRTh/LX3vbSudxwaG0HQxwsU9T4DWiMqa\nFkf2KteLEUA6HrR+0XlAZrhwoqAmrJ+8lCFX3V0gE9lpENfVHlFXDGyx10DpTB28\nDdjnY3F7EPWNzwf9P3oNT69CKW3Bk6VVr3ROOJtDxVu1ioWo3TaXltQ0VOnap2Pu\nsa5wfrpfwBDuAS9JCDg4ttNp2nW3F7tgXC6xPqw5pvGwUppEw9XNrqV8TZrxduuv\nrQ3NyZ7KSzIpmFlD3UwV/fGfz3UQmHS6Ng1evrUID9DjfYNfRqSGIGjDfxGtYD+j\nZ1gLJZuhjJpNtwBkKRtlNtrCWCJK2hidK/foxwD7kwAPo2I9FjpltxCRywZUs07X\nKwXTfBR9v6ij1LV6K58hFS+8ezZyZ05CeVBFkMQdclTOSfuPxlMkQOtjp8QWDj+F\nj/MYziT5KBkHvcbrjdRtUJIAi4N7zCsPZtjik918AK1WBNRVqPbrgq/XSEXMfuvs\n6JbfK0B76vdBDRtJFC1JsvnIrGbUztxXzyQwFLaR/AjVJqpVlysLWzPKWVX6/+SJ\nu1NQOl2E8P6ycyBsuGnO89p0S4F8cMRcI2X1XQsZ7/q0NBrOMaEp5T3SrWo9GiQ3\no2SBdbs3Y6MBPBtTu977Z/0RO63J3M5i2tjUiDfrFy7+VRLKr7qQ7JibohyB8QaR\n9tedgjn2f+of7PnP/PEl1cCphUZeHM7QKUMPT8dbqwmKtlYY43EHXcvNOT5IBk3X\n9lwJoZk/B2i+ZMRNSP34ztAwtxmasPt6RAWGQpWCn9qmttAHAnMfDqe7F7jVR6rS\nu58=\n-----END CERTIFICATE-----"
    let (test_cert, _) = pem::decode(LARGE_RSA_KEY_CERT_PEM as [byte])
    let mutable c = &Conn { conn: &DiscardConn {}, config: test_config_client.clone() }
    let mutable expected_err = "tls: server sent certificate containing RSA key larger than 8192 bits"
    let mutable err = c.verify_server_certificate([test_cert.bytes])
    if err == nil or err.error() != expected_err {
        t.common.errorf("Conn.verifyServerCertificate unexpected error: want %q, got %q", expected_err, err)
    }
    expected_err = "tls: client sent certificate containing RSA key larger than 8192 bits"
    err = c.process_certs_from_client(Certificate { certificate: [test_cert.bytes] })
    if err == nil or err.error() != expected_err {
        t.common.errorf("Conn.processCertsFromClient unexpected error: want %q, got %q", expected_err, err)
    }
}

export function test_tls13_ech_rejection_callbacks(mutable t: &testing::T) {
    set_policy(t, "all", "all")
    let (mutable k, mutable err) = ecdsa::generate_key(elliptic::p256(), rand::reader)
    if err != nil {
        t.common.fatal(err)
    }
    let tmpl = &x509::Certificate {
        serial_number: big::new_int(1),
        subject: pkix::Name { common_name: "test" },
        dns_names: ["example.golang"],
        not_before: test_config_server.time().add(-time::HOUR),
        not_after: test_config_server.time().add(time::HOUR),
    }
    let mutable cert_der: [byte] = nil
    (cert_der, err) = x509::create_certificate(rand::reader, tmpl, tmpl, k.public(), k)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable cert: &x509::Certificate = nil
    (cert, err) = x509::parse_certificate(cert_der)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable client_config = test_config_client.clone()
    let mutable server_config = test_config_server.clone()
    server_config.certificates = [Certificate { certificate: [cert_der], private_key: k }]
    server_config.min_version = VERSION_TLS13
    client_config.root_c_as = x509::new_cert_pool()
    client_config.root_c_as.add_cert(cert)
    client_config.min_version = VERSION_TLS13
    (client_config.encrypted_client_hello_config_list, _) = hex::decode_string("0041fe0d003d0100200020204bed0a11fc0dde595a9b78d966b0011128eb83f65d3c91c1cc5ac786cd246f000400010001ff0e6578616d706c652e676f6c616e670000")
    client_config.server_name = "example.golang"
    for tc in [struct { name: string, expected_err: string, verify_connection: (ConnectionState) -> Error, verify_peer_certificate: ([[byte]], [[&x509::Certificate]]) -> Error, encrypted_client_hello_rejection_verify: (ConnectionState) -> Error } { name: "no callbacks", expected_err: "tls: server rejected ECH" }, struct { name: string, expected_err: string, verify_connection: (ConnectionState) -> Error, verify_peer_certificate: ([[byte]], [[&x509::Certificate]]) -> Error, encrypted_client_hello_rejection_verify: (ConnectionState) -> Error } { name: "EncryptedClientHelloRejectionVerify, no err", encrypted_client_hello_rejection_verify: function(_: ConnectionState) -> Error {
        return nil
    }, expected_err: "tls: server rejected ECH" }, struct { name: string, expected_err: string, verify_connection: (ConnectionState) -> Error, verify_peer_certificate: ([[byte]], [[&x509::Certificate]]) -> Error, encrypted_client_hello_rejection_verify: (ConnectionState) -> Error } { name: "EncryptedClientHelloRejectionVerify, err", encrypted_client_hello_rejection_verify: function(_: ConnectionState) -> Error {
        return errors::new("callback err")
    }, expected_err: "callback err" }, struct { name: string, expected_err: string, verify_connection: (ConnectionState) -> Error, verify_peer_certificate: ([[byte]], [[&x509::Certificate]]) -> Error, encrypted_client_hello_rejection_verify: (ConnectionState) -> Error } { name: "VerifyConnection, err", verify_connection: function(_: ConnectionState) -> Error {
        return errors::new("callback err")
    }, expected_err: "tls: server rejected ECH" }, struct { name: string, expected_err: string, verify_connection: (ConnectionState) -> Error, verify_peer_certificate: ([[byte]], [[&x509::Certificate]]) -> Error, encrypted_client_hello_rejection_verify: (ConnectionState) -> Error } { name: "VerifyPeerCertificate, err", verify_peer_certificate: function(_: [[byte]], _: [[&x509::Certificate]]) -> Error {
        return errors::new("callback err")
    }, expected_err: "tls: server rejected ECH" }] {
        t.run(tc.name, function(mutable t: &testing::T) {
            let (c, s) = local_pipe(t)
            let done = Channel<Error>::new()
            concurrently { function() {
                let server_err = server(s, server_config).handshake()
                s.close()
                done.send(server_err)
            }() }
            let mutable c_config = client_config.clone()
            c_config.verify_connection = tc.verify_connection
            c_config.verify_peer_certificate = tc.verify_peer_certificate
            c_config.encrypted_client_hello_rejection_verify = tc.encrypted_client_hello_rejection_verify
            let client_err = client(c, c_config).handshake()
            c.close()
            if tc.expected_err == "" and client_err != nil {
                t.common.fatalf("unexpected err: %s", client_err)
            } else if client_err != nil and tc.expected_err != client_err.error() {
                t.common.fatalf("unexpected err: got %q, want %q", client_err, tc.expected_err)
            }
        })
    }
}

export function test_echtls12_server(mutable t: &testing::T) {
    set_policy(t, "all", "all")
    let mutable client_config = test_config_client.clone()
    let mutable server_config = test_config_server.clone()
    server_config.max_version = VERSION_TLS12
    client_config.min_version = 0
    (client_config.encrypted_client_hello_config_list, _) = hex::decode_string("0041fe0d003d0100200020204bed0a11fc0dde595a9b78d966b0011128eb83f65d3c91c1cc5ac786cd246f000400010001ff0e6578616d706c652e676f6c616e670000")
    let expected_err = "server: tls: client offered only unsupported versions: [304]\nclient: remote error: tls: protocol version not supported"
    let (_, _, err) = test_handshake(t, client_config, server_config)
    if err == nil or err.error() != expected_err {
        t.common.fatalf("unexpected handshake error: got %q, want %q", err, expected_err)
    }
}
