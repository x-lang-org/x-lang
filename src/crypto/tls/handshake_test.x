// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/tls/handshake_test.go
module tls

import bufio
import bytes
import context
import crypto.internal.boring
import encoding.hex
import errors
import flag
import fmt
import internal.testenv
import io
import net
import os
import os.exec
import runtime
import strconv
import strings
import sync
import testing
import testing.cryptotest
import time

let update = flag::bool("update", false, "update golden files on failure")

let key_file = flag::string("keylog", "", "destination file for KeyLogWriter")

let bogo_mode = flag::bool("bogo-mode", false, "Enabled bogo shim mode, ignore everything else")

let bogo_filter = flag::string("bogo-filter", "", "BoGo test filter")

let bogo_local_dir = flag::string("bogo-local-dir", "", "If not-present, checkout BoGo into this dir, or otherwise use it as a pre-existing checkout")

let bogo_report = flag::string("bogo-html-report", "", "File path to render an HTML report with BoGo results")

function run_test_and_update_if_needed(mutable t: &testing::T, name: string, run: (&testing::T, boolean) -> unit) {
    set_policy(t, "all", "all")
    skip_fips(t)
    if boring::ENABLED {
        testenv::set_godebug(t, "cryptocustomrand=1")
    }
    let success = t.run(name, function(t: &testing::T) {
        cryptotest::set_global_random(t, 0)
        run(t, false)
    })
    if not success and *update {
        t.run(name + "#update", function(t: &testing::T) {
            cryptotest::set_global_random(t, 0)
            run(t, true)
        })
    }
}

// check_open_ssl_version ensures that the version of OpenSSL looks reasonable
// before updating the test data.
function check_open_ssl_version() -> Error {
    if not (*update) {
        return nil
    }
    let mutable openssl = exec::command("openssl", "version")
    let (output, err) = openssl.combined_output()
    if err != nil {
        return err
    }
    let version = output as string
    if strings::has_prefix(version, "OpenSSL 1.1.1") {
        return nil
    }
    println("***********************************************")
    println("")
    println("You need to build OpenSSL 1.1.1 from source in order")
    println("to update the test data.")
    println("")
    println("Configure it with:")
    println("./Configure enable-weak-ssl-ciphers no-shared")
    println("and then add the apps/ directory at the front of your PATH.")
    println("***********************************************")
    return errors::new("version of OpenSSL does not appear to be suitable for updating test data")
}

// RecordingConn is a net.Conn that records the traffic that passes through it.
// WriteTo can be used to produce output that can be later be loaded with
// ParseTestData.
struct RecordingConn {
    export conn: net::Conn,
    export mutex: sync::Mutex,
    flows: [[byte]],
    reading: boolean,
}

export function (self_recv: RecordingConn).close() -> Error {
    return self_recv.conn.close()
}

export function (self_recv: RecordingConn).local_addr() -> net::Addr {
    return self_recv.conn.local_addr()
}

export function (self_recv: &RecordingConn).lock() {
    self_recv.mutex.lock()
}

export function (self_recv: RecordingConn).remote_addr() -> net::Addr {
    return self_recv.conn.remote_addr()
}

export function (self_recv: RecordingConn).set_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_deadline(t)
}

export function (self_recv: RecordingConn).set_read_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_read_deadline(t)
}

export function (self_recv: RecordingConn).set_write_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_write_deadline(t)
}

export function (self_recv: &RecordingConn).try_lock() -> boolean {
    return self_recv.mutex.try_lock()
}

export function (self_recv: &RecordingConn).unlock() {
    self_recv.mutex.unlock()
}

export function (mutable r: &RecordingConn).read(mutable b: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    {
        (n, err) = r.conn.read(b)
        if n == 0 {
            return (n, err)
        }
    }
    b = b[..<n]
    r.mutex.lock()
    defer r.mutex.unlock()
    {
        let l = r.flows.length()
        if l == 0 or not r.reading {
            let buf = ([byte])::with_length(b.length())
            buf.copy_from(b)
            r.flows = r.flows.appending(buf)
        } else {
            r.flows[l - 1] = r.flows[l - 1].extend(b[..<n])
        }
    }
    r.reading = true
    return (n, err)
}

export function (mutable r: &RecordingConn).write(mutable b: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    {
        (n, err) = r.conn.write(b)
        if n == 0 {
            return (n, err)
        }
    }
    b = b[..<n]
    r.mutex.lock()
    defer r.mutex.unlock()
    {
        let l = r.flows.length()
        if l == 0 or r.reading {
            let buf = ([byte])::with_length(b.length())
            buf.copy_from(b)
            r.flows = r.flows.appending(buf)
        } else {
            r.flows[l - 1] = r.flows[l - 1].extend(b[..<n])
        }
    }
    r.reading = false
    return (n, err)
}

