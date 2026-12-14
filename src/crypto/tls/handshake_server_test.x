// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/tls/handshake_server_test.go
module tls

import bytes
import context
import crypto
import crypto.ecdh
import crypto.elliptic
import crypto.internal.rand as internalrand
import crypto.rand
import crypto.tls.internal.fips140tls
import crypto.x509
import crypto.x509.pkix
import encoding.pem
import errors
import fmt
import internal.testenv
import io
import net
import os
import os.exec
import path.filepath
import runtime
import slices
import strings
import sync.atomic
import testing
import time

function test_client_hello(mutable t: &testing::T, server_config: &Config, m: HandshakeMessage) {
    t.common.helper()
    test_client_hello_failure(t, server_config, m, "")
}

// test_fatal is a hack to prevent the compiler from complaining that there is a
// call to t.Fatal from a non-test task
function test_fatal(mutable t: &testing::T, err: Error) {
    t.common.helper()
    t.common.fatal(err)
}

function test_client_hello_failure(mutable t: &testing::T, server_config: &Config, m: HandshakeMessage, expected_sub_str: string) {
    let (c, s) = local_pipe(t)
    concurrently { function() {
        let mutable cli = client(c, test_config_client.clone())
        {
            let (ch, ok) = try_as<&ClientHelloMsg>(m)
            if ok {
                cli.vers = ch.vers
            }
        }
        {
            let (_, err) = cli.write_handshake_record(m, nil)
            if err != nil {
                test_fatal(t, err)
            }
        }
        c.close()
    }() }
    let ctx = context::background()
    let mutable conn = server(s, server_config)
    let (ch, ech, mutable err) = conn.read_client_hello(ctx)
    if conn.vers == VERSION_TLS13 {
        let mutable hs = ServerHandshakeStateTLS13 { c: conn, ctx: ctx, client_hello: ch, ech_context: ech }
        if err == nil {
            err = hs.process_client_hello()
        }
        if err == nil {
            err = hs.check_for_resumption()
        }
        if err == nil {
            err = hs.pick_certificate()
        }
    } else {
        let mutable hs = ServerHandshakeState { c: conn, ctx: ctx, client_hello: ch }
        if err == nil {
            err = hs.process_client_hello()
        }
        if err == nil {
            err = hs.pick_cipher_suite()
        }
    }
    s.close()
    t.common.helper()
    if expected_sub_str.length() == 0 {
        if err != nil and err != io::eof {
            t.common.errorf("Got error: %s; expected to succeed", err)
        }
    } else if err == nil or not strings::contains(err.error(), expected_sub_str) {
        t.common.errorf("Got error: %v; expected to match substring '%s'", err, expected_sub_str)
    }
}

export function test_simple_error(t: &testing::T) {
    test_client_hello_failure(t, test_config_server.clone(), &ServerHelloDoneMsg {}, "unexpected handshake message")
}

let bad_protocol_versions: [uint16] = [0x0000, 0x0005, 0x0100, 0x0105, 0x0200, 0x0205, VERSION_SSL30]

export function test_reject_bad_protocol_version(t: &testing::T) {
    let mutable config = test_config_server.clone()
    config.min_version = VERSION_SSL30
    for v in bad_protocol_versions {
        test_client_hello_failure(t, config, &ClientHelloMsg { vers: v, random: ([byte])::with_length(32) }, "unsupported versions")
    }
    test_client_hello_failure(t, config, &ClientHelloMsg { vers: VERSION_TLS12, supported_versions: bad_protocol_versions, random: ([byte])::with_length(32) }, "unsupported versions")
}

export function test_no_suite_overlap(t: &testing::T) {
    let client_hello = &ClientHelloMsg {
        vers: VERSION_TLS12,
        random: ([byte])::with_length(32),
        cipher_suites: [0xff00],
        compression_methods: [COMPRESSION_NONE],
    }
    test_client_hello_failure(t, test_config_server.clone(), client_hello, "no cipher suite supported by both client and server")
}

export function test_no_compression_overlap(t: &testing::T) {
    let client_hello = &ClientHelloMsg {
        vers: VERSION_TLS12,
        random: ([byte])::with_length(32),
        cipher_suites: [TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256],
        compression_methods: [0xff],
    }
    test_client_hello_failure(t, test_config_server.clone(), client_hello, "client does not support uncompressed connections")
}

export function test_no_rc4_by_default(t: &testing::T) {
    let client_hello = &ClientHelloMsg {
        vers: VERSION_TLS12,
        random: ([byte])::with_length(32),
        cipher_suites: [TLS_RSA_WITH_RC4_128_SHA],
        compression_methods: [COMPRESSION_NONE],
    }
    let mutable server_config = test_config_server.clone()
    server_config.cipher_suites = nil
    test_client_hello_failure(t, server_config, client_hello, "no cipher suite supported by both client and server")
}

export function test_reject_sni_with_trailing_dot(t: &testing::T) {
    test_client_hello_failure(t, test_config_server.clone(), &ClientHelloMsg { vers: VERSION_TLS12, random: ([byte])::with_length(32), server_name: "foo.com." }, "decoding message")
}

export function test_dont_select_ecdsa_with_rsa_key(t: &testing::T) {
    let client_hello = &ClientHelloMsg {
        vers: VERSION_TLS12,
        random: ([byte])::with_length(32),
        cipher_suites: [TLS_ECDHE_ECDSA_WITH_AES_256_GCM_SHA384],
        compression_methods: [COMPRESSION_NONE],
        supported_curves: [CURVE_P384, CURVE_P256],
        supported_points: [POINT_FORMAT_UNCOMPRESSED],
    }
    let mutable server_config = test_config_server.clone()
    server_config.cipher_suites = client_hello.cipher_suites
    server_config.certificates = ([Certificate])::with_length(1)
    server_config.certificates[0] = test_ecdsap256_cert
    server_config.build_name_to_certificate()
    test_client_hello(t, server_config, client_hello)
    server_config.certificates = [test_rsa2048_cert]
    test_client_hello_failure(t, server_config, client_hello, "no cipher suite supported by both client and server")
}

export function test_dont_select_rsa_with_ecdsa_key(t: &testing::T) {
    let client_hello = &ClientHelloMsg {
        vers: VERSION_TLS12,
        random: ([byte])::with_length(32),
        cipher_suites: [TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256],
        compression_methods: [COMPRESSION_NONE],
        supported_curves: [CURVE_P384, CURVE_P256],
        supported_points: [POINT_FORMAT_UNCOMPRESSED],
    }
    let mutable server_config = test_config_server.clone()
    server_config.cipher_suites = client_hello.cipher_suites
    test_client_hello(t, server_config, client_hello)
    server_config.certificates = ([Certificate])::with_length(1)
    server_config.certificates[0] = test_ecdsap256_cert
    server_config.build_name_to_certificate()
    test_client_hello_failure(t, server_config, client_hello, "no cipher suite supported by both client and server")
}

export function test_renegotiation_extension(mutable t: &testing::T) {
    let client_hello = &ClientHelloMsg {
        vers: VERSION_TLS12,
        compression_methods: [COMPRESSION_NONE],
        random: ([byte])::with_length(32),
        secure_renegotiation_supported: true,
        cipher_suites: [TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256],
        supported_curves: [CURVE_P384],
        supported_points: [POINT_FORMAT_UNCOMPRESSED],
    }
    let buf_chan = Channel<[byte]>::new(1)
    let (c, s) = local_pipe(t)
    concurrently { function() {
        let mutable cli = client(c, test_config_client.clone())
        cli.vers = client_hello.vers
        {
            let (_, err) = cli.write_handshake_record(client_hello, nil)
            if err != nil {
                test_fatal(t, err)
            }
        }
        let buf = ([byte])::with_length(1024)
        let (n, err) = c.read(buf)
        if err != nil {
            t.common.errorf("Server read returned error: %s", err)
        }
        c.close()
        buf_chan.send(buf[..<n])
    }() }
    server(s, test_config_server.clone()).handshake()
    let buf = buf_chan.receive()
    if buf.length() < 5 + 4 {
        t.common.fatalf("Server returned short message of length %d", buf.length())
    }
    let server_hello_len = ((buf[6] as integer) << 16) | ((buf[7] as integer) << 8) | (buf[8] as integer)
    let mutable server_hello = ServerHelloMsg {}
    if not server_hello.unmarshal(buf[5..<9 + server_hello_len]) {
        t.common.fatalf("Failed to parse ServerHello")
    }
    if not server_hello.secure_renegotiation_supported {
        t.common.errorf("Secure renegotiation extension was not echoed.")
    }
}

export function test_tls12_only_cipher_suites(mutable t: &testing::T) {
    skip_fips(t)
    let client_hello = &ClientHelloMsg {
        vers: VERSION_TLS11,
        random: ([byte])::with_length(32),
        cipher_suites: [TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256, TLS_RSA_WITH_RC4_128_SHA],
        compression_methods: [COMPRESSION_NONE],
        supported_curves: [CURVE_P256, CURVE_P384, CURVE_P521],
        supported_points: [POINT_FORMAT_UNCOMPRESSED],
    }
    let (c, s) = local_pipe(t)
    let reply_chan = Channel<any>::new()
    concurrently { function() {
        let mutable cli = client(c, test_config_client.clone())
        cli.vers = client_hello.vers
        {
            let (_, err) = cli.write_handshake_record(client_hello, nil)
            if err != nil {
                test_fatal(t, err)
            }
        }
        let (reply, err) = cli.read_handshake(nil)
        c.close()
        if err != nil {
            reply_chan.send(err)
        } else {
            reply_chan.send(reply)
        }
    }() }
    let mutable config = test_config_server.clone()
    config.cipher_suites = client_hello.cipher_suites
    config.min_version = VERSION_TLS10
    server(s, config).handshake()
    s.close()
    let reply = reply_chan.receive()
    {
        let (err, ok) = try_as<Error>(reply)
        if ok {
            t.common.fatal(err)
        }
    }
    let (server_hello, ok) = try_as<&ServerHelloMsg>(reply)
    if not ok {
        t.common.fatalf("didn't get ServerHello message in reply. Got %v\n", reply)
    }
    {
        let s = server_hello.cipher_suite
        if s != TLS_RSA_WITH_RC4_128_SHA {
            t.common.fatalf("bad cipher suite from server: %x", s)
        }
    }
}

export function test_tls_point_formats(mutable t: &testing::T) {
    let tests: [struct { name: string, cipher_suites: [uint16], supported_curves: [CurveID], supported_points: [uint8], want_supported_points: boolean }] = [struct { name: string, cipher_suites: [uint16], supported_curves: [CurveID], supported_points: [byte], want_supported_points: boolean } {
        name: "ECC",
        cipher_suites: [TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256],
        supported_curves: [CURVE_P384],
        supported_points: [POINT_FORMAT_UNCOMPRESSED],
        want_supported_points: true,
    }, struct { name: string, cipher_suites: [uint16], supported_curves: [CurveID], supported_points: [byte], want_supported_points: boolean } {
        name: "ECC without ec_point_format",
        cipher_suites: [TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256],
        supported_curves: [CURVE_P384],
        supported_points: nil,
        want_supported_points: false,
    }, struct { name: string, cipher_suites: [uint16], supported_curves: [CurveID], supported_points: [byte], want_supported_points: boolean } {
        name: "ECC with extra values",
        cipher_suites: [TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256],
        supported_curves: [CURVE_P384],
        supported_points: [13, 37, POINT_FORMAT_UNCOMPRESSED, 42],
        want_supported_points: true,
    }, struct { name: string, cipher_suites: [uint16], supported_curves: [CurveID], supported_points: [byte], want_supported_points: boolean } {
        name: "RSA",
        cipher_suites: [TLS_RSA_WITH_AES_256_GCM_SHA384],
        supported_curves: nil,
        supported_points: nil,
        want_supported_points: false,
    }, struct { name: string, cipher_suites: [uint16], supported_curves: [CurveID], supported_points: [byte], want_supported_points: boolean } {
        name: "RSA with ec_point_format",
        cipher_suites: [TLS_RSA_WITH_AES_256_GCM_SHA384],
        supported_curves: nil,
        supported_points: [POINT_FORMAT_UNCOMPRESSED],
        want_supported_points: false,
    }]
    for tt in tests {
        if strings::has_prefix(tt.name, "RSA") and fips140tls::required() {
            t.common.logf("skipping in FIPS mode.")
            continue
        }
        t.run(tt.name, function(mutable t: &testing::T) {
            let client_hello = &ClientHelloMsg {
                vers: VERSION_TLS12,
                random: ([byte])::with_length(32),
                cipher_suites: tt.cipher_suites,
                compression_methods: [COMPRESSION_NONE],
                supported_curves: tt.supported_curves,
                supported_points: tt.supported_points,
            }
            let (c, s) = local_pipe(t)
            let reply_chan = Channel<any>::new()
            concurrently { function() {
                let mutable client_config = test_config_client.clone()
                client_config.certificates = [test_rsa2048_cert]
                let mutable cli = client(c, client_config)
                cli.vers = client_hello.vers
                {
                    let (_, err) = cli.write_handshake_record(client_hello, nil)
                    if err != nil {
                        test_fatal(t, err)
                    }
                }
                let (reply, err) = cli.read_handshake(nil)
                c.close()
                if err != nil {
                    reply_chan.send(err)
                } else {
                    reply_chan.send(reply)
                }
            }() }
            let mutable server_config = test_config_server.clone()
            server_config.certificates = [test_rsa2048_cert]
            server_config.cipher_suites = client_hello.cipher_suites
            server(s, server_config).handshake()
            s.close()
            let reply = reply_chan.receive()
            {
                let (err, ok) = try_as<Error>(reply)
                if ok {
                    t.common.fatal(err)
                }
            }
            let (server_hello, ok) = try_as<&ServerHelloMsg>(reply)
            if not ok {
                t.common.fatalf("didn't get ServerHello message in reply. Got %v\n", reply)
            }
            if tt.want_supported_points {
                if not bytes::equal(server_hello.supported_points, [POINT_FORMAT_UNCOMPRESSED]) {
                    t.common.fatal("incorrect ec_point_format extension from server")
                }
            } else {
                if server_hello.supported_points.length() != 0 {
                    t.common.fatalf("unexpected ec_point_format extension from server: %v", server_hello.supported_points)
                }
            }
        })
    }
}

export function test_alert_forwarding(mutable t: &testing::T) {
    let (c, s) = local_pipe(t)
    concurrently { function() {
        client(c, test_config_client.clone()).send_alert(ALERT_UNKNOWN_CA)
        c.close()
    }() }
    let err = server(s, test_config_server.clone()).handshake()
    s.close()
    {
        let (op_err, ok) = errors::as_type<&net::OpError>(err)
        if not ok or op_err.err != ALERT_UNKNOWN_CA as Error {
            t.common.errorf("Got error: %s; expected: %s", err, ALERT_UNKNOWN_CA as Error)
        }
    }
}

export function test_close(mutable t: &testing::T) {
    let (c, s) = local_pipe(t)
    concurrently { c.close() }
    let err = server(s, test_config_server.clone()).handshake()
    s.close()
    if err != io::eof {
        t.common.errorf("Got error: %s; expected: %s", err, io::eof)
    }
}

export function test_version(mutable t: &testing::T) {
    let mutable server_config = &Config { certificates: test_config_server.certificates, max_version: VERSION_TLS13 }
    let mutable client_config = &Config { insecure_skip_verify: true, min_version: VERSION_TLS12 }
    let (state, _, mutable err) = test_handshake(t, client_config, server_config)
    if err != nil {
        t.common.fatalf("handshake failed: %s", err)
    }
    if state.version != VERSION_TLS13 {
        t.common.fatalf("incorrect version %x, should be %x", state.version, VERSION_TLS11)
    }
    client_config.min_version = 0
    server_config.max_version = VERSION_TLS11
    (_, _, err) = test_handshake(t, client_config, server_config)
    if err == nil {
        t.common.fatalf("expected failure to connect with TLS 1.0/1.1")
    }
}

export function test_cipher_suite_preference(mutable t: &testing::T) {
    skip_fips(t)
    let server_config = &Config {
        cipher_suites: [TLS_RSA_WITH_RC4_128_SHA, TLS_AES_128_GCM_SHA256, TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305_SHA256],
        certificates: test_config_server.certificates,
        max_version: VERSION_TLS12,
        get_config_for_client: function(chi: &ClientHelloInfo) -> (&Config, Error) {
            if chi.cipher_suites[0] != TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305_SHA256 {
                t.common.error("the advertised order should not depend on Config.CipherSuites")
            }
            if chi.cipher_suites.length() != 2 + default_cipher_suites_tls13.length() {
                t.common.error("the advertised TLS 1.2 suites should be filtered by Config.CipherSuites")
            }
            return (nil, nil)
        },
    }
    let client_config = &Config { cipher_suites: [TLS_RSA_WITH_AES_128_CBC_SHA, TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305_SHA256], insecure_skip_verify: true }
    let (state, _, err) = test_handshake(t, client_config, server_config)
    if err != nil {
        t.common.fatalf("handshake failed: %s", err)
    }
    if state.cipher_suite != TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305_SHA256 {
        t.common.error("the preference order should not depend on Config.CipherSuites")
    }
}

export function test_sct_handshake(mutable t: &testing::T) {
    t.run("TLSv12", function(t: &testing::T) {
        test_sct_handshake_inner(t, VERSION_TLS12)
    })
    t.run("TLSv13", function(t: &testing::T) {
        test_sct_handshake_inner(t, VERSION_TLS13)
    })
}

function test_sct_handshake_inner(mutable t: &testing::T, version: uint16) {
    let expected: [[byte]] = ["certificate" as [byte], "transparency" as [byte]]
    let mutable cert = test_rsa2048_cert
    cert.signed_certificate_timestamps = expected
    let server_config = &Config { certificates: [cert], max_version: version }
    let client_config = &Config { insecure_skip_verify: true }
    let (_, state, err) = test_handshake(t, client_config, server_config)
    if err != nil {
        t.common.fatalf("handshake failed: %s", err)
    }
    let actual = state.signed_certificate_timestamps
    if actual.length() != expected.length() {
        t.common.fatalf("got %d scts, want %d", actual.length(), expected.length())
    }
    for (i, sct) in expected {
        if not bytes::equal(sct, actual[i]) {
            t.common.fatalf("SCT #%d was %x, but expected %x", i, actual[i], sct)
        }
    }
}

export function test_cross_version_resume(mutable t: &testing::T) {
    t.run("TLSv12", function(t: &testing::T) {
        test_cross_version_resume_inner(t, VERSION_TLS12)
    })
    t.run("TLSv13", function(t: &testing::T) {
        test_cross_version_resume_inner(t, VERSION_TLS13)
    })
}

function test_cross_version_resume_inner(mutable t: &testing::T, version: uint16) {
    let server_config = &Config { cipher_suites: [TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256], certificates: [test_rsa2048_cert], time: test_time }
    let mutable client_config = &Config {
        cipher_suites: [TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256],
        insecure_skip_verify: true,
        client_session_cache: new_lru_client_session_cache(1),
        server_name: "servername",
        min_version: VERSION_TLS12,
        time: test_time,
    }
    client_config.max_version = VERSION_TLS13
    let (_, _, mutable err) = test_handshake(t, client_config, server_config)
    if err != nil {
        t.common.fatalf("handshake failed: %s", err)
    }
    let mutable state = ConnectionState {}
    (state, _, err) = test_handshake(t, client_config, server_config)
    if err != nil {
        t.common.fatalf("handshake failed: %s", err)
    }
    if not state.did_resume {
        t.common.fatalf("handshake did not resume at the same version")
    }
    client_config.max_version = VERSION_TLS12
    (state, _, err) = test_handshake(t, client_config, server_config)
    if err != nil {
        t.common.fatalf("handshake failed: %s", err)
    }
    if state.did_resume {
        t.common.fatalf("handshake resumed at a lower version")
    }
    (state, _, err) = test_handshake(t, client_config, server_config)
    if err != nil {
        t.common.fatalf("handshake failed: %s", err)
    }
    if not state.did_resume {
        t.common.fatalf("handshake did not resume at the same version")
    }
    client_config.max_version = VERSION_TLS13
    (state, _, err) = test_handshake(t, client_config, server_config)
    if err != nil {
        t.common.fatalf("handshake failed: %s", err)
    }
    if state.did_resume {
        t.common.fatalf("handshake resumed at a higher version")
    }
}

// ServerTest represents a test of the TLS server handshake against a reference
// implementation.
struct ServerTest {
    name: string,
    command: [string],
    expected_peer_certs: [string],
    config: &Config,
    expect_handshake_error_including: string,
    validate: (ConnectionState) -> Error,
}

let mutable default_client_command: [string] = nil

// ServerTest.conn_from_command starts opens a listening socket and starts the reference
// client to connect to it. It returns a recordingConn that wraps the resulting
// connection.
function (test: &ServerTest).conn_from_command() -> (&RecordingConn, &exec::Cmd, Channel<Error>, Error) {
    let mutable err: Error = nil
    let mutable l: &net::TCPListener = nil
    (l, err) = net::listen_tcp("tcp", &net::TCPAddr { ip: net::i_pv4(127, 0, 0, 1), port: 0 })
    if err != nil {
        return (nil, nil, nil, err)
    }
    defer l.close()
    let port = (assert_as<&net::TCPAddr>(l.addr())).port
    let mutable command: [string] = nil
    command = command.extend(test.command)
    if command.length() == 0 {
        command = default_client_command
    }
    command = command.appending("-connect")
    command = command.appending(fmt::sprintf("127.0.0.1:%d", port))
    let mutable cmd = exec::command(command[0], command[1..]...)
    cmd.stdin = nil
    let mutable output = bytes::Buffer {}
    cmd.stdout = &output
    cmd.stderr = &output
    {
        let err = cmd.start()
        if err != nil {
            return (nil, nil, nil, err)
        }
    }
    let exit_chan = Channel<Error>::new(1)
    concurrently { function() {
        exit_chan.send(cmd.wait())
    }() }
    let conn_chan = Channel<any>::new(1)
    concurrently { function() {
        let (tcp_conn, err) = l.accept()
        if err != nil {
            conn_chan.send(err)
            return
        }
        conn_chan.send(tcp_conn)
    }() }
    let mutable tcp_conn: net::Conn = nil
    wait race {
        let conn_or_error = conn_chan.receive() => {
            {
                let (err, ok) = try_as<Error>(conn_or_error)
                if ok {
                    return (nil, nil, nil, err)
                }
            }
            tcp_conn = assert_as<net::Conn>(conn_or_error)
        }
        let err = exit_chan.receive() => {
            return (nil, nil, nil, fmt::errorf("child process exited before connecting: %v\n%s", err, output.string()))
        }
        time::after(2 * time::SECOND).receive() => {
            cmd.process.kill()
            return (nil, nil, nil, fmt::errorf("timed out waiting for connection from child process\n%s", output.string()))
        }
    }
    let record = &RecordingConn { conn: tcp_conn }
    return (record, cmd, exit_chan, nil)
}