// RecordingConn.write_to writes Go source code to w that contains the recorded traffic.
export function (r: &RecordingConn).write_to(w: io::Writer) -> (int64, Error) {
    let mutable client_to_server = true
    let mutable written: int64 = 0
    for (i, flow) in r.flows {
        let mutable source = "client"
        let mutable dest = "server"
        if not client_to_server {
            (source, dest) = (dest, source)
        }
        let (mutable n, mutable err) = fmt::fprintf(w, ">>> Flow %d (%s to %s)\n", i + 1, source, dest)
        written += n as int64
        if err != nil {
            return (written, err)
        }
        let dumper = hex::dumper(w)
        (n, err) = dumper.write(flow)
        written += n as int64
        if err != nil {
            return (written, err)
        }
        err = dumper.close()
        if err != nil {
            return (written, err)
        }
        client_to_server = not client_to_server
    }
    return (written, nil)
}

function parse_test_data(r: io::Reader) -> ([[byte]], Error) {
    let mutable flows: [[byte]] = nil
    let mutable current_flow: [byte] = nil
    let mutable scanner = bufio::new_scanner(r)
    while scanner.scan() {
        let mutable line = scanner.text()
        if strings::has_prefix(line, ">>> ") {
            if current_flow.length() > 0 or flows.length() > 0 {
                flows = flows.appending(current_flow)
                current_flow = nil
            }
            continue
        }
        let (_, after, mutable ok) = strings::cut(line, " ")
        if not ok {
            return (nil, errors::new("invalid test data"))
        }
        line = after
        let mutable before: string = ""
        (before, _, ok) = strings::cut(line, "|")
        if not ok {
            return (nil, errors::new("invalid test data"))
        }
        line = before
        let hex_bytes = strings::fields(line)
        for hex_byte in hex_bytes {
            let (val, err) = strconv::parse_uint(hex_byte, 16, 8)
            if err != nil {
                return (nil, errors::new("invalid hex byte in test data: " + err.error()))
            }
            current_flow = current_flow.appending(val as byte)
        }
    }
    if current_flow.length() > 0 {
        flows = flows.appending(current_flow)
    }
    return (flows, nil)
}

// ReplayingConn is a net.Conn that replays flows recorded by recordingConn.
struct ReplayingConn {
    t: testing::TB,
    export mutex: sync::Mutex,
    flows: [[byte]],
    reading: boolean,
}

export function (self_recv: &ReplayingConn).lock() {
    self_recv.mutex.lock()
}

export function (self_recv: &ReplayingConn).try_lock() -> boolean {
    return self_recv.mutex.try_lock()
}

export function (self_recv: &ReplayingConn).unlock() {
    self_recv.mutex.unlock()
}

export function (mutable r: &ReplayingConn).read(b: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    r.mutex.lock()
    defer r.mutex.unlock()
    if not r.reading {
        r.t.errorf("expected write, got read")
        return (0, fmt::errorf("recording expected write, got read"))
    }
    n = b.copy_from(r.flows[0])
    r.flows[0] = r.flows[0][n..]
    if r.flows[0].length() == 0 {
        r.flows = r.flows[1..]
        if r.flows.length() == 0 {
            return (n, io::eof)
        } else {
            r.reading = false
        }
    }
    return (n, nil)
}

export function (mutable r: &ReplayingConn).write(b: [byte]) -> (integer, Error) {
    r.mutex.lock()
    defer r.mutex.unlock()
    if r.reading {
        r.t.errorf("expected read, got write")
        return (0, fmt::errorf("recording expected read, got write"))
    }
    if not bytes::has_prefix(r.flows[0], b) {
        r.t.errorf("write mismatch: expected %x, got %x", r.flows[0], b)
        return (0, fmt::errorf("write mismatch"))
    }
    r.flows[0] = r.flows[0][b.length()..]
    if r.flows[0].length() == 0 {
        r.flows = r.flows[1..]
        r.reading = true
    }
    return (b.length(), nil)
}

export function (mutable r: &ReplayingConn).close() -> Error {
    r.mutex.lock()
    defer r.mutex.unlock()
    if r.flows.length() > 0 {
        r.t.errorf("closed with unfinished flows")
        return fmt::errorf("unexpected close")
    }
    return nil
}

export function (r: &ReplayingConn).local_addr() -> net::Addr {
    return nil
}

export function (r: &ReplayingConn).remote_addr() -> net::Addr {
    return nil
}

export function (r: &ReplayingConn).set_deadline(t: time::Time) -> Error {
    return nil
}

export function (r: &ReplayingConn).set_read_deadline(t: time::Time) -> Error {
    return nil
}

export function (r: &ReplayingConn).set_write_deadline(t: time::Time) -> Error {
    return nil
}

// temp_file creates a temp file containing contents and returns its path.
function temp_file(contents: string) -> string {
    let (mutable file, err) = os::create_temp("", "go-tls-test")
    if err != nil {
        panic("failed to create temp file: " + err.error())
    }
    let path = file.name()
    file.write_string(contents)
    file.close()
    return path
}

// local_listener is set up by TestMain and used by localPipe to create Conn
// pairs like net.Pipe, but connected by an actual buffered TCP connection.
let mutable local_listener = struct { mu: sync::Mutex, addr: net::Addr, ch: Channel<net::Conn> } {}

const LOCAL_FLAKES = 0

function local_server(l: net::Listener) {
    {
        let mutable n = 0
        loop {
            let (c, err) = l.accept()
            if err != nil {
                return
            }
            if LOCAL_FLAKES == 1 and n % 2 == 0 {
                c.close()
                n += 1
                continue
            }
            local_listener.ch.send(c)
            n += 1
        }
    }
}

let mutable is_conn_refused = function(err: Error) -> boolean {
    return false
}

function local_pipe(t: testing::TB) -> (net::Conn, net::Conn) {
    local_listener.mu.lock()
    defer local_listener.mu.unlock()
    let addr = local_listener.addr
    let mutable err: Error = nil
    label 'dialing:
    let mutable i = 0
    while i < 5 {
        let mutable too_slow = time::new_timer(1 * time::SECOND)
        defer too_slow.stop()
        let mutable c1: net::Conn = nil
        (c1, err) = net::dial(addr.network(), addr.string())
        if err != nil {
            if runtime::GOOS == "dragonfly" and (is_conn_refused(err) or os::is_timeout(err)) {
                too_slow.c.receive()
                i += 1
                continue
            }
            t.fatalf("localPipe: %v", err)
        }
        if LOCAL_FLAKES == 2 and i == 0 {
            c1.close()
            i += 1
            continue
        }
        loop {
            wait race {
                too_slow.c.receive() => {
                    t.logf("localPipe: timeout waiting for %v", c1.local_addr())
                    c1.close()
                    continue 'dialing
                }
                let c2 = local_listener.ch.receive() => {
                    if c2.remote_addr().string() == c1.local_addr().string() {
                        t.cleanup(function() {
                            c1.close()
                        })
                        t.cleanup(function() {
                            c2.close()
                        })
                        return (c1, c2)
                    }
                    t.logf("localPipe: unexpected connection: %v != %v", c2.remote_addr(), c1.local_addr())
                    c2.close()
                }
            }
        }
        i += 1
    }
    t.fatalf("localPipe: failed to connect: %v", err)
    panic("unreachable")
}

export function test_main(m: &testing::M) {
    flag::usage = function() {
        fmt::fprintf(flag::command_line.output(), "Usage of %s:\n", os::args)
        flag::print_defaults()
        if *bogo_mode {
            os::exit(89)
        }
    }
    flag::parse()
    if *bogo_mode {
        bogo_shim()
        os::exit(0)
    }
    os::exit(run_main(m))
}

function run_main(mutable m: &testing::M) -> integer {
    has_aesgcm_hardware_support = false
    let (mutable l, mutable err) = net::listen("tcp", "127.0.0.1:0")
    if err != nil {
        (l, err) = net::listen("tcp6", "[::1]:0")
    }
    if err != nil {
        fmt::fprintf(os::stderr, "Failed to open local listener: %v", err)
        os::exit(1)
    }
    local_listener.ch = Channel<net::Conn>::new()
    local_listener.addr = l.addr()
    defer l.close()
    concurrently { local_server(l) }
    {
        let err = check_open_ssl_version()
        if err != nil {
            fmt::fprintf(os::stderr, "Error: %v", err)
            os::exit(1)
        }
    }
    let root_ca_path = temp_file(TEST_ROOT_CERT_PEM)
    defer os::remove(root_ca_path)
    default_client_command = [
        "openssl", "s_client", "-no_ticket", "-verify", "1", "-verify_return_error", "-CAfile",
        root_ca_path, "-servername", "test.golang.example", "-attime",
        fmt::sprint(test_time().unix())
    ]
    let client_root_ca_path = temp_file(TEST_CLIENT_ROOT_CERT_PEM)
    defer os::remove(client_root_ca_path)
    server_command = [
        "openssl", "s_server", "-no_ticket", "-num_tickets", "0", "-naccept", "1",
        "-verify_return_error", "-verifyCAfile", client_root_ca_path, "-attime",
        fmt::sprint(test_time().unix())
    ]
    if *key_file != "" {
        let (mutable f, err) = os::open_file(*key_file, os::O_APPEND | os::O_CREATE | os::O_WRONLY, 0o644)
        if err != nil {
            panic("failed to open -keylog file: " + err.error())
        }
        test_config_client.key_log_writer = f
        test_config_server.key_log_writer = f
        test_config_fips140.key_log_writer = f
        defer f.close()
    }
    return m.run()
}