function (test: &ServerTest).data_path() -> string {
    return filepath::join("testdata", "Server-" + test.name)
}

function (mutable test: &ServerTest).load_data() -> ([[byte]], Error) {
    let mutable err: Error = nil
    let mutable in: &os::File = nil
    (in, err) = os::open(test.data_path())
    if err != nil {
        return (nil, err)
    }
    defer in.close()
    return parse_test_data(in)
}

function (mutable test: &ServerTest).run(mutable t: &testing::T, write: boolean) {
    let mutable server_conn: net::Conn = nil
    let mutable recording_conn: &RecordingConn = nil
    let mutable child_process: &exec::Cmd = nil
    let mutable child_exit: Channel<Error> = nil
    if write {
        let mutable err: Error = nil
        (recording_conn, child_process, child_exit, err) = test.conn_from_command()
        if err != nil {
            t.common.fatalf("Failed to start subcommand: %s", err)
        }
        server_conn = recording_conn
    } else {
        let (flows, err) = test.load_data()
        if err != nil {
            t.common.fatalf("Failed to load data from %s", test.data_path())
        }
        server_conn = &ReplayingConn { t: t, flows: flows, reading: true }
    }
    let mutable config = test.config
    if config == nil {
        config = test_config_server
    }
    config = config.clone()
    let mutable server = server(server_conn, config)
    let (_, err) = server.write("hello, world\n" as [byte])
    if test.expect_handshake_error_including.length() > 0 {
        if err == nil {
            t.common.errorf("Error expected, but no error returned")
        } else {
            {
                let s = err.error()
                if not strings::contains(s, test.expect_handshake_error_including) {
                    t.common.errorf("Error expected containing '%s' but got '%s'", test.expect_handshake_error_including, s)
                }
            }
        }
    } else {
        if err != nil {
            t.common.errorf("Error from Server.Write: '%s'", err)
        }
    }
    server.close()
    let conn_state = server.connection_state()
    let peer_certs = conn_state.peer_certificates
    if peer_certs.length() == test.expected_peer_certs.length() {
        for (i, peer_cert) in peer_certs {
            let (block, _) = pem::decode(test.expected_peer_certs[i] as [byte])
            if not bytes::equal(block.bytes, peer_cert.raw) {
                t.common.fatalf("%s: mismatch on peer cert %d", test.name, i + 1)
            }
        }
    } else {
        t.common.fatalf("%s: mismatch on peer list length: %d (wanted) != %d (got)", test.name, test.expected_peer_certs.length(), peer_certs.length())
    }
    if test.validate != nil and not t.common.failed() {
        {
            let err = test.validate(conn_state)
            if err != nil {
                t.common.fatalf("validate callback returned error: %s", err)
            }
        }
    }
    if write {
        server_conn.close()
        recording_conn.conn.close()
        {
            let err = child_exit.receive()
            if err != nil and test.expect_handshake_error_including.length() == 0 {
                t.common.errorf("OpenSSL exited with error: %s", err)
            }
        }
        if t.common.failed() {
            t.common.logf("OpenSSL output:\n\n%s", child_process.stdout)
            return
        }
        if recording_conn.flows.length() < 3 {
            if test.expect_handshake_error_including.length() == 0 {
                t.common.fatalf("Handshake failed")
            }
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

function run_server_test_for_version(t: &testing::T, mutable template: &ServerTest, version: string, option: string) {
    let mutable test = *template
    if template.config != nil {
        test.config = template.config.clone()
    }
    test.name = version + "-" + test.name
    if test.command.length() == 0 {
        test.command = default_client_command
    }
    test.command = (nil as [string]).extend(test.command)
    test.command = test.command.appending(option)
    run_test_and_update_if_needed(t, version, test.run)
}

function run_server_test_tls10(t: &testing::T, mutable template: &ServerTest) {
    if template.config == nil {
        template.config = test_config_server.clone()
    }
    if template.config.min_version == 0 {
        template.config.min_version = VERSION_TLS10
    }
    run_server_test_for_version(t, template, "TLSv10", "-tls1")
}

function run_server_test_tls11(t: &testing::T, mutable template: &ServerTest) {
    if template.config == nil {
        template.config = test_config_server.clone()
    }
    if template.config.min_version == 0 {
        template.config.min_version = VERSION_TLS11
    }
    run_server_test_for_version(t, template, "TLSv11", "-tls1_1")
}

function run_server_test_tls12(t: &testing::T, template: &ServerTest) {
    run_server_test_for_version(t, template, "TLSv12", "-tls1_2")
}

function run_server_test_tls13(t: &testing::T, template: &ServerTest) {
    run_server_test_for_version(t, template, "TLSv13", "-tls1_3")
}

function check_cipher_suite(want: uint16) -> (ConnectionState) -> Error {
    return function(state: ConnectionState) -> Error {
        if state.cipher_suite != want {
            return fmt::errorf("got cipher suite %x, want %x", state.cipher_suite, want)
        }
        return nil
    }
}

export function test_handshake_server_rsarc4(t: &testing::T) {
    let mutable config = test_config_server.clone()
    config.cipher_suites = [TLS_RSA_WITH_RC4_128_SHA]
    let test = &ServerTest {
        name: "RSA-RC4",
        command: default_client_command.appending_all(["-cipher", "RC4-SHA"]),
        config: config,
        validate: check_cipher_suite(TLS_RSA_WITH_RC4_128_SHA),
    }
    run_server_test_tls10(t, test)
    run_server_test_tls11(t, test)
    run_server_test_tls12(t, test)
}

export function test_handshake_server_rsa3_des(t: &testing::T) {
    let mutable config = test_config_server.clone()
    config.cipher_suites = [TLS_RSA_WITH_3_DES_EDE_CBC_SHA]
    let test = &ServerTest {
        name: "RSA-3DES",
        command: default_client_command.appending_all(["-cipher", "DES-CBC3-SHA"]),
        config: config,
        validate: check_cipher_suite(TLS_RSA_WITH_3_DES_EDE_CBC_SHA),
    }
    run_server_test_tls10(t, test)
    run_server_test_tls12(t, test)
}

export function test_handshake_server_rsaaes(t: &testing::T) {
    let mutable config = test_config_server.clone()
    config.cipher_suites = [TLS_RSA_WITH_AES_128_CBC_SHA]
    let test = &ServerTest {
        name: "RSA-AES",
        command: default_client_command.appending_all(["-cipher", "AES128-SHA"]),
        config: config,
        validate: check_cipher_suite(TLS_RSA_WITH_AES_128_CBC_SHA),
    }
    run_server_test_tls10(t, test)
    run_server_test_tls12(t, test)
}

export function test_handshake_server_aesgcm(t: &testing::T) {
    let test = &ServerTest { name: "RSA-AES-GCM", command: default_client_command.appending_all(["-cipher", "ECDHE-RSA-AES128-GCM-SHA256"]), validate: check_cipher_suite(TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256) }
    run_server_test_tls12(t, test)
}

export function test_handshake_server_aes256_gcmsha384(t: &testing::T) {
    let test = &ServerTest { name: "RSA-AES256-GCM-SHA384", command: default_client_command.appending_all(["-cipher", "ECDHE-RSA-AES256-GCM-SHA384"]), validate: check_cipher_suite(TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384) }
    run_server_test_tls12(t, test)
}

export function test_handshake_server_aes128_sha256(t: &testing::T) {
    let test = &ServerTest { name: "AES128-SHA256", command: default_client_command.appending_all(["-ciphersuites", "TLS_AES_128_GCM_SHA256"]), validate: check_cipher_suite(TLS_AES_128_GCM_SHA256) }
    run_server_test_tls13(t, test)
}

export function test_handshake_server_aes256_sha384(t: &testing::T) {
    let test = &ServerTest { name: "AES256-SHA384", command: default_client_command.appending_all(["-ciphersuites", "TLS_AES_256_GCM_SHA384"]), validate: check_cipher_suite(TLS_AES_256_GCM_SHA384) }
    run_server_test_tls13(t, test)
}

export function test_handshake_server_chacha20_sha256(t: &testing::T) {
    let test = &ServerTest { name: "CHACHA20-SHA256", command: default_client_command.appending_all(["-ciphersuites", "TLS_CHACHA20_POLY1305_SHA256"]), validate: check_cipher_suite(TLS_CHACHA20_POLY1305_SHA256) }
    run_server_test_tls13(t, test)
}

export function test_handshake_server_ecdheecdsaaes(t: &testing::T) {
    let test = &ServerTest { name: "ECDHE-ECDSA-AES", command: default_client_command.appending_all(["-sigalgs", "ecdsa_secp256r1_sha256"]) }
    run_server_test_tls10(t, test)
    run_server_test_tls12(t, test)
    run_server_test_tls13(t, test)
}

function check_curve_id(want: CurveID) -> (ConnectionState) -> Error {
    return function(state: ConnectionState) -> Error {
        if state.curve_id != want {
            return fmt::errorf("got curve %d, want %d", state.curve_id, want)
        }
        return nil
    }
}

export function test_handshake_server_x25519(t: &testing::T) {
    let test = &ServerTest { name: "X25519", command: default_client_command.appending_all(["-curves", "X25519"]), validate: check_curve_id(X25519) }
    run_server_test_tls12(t, test)
    run_server_test_tls13(t, test)
}

export function test_handshake_server_p256(t: &testing::T) {
    let test = &ServerTest { name: "P256", command: default_client_command.appending_all(["-curves", "P-256"]), validate: check_curve_id(CURVE_P256) }
    run_server_test_tls12(t, test)
    run_server_test_tls13(t, test)
}

export function test_handshake_server_hello_retry_request(t: &testing::T) {
    let mutable config = test_config_server.clone()
    config.curve_preferences = [CURVE_P256]
    let mutable client_hello_info_hrr: boolean = false
    let mutable get_certificate_called: boolean = false
    config.get_certificate = function(client_hello: &ClientHelloInfo) -> (&Certificate, Error) {
        get_certificate_called = true
        client_hello_info_hrr = client_hello.hello_retry_request
        return (nil, nil)
    }
    let test = &ServerTest {
        name: "HelloRetryRequest",
        command: default_client_command.appending_all(["-curves", "X25519:P-256"]),
        config: config,
        validate: function(cs: ConnectionState) -> Error {
            if not cs.hello_retry_request {
                return errors::new("expected HelloRetryRequest")
            }
            if not get_certificate_called {
                return errors::new("expected GetCertificate to be called")
            }
            if not client_hello_info_hrr {
                return errors::new("expected ClientHelloInfo.HelloRetryRequest to be true")
            }
            return nil
        },
    }
    run_server_test_tls13(t, test)
}

// test_handshake_server_key_share_preference checks that we prefer a key share even
// if it's later in the CurvePreferences order, and that the client hello HRR
// field is correctly represented.
export function test_handshake_server_key_share_preference(t: &testing::T) {
    let mutable config = test_config_server.clone()
    config.curve_preferences = [X25519, CURVE_P256]
    let mutable client_hello_info_hrr: boolean = false
    let mutable get_certificate_called: boolean = false
    config.get_certificate = function(client_hello: &ClientHelloInfo) -> (&Certificate, Error) {
        get_certificate_called = true
        client_hello_info_hrr = client_hello.hello_retry_request
        return (&config.certificates[0], nil)
    }
    let test = &ServerTest {
        name: "KeySharePreference",
        command: default_client_command.appending_all(["-curves", "P-256:X25519"]),
        config: config,
        validate: function(cs: ConnectionState) -> Error {
            if cs.hello_retry_request {
                return errors::new("unexpected HelloRetryRequest")
            }
            if not get_certificate_called {
                return errors::new("expected GetCertificate to be called")
            }
            if client_hello_info_hrr {
                return errors::new("expected ClientHelloInfo.HelloRetryRequest to be false")
            }
            return nil
        },
    }
    run_server_test_tls13(t, test)
}

function check_negotiated_protocol(want: string) -> (ConnectionState) -> Error {
    return function(state: ConnectionState) -> Error {
        if state.negotiated_protocol != want {
            return fmt::errorf("got protocol %q, want %q", state.negotiated_protocol, want)
        }
        return nil
    }
}

export function test_handshake_server_alpn(t: &testing::T) {
    let mutable config = test_config_server.clone()
    config.next_protos = ["proto1", "proto2"]
    let test = &ServerTest {
        name: "ALPN",
        command: default_client_command.appending_all(["-alpn", "proto2,proto1"]),
        config: config,
        validate: check_negotiated_protocol("proto1"),
    }
    run_server_test_tls12(t, test)
    run_server_test_tls13(t, test)
}

export function test_handshake_server_alpn_no_match(t: &testing::T) {
    let mutable config = test_config_server.clone()
    config.next_protos = ["proto3"]
    let test = &ServerTest {
        name: "ALPN-NoMatch",
        command: default_client_command.appending_all(["-alpn", "proto2,proto1"]),
        config: config,
        expect_handshake_error_including: "client requested unsupported application protocol",
    }
    run_server_test_tls12(t, test)
    run_server_test_tls13(t, test)
}

export function test_handshake_server_alpn_not_configured(t: &testing::T) {
    let mutable config = test_config_server.clone()
    config.next_protos = nil
    let test = &ServerTest {
        name: "ALPN-NotConfigured",
        command: default_client_command.appending_all(["-alpn", "proto2,proto1"]),
        config: config,
        validate: check_negotiated_protocol(""),
    }
    run_server_test_tls12(t, test)
    run_server_test_tls13(t, test)
}

export function test_handshake_server_alpn_fallback(t: &testing::T) {
    let mutable config = test_config_server.clone()
    config.next_protos = ["proto1", "h2", "proto2"]
    let test = &ServerTest {
        name: "ALPN-Fallback",
        command: default_client_command.appending_all(["-alpn", "proto3,http/1.1,proto4"]),
        config: config,
        validate: check_negotiated_protocol(""),
    }
    run_server_test_tls12(t, test)
    run_server_test_tls13(t, test)
}

function check_server_name(want: string) -> (ConnectionState) -> Error {
    return function(state: ConnectionState) -> Error {
        if state.server_name != want {
            return fmt::errorf("got ServerName %q, want %q", state.server_name, want)
        }
        return nil
    }
}

// test_handshake_server_sni involves a client sending an SNI extension that
// matches a later certificate in Config.Certificates. The test verifies that
// the server correctly selects that certificate.
export function test_handshake_server_sni(t: &testing::T) {
    let mutable command = slices::clone(default_client_command)
    command[slices::index(command, "-servername") + 1] = "different.example.com"
    let test = &ServerTest { name: "SNI", command: command, validate: check_server_name("different.example.com") }
    run_server_test_tls12(t, test)
    run_server_test_tls13(t, test)
}

// test_handshake_server_sni_get_certificate is similar to TestHandshakeServerSNI, but
// tests the dynamic GetCertificate method
export function test_handshake_server_sni_get_certificate(t: &testing::T) {
    let mutable config = test_config_server.clone()
    config.get_certificate = function(client_hello: &ClientHelloInfo) -> (&Certificate, Error) {
        return (&test_sni_cert, nil)
    }
    let mutable command = slices::clone(default_client_command)
    command[slices::index(command, "-servername") + 1] = "different.example.com"
    let test = &ServerTest {
        name: "SNI-GetCertificate",
        command: command,
        config: config,
        validate: check_server_name("different.example.com"),
    }
    run_server_test_tls12(t, test)
    run_server_test_tls13(t, test)
}

// test_handshake_server_sni_get_certificate_not_found is similar to
// TestHandshakeServerSNICertForName, but tests to make sure that when the
// GetCertificate method doesn't return a cert, we fall back to what's in
// the NameToCertificate map.
export function test_handshake_server_sni_get_certificate_not_found(t: &testing::T) {
    let mutable config = test_config_server.clone()
    config.get_certificate = function(client_hello: &ClientHelloInfo) -> (&Certificate, Error) {
        return (nil, nil)
    }
    let mutable command = slices::clone(default_client_command)
    command[slices::index(command, "-servername") + 1] = "different.example.com"
    let test = &ServerTest {
        name: "SNI-GetCertificateNotFound",
        command: command,
        config: config,
        validate: check_server_name("different.example.com"),
    }
    run_server_test_tls12(t, test)
    run_server_test_tls13(t, test)
}

// test_handshake_server_get_certificate_extensions tests to make sure that the
// Extensions passed to GetCertificate match what we expect based on the
// clientHelloMsg
export function test_handshake_server_get_certificate_extensions(mutable t: &testing::T) {
    const ERR_MSG = "TestHandshakeServerGetCertificateExtensions error"
    let mutable called = atomic::Int32 {}
    let test_versions: [uint16] = [VERSION_TLS12, VERSION_TLS13]
    for vers in test_versions {
        t.run(fmt::sprintf("TLS version %04x", vers), function(mutable t: &testing::T) {
            let (mutable pk, _) = ecdh::p384().generate_key(rand::reader)
            let mutable client_hello = &ClientHelloMsg {
                vers: vers,
                random: ([byte])::with_length(32),
                cipher_suites: [TLS_AES_128_GCM_SHA256],
                compression_methods: [COMPRESSION_NONE],
                server_name: "test",
                key_shares: [KeyShare { group: CURVE_P384, data: pk.public_key().bytes() }],
                supported_curves: [CURVE_P384],
                supported_signature_algorithms: [ECDSA_WITH_P256_AND_SHA256],
            }
            let mutable expected_extensions: [uint16] = [EXTENSION_SERVER_NAME, EXTENSION_SUPPORTED_CURVES, EXTENSION_SIGNATURE_ALGORITHMS, EXTENSION_KEY_SHARE]
            if vers == VERSION_TLS13 {
                client_hello.supported_versions = [VERSION_TLS13]
                expected_extensions = expected_extensions.appending(EXTENSION_SUPPORTED_VERSIONS)
            }
            slices::sort(expected_extensions)
            let mutable server_config = test_config_server.clone()
            server_config.get_certificate = function(client_hello: &ClientHelloInfo) -> (&Certificate, Error) {
                if not slices::equal(expected_extensions, client_hello.extensions) {
                    t.common.errorf("expected extensions on ClientHelloInfo (%v) to match clientHelloMsg (%v)", expected_extensions, client_hello.extensions)
                }
                called.add(1)
                return (nil, errors::new(ERR_MSG))
            }
            test_client_hello_failure(t, server_config, client_hello, ERR_MSG)
        })
    }
    if called.load() as integer != test_versions.length() {
        t.common.error("expected our GetCertificate test to be called twice")
    }
}

// test_handshake_server_sni_get_certificate_error tests to make sure that errors in
// GetCertificate result in a tls alert.
export function test_handshake_server_sni_get_certificate_error(t: &testing::T) {
    const ERR_MSG = "TestHandshakeServerSNIGetCertificateError error"
    let mutable server_config = test_config_server.clone()
    server_config.get_certificate = function(client_hello: &ClientHelloInfo) -> (&Certificate, Error) {
        return (nil, errors::new(ERR_MSG))
    }
    let client_hello = &ClientHelloMsg {
        vers: VERSION_TLS12,
        random: ([byte])::with_length(32),
        cipher_suites: [TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256],
        compression_methods: [COMPRESSION_NONE],
        server_name: "test",
    }
    test_client_hello_failure(t, server_config, client_hello, ERR_MSG)
}

// test_handshake_server_empty_certificates tests that GetCertificates is called in
// the case that Certificates is empty, even without SNI.
export function test_handshake_server_empty_certificates(t: &testing::T) {
    const ERR_MSG = "TestHandshakeServerEmptyCertificates error"
    let mutable server_config = test_config_server.clone()
    server_config.get_certificate = function(client_hello: &ClientHelloInfo) -> (&Certificate, Error) {
        return (nil, errors::new(ERR_MSG))
    }
    server_config.certificates = nil
    let mutable client_hello = &ClientHelloMsg {
        vers: VERSION_TLS12,
        random: ([byte])::with_length(32),
        cipher_suites: [TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256],
        compression_methods: [COMPRESSION_NONE],
    }
    test_client_hello_failure(t, server_config, client_hello, ERR_MSG)
    server_config.get_certificate = nil
    client_hello = &ClientHelloMsg {
        vers: VERSION_TLS12,
        random: ([byte])::with_length(32),
        cipher_suites: [TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256],
        compression_methods: [COMPRESSION_NONE],
    }
    test_client_hello_failure(t, server_config, client_hello, "no certificates")
}

function check_did_resume(want: boolean) -> (ConnectionState) -> Error {
    return function(state: ConnectionState) -> Error {
        if state.did_resume != want {
            return fmt::errorf("got DidResume %t, want %t", state.did_resume, want)
        }
        return nil
    }
}

export function test_server_resumption(t: &testing::T) {
    let session_file_path = temp_file("")
    defer os::remove(session_file_path)
    let mutable command = slices::clone(default_client_command)
    command = slices::delete_func(command, function(s: string) -> boolean {
        return s == "-no_ticket"
    })
    let test_issue = &ServerTest { name: "IssueTicket", command: command.appending_all(["-sess_out", session_file_path]) }
    let test_resume = &ServerTest { name: "Resume", command: command.appending_all(["-sess_in", session_file_path]), validate: check_did_resume(true) }
    run_server_test_tls12(t, test_issue)
    run_server_test_tls12(t, test_resume)
    run_server_test_tls13(t, test_issue)
    run_server_test_tls13(t, test_resume)
    let mutable config = test_config_server.clone()
    config.curve_preferences = [CURVE_P256]
    let test_resume_hrr = &ServerTest {
        name: "Resume-HelloRetryRequest",
        command: command.appending_all(["-curves", "X25519:P-256", "-sess_in", session_file_path]),
        config: config,
        validate: function(state: ConnectionState) -> Error {
            if not state.did_resume {
                return errors::new("did not resume")
            }
            if not state.hello_retry_request {
                return errors::new("expected HelloRetryRequest")
            }
            return nil
        },
    }
    run_server_test_tls13(t, test_resume_hrr)
}

export function test_server_resumption_disabled(t: &testing::T) {
    let session_file_path = temp_file("")
    defer os::remove(session_file_path)
    let mutable config = test_config_server.clone()
    let mutable command = slices::clone(default_client_command)
    command = slices::delete_func(command, function(s: string) -> boolean {
        return s == "-no_ticket"
    })
    let test_issue = &ServerTest { name: "IssueTicketPreDisable", command: command.appending_all(["-sess_out", session_file_path]), config: config }
    let test_resume = &ServerTest {
        name: "ResumeDisabled",
        command: command.appending_all(["-sess_in", session_file_path]),
        config: config,
        validate: check_did_resume(false),
    }
    config.session_tickets_disabled = false
    run_server_test_tls12(t, test_issue)
    config.session_tickets_disabled = true
    run_server_test_tls12(t, test_resume)
    config.session_tickets_disabled = false
    run_server_test_tls13(t, test_issue)
    config.session_tickets_disabled = true
    run_server_test_tls13(t, test_resume)
}

export function test_fallback_scsv(t: &testing::T) {
    let test = &ServerTest { name: "FallbackSCSV", command: default_client_command.appending("--fallback_scsv"), expect_handshake_error_including: "inappropriate protocol fallback" }
    run_server_test_tls11(t, test)
}

export function test_handshake_server_export_keying_material(t: &testing::T) {
    let test = &ServerTest { name: "ExportKeyingMaterial", validate: function(mutable state: ConnectionState) -> Error {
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
    run_server_test_tls10(t, test)
    run_server_test_tls12(t, test)
    run_server_test_tls13(t, test)
}

export function test_handshake_server_rsapkcs1v15(t: &testing::T) {
    let test = &ServerTest { name: "RSA-RSAPKCS1v15", command: default_client_command.appending_all(["-sigalgs", "rsa_pkcs1_sha256"]) }
    run_server_test_tls12(t, test)
}

export function test_handshake_server_rsapss(t: &testing::T) {
    let mutable config = test_config_server.clone()
    config.certificates = [test_rsa1024_cert]
    let mutable test = &ServerTest { name: "RSA-RSAPSS", config: config, command: default_client_command.appending_all(["-sigalgs", "rsa_pss_rsae_sha512:rsa_pss_rsae_sha256", "-auth_level", "0"]) }
    run_server_test_tls12(t, test)
    run_server_test_tls13(t, test)
    test = &ServerTest {
        name: "RSA-RSAPSS-TooSmall",
        config: config,
        command: default_client_command.appending_all(["-sigalgs", "rsa_pss_rsae_sha512", "-auth_level", "0"]),
        expect_handshake_error_including: "peer doesn't support any of the certificate's signature algorithms",
    }
    run_server_test_tls13(t, test)
}

export function test_handshake_server_ed25519(t: &testing::T) {
    let test = &ServerTest { name: "Ed25519", command: default_client_command.appending_all(["-sigalgs", "ed25519"]) }
    run_server_test_tls12(t, test)
    run_server_test_tls13(t, test)
}

// ZeroSource is an io.Reader that returns an unlimited number of zero bytes.
struct ZeroSource {}

export function (ZeroSource).read(b: [byte]) -> (integer, Error) {
    b.clear()
    return (b.length(), nil)
}

function benchmark_handshake_server_inner(mutable b: &testing::B, version: uint16, cipher_suite: uint16, curve: CurveID, cert: [byte], key: crypto::PrivateKey) {
    let mutable config = test_config_server.clone()
    internalrand::set_testing_reader(ZeroSource {})
    defer internalrand::set_testing_reader(nil)
    config.cipher_suites = [cipher_suite]
    config.curve_preferences = [curve]
    config.certificates = ([Certificate])::with_length(1)
    config.certificates[0].certificate = [cert]
    config.certificates[0].private_key = key
    config.build_name_to_certificate()
    let (client_conn, mutable server_conn) = local_pipe(b)
    server_conn = &RecordingConn { conn: server_conn }
    concurrently { function() {
        let mutable config = test_config_client.clone()
        config.max_version = version
        config.cipher_suites = [cipher_suite]
        config.curve_preferences = [curve]
        let mutable client = client(client_conn, config)
        client.handshake()
    }() }
    let mutable server = server(server_conn, config)
    {
        let err = server.handshake()
        if err != nil {
            b.common.fatalf("handshake failed: %v", err)
        }
    }
    server_conn.close()
    let flows = (assert_as<&RecordingConn>(server_conn)).flows
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            let replay = &ReplayingConn { t: b, flows: slices::clone(flows), reading: true }
            let mutable server = server(replay, config)
            {
                let err = server.handshake()
                if err != nil {
                    b.common.fatalf("handshake failed: %v", err)
                }
            }
            i += 1
        }
    }
}

export function benchmark_handshake_server(mutable b: &testing::B) {
    b.run("RSA", function(b: &testing::B) {
        benchmark_handshake_server_inner(b, VERSION_TLS12, TLS_RSA_WITH_AES_128_GCM_SHA256, 0, test_rsa2048_cert.certificate[0], test_rsa2048_key)
    })
    b.run("ECDHE-P256-RSA", function(mutable b: &testing::B) {
        b.run("TLSv13", function(b: &testing::B) {
            benchmark_handshake_server_inner(b, VERSION_TLS13, TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305_SHA256, CURVE_P256, test_rsa2048_cert.certificate[0], test_rsa2048_key)
        })
        b.run("TLSv12", function(b: &testing::B) {
            benchmark_handshake_server_inner(b, VERSION_TLS12, TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305_SHA256, CURVE_P256, test_rsa2048_cert.certificate[0], test_rsa2048_key)
        })
    })
    b.run("ECDHE-P256-ECDSA-P256", function(mutable b: &testing::B) {
        b.run("TLSv13", function(b: &testing::B) {
            benchmark_handshake_server_inner(b, VERSION_TLS13, TLS_ECDHE_ECDSA_WITH_CHACHA20_POLY1305_SHA256, CURVE_P256, test_ecdsap256_cert.certificate[0], test_ecdsap256_key)
        })
        b.run("TLSv12", function(b: &testing::B) {
            benchmark_handshake_server_inner(b, VERSION_TLS12, TLS_ECDHE_ECDSA_WITH_CHACHA20_POLY1305_SHA256, CURVE_P256, test_ecdsap256_cert.certificate[0], test_ecdsap256_key)
        })
    })
    b.run("ECDHE-X25519-ECDSA-P256", function(mutable b: &testing::B) {
        b.run("TLSv13", function(b: &testing::B) {
            benchmark_handshake_server_inner(b, VERSION_TLS13, TLS_ECDHE_ECDSA_WITH_CHACHA20_POLY1305_SHA256, X25519, test_ecdsap256_cert.certificate[0], test_ecdsap256_key)
        })
        b.run("TLSv12", function(b: &testing::B) {
            benchmark_handshake_server_inner(b, VERSION_TLS12, TLS_ECDHE_ECDSA_WITH_CHACHA20_POLY1305_SHA256, X25519, test_ecdsap256_cert.certificate[0], test_ecdsap256_key)
        })
    })
    b.run("ECDHE-P521-ECDSA-P521", function(mutable b: &testing::B) {
        if test_ecdsap521_key.public_key.curve != elliptic::p521() {
            b.common.fatal("test ECDSA key doesn't use curve P-521")
        }
        b.run("TLSv13", function(b: &testing::B) {
            benchmark_handshake_server_inner(b, VERSION_TLS13, TLS_ECDHE_ECDSA_WITH_CHACHA20_POLY1305_SHA256, CURVE_P521, test_ecdsap521_cert.certificate[0], test_ecdsap521_key)
        })
        b.run("TLSv12", function(b: &testing::B) {
            benchmark_handshake_server_inner(b, VERSION_TLS12, TLS_ECDHE_ECDSA_WITH_CHACHA20_POLY1305_SHA256, CURVE_P521, test_ecdsap521_cert.certificate[0], test_ecdsap521_key)
        })
    })
}

export function test_client_auth(t: &testing::T) {
    let mutable cert_path: string = ""
    let mutable key_path: string = ""
    let mutable ecdsa_cert_path: string = ""
    let mutable ecdsa_key_path: string = ""
    let mutable ed25519_cert_path: string = ""
    let mutable ed25519_key_path: string = ""
    if *update {
        cert_path = temp_file(TEST_CLIENT_RSA2048_CERT_PEM)
        defer os::remove(cert_path)
        key_path = temp_file(testing_key(TEST_CLIENT_RSA2048_KEY_PEM))
        defer os::remove(key_path)
        ecdsa_cert_path = temp_file(TEST_CLIENT_ECDSAP256_CERT_PEM)
        defer os::remove(ecdsa_cert_path)
        ecdsa_key_path = temp_file(testing_key(TEST_CLIENT_ECDSAP256_KEY_PEM))
        defer os::remove(ecdsa_key_path)
        ed25519_cert_path = temp_file(TEST_CLIENT_ED25519_CERT_PEM)
        defer os::remove(ed25519_cert_path)
        ed25519_key_path = temp_file(testing_key(TEST_CLIENT_ED25519_KEY_PEM))
        defer os::remove(ed25519_key_path)
    }
    let mutable config = test_config_server.clone()
    config.client_auth = REQUEST_CLIENT_CERT
    let mutable test = &ServerTest { name: "ClientAuthRequestedNotGiven", config: config }
    run_server_test_tls12(t, test)
    run_server_test_tls13(t, test)
    test = &ServerTest {
        name: "ClientAuthRequestedAndGiven",
        command: default_client_command.appending_all(["-cert", cert_path, "-key", key_path, "-client_sigalgs", "rsa_pss_rsae_sha256"]),
        config: config,
        expected_peer_certs: [TEST_CLIENT_RSA2048_CERT_PEM],
    }
    run_server_test_tls12(t, test)
    run_server_test_tls13(t, test)
    test = &ServerTest {
        name: "ClientAuthRequestedAndECDSAGiven",
        command: default_client_command.appending_all(["-cert", ecdsa_cert_path, "-key", ecdsa_key_path]),
        config: config,
        expected_peer_certs: [TEST_CLIENT_ECDSAP256_CERT_PEM],
    }
    run_server_test_tls12(t, test)
    run_server_test_tls13(t, test)
    test = &ServerTest {
        name: "ClientAuthRequestedAndEd25519Given",
        command: default_client_command.appending_all(["-cert", ed25519_cert_path, "-key", ed25519_key_path]),
        config: config,
        expected_peer_certs: [TEST_CLIENT_ED25519_CERT_PEM],
    }
    run_server_test_tls12(t, test)
    run_server_test_tls13(t, test)
    test = &ServerTest {
        name: "ClientAuthRequestedAndPKCS1v15Given",
        command: default_client_command.appending_all(["-cert", cert_path, "-key", key_path, "-client_sigalgs", "rsa_pkcs1_sha256"]),
        config: config,
        expected_peer_certs: [TEST_CLIENT_RSA2048_CERT_PEM],
    }
    run_server_test_tls12(t, test)
}

export function test_sni_given_on_failure(mutable t: &testing::T) {
    const EXPECTED_SERVER_NAME = "test.testing"
    let client_hello = &ClientHelloMsg {
        vers: VERSION_TLS12,
        random: ([byte])::with_length(32),
        cipher_suites: [TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256],
        compression_methods: [COMPRESSION_NONE],
        server_name: EXPECTED_SERVER_NAME,
    }
    let mutable server_config = test_config_server.clone()
    server_config.cipher_suites = nil
    let (c, s) = local_pipe(t)
    concurrently { function() {
        let mutable cli = client(c, test_config_client.clone())
        cli.vers = client_hello.vers
        {
            let (_, err) = cli.write_handshake_record(client_hello, nil)
            if err != nil {
                test_fatal(t, err)
            }
        }
        c.close()
    }() }
    let mutable conn = server(s, server_config)
    let ctx = context::background()
    let (ch, _, mutable err) = conn.read_client_hello(ctx)
    let mutable hs = ServerHandshakeState { c: conn, ctx: ctx, client_hello: ch }
    if err == nil {
        err = hs.process_client_hello()
    }
    if err == nil {
        err = hs.pick_cipher_suite()
    }
    defer s.close()
    if err == nil {
        t.common.error("No error reported from server")
    }
    let cs = hs.c.connection_state()
    if cs.handshake_complete {
        t.common.error("Handshake registered as complete")
    }
    if cs.server_name != EXPECTED_SERVER_NAME {
        t.common.errorf("Expected ServerName of %q, but got %q", EXPECTED_SERVER_NAME, cs.server_name)
    }
}

let get_config_for_client_tests: [struct { setup: (&Config) -> unit, callback: (&ClientHelloInfo) -> (&Config, Error), error_substring: string, verify: (&Config) -> Error }] = [struct { setup: (&Config) -> unit, callback: (&ClientHelloInfo) -> (&Config, Error), error_substring: string, verify: (&Config) -> Error } {
    setup: nil,
    callback: function(client_hello: &ClientHelloInfo) -> (&Config, Error) {
        return (nil, nil)
    },
    error_substring: "",
    verify: nil,
}, struct { setup: (&Config) -> unit, callback: (&ClientHelloInfo) -> (&Config, Error), error_substring: string, verify: (&Config) -> Error } {
    setup: nil,
    callback: function(client_hello: &ClientHelloInfo) -> (&Config, Error) {
        return (nil, errors::new("should bubble up"))
    },
    error_substring: "should bubble up",
    verify: nil,
}, struct { setup: (&Config) -> unit, callback: (&ClientHelloInfo) -> (&Config, Error), error_substring: string, verify: (&Config) -> Error } {
    setup: nil,
    callback: function(client_hello: &ClientHelloInfo) -> (&Config, Error) {
        let mutable config = test_config_server.clone()
        config.max_version = VERSION_TLS11
        return (config, nil)
    },
    error_substring: "client offered only unsupported versions",
    verify: nil,
}, struct { setup: (&Config) -> unit, callback: (&ClientHelloInfo) -> (&Config, Error), error_substring: string, verify: (&Config) -> Error } {
    setup: function(mutable config: &Config) {
        for i in 0..<config.session_ticket_key.length() {
            config.session_ticket_key[i] = i as byte
        }
        config.session_ticket_keys = nil
    },
    callback: function(client_hello: &ClientHelloInfo) -> (&Config, Error) {
        let mutable config = test_config_server.clone()
        config.session_ticket_key[..].clear()
        config.session_ticket_keys = nil
        return (config, nil)
    },
    error_substring: "",
    verify: function(config: &Config) -> Error {
        if config.session_ticket_key == ([byte; 32])::zero() {
            return fmt::errorf("expected SessionTicketKey to be set")
        }
        return nil
    },
}, struct { setup: (&Config) -> unit, callback: (&ClientHelloInfo) -> (&Config, Error), error_substring: string, verify: (&Config) -> Error } {
    setup: function(mutable config: &Config) {
        let mutable dummy_key: [byte; 32] = ([byte; 32])::zero()
        for i in 0..<dummy_key.length() {
            dummy_key[i] = i as byte
        }
        config.set_session_ticket_keys([dummy_key])
    },
    callback: function(client_hello: &ClientHelloInfo) -> (&Config, Error) {
        let mutable config = test_config_server.clone()
        config.session_ticket_keys = nil
        return (config, nil)
    },
    error_substring: "",
    verify: function(config: &Config) -> Error {
        if config.session_ticket_key == ([byte; 32])::zero() {
            return fmt::errorf("expected SessionTicketKey to be set")
        }
        return nil
    },
}]

export function test_get_config_for_client(mutable t: &testing::T) {
    let mutable server_config = test_config_server.clone()
    let mutable client_config = test_config_client.clone()
    client_config.min_version = VERSION_TLS12
    for (i, test) in get_config_for_client_tests {
        if test.setup != nil {
            test.setup(server_config)
        }
        let mutable config_returned: &Config = nil
        server_config.get_config_for_client = function(client_hello: &ClientHelloInfo) -> (&Config, Error) {
            let (config, err) = test.callback(client_hello)
            config_returned = config
            return (config, err)
        }
        let (c, s) = local_pipe(t)
        let done = Channel<Error>::new()
        concurrently { function() {
            defer s.close()
            done.send(server(s, server_config).handshake())
        }() }
        let client_err = client(c, client_config).handshake()
        c.close()
        let server_err = done.receive()
        if test.error_substring.length() == 0 {
            if server_err != nil or client_err != nil {
                t.common.errorf("test[%d]: expected no error but got serverErr: %q, clientErr: %q", i, server_err, client_err)
            }
            if test.verify != nil {
                {
                    let err = test.verify(config_returned)
                    if err != nil {
                        t.common.errorf("test[%d]: verify returned error: %v", i, err)
                    }
                }
            }
        } else {
            if server_err == nil {
                t.common.errorf("test[%d]: expected error containing %q but got no error", i, test.error_substring)
            } else if not strings::contains(server_err.error(), test.error_substring) {
                t.common.errorf("test[%d]: expected error to contain %q but it was %q", i, test.error_substring, server_err)
            }
        }
    }
}

export function test_close_server_connection_on_idle_client(mutable t: &testing::T) {
    let (client_conn, server_conn) = local_pipe(t)
    let mutable server = server(server_conn, test_config_server.clone())
    concurrently { function() {
        client_conn.write(['0'])
        server.close()
    }() }
    server.set_read_deadline(time::now().add(time::MINUTE))
    let err = server.handshake()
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

export function test_clone_hash(mutable t: &testing::T) {
    let h1 = crypto::SHA256.new()
    h1.write("test" as [byte])
    let s1 = h1.sum(nil)
    let h2 = clone_hash(h1, crypto::SHA256)
    let s2 = h2.sum(nil)
    if not bytes::equal(s1, s2) {
        t.common.error("cloned hash generated a different sum")
    }
}

function expect_error(mutable t: &testing::T, err: Error, sub: string) {
    if err == nil {
        t.common.errorf("expected error %q, got nil", sub)
    } else if not strings::contains(err.error(), sub) {
        t.common.errorf("expected error %q, got %q", sub, err)
    }
}

export function test_key_too_small_for_rsapss(t: &testing::T) {
    testenv::set_godebug(t, "rsa1024min=0")
    let (client_conn, server_conn) = local_pipe(t)
    let mutable client = client(client_conn, test_config_client.clone())
    let done = Channel<struct {}>::new()
    concurrently { function() {
        let mutable config = test_config_server.clone()
        config.certificates = [test_rsa512_cert]
        config.min_version = VERSION_TLS13
        let mutable server = server(server_conn, config)
        let err = server.handshake()
        expect_error(t, err, "key size too small")
        done.close()
    }() }
    let err = client.handshake()
    expect_error(t, err, "handshake failure")
    done.receive()
}

export function test_multiple_certificates(mutable t: &testing::T) {
    let mutable client_config = test_config_client.clone()
    client_config.cipher_suites = [TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256]
    client_config.max_version = VERSION_TLS12
    let mutable server_config = test_config_server.clone()
    server_config.certificates = [test_ecdsap256_cert, test_rsa2048_cert]
    let (_, client_state, err) = test_handshake(t, client_config, server_config)
    if err != nil {
        t.common.fatal(err)
    }
    {
        let got = client_state.peer_certificates[0].public_key_algorithm
        if got != x509::RSA {
            t.common.errorf("expected RSA certificate, got %v", got)
        }
    }
}

export function test_aes_cipher_reordering(mutable t: &testing::T) {
    skip_fips(t)
    let current_aes_support = has_aesgcm_hardware_support
    defer function() {
        has_aesgcm_hardware_support = current_aes_support
    }()
    let tests: [struct { name: string, client_ciphers: [uint16], server_has_aesgcm: boolean, server_ciphers: [uint16], expected_cipher: uint16 }] = [struct { name: string, client_ciphers: [uint16], server_has_aesgcm: boolean, server_ciphers: [uint16], expected_cipher: uint16 } {
        name: "server has hardware AES, client doesn't (pick ChaCha)",
        client_ciphers: [TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305_SHA256, TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256, TLS_RSA_WITH_AES_128_CBC_SHA],
        server_has_aesgcm: true,
        expected_cipher: TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305_SHA256,
    }, struct { name: string, client_ciphers: [uint16], server_has_aesgcm: boolean, server_ciphers: [uint16], expected_cipher: uint16 } {
        name: "client prefers AES-GCM, server doesn't have hardware AES (pick ChaCha)",
        client_ciphers: [TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256, TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305_SHA256, TLS_RSA_WITH_AES_128_CBC_SHA],
        server_has_aesgcm: false,
        expected_cipher: TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305_SHA256,
    }, struct { name: string, client_ciphers: [uint16], server_has_aesgcm: boolean, server_ciphers: [uint16], expected_cipher: uint16 } {
        name: "client prefers AES-GCM, server has hardware AES (pick AES-GCM)",
        client_ciphers: [TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256, TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305_SHA256, TLS_RSA_WITH_AES_128_CBC_SHA],
        server_has_aesgcm: true,
        expected_cipher: TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256,
    }, struct { name: string, client_ciphers: [uint16], server_has_aesgcm: boolean, server_ciphers: [uint16], expected_cipher: uint16 } {
        name: "client prefers AES-GCM and sends GREASE, server has hardware AES (pick AES-GCM)",
        client_ciphers: [0x0A0A, TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256, TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305_SHA256, TLS_RSA_WITH_AES_128_CBC_SHA],
        server_has_aesgcm: true,
        expected_cipher: TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256,
    }, struct { name: string, client_ciphers: [uint16], server_has_aesgcm: boolean, server_ciphers: [uint16], expected_cipher: uint16 } {
        name: "client prefers AES-GCM and doesn't support ChaCha, server doesn't have hardware AES (pick AES-GCM)",
        client_ciphers: [TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256, TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256, TLS_RSA_WITH_AES_128_CBC_SHA],
        server_has_aesgcm: false,
        expected_cipher: TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256,
    }, struct { name: string, client_ciphers: [uint16], server_has_aesgcm: boolean, server_ciphers: [uint16], expected_cipher: uint16 } {
        name: "client prefers AES-GCM and AES-CBC over ChaCha, server doesn't have hardware AES (pick ChaCha)",
        client_ciphers: [TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256, TLS_RSA_WITH_AES_128_CBC_SHA, TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305_SHA256],
        server_has_aesgcm: false,
        expected_cipher: TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305_SHA256,
    }, struct { name: string, client_ciphers: [uint16], server_has_aesgcm: boolean, server_ciphers: [uint16], expected_cipher: uint16 } {
        name: "client prefers AES-GCM over ChaCha and sends GREASE, server doesn't have hardware AES (pick ChaCha)",
        client_ciphers: [0x0A0A, TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256, TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305_SHA256, TLS_RSA_WITH_AES_128_CBC_SHA],
        server_has_aesgcm: false,
        expected_cipher: TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305_SHA256,
    }, struct { name: string, client_ciphers: [uint16], server_has_aesgcm: boolean, server_ciphers: [uint16], expected_cipher: uint16 } {
        name: "client supports multiple AES-GCM, server doesn't have hardware AES and doesn't support ChaCha (AES-GCM)",
        client_ciphers: [TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384, TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305_SHA256, TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256],
        server_has_aesgcm: false,
        server_ciphers: [TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384, TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256],
        expected_cipher: TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256,
    }, struct { name: string, client_ciphers: [uint16], server_has_aesgcm: boolean, server_ciphers: [uint16], expected_cipher: uint16 } {
        name: "client prefers AES-GCM, server has hardware but doesn't support AES (pick ChaCha)",
        client_ciphers: [TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256, TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305_SHA256, TLS_RSA_WITH_AES_128_CBC_SHA],
        server_has_aesgcm: true,
        server_ciphers: [TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305_SHA256],
        expected_cipher: TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305_SHA256,
    }]
    for tc in tests {
        t.run(tc.name, function(mutable t: &testing::T) {
            has_aesgcm_hardware_support = tc.server_has_aesgcm
            let mutable hs = &ServerHandshakeState {
                c: &Conn { config: &Config { cipher_suites: tc.server_ciphers }, vers: VERSION_TLS12 },
                client_hello: &ClientHelloMsg { cipher_suites: tc.client_ciphers, vers: VERSION_TLS12 },
                ecdhe_ok: true,
                rsa_sign_ok: true,
                rsa_decrypt_ok: true,
            }
            let err = hs.pick_cipher_suite()
            if err != nil {
                t.common.errorf("pickCipherSuite failed: %s", err)
            }
            if tc.expected_cipher != hs.suite.id {
                t.common.errorf("unexpected cipher chosen: want %d, got %d", tc.expected_cipher, hs.suite.id)
            }
        })
    }
}

export function test_aes_cipher_reordering_tls13(mutable t: &testing::T) {
    skip_fips(t)
    let current_aes_support = has_aesgcm_hardware_support
    defer function() {
        has_aesgcm_hardware_support = current_aes_support
    }()
    let tests: [struct { name: string, client_ciphers: [uint16], server_has_aesgcm: boolean, expected_cipher: uint16 }] = [struct { name: string, client_ciphers: [uint16], server_has_aesgcm: boolean, expected_cipher: uint16 } {
        name: "server has hardware AES, client doesn't (pick ChaCha)",
        client_ciphers: [TLS_CHACHA20_POLY1305_SHA256, TLS_AES_128_GCM_SHA256],
        server_has_aesgcm: true,
        expected_cipher: TLS_CHACHA20_POLY1305_SHA256,
    }, struct { name: string, client_ciphers: [uint16], server_has_aesgcm: boolean, expected_cipher: uint16 } {
        name: "neither server nor client have hardware AES (pick ChaCha)",
        client_ciphers: [TLS_CHACHA20_POLY1305_SHA256, TLS_AES_128_GCM_SHA256],
        server_has_aesgcm: false,
        expected_cipher: TLS_CHACHA20_POLY1305_SHA256,
    }, struct { name: string, client_ciphers: [uint16], server_has_aesgcm: boolean, expected_cipher: uint16 } {
        name: "client prefers AES, server doesn't have hardware (pick ChaCha)",
        client_ciphers: [TLS_AES_128_GCM_SHA256, TLS_CHACHA20_POLY1305_SHA256],
        server_has_aesgcm: false,
        expected_cipher: TLS_CHACHA20_POLY1305_SHA256,
    }, struct { name: string, client_ciphers: [uint16], server_has_aesgcm: boolean, expected_cipher: uint16 } {
        name: "client prefers AES and sends GREASE, server doesn't have hardware (pick ChaCha)",
        client_ciphers: [0x0A0A, TLS_AES_128_GCM_SHA256, TLS_CHACHA20_POLY1305_SHA256],
        server_has_aesgcm: false,
        expected_cipher: TLS_CHACHA20_POLY1305_SHA256,
    }, struct { name: string, client_ciphers: [uint16], server_has_aesgcm: boolean, expected_cipher: uint16 } {
        name: "client prefers AES, server has hardware AES (pick AES)",
        client_ciphers: [TLS_AES_128_GCM_SHA256, TLS_CHACHA20_POLY1305_SHA256],
        server_has_aesgcm: true,
        expected_cipher: TLS_AES_128_GCM_SHA256,
    }, struct { name: string, client_ciphers: [uint16], server_has_aesgcm: boolean, expected_cipher: uint16 } {
        name: "client prefers AES and sends GREASE, server has hardware AES (pick AES)",
        client_ciphers: [0x0A0A, TLS_AES_128_GCM_SHA256, TLS_CHACHA20_POLY1305_SHA256],
        server_has_aesgcm: true,
        expected_cipher: TLS_AES_128_GCM_SHA256,
    }]
    for tc in tests {
        t.run(tc.name, function(mutable t: &testing::T) {
            has_aesgcm_hardware_support = tc.server_has_aesgcm
            let (mutable pk, _) = ecdh::p384().generate_key(rand::reader)
            let mutable hs = &ServerHandshakeStateTLS13 { c: &Conn { config: &Config {}, vers: VERSION_TLS13 }, client_hello: &ClientHelloMsg {
                cipher_suites: tc.client_ciphers,
                supported_versions: [VERSION_TLS13],
                compression_methods: [COMPRESSION_NONE],
                key_shares: [KeyShare { group: CURVE_P384, data: pk.public_key().bytes() }],
                supported_curves: [CURVE_P384],
            } }
            let err = hs.process_client_hello()
            if err != nil {
                t.common.errorf("pickCipherSuite failed: %s", err)
            }
            if tc.expected_cipher != hs.suite.id {
                t.common.errorf("unexpected cipher chosen: want %d, got %d", tc.expected_cipher, hs.suite.id)
            }
        })
    }
}

// test_server_handshake_context_cancellation tests that canceling
// the context given to the server side conn.HandshakeContext
// interrupts the in-progress handshake.
export function test_server_handshake_context_cancellation(mutable t: &testing::T) {
    let (c, s) = local_pipe(t)
    let (ctx, cancel) = context::with_cancel(context::background())
    let unblock_client = Channel<struct {}>::new()
    defer unblock_client.close()
    concurrently { function() {
        cancel()
        unblock_client.receive()
        _ = c.close()
    }() }
    let mutable conn = server(s, test_config_server.clone())
    let mutable err = conn.handshake_context(ctx)
    if err == nil {
        t.common.fatal("Server handshake did not error when the context was canceled")
    }
    if err != context::canceled {
        t.common.errorf("Unexpected server handshake error: %v", err)
    }
    if runtime::GOOS == "js" or runtime::GOOS == "wasip1" {
        t.common.skip("conn.Close does not error as expected when called multiple times on GOOS=js or GOOS=wasip1")
    }
    err = conn.close()
    if err == nil {
        t.common.error("Server connection was not closed when the context was canceled")
    }
}

// test_handshake_context_hierarchy tests whether the contexts
// available to GetClientCertificate and GetCertificate are
// derived from the context provided to HandshakeContext, and
// that those contexts are canceled after HandshakeContext has
// returned.
export function test_handshake_context_hierarchy(mutable t: &testing::T) {
    let (c, s) = local_pipe(t)
    let client_err = Channel<Error>::new(1)
    let mutable client_config = test_config_client.clone()
    let mutable server_config = test_config_server.clone()
    let (mutable ctx, cancel) = context::with_cancel(context::background())
    defer cancel()
    let key = struct {}
    ctx = context::with_value(ctx, key, true)
    concurrently { function() {
        defer client_err.close()
        defer c.close()
        let mutable inner_ctx: context::Context = nil
        client_config.certificates = nil
        client_config.get_client_certificate = function(mutable certificate_request: &CertificateRequestInfo) -> (&Certificate, Error) {
            {
                let (val, ok) = try_as<boolean>(certificate_request.context().value(key))
                if not ok or not val {
                    t.common.errorf("GetClientCertificate context was not child of HandshakeContext")
                }
            }
            inner_ctx = certificate_request.context()
            return (&test_rsa2048_cert, nil)
        }
        let mutable cli = client(c, client_config)
        let err = cli.handshake_context(ctx)
        if err != nil {
            client_err.send(err)
            return
        }
        wait race {
            inner_ctx.done().receive() => {
            }
            _ => {
                t.common.errorf("GetClientCertificate context was not canceled after HandshakeContext returned.")
            }
        }
    }() }
    let mutable inner_ctx: context::Context = nil
    server_config.certificates = nil
    server_config.client_auth = REQUEST_CLIENT_CERT
    server_config.get_certificate = function(mutable client_hello: &ClientHelloInfo) -> (&Certificate, Error) {
        {
            let (val, ok) = try_as<boolean>(client_hello.context().value(key))
            if not ok or not val {
                t.common.errorf("GetClientCertificate context was not child of HandshakeContext")
            }
        }
        inner_ctx = client_hello.context()
        return (&test_rsa2048_cert, nil)
    }
    let mutable conn = server(s, server_config)
    let err = conn.handshake_context(ctx)
    if err != nil {
        t.common.errorf("Unexpected server handshake error: %v", err)
    }
    wait race {
        inner_ctx.done().receive() => {
        }
        _ => {
            t.common.errorf("GetCertificate context was not canceled after HandshakeContext returned.")
        }
    }
    {
        let err = client_err.receive()
        if err != nil {
            t.common.errorf("Unexpected client error: %v", err)
        }
    }
}

export function test_handshake_chain_expiry_resumption(mutable t: &testing::T) {
    t.run("TLS1.2", function(t: &testing::T) {
        test_handshake_chain_expiry_resumption_inner(t, VERSION_TLS12)
    })
    t.run("TLS1.3", function(t: &testing::T) {
        test_handshake_chain_expiry_resumption_inner(t, VERSION_TLS13)
    })
}

function test_handshake_chain_expiry_resumption_inner(mutable t: &testing::T, version: uint16) {
    let now = time::now()
    let create_chain = function(leaf_not_after: time::Time, root_not_after: time::Time) -> ([byte], [byte], &x509::Certificate) {
        let mutable root: &x509::Certificate = nil
        let mutable tmpl = &x509::Certificate {
            subject: pkix::Name { common_name: "root" },
            not_before: root_not_after.add(-time::HOUR * 24),
            not_after: root_not_after,
            is_ca: true,
            basic_constraints_valid: true,
        }
        let (root_der, mutable err) = x509::create_certificate(rand::reader, tmpl, tmpl, &test_ecdsap521_key.public_key, test_ecdsap521_key)
        if err != nil {
            t.common.fatalf("CreateCertificate: %v", err)
        }
        (root, err) = x509::parse_certificate(root_der)
        if err != nil {
            t.common.fatalf("ParseCertificate: %v", err)
        }
        tmpl = &x509::Certificate {
            subject: pkix::Name {},
            dns_names: ["expired-resume.example.com"],
            not_before: leaf_not_after.add(-time::HOUR * 24),
            not_after: leaf_not_after,
            key_usage: x509::KEY_USAGE_DIGITAL_SIGNATURE,
        }
        let mutable leaf_cert_der: [byte] = nil
        (leaf_cert_der, err) = x509::create_certificate(rand::reader, tmpl, root, &test_ecdsap256_key.public_key, test_ecdsap521_key)
        if err != nil {
            t.common.fatalf("CreateCertificate: %v", err)
        }
        (tmpl.not_before, tmpl.not_after) = (leaf_not_after.add(-time::HOUR * 24 * 365), leaf_not_after.add(-time::HOUR * 24 * 364))
        let mutable expired_leaf_der_cert_der: [byte] = nil
        (expired_leaf_der_cert_der, err) = x509::create_certificate(rand::reader, tmpl, root, &test_ecdsap256_key.public_key, test_ecdsap521_key)
        if err != nil {
            t.common.fatalf("CreateCertificate: %v", err)
        }
        return (leaf_cert_der, expired_leaf_der_cert_der, root)
    }
    let test_expiration = function(name: string, leaf_not_after: time::Time, root_not_after: time::Time) {
        t.run(name, function(t: &testing::T) {
            let (initial_leaf_der, mutable expired_leaf_der, initial_root) = create_chain(leaf_not_after, root_not_after)
            let mutable server_config = test_config_server.clone()
            server_config.max_version = version
            server_config.certificates = [Certificate { certificate: [initial_leaf_der, expired_leaf_der], private_key: test_ecdsap256_key }]
            server_config.client_c_as = x509::new_cert_pool()
            server_config.client_c_as.add_cert(initial_root)
            server_config.client_auth = REQUIRE_AND_VERIFY_CLIENT_CERT
            server_config.time = function() -> time::Time {
                return now
            }
            server_config.insecure_skip_verify = false
            server_config.server_name = "expired-resume.example.com"
            let mutable client_config = test_config_client.clone()
            client_config.max_version = version
            client_config.certificates = [Certificate { certificate: [initial_leaf_der, expired_leaf_der], private_key: test_ecdsap256_key }]
            client_config.root_c_as = x509::new_cert_pool()
            client_config.root_c_as.add_cert(initial_root)
            client_config.server_name = "expired-resume.example.com"
            client_config.client_session_cache = new_lru_client_session_cache(32)
            client_config.insecure_skip_verify = false
            client_config.server_name = "expired-resume.example.com"
            client_config.time = function() -> time::Time {
                return now
            }
            let test_resume = function(mutable t: &testing::T, sc: &Config, cc: &Config, expect_resume: boolean) {
                t.common.helper()
                let (ss, cs, err) = test_handshake(t, cc, sc)
                if err != nil {
                    t.common.fatalf("handshake: %v", err)
                }
                if cs.did_resume != expect_resume {
                    t.common.fatalf("DidResume = %v; want %v", cs.did_resume, expect_resume)
                }
                if ss.did_resume != expect_resume {
                    t.common.fatalf("DidResume = %v; want %v", cs.did_resume, expect_resume)
                }
            }
            test_resume(t, server_config, client_config, false)
            test_resume(t, server_config, client_config, true)
            let expired_now = time::unix(0, min(leaf_not_after.unix_nano(), root_not_after.unix_nano())).add(time::MINUTE)
            let mutable fresh_leaf_der: [byte] = nil
            let mutable fresh_root: &x509::Certificate = nil
            (fresh_leaf_der, expired_leaf_der, fresh_root) = create_chain(expired_now.add(time::HOUR), expired_now.add(time::HOUR))
            client_config.certificates = [Certificate { certificate: [fresh_leaf_der, expired_leaf_der], private_key: test_ecdsap256_key }]
            server_config.time = function() -> time::Time {
                return expired_now
            }
            server_config.client_c_as = x509::new_cert_pool()
            server_config.client_c_as.add_cert(fresh_root)
            test_resume(t, server_config, client_config, false)
        })
    }
    test_expiration("LeafExpiresBeforeRoot", now.add(2 * time::HOUR), now.add(3 * time::HOUR))
    test_expiration("LeafExpiresAfterRoot", now.add(2 * time::HOUR), now.add(time::HOUR))
}

export function test_handshake_get_config_for_client_different_client_c_as(mutable t: &testing::T) {
    t.run("TLS1.2", function(t: &testing::T) {
        test_handshake_get_config_for_client_different_client_c_as_inner(t, VERSION_TLS12)
    })
    t.run("TLS1.3", function(t: &testing::T) {
        test_handshake_get_config_for_client_different_client_c_as_inner(t, VERSION_TLS13)
    })
}

function test_handshake_get_config_for_client_different_client_c_as_inner(mutable t: &testing::T, version: uint16) {
    let now = time::now()
    let mutable tmpl = &x509::Certificate {
        subject: pkix::Name { common_name: "root" },
        not_before: now.add(-time::HOUR * 24),
        not_after: now.add(time::HOUR * 24),
        is_ca: true,
        basic_constraints_valid: true,
    }
    let (mutable root_der, mutable err) = x509::create_certificate(rand::reader, tmpl, tmpl, &test_ecdsap521_key.public_key, test_ecdsap521_key)
    if err != nil {
        t.common.fatalf("CreateCertificate: %v", err)
    }
    let mutable root_a: &x509::Certificate = nil
    (root_a, err) = x509::parse_certificate(root_der)
    if err != nil {
        t.common.fatalf("ParseCertificate: %v", err)
    }
    (root_der, err) = x509::create_certificate(rand::reader, tmpl, tmpl, &test_rsa2048_key.public_key, test_rsa2048_key)
    if err != nil {
        t.common.fatalf("CreateCertificate: %v", err)
    }
    let mutable root_b: &x509::Certificate = nil
    (root_b, err) = x509::parse_certificate(root_der)
    if err != nil {
        t.common.fatalf("ParseCertificate: %v", err)
    }
    tmpl = &x509::Certificate {
        subject: pkix::Name {},
        dns_names: ["example.com"],
        not_before: now.add(-time::HOUR * 24),
        not_after: now.add(time::HOUR * 24),
        key_usage: x509::KEY_USAGE_DIGITAL_SIGNATURE,
    }
    let mutable cert_a: [byte] = nil
    (cert_a, err) = x509::create_certificate(rand::reader, tmpl, root_a, &test_ecdsap256_key.public_key, test_ecdsap521_key)
    if err != nil {
        t.common.fatalf("CreateCertificate: %v", err)
    }
    let mutable cert_b: [byte] = nil
    (cert_b, err) = x509::create_certificate(rand::reader, tmpl, root_b, &test_ecdsap256_key.public_key, test_rsa2048_key)
    if err != nil {
        t.common.fatalf("CreateCertificate: %v", err)
    }
    let mutable server_config = test_config_server.clone()
    server_config.max_version = version
    server_config.certificates = [Certificate { certificate: [cert_a], private_key: test_ecdsap256_key }]
    server_config.time = function() -> time::Time {
        return now
    }
    server_config.client_c_as = x509::new_cert_pool()
    server_config.client_c_as.add_cert(root_a)
    server_config.client_auth = REQUIRE_AND_VERIFY_CLIENT_CERT
    let mutable switch_config = false
    server_config.get_config_for_client = function(client_hello: &ClientHelloInfo) -> (&Config, Error) {
        if not switch_config {
            return (nil, nil)
        }
        let mutable cfg = server_config.clone()
        cfg.client_c_as = x509::new_cert_pool()
        cfg.client_c_as.add_cert(root_b)
        return (cfg, nil)
    }
    server_config.insecure_skip_verify = false
    server_config.server_name = "example.com"
    let mutable client_config = test_config_client.clone()
    client_config.max_version = version
    client_config.certificates = [Certificate { certificate: [cert_a], private_key: test_ecdsap256_key }]
    client_config.client_session_cache = new_lru_client_session_cache(32)
    client_config.root_c_as = x509::new_cert_pool()
    client_config.root_c_as.add_cert(root_a)
    client_config.time = function() -> time::Time {
        return now
    }
    client_config.insecure_skip_verify = false
    client_config.server_name = "example.com"
    let test_resume = function(mutable t: &testing::T, sc: &Config, cc: &Config, expect_resume: boolean) {
        t.common.helper()
        let (ss, cs, err) = test_handshake(t, cc, sc)
        if err != nil {
            t.common.fatalf("handshake: %v", err)
        }
        if cs.did_resume != expect_resume {
            t.common.fatalf("DidResume = %v; want %v", cs.did_resume, expect_resume)
        }
        if ss.did_resume != expect_resume {
            t.common.fatalf("DidResume = %v; want %v", cs.did_resume, expect_resume)
        }
    }
    test_resume(t, server_config, client_config, false)
    test_resume(t, server_config, client_config, true)
    client_config.certificates[0].certificate = [cert_b]
    switch_config = true
    test_resume(t, server_config, client_config, false)
    test_resume(t, server_config, client_config, true)
}

export function test_handshake_change_root_c_as_resumption(mutable t: &testing::T) {
    t.run("TLS1.2", function(t: &testing::T) {
        test_handshake_change_root_c_as_resumption_inner(t, VERSION_TLS12)
    })
    t.run("TLS1.3", function(t: &testing::T) {
        test_handshake_change_root_c_as_resumption_inner(t, VERSION_TLS13)
    })
}

function test_handshake_change_root_c_as_resumption_inner(mutable t: &testing::T, version: uint16) {
    let now = time::now()
    let mutable tmpl = &x509::Certificate {
        subject: pkix::Name { common_name: "root" },
        not_before: now.add(-time::HOUR * 24),
        not_after: now.add(time::HOUR * 24),
        is_ca: true,
        basic_constraints_valid: true,
    }
    let (mutable root_der, mutable err) = x509::create_certificate(rand::reader, tmpl, tmpl, &test_ecdsap521_key.public_key, test_ecdsap521_key)
    if err != nil {
        t.common.fatalf("CreateCertificate: %v", err)
    }
    let mutable root_a: &x509::Certificate = nil
    (root_a, err) = x509::parse_certificate(root_der)
    if err != nil {
        t.common.fatalf("ParseCertificate: %v", err)
    }
    (root_der, err) = x509::create_certificate(rand::reader, tmpl, tmpl, &test_rsa2048_key.public_key, test_rsa2048_key)
    if err != nil {
        t.common.fatalf("CreateCertificate: %v", err)
    }
    let mutable root_b: &x509::Certificate = nil
    (root_b, err) = x509::parse_certificate(root_der)
    if err != nil {
        t.common.fatalf("ParseCertificate: %v", err)
    }
    tmpl = &x509::Certificate {
        subject: pkix::Name {},
        dns_names: ["example.com"],
        not_before: now.add(-time::HOUR * 24),
        not_after: now.add(time::HOUR * 24),
        key_usage: x509::KEY_USAGE_DIGITAL_SIGNATURE,
    }
    let mutable cert_a: [byte] = nil
    (cert_a, err) = x509::create_certificate(rand::reader, tmpl, root_a, &test_ecdsap256_key.public_key, test_ecdsap521_key)
    if err != nil {
        t.common.fatalf("CreateCertificate: %v", err)
    }
    let mutable cert_b: [byte] = nil
    (cert_b, err) = x509::create_certificate(rand::reader, tmpl, root_b, &test_ecdsap256_key.public_key, test_rsa2048_key)
    if err != nil {
        t.common.fatalf("CreateCertificate: %v", err)
    }
    let mutable server_config = test_config_server.clone()
    server_config.max_version = version
    server_config.certificates = [Certificate { certificate: [cert_a], private_key: test_ecdsap256_key }]
    server_config.time = function() -> time::Time {
        return now
    }
    server_config.client_c_as = x509::new_cert_pool()
    server_config.client_c_as.add_cert(root_a)
    server_config.client_auth = REQUIRE_AND_VERIFY_CLIENT_CERT
    server_config.insecure_skip_verify = false
    server_config.server_name = "example.com"
    let mutable client_config = test_config_client.clone()
    client_config.max_version = version
    client_config.certificates = [Certificate { certificate: [cert_a], private_key: test_ecdsap256_key }]
    client_config.client_session_cache = new_lru_client_session_cache(32)
    client_config.root_c_as = x509::new_cert_pool()
    client_config.root_c_as.add_cert(root_a)
    client_config.time = function() -> time::Time {
        return now
    }
    client_config.insecure_skip_verify = false
    client_config.server_name = "example.com"
    let test_resume = function(mutable t: &testing::T, sc: &Config, cc: &Config, expect_resume: boolean) {
        t.common.helper()
        let (ss, cs, err) = test_handshake(t, cc, sc)
        if err != nil {
            t.common.fatalf("handshake: %v", err)
        }
        if cs.did_resume != expect_resume {
            t.common.fatalf("DidResume = %v; want %v", cs.did_resume, expect_resume)
        }
        if ss.did_resume != expect_resume {
            t.common.fatalf("DidResume = %v; want %v", cs.did_resume, expect_resume)
        }
    }
    test_resume(t, server_config, client_config, false)
    test_resume(t, server_config, client_config, true)
    client_config = client_config.clone()
    client_config.root_c_as = x509::new_cert_pool()
    client_config.root_c_as.add_cert(root_b)
    server_config.certificates[0].certificate = [cert_b]
    test_resume(t, server_config, client_config, false)
    test_resume(t, server_config, client_config, true)
}