function test_handshake(mutable t: &testing::T, client_config: &Config, server_config: &Config) -> (ConnectionState, ConnectionState, Error) {
    let mutable server_state = ConnectionState {}
    let mutable client_state = ConnectionState {}
    let mutable err: Error = nil
    const SENTINEL = "SENTINEL\n"
    let (c, s) = local_pipe(t)
    let err_chan = Channel<Error>::new(1)
    concurrently { function() {
        let mutable cli = client(c, client_config)
        let mutable err = cli.handshake()
        if err != nil {
            err_chan.send(fmt::errorf("client: %v", err))
            c.close()
            return
        }
        client_state = cli.connection_state()
        let mutable buf: [byte] = nil
        (buf, err) = io::read_all(cli)
        if err != nil {
            if server_config.client_auth != NO_CLIENT_CERT and client_state.version == VERSION_TLS13 {
                err_chan.send(fmt::errorf("client (from Read): %v", err))
                c.close()
                return
            } else {
                t.common.errorf("failed to call cli.Read: %v", err)
            }
        }
        defer function() {
            err_chan.send(nil)
        }()
        {
            let got = buf as string
            if got != SENTINEL {
                t.common.errorf("read %q from TLS connection, but expected %q", got, SENTINEL)
            }
        }
        cli.close()
    }() }
    let mutable server = server(s, server_config)
    err = server.handshake()
    if err == nil {
        server_state = server.connection_state()
        {
            let (_, err) = io::write_string(server, SENTINEL)
            if err != nil {
                t.common.errorf("failed to call server.Write: %v", err)
            }
        }
        {
            let err = server.close()
            if err != nil {
                t.common.errorf("failed to call server.Close: %v", err)
            }
        }
    } else {
        err = fmt::errorf("server: %v", err)
        s.close()
    }
    err = errors::join(err, err_chan.receive())
    return (server_state, client_state, err)
}

function from_hex(s: string) -> [byte] {
    let (b, _) = hex::decode_string(s)
    return b
}

export function test_server_hello_trailing_message(mutable t: &testing::T) {
    let (c, s) = local_pipe(t)
    concurrently { function() {
        let ctx = context::background()
        let mutable srv = server(s, test_config_server.clone())
        let (client_hello, _, mutable err) = srv.read_client_hello(ctx)
        if err != nil {
            test_fatal(t, err)
        }
        let mutable hs = ServerHandshakeStateTLS13 { c: srv, ctx: ctx, client_hello: client_hello }
        {
            let err = hs.process_client_hello()
            if err != nil {
                test_fatal(t, err)
            }
        }
        {
            let err = transcript_msg(hs.client_hello, hs.transcript)
            if err != nil {
                test_fatal(t, err)
            }
        }
        let mutable record: [byte] = nil
        (record, err) = concat_handshake_messages(hs.hello, &EncryptedExtensionsMsg { alpn_protocol: "h2" })
        if err != nil {
            test_fatal(t, err)
        }
        {
            let (_, err) = s.write(record)
            if err != nil {
                test_fatal(t, err)
            }
        }
        srv.close()
    }() }
    let mutable cli = client(c, test_config_client.clone())
    let expected_err = "tls: handshake buffer not empty before setting read traffic secret"
    {
        let err = cli.handshake()
        if err == nil {
            t.common.fatal("expected error from incomplete handshake, got nil")
        } else if err.error() != expected_err {
            t.common.fatalf("expected error %q, got %q", expected_err, err.error())
        }
    }
}

export function test_client_hello_trailing_message(mutable t: &testing::T) {
    let (c, s) = local_pipe(t)
    concurrently { function() {
        let mutable cli = client(c, test_config_client.clone())
        let (hello, _, _, mutable err) = cli.make_client_hello()
        if err != nil {
            test_fatal(t, err)
        }
        let mutable record: [byte] = nil
        (record, err) = concat_handshake_messages(hello, &CertificateMsgTLS13 {})
        if err != nil {
            test_fatal(t, err)
        }
        {
            let (_, err) = c.write(record)
            if err != nil {
                test_fatal(t, err)
            }
        }
        cli.close()
    }() }
    let mutable srv = server(s, test_config_server.clone())
    let expected_err = "tls: handshake buffer not empty before setting read traffic secret"
    {
        let err = srv.handshake()
        if err == nil {
            t.common.fatal("expected error from incomplete handshake, got nil")
        } else if err.error() != expected_err {
            t.common.fatalf("expected error %q, got %q", expected_err, err.error())
        }
    }
}

export function test_double_client_hello_hrr(mutable t: &testing::T) {
    let (c, s) = local_pipe(t)
    concurrently { function() {
        let mutable cli = client(c, test_config_client.clone())
        let (mutable hello, _, _, mutable err) = cli.make_client_hello()
        if err != nil {
            test_fatal(t, err)
        }
        hello.key_shares = nil
        let mutable record: [byte] = nil
        (record, err) = concat_handshake_messages(hello, hello)
        if err != nil {
            test_fatal(t, err)
        }
        {
            let (_, err) = c.write(record)
            if err != nil {
                test_fatal(t, err)
            }
        }
        cli.close()
    }() }
    let mutable srv = server(s, test_config_server.clone())
    let expected_err = "tls: handshake buffer not empty before HelloRetryRequest"
    {
        let err = srv.handshake()
        if err == nil {
            t.common.fatal("expected error from incomplete handshake, got nil")
        } else if err.error() != expected_err {
            t.common.fatalf("expected error %q, got %q", expected_err, err.error())
        }
    }
}

// concat_handshake_messages marshals and concatenates the given handshake
// messages into a single record.
function concat_handshake_messages(msgs: [HandshakeMessage]...) -> ([byte], Error) {
    let mutable marshalled: [byte] = nil
    for msg in msgs {
        let (data, err) = msg.marshal()
        if err != nil {
            return (nil, err)
        }
        marshalled = marshalled.extend(data)
    }
    let m = marshalled.length()
    let mutable out_buf = ([byte])::with_length(RECORD_HEADER_LEN)
    out_buf[0] = RECORD_TYPE_HANDSHAKE as byte
    let vers = VERSION_TLS12
    out_buf[1] = (vers >> 8) as byte
    out_buf[2] = vers as byte
    out_buf[3] = (m >> 8) as byte
    out_buf[4] = m as byte
    out_buf = out_buf.extend(marshalled)
    return (out_buf, nil)
}

export function test_multiple_key_update(mutable t: &testing::T) {
    for request_update in [true, false] {
        t.run(fmt::sprintf("requestUpdate=%t", request_update), function(mutable t: &testing::T) {
            let (c, s) = local_pipe(t)
            let mutable client_config = test_config_client.clone()
            client_config.min_version = VERSION_TLS13
            client_config.max_version = VERSION_TLS13
            let mutable server_config = test_config_server.clone()
            server_config.min_version = VERSION_TLS13
            server_config.max_version = VERSION_TLS13
            let mutable client = client(c, client_config)
            let mutable server = server(s, server_config)
            let client_handshake_done = Channel<struct {}>::new()
            concurrently { function() {
                {
                    let err = client.handshake()
                    if err != nil {
                    }
                }
                client_handshake_done.close()
                io::copy(io::discard, server)
            }() }
            {
                let err = server.handshake()
                if err != nil {
                    t.common.fatalf("server handshake failed: %v\n", err)
                }
            }
            client_handshake_done.receive()
            c.set_read_deadline(time::now().add(1 * time::SECOND))
            s.set_read_deadline(time::now().add(1 * time::SECOND))
            let (ku_msg, mutable err) = (&KeyUpdateMsg { update_requested: request_update }).marshal()
            if err != nil {
                t.common.fatalf("failed to marshal key update message: %v", err)
            }
            client.out.mutex.lock()
            {
                let (_, err) = client.write_record_locked(RECORD_TYPE_HANDSHAKE, ku_msg.extend(ku_msg))
                if err != nil {
                    t.common.fatalf("failed to write key update messages: %v", err)
                }
            }
            client.out.mutex.unlock()
            (_, err) = io::copy(io::discard, client)
            if err == nil {
                t.common.fatal("expected multiple key update messages to cause an error, got nil")
            } else if not strings::has_suffix(err.error(), "tls: unexpected message") {
                t.common.fatalf("unexpected error: %v", err)
            }
        })
    }
}
