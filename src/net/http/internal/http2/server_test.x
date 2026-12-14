// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/internal/http2/server_test.go
module http2_test

import bytes
import compress.gzip
import compress.zlib
import context
import crypto.tls
import crypto.x509
import errors
import flag
import fmt
import io
import log
import math
import net
import net.http
import net.http.httptest
import os
import reflect
import runtime
import slices
import strconv
import strings
import sync
import testing
import testing.synctest
import time
import unsafe as _
import net.http.internal.http2
import net.http.internal.http2 as .
import net.http.internal.testcert
import "golang.org/x/net/http2/hpack"

//go:linkname stderr_verbose net/http/internal/http2.stderrVerbose
let stderr_verbose = flag::bool_val("stderr_verbose", false, "Mirror verbosity to stderr, unbuffered")

function stderrv() -> io::Writer {
    if *stderr_verbose {
        return os::stderr
    }
    return io::discard
}

struct SafeBuffer {
    b: bytes::Buffer,
    m: sync::Mutex,
}

export function (mutable sb: &SafeBuffer).write(d: [byte]) -> (integer, Error) {
    sb.m.lock()
    defer sb.m.unlock()
    return sb.b.write(d)
}

export function (mutable sb: &SafeBuffer).bytes() -> [byte] {
    sb.m.lock()
    defer sb.m.unlock()
    return sb.b.bytes()
}

export function (mutable sb: &SafeBuffer).len() -> integer {
    sb.m.lock()
    defer sb.m.unlock()
    return sb.b.len()
}

struct ServerTester {
    cc: net::Conn,
    t: &testing::T,
    h1server: &http::Server,
    h2server: &Server,
    server_log_buf: SafeBuffer,
    log_filter: [string],
    sc_mu: sync::Mutex,
    sc: &ServerConn,
    wrote_preface: boolean,
    test_conn_framer: TestConnFramer,
    calls_mu: sync::Mutex,
    calls: [&ServerHandlerCall],
    frame_read_log_mu: sync::Mutex,
    frame_read_log_buf: bytes::Buffer,
    frame_write_log_mu: sync::Mutex,
    frame_write_log_buf: bytes::Buffer,
    header_buf: bytes::Buffer,
    hpack_enc: &hpack::Encoder,
}

function (self_recv: &ServerTester).decode_header(header_block: [byte]) -> [[string; 2]] {
    return self_recv.test_conn_framer.decode_header(header_block)
}

function (self_recv: &ServerTester).read_frame() -> http2::Frame {
    return self_recv.test_conn_framer.read_frame()
}

function (self_recv: &ServerTester).want_closed() {
    self_recv.test_conn_framer.want_closed()
}

function (self_recv: &ServerTester).want_data(want: WantData) {
    self_recv.test_conn_framer.want_data(want)
}

function (self_recv: &ServerTester).want_frame_type(want: http2::FrameType) {
    self_recv.test_conn_framer.want_frame_type(want)
}

function (self_recv: &ServerTester).want_go_away(max_stream_id: uint32, code: http2::ErrCode) {
    self_recv.test_conn_framer.want_go_away(max_stream_id, code)
}

function (self_recv: &ServerTester).want_headers(want: WantHeader) {
    self_recv.test_conn_framer.want_headers(want)
}

function (self_recv: &ServerTester).want_idle() {
    self_recv.test_conn_framer.want_idle()
}

function (self_recv: &ServerTester).want_rst_stream(stream_id: uint32, code: http2::ErrCode) {
    self_recv.test_conn_framer.want_rst_stream(stream_id, code)
}

function (self_recv: &ServerTester).want_settings(want: {http2::SettingID: uint32}) {
    self_recv.test_conn_framer.want_settings(want)
}

function (self_recv: &ServerTester).want_settings_ack() {
    self_recv.test_conn_framer.want_settings_ack()
}

function (self_recv: &ServerTester).want_unordered_frames(want: any...) {
    self_recv.test_conn_framer.want_unordered_frames(want...)
}

function (self_recv: &ServerTester).want_window_update(stream_id: uint32, incr: uint32) {
    self_recv.test_conn_framer.want_window_update(stream_id, incr)
}

function (self_recv: &ServerTester).write_continuation(stream_id: uint32, end_headers: boolean, header_block_fragment: [byte]) {
    self_recv.test_conn_framer.write_continuation(stream_id, end_headers, header_block_fragment)
}

function (self_recv: &ServerTester).write_data(stream_id: uint32, end_stream: boolean, data: [byte]) {
    self_recv.test_conn_framer.write_data(stream_id, end_stream, data)
}

function (self_recv: &ServerTester).write_data_padded(stream_id: uint32, end_stream: boolean, data: [byte], pad: [byte]) {
    self_recv.test_conn_framer.write_data_padded(stream_id, end_stream, data, pad)
}

function (self_recv: &ServerTester).write_go_away(max_stream_id: uint32, code: http2::ErrCode, debug_data: [byte]) {
    self_recv.test_conn_framer.write_go_away(max_stream_id, code, debug_data)
}

function (self_recv: &ServerTester).write_headers(p: http2::HeadersFrameParam) {
    self_recv.test_conn_framer.write_headers(p)
}

function (self_recv: &ServerTester).write_headers_mode(mode: HeaderType, p: http2::HeadersFrameParam) {
    self_recv.test_conn_framer.write_headers_mode(mode, p)
}

function (self_recv: &ServerTester).write_ping(ack: boolean, data: [byte; 8]) {
    self_recv.test_conn_framer.write_ping(ack, data)
}

function (self_recv: &ServerTester).write_priority(id: uint32, p: http2::PriorityParam) {
    self_recv.test_conn_framer.write_priority(id, p)
}

function (self_recv: &ServerTester).write_priority_update(id: uint32, p: string) {
    self_recv.test_conn_framer.write_priority_update(id, p)
}

function (self_recv: &ServerTester).write_rst_stream(stream_id: uint32, code: http2::ErrCode) {
    self_recv.test_conn_framer.write_rst_stream(stream_id, code)
}

function (self_recv: &ServerTester).write_settings(settings: http2::Setting...) {
    self_recv.test_conn_framer.write_settings(settings...)
}

function (self_recv: &ServerTester).write_settings_ack() {
    self_recv.test_conn_framer.write_settings_ack()
}

function (self_recv: &ServerTester).write_window_update(stream_id: uint32, incr: uint32) {
    self_recv.test_conn_framer.write_window_update(stream_id, incr)
}

struct Twriter {
    t: testing::TB,
    st: &ServerTester,
}

export function (w: Twriter).write(p: [byte]) -> (integer, Error) {
    if w.st != nil {
        let ps = p as string
        for phrase in w.st.log_filter {
            if strings::contains(ps, phrase) {
                return (p.length(), nil)
            }
        }
    }
    w.t.logf("%s", p)
    return (p.length(), nil)
}

//go:linkname new_test_server net/http/internal/http2.newTestServer
function new_test_server(t: testing::TB, mutable handler: http::HandlerFunc, opts: [any]...) -> &httptest::Server {
    t.helper()
    if handler == nil {
        handler = function(w: http::ResponseWriter, req: &http::Request) {
        }
    }
    let mutable ts = httptest::new_unstarted_server(handler)
    ts.enable_http2 = true
    ts.config.error_log = log::new(Twriter { t: t }, "", log::LSTD_FLAGS)
    ts.config.protocols = protocols("h2")
    for opt in opts {
        {
            let v = opt
            when v is {
                (&httptest::Server) -> unit as v => {
                    v(ts)
                }
                (&http::Server) -> unit as v => {
                    v(ts.config)
                }
                (&http::HTTP2Config) -> unit as v => {
                    if ts.config.http2 == nil {
                        ts.config.http2 = &http::HTTP2Config {}
                    }
                    v(ts.config.http2)
                }
                _ => {
                    t.fatalf("unknown newTestServer option type %T", v)
                }
            }
        }
    }
    if ts.config.protocols.http2() {
        ts.tls = test_server_tls_config
        if ts.config.tls_config != nil {
            ts.tls = ts.config.tls_config
        }
        ts.start_tls()
    } else if ts.config.protocols.unencrypted_http2() {
        ts.enable_http2 = false
        ts.start()
    } else {
        t.fatalf("Protocols contains neither HTTP2 nor UnencryptedHTTP2")
    }
    t.cleanup(function() {
        ts.close_client_connections()
        ts.close()
    })
    return ts
}

type ServerTesterOpt = string

//go:linkname opt_framer_reuse_frames net/http/internal/http2.optFramerReuseFrames
let opt_framer_reuse_frames = "frame_reuse_frames" as ServerTesterOpt

//go:linkname opt_quiet net/http/internal/http2.optQuiet
let opt_quiet = function(mutable server: &http::Server) {
    server.error_log = log::new(io::discard, "", 0)
}

//go:linkname new_server_tester net/http/internal/http2.newServerTester
function new_server_tester(mutable t: &testing::T, mutable handler: http::HandlerFunc, opts: [any]...) -> &ServerTester {
    t.helper()
    let mutable h1server = &http::Server {}
    let mutable tls_state: &tls::ConnectionState = nil
    for opt in opts {
        {
            let v = opt
            when v is {
                (&http::Server) -> unit as v => {
                    v(h1server)
                }
                (&http::HTTP2Config) -> unit as v => {
                    if h1server.http2 == nil {
                        h1server.http2 = &http::HTTP2Config {}
                    }
                    v(h1server.http2)
                }
                (&tls::ConnectionState) -> unit as v => {
                    if tls_state == nil {
                        tls_state = &tls::ConnectionState { version: tls::VERSION_TLS13, server_name: "go.dev", cipher_suite: tls::TLS_AES_128_GCM_SHA256 }
                    }
                    v(tls_state)
                }
                _ => {
                    t.fatalf("unknown newServerTester option type %T", v)
                }
            }
        }
    }
    let mutable tls_config = h1server.tls_config
    if tls_config == nil {
        let (cert, err) = tls::x509_key_pair(testcert::localhost_cert, testcert::localhost_key)
        if err != nil {
            t.fatal(err)
        }
        tls_config = &tls::Config { certificates: [cert], insecure_skip_verify: true, next_protos: ["h2"] }
        h1server.tls_config = tls_config
    }
    let mutable cli: net::Conn = nil
    let mutable srv: net::Conn = nil
    let (mutable cli_pipe, srv_pipe) = synctest_net_pipe()
    if h1server.protocols != nil and h1server.protocols.unencrypted_http2() {
        (cli, srv) = (cli_pipe, srv_pipe)
    } else {
        cli = tls::client(cli_pipe, &tls::Config { insecure_skip_verify: true, next_protos: ["h2"] })
        srv = tls::server(srv_pipe, tls_config)
    }
    let mutable st = &ServerTester { t: t, cc: cli, h1server: h1server }
    st.hpack_enc = hpack::new_encoder(&st.header_buf)
    if h1server.error_log == nil {
        h1server.error_log = log::new(io::multi_writer(stderrv(), Twriter { t: t, st: st }, &st.server_log_buf), "", log::LSTD_FLAGS)
    }
    if handler == nil {
        handler = ServerTesterHandler { st: st }.serve_http
    }
    h1server.handler = handler
    t.cleanup(function() {
        st.close()
        time::sleep(go_away_timeout)
    })
    let connc = Channel<&ServerConn>::new()
    h1server.conn_context = function(mutable ctx: context::Context, conn: net::Conn) -> context::Context {
        ctx = context::with_value(ctx, new_conn_context_key, function(sc: &ServerConn) {
            connc.send(sc)
        })
        if tls_state != nil {
            ctx = context::with_value(ctx, connection_state_context_key, function() -> tls::ConnectionState {
                return *tls_state
            })
        }
        return ctx
    }
    concurrently { function() {
        let li = new_one_conn_listener(srv)
        t.cleanup(function() {
            li.close()
        })
        h1server.serve(li)
    }() }
    {
        let (mutable cli_tls, ok) = try_as<&tls::Conn>(cli)
        if ok {
            {
                let err = cli_tls.handshake()
                if err != nil {
                    t.fatalf("client TLS handshake: %v", err)
                }
            }
            cli_tls.set_read_deadline(time::now())
        } else {
            st.write_preface()
            st.wrote_preface = true
            cli_pipe.set_read_deadline(time::now())
        }
    }
    st.sc = connc.receive()
    st.test_conn_framer.fr = new_framer(st.cc, st.cc)
    st.test_conn_framer = TestConnFramer { t: t, fr: new_framer(cli, cli), dec: hpack::new_decoder(initial_header_table_size, nil) }
    synctest::wait()
    return st
}

struct NetConnWithConnectionState {
    export conn: net::Conn,
    state: tls::ConnectionState,
}

export function (self_recv: NetConnWithConnectionState).close() -> Error {
    return self_recv.conn.close()
}

export function (self_recv: NetConnWithConnectionState).local_addr() -> net::Addr {
    return self_recv.conn.local_addr()
}

export function (self_recv: NetConnWithConnectionState).read(b: [byte]) -> (integer, Error) {
    return self_recv.conn.read(b)
}

export function (self_recv: NetConnWithConnectionState).remote_addr() -> net::Addr {
    return self_recv.conn.remote_addr()
}

export function (self_recv: NetConnWithConnectionState).set_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_deadline(t)
}

export function (self_recv: NetConnWithConnectionState).set_read_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_read_deadline(t)
}

export function (self_recv: NetConnWithConnectionState).set_write_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_write_deadline(t)
}

export function (self_recv: NetConnWithConnectionState).write(b: [byte]) -> (integer, Error) {
    return self_recv.conn.write(b)
}

export function (c: &NetConnWithConnectionState).connection_state() -> tls::ConnectionState {
    return c.state
}

export function (c: &NetConnWithConnectionState).handshake_context() -> tls::ConnectionState {
    return c.state
}

struct ServerTesterHandler {
    st: &ServerTester,
}

export function (mutable h: ServerTesterHandler).serve_http(w: http::ResponseWriter, req: &http::Request) {
    let call = &ServerHandlerCall { w: w, req: req, ch: Channel<() -> unit>::new() }
    h.st.t.cleanup(call.exit)
    h.st.calls_mu.lock()
    h.st.calls = h.st.calls.appending(call)
    h.st.calls_mu.unlock()
    for f in call.ch {
        f()
    }
}

// ServerHandlerCall is a call to the server handler's ServeHTTP method.
struct ServerHandlerCall {
    w: http::ResponseWriter,
    req: &http::Request,
    close_once: sync::Once,
    ch: Channel<() -> unit>,
}

// ServerHandlerCall.do executes f in the handler's task.
function (call: &ServerHandlerCall).do(f: (http::ResponseWriter, &http::Request) -> unit) {
    let donec = Channel<struct {}>::new()
    call.ch.send(function() {
        defer donec.close()
        f(call.w, call.req)
    })
    donec.receive()
}

// ServerHandlerCall.exit causes the handler to return.
function (mutable call: &ServerHandlerCall).exit() {
    call.close_once.do(function() {
        call.ch.close()
    })
}

// ServerTester.sync waits for all tasks to idle.
function (st: &ServerTester).sync() {
    synctest::wait()
}

// ServerTester.advance advances synthetic time by a duration.
function (st: &ServerTester).advance(d: time::Duration) {
    time::sleep(d)
    synctest::wait()
}

function (st: &ServerTester).authority() -> string {
    return "dummy.tld"
}

function (mutable st: &ServerTester).add_log_filter(phrase: string) {
    st.log_filter = st.log_filter.appending(phrase)
}

function (mutable st: &ServerTester).next_handler_call() -> &ServerHandlerCall {
    st.t.helper()
    synctest::wait()
    st.calls_mu.lock()
    defer st.calls_mu.unlock()
    if st.calls.length() == 0 {
        st.t.fatal("expected server handler call, got none")
    }
    let call = st.calls[0]
    st.calls = st.calls[1..]
    return call
}

function (st: &ServerTester).stream_exists(id: uint32) -> boolean {
    return st.sc.test_stream_exists(id)
}

function (st: &ServerTester).stream_state(id: uint32) -> StreamState {
    return st.sc.test_stream_state(id)
}

export function (mutable st: &ServerTester).close() {
    if st.t.failed() {
        st.frame_read_log_mu.lock()
        if st.frame_read_log_buf.len() > 0 {
            st.t.logf("Framer read log:\n%s", st.frame_read_log_buf.string())
        }
        st.frame_read_log_mu.unlock()
        st.frame_write_log_mu.lock()
        if st.frame_write_log_buf.len() > 0 {
            st.t.logf("Framer write log:\n%s", st.frame_write_log_buf.string())
        }
        st.frame_write_log_mu.unlock()
        if st.cc != nil {
            st.cc.close()
        }
    }
    if st.cc != nil {
        st.cc.close()
    }
    log::set_output(os::stderr)
}

// ServerTester.greet initiates the client's HTTP/2 connection into a state where
// frames may be sent.
function (mutable st: &ServerTester).greet() {
    st.t.helper()
    st.greet_and_check_settings(function(_: Setting) -> Error {
        return nil
    })
}

function (mutable st: &ServerTester).greet_and_check_settings(check_setting: (Setting) -> Error) {
    st.t.helper()
    st.write_preface()
    st.test_conn_framer.write_settings()
    st.sync()
    read_frame<&SettingsFrame>(st.t, st).foreach_setting(check_setting)
    st.test_conn_framer.write_settings_ack()
    let mutable got_settings_ack: boolean = false
    let mutable got_window_update: boolean = false
    for _ in 0..<2 {
        let f = st.test_conn_framer.read_frame()
        if f == nil {
            st.t.fatal("wanted a settings ACK and window update, got none")
        }
        {
            let f = f
            when f is {
                &SettingsFrame as f => {
                    if not f.frame_header.header().flags.has(FLAG_SETTINGS_ACK) {
                        st.t.fatal("Settings Frame didn't have ACK set")
                    }
                    got_settings_ack = true
                }
                &WindowUpdateFrame as f => {
                    if f.frame_header.stream_id != 0 {
                        st.t.fatalf("WindowUpdate StreamID = %d; want 0", f.frame_header.stream_id)
                    }
                    got_window_update = true
                }
                _ => {
                    st.t.fatalf("Wanting a settings ACK or window update, received a %T", f)
                }
            }
        }
    }
    if not got_settings_ack {
        st.t.fatalf("Didn't get a settings ACK")
    }
    if not got_window_update {
        st.t.fatalf("Didn't get a window update")
    }
}

function (mutable st: &ServerTester).write_preface() {
    if st.wrote_preface {
        return
    }
    let (n, err) = st.cc.write(CLIENT_PREFACE as [byte])
    if err != nil {
        st.t.fatalf("Error writing client preface: %v", err)
    }
    if n != CLIENT_PREFACE.length() {
        st.t.fatalf("Writing client preface, wrote %d bytes; want %d", n, CLIENT_PREFACE.length())
    }
}

function (mutable st: &ServerTester).encode_header_field(k: string, v: string) {
    let err = st.hpack_enc.write_field(hpack::HeaderField { name: k, value: v })
    if err != nil {
        st.t.fatalf("HPACK encoding error for %q/%q: %v", k, v, err)
    }
}

// ServerTester.encode_header_raw is the magic-free version of encodeHeader.
// It takes 0 or more (k, v) pairs and encodes them.
function (mutable st: &ServerTester).encode_header_raw(mutable headers: [string]...) -> [byte] {
    if headers.length() % 2 == 1 {
        panic("odd number of kv args")
    }
    st.header_buf.reset()
    while headers.length() > 0 {
        let k = headers[0]
        let v = headers[1]
        st.encode_header_field(k, v)
        headers = headers[2..]
    }
    return st.header_buf.bytes()
}

// ServerTester.encode_header encodes headers and returns their HPACK bytes. headers
// must contain an even number of key/value pairs. There may be
// multiple pairs for keys (e.g. "cookie").  The :method, :path, and
// :scheme headers default to GET, / and https. The :authority header
// defaults to st.ts.Listener.Addr().
function (mutable st: &ServerTester).encode_header(mutable headers: [string]...) -> [byte] {
    if headers.length() % 2 == 1 {
        panic("odd number of kv args")
    }
    st.header_buf.reset()
    let default_authority = st.authority()
    if headers.length() == 0 {
        st.encode_header_field(":method", "GET")
        st.encode_header_field(":scheme", "https")
        st.encode_header_field(":authority", default_authority)
        st.encode_header_field(":path", "/")
        return st.header_buf.bytes()
    }
    if headers.length() == 2 and headers[0] == ":method" {
        st.encode_header_field(":method", headers[1])
        st.encode_header_field(":scheme", "https")
        st.encode_header_field(":authority", default_authority)
        st.encode_header_field(":path", "/")
        return st.header_buf.bytes()
    }
    let mutable pseudo_count = ({string: integer})::new()
    let mutable keys = [":method", ":scheme", ":authority", ":path"]
    let mutable vals = { ":method": ["GET"], ":scheme": ["https"], ":authority": [default_authority], ":path": ["/"] }
    while headers.length() > 0 {
        let k = headers[0]
        let v = headers[1]
        headers = headers[2..]
        {
            let (_, ok) = vals[k]
            if not ok {
                keys = keys.appending(k)
            }
        }
        if strings::has_prefix(k, ":") {
            pseudo_count[k] += 1
            if pseudo_count[k] == 1 {
                vals[k] = [v]
            } else {
                vals[k] = vals[k].appending(v)
            }
        } else {
            vals[k] = vals[k].appending(v)
        }
    }
    for k in keys {
        for v in vals[k] {
            st.encode_header_field(k, v)
        }
    }
    return st.header_buf.bytes()
}

// ServerTester.bodyless_req1 writes a HEADERS frames with StreamID 1 and EndStream and EndHeaders set.
function (mutable st: &ServerTester).bodyless_req1(headers: [string]...) {
    st.test_conn_framer.write_headers(HeadersFrameParam { stream_id: 1, block_fragment: st.encode_header(headers...), end_stream: true, end_headers: true })
}

function (mutable st: &ServerTester).want_conn_flow_control_consumed(consumed: int32) {
    {
        let got = st.sc.test_flow_control_consumed()
        let want = consumed
        if got != want {
            st.t.errorf("connection flow control consumed: %v, want %v", got, want)
        }
    }
}

//go:linkname test_server net/http/internal/http2.TestServer
export function test_server(t: &testing::T) {
    synctest::test(t, test_server_inner)
}

//go:linkname test_server_inner net/http/internal/http2.testServer
function test_server_inner(t: &testing::T) {
    let got_req = Channel<boolean>::new(1)
    let mutable st = new_server_tester(t, function(w: http::ResponseWriter, r: &http::Request) {
        w.header().set("Foo", "Bar")
        got_req.send(true)
    })
    defer st.close()
    st.greet()
    st.test_conn_framer.write_headers(HeadersFrameParam { stream_id: 1, block_fragment: st.encode_header(), end_stream: true, end_headers: true })
    got_req.receive()
}

//go:linkname test_server_request_tls net/http/internal/http2.TestServer_Request_TLS
export function test_server_request_tls(mutable t: &testing::T) {
    for unencrypted in [false, true] {
        for scheme in ["https", "http", ""] {
            let mutable name = scheme
            if scheme == "" {
                name = "CONNECT"
            }
            t.run(fmt::sprintf("unencrypted=%v/%s", unencrypted, name), function(t: &testing::T) {
                synctest::test(t, function(mutable t: &testing::T) {
                    let got_tls = Channel<&tls::ConnectionState>::new(1)
                    let mutable st = new_server_tester(t, function(w: http::ResponseWriter, r: &http::Request) {
                        got_tls.send(r.tls)
                    }, function(mutable s: &http::Server) {
                        s.protocols = &http::Protocols {}
                        s.protocols.set_http2(not unencrypted)
                        s.protocols.set_unencrypted_http2(unencrypted)
                    })
                    st.greet()
                    let mutable headers = [":method", "CONNECT", ":authority", "example.com:443"]
                    if scheme != "" {
                        headers = [":method", "GET", ":authority", "example.com", ":scheme", scheme, ":path", "/"]
                    }
                    st.test_conn_framer.write_headers(HeadersFrameParam {
                        stream_id: 1,
                        block_fragment: st.encode_header_raw(headers...),
                        end_stream: true,
                        end_headers: true,
                    })
                    let state = got_tls.receive()
                    if unencrypted {
                        if state != nil {
                            t.fatalf("Request.TLS = %v; want nil for an unencrypted connection", state)
                        }
                    } else {
                        if state == nil {
                            t.fatal("Request.TLS = nil; want TLS connection state")
                        }
                        if not state.handshake_complete or state.negotiated_protocol != "h2" {
                            t.errorf("Request.TLS = %+v; want completed HTTP/2 TLS handshake", state)
                        }
                    }
                })
            })
        }
    }
}

//go:linkname test_server_request_get net/http/internal/http2.TestServer_Request_Get
export function test_server_request_get(t: &testing::T) {
    synctest::test(t, test_server_request_get_inner)
}

//go:linkname test_server_request_get_inner net/http/internal/http2.testServer_Request_Get
function test_server_request_get_inner(mutable t: &testing::T) {
    test_server_request(t, function(mutable st: &ServerTester) {
        st.test_conn_framer.write_headers(HeadersFrameParam {
            stream_id: 1,
            block_fragment: st.encode_header("foo-bar", "some-value"),
            end_stream: true,
            end_headers: true,
        })
    }, function(r: &http::Request) {
        if r.method != "GET" {
            t.errorf("Method = %q; want GET", r.method)
        }
        if r.url.path != "/" {
            t.errorf("URL.Path = %q; want /", r.url.path)
        }
        if r.content_length != 0 {
            t.errorf("ContentLength = %v; want 0", r.content_length)
        }
        if r.close {
            t.error("Close = true; want false")
        }
        if not strings::contains(r.remote_addr, ":") {
            t.errorf("RemoteAddr = %q; want something with a colon", r.remote_addr)
        }
        if r.proto != "HTTP/2.0" or r.proto_major != 2 or r.proto_minor != 0 {
            t.errorf("Proto = %q Major=%v,Minor=%v; want HTTP/2.0", r.proto, r.proto_major, r.proto_minor)
        }
        let want_header = { "Foo-Bar": ["some-value"] }
        if not reflect::deep_equal(r.header, want_header) {
            t.errorf("Header = %#v; want %#v", r.header, want_header)
        }
        {
            let (n, err) = r.body.read(" " as [byte])
            if err != io::eof or n != 0 {
                t.errorf("Read = %d, %v; want 0, EOF", n, err)
            }
        }
    })
}

//go:linkname test_server_request_get_path_slashes net/http/internal/http2.TestServer_Request_Get_PathSlashes
export function test_server_request_get_path_slashes(t: &testing::T) {
    synctest::test(t, test_server_request_get_path_slashes_inner)
}

//go:linkname test_server_request_get_path_slashes_inner net/http/internal/http2.testServer_Request_Get_PathSlashes
function test_server_request_get_path_slashes_inner(mutable t: &testing::T) {
    test_server_request(t, function(mutable st: &ServerTester) {
        st.test_conn_framer.write_headers(HeadersFrameParam {
            stream_id: 1,
            block_fragment: st.encode_header(":path", "/%2f/"),
            end_stream: true,
            end_headers: true,
        })
    }, function(r: &http::Request) {
        if r.request_uri != "/%2f/" {
            t.errorf("RequestURI = %q; want /%%2f/", r.request_uri)
        }
        if r.url.path != "///" {
            t.errorf("URL.Path = %q; want ///", r.url.path)
        }
    })
}

//go:linkname test_server_request_post_no_content_length_end_stream net/http/internal/http2.TestServer_Request_Post_NoContentLength_EndStream
export function test_server_request_post_no_content_length_end_stream(t: &testing::T) {
    synctest::test(t, test_server_request_post_no_content_length_end_stream_inner)
}

//go:linkname test_server_request_post_no_content_length_end_stream_inner net/http/internal/http2.testServer_Request_Post_NoContentLength_EndStream
function test_server_request_post_no_content_length_end_stream_inner(mutable t: &testing::T) {
    test_server_request(t, function(mutable st: &ServerTester) {
        st.test_conn_framer.write_headers(HeadersFrameParam {
            stream_id: 1,
            block_fragment: st.encode_header(":method", "POST"),
            end_stream: true,
            end_headers: true,
        })
    }, function(r: &http::Request) {
        if r.method != "POST" {
            t.errorf("Method = %q; want POST", r.method)
        }
        if r.content_length != 0 {
            t.errorf("ContentLength = %v; want 0", r.content_length)
        }
        {
            let (n, err) = r.body.read(" " as [byte])
            if err != io::eof or n != 0 {
                t.errorf("Read = %d, %v; want 0, EOF", n, err)
            }
        }
    })
}

//go:linkname test_server_request_post_body_immediate_eof net/http/internal/http2.TestServer_Request_Post_Body_ImmediateEOF
export function test_server_request_post_body_immediate_eof(t: &testing::T) {
    synctest::test(t, test_server_request_post_body_immediate_eof_inner)
}

//go:linkname test_server_request_post_body_immediate_eof_inner net/http/internal/http2.testServer_Request_Post_Body_ImmediateEOF
function test_server_request_post_body_immediate_eof_inner(t: &testing::T) {
    test_body_contents(t, -1, "", function(mutable st: &ServerTester) {
        st.test_conn_framer.write_headers(HeadersFrameParam {
            stream_id: 1,
            block_fragment: st.encode_header(":method", "POST"),
            end_stream: false,
            end_headers: true,
        })
        st.test_conn_framer.write_data(1, true, nil)
    })
}

//go:linkname test_server_request_post_body_one_data net/http/internal/http2.TestServer_Request_Post_Body_OneData
export function test_server_request_post_body_one_data(t: &testing::T) {
    synctest::test(t, test_server_request_post_body_one_data_inner)
}

//go:linkname test_server_request_post_body_one_data_inner net/http/internal/http2.testServer_Request_Post_Body_OneData
function test_server_request_post_body_one_data_inner(t: &testing::T) {
    const CONTENT = "Some content"
    test_body_contents(t, -1, CONTENT, function(mutable st: &ServerTester) {
        st.test_conn_framer.write_headers(HeadersFrameParam {
            stream_id: 1,
            block_fragment: st.encode_header(":method", "POST"),
            end_stream: false,
            end_headers: true,
        })
        st.test_conn_framer.write_data(1, true, CONTENT as [byte])
    })
}

//go:linkname test_server_request_post_body_two_data net/http/internal/http2.TestServer_Request_Post_Body_TwoData
export function test_server_request_post_body_two_data(t: &testing::T) {
    synctest::test(t, test_server_request_post_body_two_data_inner)
}

//go:linkname test_server_request_post_body_two_data_inner net/http/internal/http2.testServer_Request_Post_Body_TwoData
function test_server_request_post_body_two_data_inner(t: &testing::T) {
    const CONTENT = "Some content"
    test_body_contents(t, -1, CONTENT, function(mutable st: &ServerTester) {
        st.test_conn_framer.write_headers(HeadersFrameParam {
            stream_id: 1,
            block_fragment: st.encode_header(":method", "POST"),
            end_stream: false,
            end_headers: true,
        })
        st.test_conn_framer.write_data(1, false, CONTENT[..<5] as [byte])
        st.test_conn_framer.write_data(1, true, CONTENT[5..] as [byte])
    })
}

//go:linkname test_server_request_post_body_content_length_correct net/http/internal/http2.TestServer_Request_Post_Body_ContentLength_Correct
export function test_server_request_post_body_content_length_correct(t: &testing::T) {
    synctest::test(t, test_server_request_post_body_content_length_correct_inner)
}

//go:linkname test_server_request_post_body_content_length_correct_inner net/http/internal/http2.testServer_Request_Post_Body_ContentLength_Correct
function test_server_request_post_body_content_length_correct_inner(t: &testing::T) {
    const CONTENT = "Some content"
    test_body_contents(t, CONTENT.length() as int64, CONTENT, function(mutable st: &ServerTester) {
        st.test_conn_framer.write_headers(HeadersFrameParam {
            stream_id: 1,
            block_fragment: st.encode_header(":method", "POST", "content-length", strconv::itoa(CONTENT.length())),
            end_stream: false,
            end_headers: true,
        })
        st.test_conn_framer.write_data(1, true, CONTENT as [byte])
    })
}

//go:linkname test_server_request_post_body_content_length_too_large net/http/internal/http2.TestServer_Request_Post_Body_ContentLength_TooLarge
export function test_server_request_post_body_content_length_too_large(t: &testing::T) {
    synctest::test(t, test_server_request_post_body_content_length_too_large_inner)
}

//go:linkname test_server_request_post_body_content_length_too_large_inner net/http/internal/http2.testServer_Request_Post_Body_ContentLength_TooLarge
function test_server_request_post_body_content_length_too_large_inner(t: &testing::T) {
    test_body_contents_fail(t, 3, "request declared a Content-Length of 3 but only wrote 2 bytes", function(mutable st: &ServerTester) {
        st.test_conn_framer.write_headers(HeadersFrameParam {
            stream_id: 1,
            block_fragment: st.encode_header(":method", "POST", "content-length", "3"),
            end_stream: false,
            end_headers: true,
        })
        st.test_conn_framer.write_data(1, true, "12" as [byte])
    })
}

//go:linkname test_server_request_post_body_content_length_end_stream net/http/internal/http2.TestServer_Request_Post_Body_ContentLength_EndStream
export function test_server_request_post_body_content_length_end_stream(t: &testing::T) {
    test_reject_request(t, function(mutable st: &ServerTester) {
        st.test_conn_framer.write_headers(HeadersFrameParam {
            stream_id: 1,
            block_fragment: st.encode_header(":method", "POST", "content-length", "3"),
            end_stream: true,
            end_headers: true,
        })
    })
}

//go:linkname test_server_request_post_body_content_length_too_small net/http/internal/http2.TestServer_Request_Post_Body_ContentLength_TooSmall
export function test_server_request_post_body_content_length_too_small(t: &testing::T) {
    synctest::test(t, test_server_request_post_body_content_length_too_small_inner)
}

//go:linkname test_server_request_post_body_content_length_too_small_inner net/http/internal/http2.testServer_Request_Post_Body_ContentLength_TooSmall
function test_server_request_post_body_content_length_too_small_inner(t: &testing::T) {
    test_body_contents_fail(t, 4, "sender tried to send more than declared Content-Length of 4 bytes", function(mutable st: &ServerTester) {
        st.test_conn_framer.write_headers(HeadersFrameParam {
            stream_id: 1,
            block_fragment: st.encode_header(":method", "POST", "content-length", "4"),
            end_stream: false,
            end_headers: true,
        })
        st.test_conn_framer.write_data(1, true, "12345" as [byte])
        st.test_conn_framer.want_rst_stream(1, ERR_CODE_PROTOCOL)
        st.want_conn_flow_control_consumed(0)
    })
}

//go:linkname test_body_contents net/http/internal/http2.testBodyContents
function test_body_contents(mutable t: &testing::T, want_content_length: int64, want_body: string, write: (&ServerTester) -> unit) {
    test_server_request(t, write, function(r: &http::Request) {
        if r.method != "POST" {
            t.errorf("Method = %q; want POST", r.method)
        }
        if r.content_length != want_content_length {
            t.errorf("ContentLength = %v; want %d", r.content_length, want_content_length)
        }
        let (all, err) = io::read_all(r.body)
        if err != nil {
            t.fatal(err)
        }
        if all as string != want_body {
            t.errorf("Read = %q; want %q", all, want_body)
        }
        {
            let err = r.body.close()
            if err != nil {
                t.fatalf("Close: %v", err)
            }
        }
    })
}

//go:linkname test_body_contents_fail net/http/internal/http2.testBodyContentsFail
function test_body_contents_fail(mutable t: &testing::T, want_content_length: int64, want_read_error: string, write: (&ServerTester) -> unit) {
    test_server_request(t, write, function(r: &http::Request) {
        if r.method != "POST" {
            t.errorf("Method = %q; want POST", r.method)
        }
        if r.content_length != want_content_length {
            t.errorf("ContentLength = %v; want %d", r.content_length, want_content_length)
        }
        let (all, err) = io::read_all(r.body)
        if err == nil {
            t.fatalf("expected an error (%q) reading from the body. Successfully read %q instead.", want_read_error, all)
        }
        if not strings::contains(err.error(), want_read_error) {
            t.fatalf("Body.Read = %v; want substring %q", err, want_read_error)
        }
        {
            let err = r.body.close()
            if err != nil {
                t.fatalf("Close: %v", err)
            }
        }
    })
}

//go:linkname test_server_request_get_host net/http/internal/http2.TestServer_Request_Get_Host
// Using a Host header, instead of :authority
export function test_server_request_get_host(t: &testing::T) {
    synctest::test(t, test_server_request_get_host_inner)
}

//go:linkname test_server_request_get_host_inner net/http/internal/http2.testServer_Request_Get_Host
function test_server_request_get_host_inner(mutable t: &testing::T) {
    const HOST = "example.com"
    test_server_request(t, function(mutable st: &ServerTester) {
        st.test_conn_framer.write_headers(HeadersFrameParam {
            stream_id: 1,
            block_fragment: st.encode_header(":authority", "", "host", HOST),
            end_stream: true,
            end_headers: true,
        })
    }, function(r: &http::Request) {
        if r.host != HOST {
            t.errorf("Host = %q; want %q", r.host, HOST)
        }
    })
}

//go:linkname test_server_request_get_authority net/http/internal/http2.TestServer_Request_Get_Authority
// Using an :authority pseudo-header, instead of Host
export function test_server_request_get_authority(t: &testing::T) {
    synctest::test(t, test_server_request_get_authority_inner)
}

//go:linkname test_server_request_get_authority_inner net/http/internal/http2.testServer_Request_Get_Authority
function test_server_request_get_authority_inner(mutable t: &testing::T) {
    const HOST = "example.com"
    test_server_request(t, function(mutable st: &ServerTester) {
        st.test_conn_framer.write_headers(HeadersFrameParam {
            stream_id: 1,
            block_fragment: st.encode_header(":authority", HOST),
            end_stream: true,
            end_headers: true,
        })
    }, function(r: &http::Request) {
        if r.host != HOST {
            t.errorf("Host = %q; want %q", r.host, HOST)
        }
    })
}

//go:linkname test_server_request_with_continuation net/http/internal/http2.TestServer_Request_WithContinuation
export function test_server_request_with_continuation(t: &testing::T) {
    synctest::test(t, test_server_request_with_continuation_inner)
}

//go:linkname test_server_request_with_continuation_inner net/http/internal/http2.testServer_Request_WithContinuation
function test_server_request_with_continuation_inner(mutable t: &testing::T) {
    let want_header = { "Foo-One": ["value-one"], "Foo-Two": ["value-two"], "Foo-Three": ["value-three"] }
    test_server_request(t, function(mutable st: &ServerTester) {
        let full_headers = st.encode_header("foo-one", "value-one", "foo-two", "value-two", "foo-three", "value-three")
        let mutable remain = full_headers
        let mutable chunks = 0
        while remain.length() > 0 {
            const MAX_CHUNK_SIZE = 5
            let mutable chunk = remain
            if chunk.length() > MAX_CHUNK_SIZE {
                chunk = chunk[..<MAX_CHUNK_SIZE]
            }
            remain = remain[chunk.length()..]
            if chunks == 0 {
                st.test_conn_framer.write_headers(HeadersFrameParam { stream_id: 1, block_fragment: chunk, end_stream: true, end_headers: false })
            } else {
                let err = st.test_conn_framer.fr.write_continuation(1, remain.length() == 0, chunk)
                if err != nil {
                    t.fatal(err)
                }
            }
            chunks += 1
        }
        if chunks < 2 {
            t.fatal("too few chunks")
        }
    }, function(r: &http::Request) {
        if not reflect::deep_equal(r.header, want_header) {
            t.errorf("Header = %#v; want %#v", r.header, want_header)
        }
    })
}

//go:linkname test_server_request_cookie_concat net/http/internal/http2.TestServer_Request_CookieConcat
// Concatenated cookie headers. ("8.1.2.5 Compressing the Cookie Header Field")
export function test_server_request_cookie_concat(t: &testing::T) {
    synctest::test(t, test_server_request_cookie_concat_inner)
}

//go:linkname test_server_request_cookie_concat_inner net/http/internal/http2.testServer_Request_CookieConcat
function test_server_request_cookie_concat_inner(mutable t: &testing::T) {
    const HOST = "example.com"
    test_server_request(t, function(mutable st: &ServerTester) {
        st.bodyless_req1(":authority", HOST, "cookie", "a=b", "cookie", "c=d", "cookie", "e=f")
    }, function(r: &http::Request) {
        const WANT = "a=b; c=d; e=f"
        {
            let got = r.header.get("Cookie")
            if got != WANT {
                t.errorf("Cookie = %q; want %q", got, WANT)
            }
        }
    })
}

//go:linkname test_server_request_reject_capital_header net/http/internal/http2.TestServer_Request_Reject_CapitalHeader
export function test_server_request_reject_capital_header(t: &testing::T) {
    test_reject_request(t, function(mutable st: &ServerTester) {
        st.bodyless_req1("UPPER", "v")
    })
}

//go:linkname test_server_request_reject_header_field_name_colon net/http/internal/http2.TestServer_Request_Reject_HeaderFieldNameColon
export function test_server_request_reject_header_field_name_colon(t: &testing::T) {
    test_reject_request(t, function(mutable st: &ServerTester) {
        st.bodyless_req1("has:colon", "v")
    })
}

//go:linkname test_server_request_reject_header_field_name_null net/http/internal/http2.TestServer_Request_Reject_HeaderFieldNameNULL
export function test_server_request_reject_header_field_name_null(t: &testing::T) {
    test_reject_request(t, function(mutable st: &ServerTester) {
        st.bodyless_req1("has\x00null", "v")
    })
}

//go:linkname test_server_request_reject_header_field_name_empty net/http/internal/http2.TestServer_Request_Reject_HeaderFieldNameEmpty
export function test_server_request_reject_header_field_name_empty(t: &testing::T) {
    test_reject_request(t, function(mutable st: &ServerTester) {
        st.bodyless_req1("", "v")
    })
}

//go:linkname test_server_request_reject_header_field_value_newline net/http/internal/http2.TestServer_Request_Reject_HeaderFieldValueNewline
export function test_server_request_reject_header_field_value_newline(t: &testing::T) {
    test_reject_request(t, function(mutable st: &ServerTester) {
        st.bodyless_req1("foo", "has\nnewline")
    })
}

//go:linkname test_server_request_reject_header_field_value_cr net/http/internal/http2.TestServer_Request_Reject_HeaderFieldValueCR
export function test_server_request_reject_header_field_value_cr(t: &testing::T) {
    test_reject_request(t, function(mutable st: &ServerTester) {
        st.bodyless_req1("foo", "has\rcarriage")
    })
}

//go:linkname test_server_request_reject_header_field_value_del net/http/internal/http2.TestServer_Request_Reject_HeaderFieldValueDEL
export function test_server_request_reject_header_field_value_del(t: &testing::T) {
    test_reject_request(t, function(mutable st: &ServerTester) {
        st.bodyless_req1("foo", "has\x7fdel")
    })
}

//go:linkname test_server_request_reject_pseudo_missing_method net/http/internal/http2.TestServer_Request_Reject_Pseudo_Missing_method
export function test_server_request_reject_pseudo_missing_method(t: &testing::T) {
    test_reject_request(t, function(mutable st: &ServerTester) {
        st.bodyless_req1(":method", "")
    })
}

//go:linkname test_server_request_reject_pseudo_exactly_one net/http/internal/http2.TestServer_Request_Reject_Pseudo_ExactlyOne
export function test_server_request_reject_pseudo_exactly_one(t: &testing::T) {
    test_reject_request(t, function(mutable st: &ServerTester) {
        st.add_log_filter("duplicate pseudo-header")
        st.bodyless_req1(":method", "GET", ":method", "POST")
    })
}

//go:linkname test_server_request_reject_pseudo_after_regular net/http/internal/http2.TestServer_Request_Reject_Pseudo_AfterRegular
export function test_server_request_reject_pseudo_after_regular(t: &testing::T) {
    test_reject_request(t, function(mutable st: &ServerTester) {
        st.add_log_filter("pseudo-header after regular header")
        let mutable buf = bytes::Buffer {}
        let mutable enc = hpack::new_encoder(&buf)
        enc.write_field(hpack::HeaderField { name: ":method", value: "GET" })
        enc.write_field(hpack::HeaderField { name: "regular", value: "foobar" })
        enc.write_field(hpack::HeaderField { name: ":path", value: "/" })
        enc.write_field(hpack::HeaderField { name: ":scheme", value: "https" })
        st.test_conn_framer.write_headers(HeadersFrameParam { stream_id: 1, block_fragment: buf.bytes(), end_stream: true, end_headers: true })
    })
}

//go:linkname test_server_request_reject_pseudo_missing_path net/http/internal/http2.TestServer_Request_Reject_Pseudo_Missing_path
export function test_server_request_reject_pseudo_missing_path(t: &testing::T) {
    test_reject_request(t, function(mutable st: &ServerTester) {
        st.bodyless_req1(":path", "")
    })
}

//go:linkname test_server_request_reject_pseudo_missing_scheme net/http/internal/http2.TestServer_Request_Reject_Pseudo_Missing_scheme
export function test_server_request_reject_pseudo_missing_scheme(t: &testing::T) {
    test_reject_request(t, function(mutable st: &ServerTester) {
        st.bodyless_req1(":scheme", "")
    })
}

//go:linkname test_server_request_reject_pseudo_scheme_invalid net/http/internal/http2.TestServer_Request_Reject_Pseudo_scheme_invalid
export function test_server_request_reject_pseudo_scheme_invalid(t: &testing::T) {
    test_reject_request(t, function(mutable st: &ServerTester) {
        st.bodyless_req1(":scheme", "bogus")
    })
}

//go:linkname test_server_request_reject_pseudo_unknown net/http/internal/http2.TestServer_Request_Reject_Pseudo_Unknown
export function test_server_request_reject_pseudo_unknown(t: &testing::T) {
    test_reject_request(t, function(mutable st: &ServerTester) {
        st.add_log_filter("invalid pseudo-header \":unknown_thing\"")
        st.bodyless_req1(":unknown_thing", "")
    })
}

//go:linkname test_server_request_reject_authority_userinfo net/http/internal/http2.TestServer_Request_Reject_Authority_Userinfo
export function test_server_request_reject_authority_userinfo(t: &testing::T) {
    test_reject_request(t, function(mutable st: &ServerTester) {
        let mutable buf = bytes::Buffer {}
        let mutable enc = hpack::new_encoder(&buf)
        enc.write_field(hpack::HeaderField { name: ":authority", value: "userinfo@example.tld" })
        enc.write_field(hpack::HeaderField { name: ":method", value: "GET" })
        enc.write_field(hpack::HeaderField { name: ":path", value: "/" })
        enc.write_field(hpack::HeaderField { name: ":scheme", value: "https" })
        st.test_conn_framer.write_headers(HeadersFrameParam { stream_id: 1, block_fragment: buf.bytes(), end_stream: true, end_headers: true })
    })
}

//go:linkname test_reject_request net/http/internal/http2.testRejectRequest
function test_reject_request(t: &testing::T, send: (&ServerTester) -> unit) {
    synctest::test(t, function(mutable t: &testing::T) {
        let mutable st = new_server_tester(t, function(w: http::ResponseWriter, r: &http::Request) {
            t.error("server request made it to handler; should've been rejected")
        })
        defer st.close()
        st.greet()
        send(st)
        st.test_conn_framer.want_rst_stream(1, ERR_CODE_PROTOCOL)
    })
}

//go:linkname new_server_tester_for_error net/http/internal/http2.newServerTesterForError
function new_server_tester_for_error(mutable t: &testing::T) -> &ServerTester {
    t.helper()
    let mutable st = new_server_tester(t, function(w: http::ResponseWriter, r: &http::Request) {
        t.error("server request made it to handler; should've been rejected")
    }, opt_quiet)
    st.greet()
    return st
}

//go:linkname test_reject_frame_on_idle_window_update net/http/internal/http2.TestRejectFrameOnIdle_WindowUpdate
// Section 5.1, on idle connections: "Receiving any frame other than
// HEADERS or PRIORITY on a stream in this state MUST be treated as a
// connection error (Section 5.4.1) of type PROTOCOL_ERROR."
export function test_reject_frame_on_idle_window_update(t: &testing::T) {
    synctest::test(t, test_reject_frame_on_idle_window_update_inner)
}

//go:linkname test_reject_frame_on_idle_window_update_inner net/http/internal/http2.testRejectFrameOnIdle_WindowUpdate
function test_reject_frame_on_idle_window_update_inner(t: &testing::T) {
    let mutable st = new_server_tester_for_error(t)
    st.test_conn_framer.fr.write_window_update(123, 456)
    st.test_conn_framer.want_go_away(123, ERR_CODE_PROTOCOL)
}

//go:linkname test_reject_frame_on_idle_data net/http/internal/http2.TestRejectFrameOnIdle_Data
export function test_reject_frame_on_idle_data(t: &testing::T) {
    synctest::test(t, test_reject_frame_on_idle_data_inner)
}

//go:linkname test_reject_frame_on_idle_data_inner net/http/internal/http2.testRejectFrameOnIdle_Data
function test_reject_frame_on_idle_data_inner(t: &testing::T) {
    let mutable st = new_server_tester_for_error(t)
    st.test_conn_framer.fr.write_data(123, true, nil)
    st.test_conn_framer.want_go_away(123, ERR_CODE_PROTOCOL)
}

//go:linkname test_reject_frame_on_idle_rst_stream net/http/internal/http2.TestRejectFrameOnIdle_RSTStream
export function test_reject_frame_on_idle_rst_stream(t: &testing::T) {
    synctest::test(t, test_reject_frame_on_idle_rst_stream_inner)
}

//go:linkname test_reject_frame_on_idle_rst_stream_inner net/http/internal/http2.testRejectFrameOnIdle_RSTStream
function test_reject_frame_on_idle_rst_stream_inner(t: &testing::T) {
    let mutable st = new_server_tester_for_error(t)
    st.test_conn_framer.fr.write_rst_stream(123, ERR_CODE_CANCEL)
    st.test_conn_framer.want_go_away(123, ERR_CODE_PROTOCOL)
}

//go:linkname test_server_request_connect net/http/internal/http2.TestServer_Request_Connect
export function test_server_request_connect(t: &testing::T) {
    synctest::test(t, test_server_request_connect_inner)
}

//go:linkname test_server_request_connect_inner net/http/internal/http2.testServer_Request_Connect
function test_server_request_connect_inner(mutable t: &testing::T) {
    test_server_request(t, function(mutable st: &ServerTester) {
        st.test_conn_framer.write_headers(HeadersFrameParam {
            stream_id: 1,
            block_fragment: st.encode_header_raw(":method", "CONNECT", ":authority", "example.com:123"),
            end_stream: true,
            end_headers: true,
        })
    }, function(r: &http::Request) {
        {
            let g = r.method
            let w = "CONNECT"
            if g != w {
                t.errorf("Method = %q; want %q", g, w)
            }
        }
        {
            let g = r.request_uri
            let w = "example.com:123"
            if g != w {
                t.errorf("RequestURI = %q; want %q", g, w)
            }
        }
        {
            let g = r.url.host
            let w = "example.com:123"
            if g != w {
                t.errorf("URL.Host = %q; want %q", g, w)
            }
        }
    })
}

//go:linkname test_server_request_connect_invalid_path net/http/internal/http2.TestServer_Request_Connect_InvalidPath
export function test_server_request_connect_invalid_path(t: &testing::T) {
    synctest::test(t, test_server_request_connect_invalid_path_inner)
}

//go:linkname test_server_request_connect_invalid_path_inner net/http/internal/http2.testServer_Request_Connect_InvalidPath
function test_server_request_connect_invalid_path_inner(t: &testing::T) {
    test_server_rejects_stream(t, ERR_CODE_PROTOCOL, function(mutable st: &ServerTester) {
        st.test_conn_framer.write_headers(HeadersFrameParam {
            stream_id: 1,
            block_fragment: st.encode_header_raw(":method", "CONNECT", ":authority", "example.com:123", ":path", "/bogus"),
            end_stream: true,
            end_headers: true,
        })
    })
}

//go:linkname test_server_request_connect_invalid_scheme net/http/internal/http2.TestServer_Request_Connect_InvalidScheme
export function test_server_request_connect_invalid_scheme(t: &testing::T) {
    synctest::test(t, test_server_request_connect_invalid_scheme_inner)
}

//go:linkname test_server_request_connect_invalid_scheme_inner net/http/internal/http2.testServer_Request_Connect_InvalidScheme
function test_server_request_connect_invalid_scheme_inner(t: &testing::T) {
    test_server_rejects_stream(t, ERR_CODE_PROTOCOL, function(mutable st: &ServerTester) {
        st.test_conn_framer.write_headers(HeadersFrameParam {
            stream_id: 1,
            block_fragment: st.encode_header_raw(":method", "CONNECT", ":authority", "example.com:123", ":scheme", "https"),
            end_stream: true,
            end_headers: true,
        })
    })
}

//go:linkname test_server_ping net/http/internal/http2.TestServer_Ping
export function test_server_ping(t: &testing::T) {
    synctest::test(t, test_server_ping_inner)
}

//go:linkname test_server_ping_inner net/http/internal/http2.testServer_Ping
function test_server_ping_inner(mutable t: &testing::T) {
    let mutable st = new_server_tester(t, nil)
    defer st.close()
    st.greet()
    let ack_ping_data = ([byte; 8]) { 1, 2, 4, 8, 16, 32, 64, 128 }
    {
        let err = st.test_conn_framer.fr.write_ping(true, ack_ping_data)
        if err != nil {
            t.fatal(err)
        }
    }
    let ping_data = ([byte; 8]) { 1, 2, 3, 4, 5, 6, 7, 8 }
    {
        let err = st.test_conn_framer.fr.write_ping(false, ping_data)
        if err != nil {
            t.fatal(err)
        }
    }
    let pf = read_frame<&PingFrame>(t, st)
    if not pf.frame_header.flags.has(FLAG_PING_ACK) {
        t.error("response ping doesn't have ACK set")
    }
    if pf.data != ping_data {
        t.errorf("response ping has data %q; want %q", pf.data, ping_data)
    }
}

struct FilterListener {
    export listener: net::Listener,
    accept_field: (net::Conn) -> (net::Conn, Error),
}

export function (self_recv: FilterListener).addr() -> net::Addr {
    return self_recv.listener.addr()
}

export function (self_recv: FilterListener).close() -> Error {
    return self_recv.listener.close()
}

export function (l: &FilterListener).accept() -> (net::Conn, Error) {
    let (c, err) = l.listener.accept()
    if err != nil {
        return (nil, err)
    }
    return l.accept_field(c)
}

//go:linkname test_server_max_queued_control_frames net/http/internal/http2.TestServer_MaxQueuedControlFrames
export function test_server_max_queued_control_frames(t: &testing::T) {
    synctest::test(t, test_server_max_queued_control_frames_inner)
}

//go:linkname test_server_max_queued_control_frames_inner net/http/internal/http2.testServer_MaxQueuedControlFrames
function test_server_max_queued_control_frames_inner(t: &testing::T) {
    disable_goroutine_tracking(t)
    let mutable st = new_server_tester(t, nil)
    st.greet()
    (assert_as<&SynctestNetConn>((assert_as<&tls::Conn>(st.cc)).net_conn())).set_read_buffer_size(0)
    // Send maxQueuedControlFrames pings, plus a few extra
    // to account for ones that enter the server's write buffer.
    const EXTRA_PINGS = 2
    for _ in max_queued_control_frames + EXTRA_PINGS {
        let ping_data = ([byte; 8]) { 1, 2, 3, 4, 5, 6, 7, 8 }
        st.test_conn_framer.fr.write_ping(false, ping_data)
    }
    synctest::wait()
    (assert_as<&SynctestNetConn>((assert_as<&tls::Conn>(st.cc)).net_conn())).set_read_buffer_size(math::MAX_INT)
    st.advance(go_away_timeout)
    for _ in 0..<10 {
        if st.test_conn_framer.read_frame() == nil {
            break
        }
    }
    st.test_conn_framer.want_closed()
}

//go:linkname test_server_rejects_large_frames net/http/internal/http2.TestServer_RejectsLargeFrames
export function test_server_rejects_large_frames(t: &testing::T) {
    synctest::test(t, test_server_rejects_large_frames_inner)
}

//go:linkname test_server_rejects_large_frames_inner net/http/internal/http2.testServer_RejectsLargeFrames
function test_server_rejects_large_frames_inner(mutable t: &testing::T) {
    if runtime::GOOS == "windows" or runtime::GOOS == "plan9" or runtime::GOOS == "zos" {
        t.skip("see golang.org/issue/13434, golang.org/issue/37321")
    }
    let mutable st = new_server_tester(t, nil)
    defer st.close()
    st.greet()
    st.test_conn_framer.fr.write_raw_frame(0xff, 0, 0, ([byte])::with_length(default_max_read_frame_size + 1))
    st.test_conn_framer.want_go_away(0, ERR_CODE_FRAME_SIZE)
    st.advance(go_away_timeout)
    st.test_conn_framer.want_closed()
}

//go:linkname test_server_handler_sends_window_update net/http/internal/http2.TestServer_Handler_Sends_WindowUpdate
export function test_server_handler_sends_window_update(t: &testing::T) {
    synctest::test(t, test_server_handler_sends_window_update_inner)
}

//go:linkname test_server_handler_sends_window_update_inner net/http/internal/http2.testServer_Handler_Sends_WindowUpdate
function test_server_handler_sends_window_update_inner(t: &testing::T) {
    // Need to set this to at least twice the initial window size,
    // or st.greet gets stuck waiting for a WINDOW_UPDATE.
    // This also needs to be less than MAX_FRAME_SIZE.
    const WINDOW_SIZE = 65535 * 2
    let mutable st = new_server_tester(t, nil, function(mutable h2: &http::HTTP2Config) {
        h2.max_receive_buffer_per_connection = WINDOW_SIZE
        h2.max_receive_buffer_per_stream = WINDOW_SIZE
    })
    defer st.close()
    st.greet()
    st.test_conn_framer.write_headers(HeadersFrameParam {
        stream_id: 1,
        block_fragment: st.encode_header(":method", "POST"),
        end_stream: false,
        end_headers: true,
    })
    let mutable call = st.next_handler_call()
    let data = ([byte])::with_length(WINDOW_SIZE)
    st.test_conn_framer.write_data(1, false, data[..<1024])
    call.do(read_body_handler(t, data[..<1024] as string))
    st.test_conn_framer.write_data(1, false, data[1024..])
    st.test_conn_framer.want_window_update(0, 1024)
    st.test_conn_framer.want_window_update(1, 1024)
    call.do(read_body_handler(t, data[1024..] as string))
    st.test_conn_framer.want_window_update(0, WINDOW_SIZE - 1024)
    st.test_conn_framer.want_window_update(1, WINDOW_SIZE - 1024)
}

//go:linkname test_server_handler_sends_window_update_padding net/http/internal/http2.TestServer_Handler_Sends_WindowUpdate_Padding
// the version of the TestServer_Handler_Sends_WindowUpdate with padding.
// See golang.org/issue/16556
export function test_server_handler_sends_window_update_padding(t: &testing::T) {
    synctest::test(t, test_server_handler_sends_window_update_padding_inner)
}

//go:linkname test_server_handler_sends_window_update_padding_inner net/http/internal/http2.testServer_Handler_Sends_WindowUpdate_Padding
function test_server_handler_sends_window_update_padding_inner(t: &testing::T) {
    const WINDOW_SIZE = 65535 * 2
    let mutable st = new_server_tester(t, nil, function(mutable h2: &http::HTTP2Config) {
        h2.max_receive_buffer_per_connection = WINDOW_SIZE
        h2.max_receive_buffer_per_stream = WINDOW_SIZE
    })
    defer st.close()
    st.greet()
    st.test_conn_framer.write_headers(HeadersFrameParam {
        stream_id: 1,
        block_fragment: st.encode_header(":method", "POST"),
        end_stream: false,
        end_headers: true,
    })
    let mutable call = st.next_handler_call()
    let data = ([byte])::with_length(WINDOW_SIZE / 2)
    let pad = ([byte])::with_length(4)
    st.test_conn_framer.write_data_padded(1, false, data, pad)
    call.do(read_body_handler(t, data as string))
    st.test_conn_framer.want_window_update(0, (data.length() + 1 + pad.length()) as uint32)
    st.test_conn_framer.want_window_update(1, (data.length() + 1 + pad.length()) as uint32)
}

//go:linkname test_server_send_go_away_after_bogus_window_update net/http/internal/http2.TestServer_Send_GoAway_After_Bogus_WindowUpdate
export function test_server_send_go_away_after_bogus_window_update(t: &testing::T) {
    synctest::test(t, test_server_send_go_away_after_bogus_window_update_inner)
}

//go:linkname test_server_send_go_away_after_bogus_window_update_inner net/http/internal/http2.testServer_Send_GoAway_After_Bogus_WindowUpdate
function test_server_send_go_away_after_bogus_window_update_inner(mutable t: &testing::T) {
    let mutable st = new_server_tester(t, nil)
    defer st.close()
    st.greet()
    {
        let err = st.test_conn_framer.fr.write_window_update(0, (1 << 31) - 1)
        if err != nil {
            t.fatal(err)
        }
    }
    st.test_conn_framer.want_go_away(0, ERR_CODE_FLOW_CONTROL)
}

//go:linkname test_server_send_rst_stream_after_bogus_window_update net/http/internal/http2.TestServer_Send_RstStream_After_Bogus_WindowUpdate
export function test_server_send_rst_stream_after_bogus_window_update(t: &testing::T) {
    synctest::test(t, test_server_send_rst_stream_after_bogus_window_update_inner)
}

//go:linkname test_server_send_rst_stream_after_bogus_window_update_inner net/http/internal/http2.testServer_Send_RstStream_After_Bogus_WindowUpdate
function test_server_send_rst_stream_after_bogus_window_update_inner(mutable t: &testing::T) {
    let in_handler = Channel<boolean>::new()
    let block_handler = Channel<boolean>::new()
    let mutable st = new_server_tester(t, function(w: http::ResponseWriter, r: &http::Request) {
        in_handler.send(true)
        block_handler.receive()
    })
    defer st.close()
    defer block_handler.close()
    st.greet()
    st.test_conn_framer.write_headers(HeadersFrameParam {
        stream_id: 1,
        block_fragment: st.encode_header(":method", "POST"),
        end_stream: false,
        end_headers: true,
    })
    in_handler.receive()
    {
        let err = st.test_conn_framer.fr.write_window_update(1, (1 << 31) - 1)
        if err != nil {
            t.fatal(err)
        }
    }
    st.test_conn_framer.want_rst_stream(1, ERR_CODE_FLOW_CONTROL)
    st.test_conn_framer.write_ping(false, ([byte; 8])::zero())
    st.test_conn_framer.want_frame_type(FRAME_PING)
}

//go:linkname test_server_post_unblock net/http/internal/http2.testServerPostUnblock
// test_server_post_unblock sends a hanging POST with unsent data to handler,
// then runs fn once in the handler, and verifies that the error returned from
// handler is acceptable. It fails if takes over 5 seconds for handler to exit.
function test_server_post_unblock(t: &testing::T, handler: (http::ResponseWriter, &http::Request) -> Error, fn: (&ServerTester) -> unit, check_err: (Error) -> unit, other_headers: [string]...) {
    let in_handler = Channel<boolean>::new()
    let errc = Channel<Error>::new(1)
    let mutable st = new_server_tester(t, function(w: http::ResponseWriter, r: &http::Request) {
        in_handler.send(true)
        errc.send(handler(w, r))
    })
    defer st.close()
    st.greet()
    st.test_conn_framer.write_headers(HeadersFrameParam {
        stream_id: 1,
        block_fragment: st.encode_header([":method", "POST"].extend(other_headers)...),
        end_stream: false,
        end_headers: true,
    })
    in_handler.receive()
    fn(st)
    let err = errc.receive()
    if check_err != nil {
        check_err(err)
    }
}

//go:linkname test_server_rst_stream_unblocks_read net/http/internal/http2.TestServer_RSTStream_Unblocks_Read
export function test_server_rst_stream_unblocks_read(t: &testing::T) {
    synctest::test(t, test_server_rst_stream_unblocks_read_inner)
}

//go:linkname test_server_rst_stream_unblocks_read_inner net/http/internal/http2.testServer_RSTStream_Unblocks_Read
function test_server_rst_stream_unblocks_read_inner(mutable t: &testing::T) {
    test_server_post_unblock(t, function(w: http::ResponseWriter, r: &http::Request) -> Error {
        let mutable err: Error = nil
        (_, err) = r.body.read(([byte])::with_length(1))
        return err
    }, function(mutable st: &ServerTester) {
        {
            let err = st.test_conn_framer.fr.write_rst_stream(1, ERR_CODE_CANCEL)
            if err != nil {
                t.fatal(err)
            }
        }
    }, function(err: Error) {
        let want = StreamError { stream_id: 0x1, code: 0x8 }
        if not reflect::deep_equal(err, want) {
            t.errorf("Read error = %v; want %v", err, want)
        }
    })
}

//go:linkname test_server_rst_stream_unblocks_header_write net/http/internal/http2.TestServer_RSTStream_Unblocks_Header_Write
export function test_server_rst_stream_unblocks_header_write(t: &testing::T) {
    let mutable n = 50
    if testing::short() {
        n = 5
    }
    {
        let mutable i = 0
        while i < n {
            synctest::test(t, test_server_rst_stream_unblocks_header_write_inner)
            i += 1
        }
    }
}

//go:linkname test_server_rst_stream_unblocks_header_write_inner net/http/internal/http2.testServer_RSTStream_Unblocks_Header_Write
function test_server_rst_stream_unblocks_header_write_inner(mutable t: &testing::T) {
    let in_handler = Channel<boolean>::new(1)
    let unblock_handler = Channel<boolean>::new(1)
    let header_written = Channel<boolean>::new(1)
    let wrote_rst = Channel<boolean>::new(1)
    let mutable st = new_server_tester(t, function(w: http::ResponseWriter, r: &http::Request) {
        in_handler.send(true)
        wrote_rst.receive()
        w.header().set("foo", "bar")
        w.write_header(200)
        (assert_as<http::Flusher>(w)).flush()
        header_written.send(true)
        unblock_handler.receive()
    })
    defer st.close()
    st.greet()
    st.test_conn_framer.write_headers(HeadersFrameParam {
        stream_id: 1,
        block_fragment: st.encode_header(":method", "POST"),
        end_stream: false,
        end_headers: true,
    })
    in_handler.receive()
    {
        let err = st.test_conn_framer.fr.write_rst_stream(1, ERR_CODE_CANCEL)
        if err != nil {
            t.fatal(err)
        }
    }
    wrote_rst.send(true)
    synctest::wait()
    header_written.receive()
    unblock_handler.send(true)
}

//go:linkname test_server_dead_conn_unblocks_read net/http/internal/http2.TestServer_DeadConn_Unblocks_Read
export function test_server_dead_conn_unblocks_read(t: &testing::T) {
    synctest::test(t, test_server_dead_conn_unblocks_read_inner)
}

//go:linkname test_server_dead_conn_unblocks_read_inner net/http/internal/http2.testServer_DeadConn_Unblocks_Read
function test_server_dead_conn_unblocks_read_inner(mutable t: &testing::T) {
    test_server_post_unblock(t, function(w: http::ResponseWriter, r: &http::Request) -> Error {
        let mutable err: Error = nil
        (_, err) = r.body.read(([byte])::with_length(1))
        return err
    }, function(st: &ServerTester) {
        st.cc.close()
    }, function(err: Error) {
        if err == nil {
            t.error("unexpected nil error from Request.Body.Read")
        }
    })
}

//go:linkname block_until_closed net/http/internal/http2.blockUntilClosed
let block_until_closed = function(w: http::ResponseWriter, r: &http::Request) -> Error {
    (assert_as<http::CloseNotifier>(w)).close_notify().receive()
    return nil
}

//go:linkname test_server_close_notify_after_rst_stream net/http/internal/http2.TestServer_CloseNotify_After_RSTStream
export function test_server_close_notify_after_rst_stream(t: &testing::T) {
    synctest::test(t, test_server_close_notify_after_rst_stream_inner)
}

//go:linkname test_server_close_notify_after_rst_stream_inner net/http/internal/http2.testServer_CloseNotify_After_RSTStream
function test_server_close_notify_after_rst_stream_inner(mutable t: &testing::T) {
    test_server_post_unblock(t, block_until_closed, function(mutable st: &ServerTester) {
        {
            let err = st.test_conn_framer.fr.write_rst_stream(1, ERR_CODE_CANCEL)
            if err != nil {
                t.fatal(err)
            }
        }
    }, nil)
}

//go:linkname test_server_close_notify_after_conn_close net/http/internal/http2.TestServer_CloseNotify_After_ConnClose
export function test_server_close_notify_after_conn_close(t: &testing::T) {
    synctest::test(t, test_server_close_notify_after_conn_close_inner)
}

//go:linkname test_server_close_notify_after_conn_close_inner net/http/internal/http2.testServer_CloseNotify_After_ConnClose
function test_server_close_notify_after_conn_close_inner(t: &testing::T) {
    test_server_post_unblock(t, block_until_closed, function(st: &ServerTester) {
        st.cc.close()
    }, nil)
}

//go:linkname test_server_close_notify_after_stream_error net/http/internal/http2.TestServer_CloseNotify_After_StreamError
// that CloseNotify unblocks after a stream error due to the client's
// problem that's unrelated to them explicitly canceling it (which is
// TestServer_CloseNotify_After_RSTStream above)
export function test_server_close_notify_after_stream_error(t: &testing::T) {
    synctest::test(t, test_server_close_notify_after_stream_error_inner)
}

//go:linkname test_server_close_notify_after_stream_error_inner net/http/internal/http2.testServer_CloseNotify_After_StreamError
function test_server_close_notify_after_stream_error_inner(t: &testing::T) {
    test_server_post_unblock(t, block_until_closed, function(mutable st: &ServerTester) {
        st.test_conn_framer.write_data(1, true, "1234" as [byte])
    }, nil, "content-length", "3")
}

//go:linkname test_server_state_transitions net/http/internal/http2.TestServer_StateTransitions
export function test_server_state_transitions(t: &testing::T) {
    synctest::test(t, test_server_state_transitions_inner)
}

//go:linkname test_server_state_transitions_inner net/http/internal/http2.testServer_StateTransitions
function test_server_state_transitions_inner(mutable t: &testing::T) {
    let mutable st: &ServerTester = nil
    let in_handler = Channel<boolean>::new()
    let write_data = Channel<boolean>::new()
    let leave_handler = Channel<boolean>::new()
    st = new_server_tester(t, function(w: http::ResponseWriter, r: &http::Request) {
        in_handler.send(true)
        if not st.stream_exists(1) {
            t.errorf("stream 1 does not exist in handler")
        }
        {
            let got = st.stream_state(1)
            let want = state_open
            if got != want {
                t.errorf("in handler, state is %v; want %v", got, want)
            }
        }
        write_data.send(true)
        {
            let (n, err) = r.body.read(([byte])::with_length(1))
            if n != 0 or err != io::eof {
                t.errorf("body read = %d, %v; want 0, EOF", n, err)
            }
        }
        {
            let got = st.stream_state(1)
            let want = state_half_closed_remote
            if got != want {
                t.errorf("in handler, state is %v; want %v", got, want)
            }
        }
        leave_handler.receive()
    })
    st.greet()
    if st.stream_exists(1) {
        t.fatal("stream 1 should be empty")
    }
    {
        let got = st.stream_state(1)
        if got != state_idle {
            t.fatalf("stream 1 should be idle; got %v", got)
        }
    }
    st.test_conn_framer.write_headers(HeadersFrameParam {
        stream_id: 1,
        block_fragment: st.encode_header(":method", "POST"),
        end_stream: false,
        end_headers: true,
    })
    in_handler.receive()
    write_data.receive()
    st.test_conn_framer.write_data(1, true, nil)
    leave_handler.send(true)
    st.test_conn_framer.want_headers(WantHeader { stream_id: 1, end_stream: true })
    {
        let got = st.stream_state(1)
        let want = state_closed
        if got != want {
            t.errorf("at end, state is %v; want %v", got, want)
        }
    }
    if st.stream_exists(1) {
        t.fatal("at end, stream 1 should be gone")
    }
}

//go:linkname test_server_rejects_headers_no_end_then_headers net/http/internal/http2.TestServer_Rejects_HeadersNoEnd_Then_Headers
// test HEADERS w/o EndHeaders + another HEADERS (should get rejected)
export function test_server_rejects_headers_no_end_then_headers(t: &testing::T) {
    synctest::test(t, test_server_rejects_headers_no_end_then_headers_inner)
}

//go:linkname test_server_rejects_headers_no_end_then_headers_inner net/http/internal/http2.testServer_Rejects_HeadersNoEnd_Then_Headers
function test_server_rejects_headers_no_end_then_headers_inner(t: &testing::T) {
    let mutable st = new_server_tester_for_error(t)
    st.test_conn_framer.write_headers(HeadersFrameParam { stream_id: 1, block_fragment: st.encode_header(), end_stream: true, end_headers: false })
    st.test_conn_framer.write_headers(HeadersFrameParam { stream_id: 3, block_fragment: st.encode_header(), end_stream: true, end_headers: true })
    st.test_conn_framer.want_go_away(0, ERR_CODE_PROTOCOL)
}

//go:linkname test_server_rejects_headers_no_end_then_ping net/http/internal/http2.TestServer_Rejects_HeadersNoEnd_Then_Ping
// test HEADERS w/o EndHeaders + PING (should get rejected)
export function test_server_rejects_headers_no_end_then_ping(t: &testing::T) {
    synctest::test(t, test_server_rejects_headers_no_end_then_ping_inner)
}

//go:linkname test_server_rejects_headers_no_end_then_ping_inner net/http/internal/http2.testServer_Rejects_HeadersNoEnd_Then_Ping
function test_server_rejects_headers_no_end_then_ping_inner(mutable t: &testing::T) {
    let mutable st = new_server_tester_for_error(t)
    st.test_conn_framer.write_headers(HeadersFrameParam { stream_id: 1, block_fragment: st.encode_header(), end_stream: true, end_headers: false })
    {
        let err = st.test_conn_framer.fr.write_ping(false, ([byte; 8])::zero())
        if err != nil {
            t.fatal(err)
        }
    }
    st.test_conn_framer.want_go_away(0, ERR_CODE_PROTOCOL)
}

//go:linkname test_server_rejects_headers_end_then_continuation net/http/internal/http2.TestServer_Rejects_HeadersEnd_Then_Continuation
// test HEADERS w/ EndHeaders + a continuation HEADERS (should get rejected)
export function test_server_rejects_headers_end_then_continuation(t: &testing::T) {
    synctest::test(t, test_server_rejects_headers_end_then_continuation_inner)
}

//go:linkname test_server_rejects_headers_end_then_continuation_inner net/http/internal/http2.testServer_Rejects_HeadersEnd_Then_Continuation
function test_server_rejects_headers_end_then_continuation_inner(mutable t: &testing::T) {
    let mutable st = new_server_tester(t, function(w: http::ResponseWriter, r: &http::Request) {
    }, opt_quiet)
    st.greet()
    st.test_conn_framer.write_headers(HeadersFrameParam { stream_id: 1, block_fragment: st.encode_header(), end_stream: true, end_headers: true })
    st.test_conn_framer.want_headers(WantHeader { stream_id: 1, end_stream: true })
    {
        let err = st.test_conn_framer.fr.write_continuation(1, true, encode_header_raw(t, "foo", "bar"))
        if err != nil {
            t.fatal(err)
        }
    }
    st.test_conn_framer.want_go_away(1, ERR_CODE_PROTOCOL)
}

//go:linkname test_server_rejects_headers_no_end_then_continuation_wrong_stream net/http/internal/http2.TestServer_Rejects_HeadersNoEnd_Then_ContinuationWrongStream
// test HEADERS w/o EndHeaders + a continuation HEADERS on wrong stream ID
export function test_server_rejects_headers_no_end_then_continuation_wrong_stream(t: &testing::T) {
    synctest::test(t, test_server_rejects_headers_no_end_then_continuation_wrong_stream_inner)
}

//go:linkname test_server_rejects_headers_no_end_then_continuation_wrong_stream_inner net/http/internal/http2.testServer_Rejects_HeadersNoEnd_Then_ContinuationWrongStream
function test_server_rejects_headers_no_end_then_continuation_wrong_stream_inner(mutable t: &testing::T) {
    let mutable st = new_server_tester_for_error(t)
    st.test_conn_framer.write_headers(HeadersFrameParam { stream_id: 1, block_fragment: st.encode_header(), end_stream: true, end_headers: false })
    {
        let err = st.test_conn_framer.fr.write_continuation(3, true, encode_header_raw(t, "foo", "bar"))
        if err != nil {
            t.fatal(err)
        }
    }
    st.test_conn_framer.want_go_away(0, ERR_CODE_PROTOCOL)
}

//go:linkname test_server_rejects_headers0 net/http/internal/http2.TestServer_Rejects_Headers0
// No HEADERS on stream 0.
export function test_server_rejects_headers0(t: &testing::T) {
    synctest::test(t, test_server_rejects_headers0_inner)
}

//go:linkname test_server_rejects_headers0_inner net/http/internal/http2.testServer_Rejects_Headers0
function test_server_rejects_headers0_inner(t: &testing::T) {
    let mutable st = new_server_tester_for_error(t)
    st.test_conn_framer.fr.allow_illegal_writes = true
    st.test_conn_framer.write_headers(HeadersFrameParam { stream_id: 0, block_fragment: st.encode_header(), end_stream: true, end_headers: true })
    st.test_conn_framer.want_go_away(0, ERR_CODE_PROTOCOL)
}

//go:linkname test_server_rejects_continuation0 net/http/internal/http2.TestServer_Rejects_Continuation0
// No CONTINUATION on stream 0.
export function test_server_rejects_continuation0(t: &testing::T) {
    synctest::test(t, test_server_rejects_continuation0_inner)
}

//go:linkname test_server_rejects_continuation0_inner net/http/internal/http2.testServer_Rejects_Continuation0
function test_server_rejects_continuation0_inner(mutable t: &testing::T) {
    let mutable st = new_server_tester_for_error(t)
    st.test_conn_framer.fr.allow_illegal_writes = true
    {
        let err = st.test_conn_framer.fr.write_continuation(0, true, st.encode_header())
        if err != nil {
            t.fatal(err)
        }
    }
    st.test_conn_framer.want_go_away(0, ERR_CODE_PROTOCOL)
}

//go:linkname test_server_rejects_priority0 net/http/internal/http2.TestServer_Rejects_Priority0
// No PRIORITY on stream 0.
export function test_server_rejects_priority0(t: &testing::T) {
    synctest::test(t, test_server_rejects_priority0_inner)
}

//go:linkname test_server_rejects_priority0_inner net/http/internal/http2.testServer_Rejects_Priority0
function test_server_rejects_priority0_inner(t: &testing::T) {
    let mutable st = new_server_tester_for_error(t)
    st.test_conn_framer.fr.allow_illegal_writes = true
    st.test_conn_framer.write_priority(0, PriorityParam { stream_dep: 1 })
    st.test_conn_framer.want_go_away(0, ERR_CODE_PROTOCOL)
}

//go:linkname test_server_rejects_priority_update0 net/http/internal/http2.TestServer_Rejects_PriorityUpdate0
// PRIORITY_UPDATE only accepts non-zero ID for the prioritized stream ID in
// its payload.
export function test_server_rejects_priority_update0(t: &testing::T) {
    synctest::test(t, test_server_rejects_priority_update0_inner)
}

//go:linkname test_server_rejects_priority_update0_inner net/http/internal/http2.testServer_Rejects_PriorityUpdate0
function test_server_rejects_priority_update0_inner(t: &testing::T) {
    let mutable st = new_server_tester_for_error(t)
    st.test_conn_framer.fr.allow_illegal_writes = true
    st.test_conn_framer.write_priority_update(0, "")
    st.test_conn_framer.want_go_away(0, ERR_CODE_PROTOCOL)
}

//go:linkname test_server_rejects_priority_update_unparsable net/http/internal/http2.TestServer_Rejects_PriorityUpdateUnparsable
// PRIORITY_UPDATE with unparsable priority parameters may be rejected.
export function test_server_rejects_priority_update_unparsable(t: &testing::T) {
    synctest::test(t, test_server_rejects_priority_unparsable)
}

//go:linkname test_server_rejects_priority_unparsable net/http/internal/http2.testServer_Rejects_PriorityUnparsable
function test_server_rejects_priority_unparsable(t: &testing::T) {
    let mutable st = new_server_tester(t, nil)
    defer st.close()
    st.greet()
    st.test_conn_framer.write_priority_update(1, "Invalid dictionary: ((((")
    st.test_conn_framer.want_rst_stream(1, ERR_CODE_PROTOCOL)
}

//go:linkname test_server_rejects_headers_self_dependence net/http/internal/http2.TestServer_Rejects_HeadersSelfDependence
// No HEADERS frame with a self-dependence.
export function test_server_rejects_headers_self_dependence(t: &testing::T) {
    synctest::test(t, test_server_rejects_headers_self_dependence_inner)
}

//go:linkname test_server_rejects_headers_self_dependence_inner net/http/internal/http2.testServer_Rejects_HeadersSelfDependence
function test_server_rejects_headers_self_dependence_inner(t: &testing::T) {
    test_server_rejects_stream(t, ERR_CODE_PROTOCOL, function(mutable st: &ServerTester) {
        st.test_conn_framer.fr.allow_illegal_writes = true
        st.test_conn_framer.write_headers(HeadersFrameParam {
            stream_id: 1,
            block_fragment: st.encode_header(),
            end_stream: true,
            end_headers: true,
            priority: PriorityParam { stream_dep: 1 },
        })
    })
}

//go:linkname test_server_rejects_priority_self_dependence net/http/internal/http2.TestServer_Rejects_PrioritySelfDependence
// No PRIORITY frame with a self-dependence.
export function test_server_rejects_priority_self_dependence(t: &testing::T) {
    synctest::test(t, test_server_rejects_priority_self_dependence_inner)
}

//go:linkname test_server_rejects_priority_self_dependence_inner net/http/internal/http2.testServer_Rejects_PrioritySelfDependence
function test_server_rejects_priority_self_dependence_inner(t: &testing::T) {
    test_server_rejects_stream(t, ERR_CODE_PROTOCOL, function(mutable st: &ServerTester) {
        st.test_conn_framer.fr.allow_illegal_writes = true
        st.test_conn_framer.write_priority(1, PriorityParam { stream_dep: 1 })
    })
}

//go:linkname test_server_rejects_push_promise net/http/internal/http2.TestServer_Rejects_PushPromise
export function test_server_rejects_push_promise(t: &testing::T) {
    synctest::test(t, test_server_rejects_push_promise_inner)
}

//go:linkname test_server_rejects_push_promise_inner net/http/internal/http2.testServer_Rejects_PushPromise
function test_server_rejects_push_promise_inner(mutable t: &testing::T) {
    let mutable st = new_server_tester_for_error(t)
    let pp = PushPromiseParam { stream_id: 1, promise_id: 3 }
    {
        let err = st.test_conn_framer.fr.write_push_promise(pp)
        if err != nil {
            t.fatal(err)
        }
    }
    st.test_conn_framer.want_go_away(1, ERR_CODE_PROTOCOL)
}

//go:linkname test_server_rejects_stream net/http/internal/http2.testServerRejectsStream
// test_server_rejects_stream tests that the server sends a RST_STREAM with the provided
// error code after a client sends a bogus request.
function test_server_rejects_stream(t: &testing::T, code: ErrCode, write_req: (&ServerTester) -> unit) {
    let mutable st = new_server_tester(t, function(w: http::ResponseWriter, r: &http::Request) {
    })
    defer st.close()
    st.greet()
    write_req(st)
    st.test_conn_framer.want_rst_stream(1, code)
}

//go:linkname test_server_request net/http/internal/http2.testServerRequest
// test_server_request sets up an idle HTTP/2 connection and lets you
// write a single request with writeReq, and then verify that the
// *http.Request is built correctly in checkReq.
function test_server_request(mutable t: &testing::T, write_req: (&ServerTester) -> unit, check_req: (&http::Request) -> unit) {
    let got_req = Channel<boolean>::new(1)
    let mutable st = new_server_tester(t, function(w: http::ResponseWriter, r: &http::Request) {
        if r.body == nil {
            t.fatal("nil Body")
        }
        check_req(r)
        got_req.send(true)
    })
    defer st.close()
    st.greet()
    write_req(st)
    got_req.receive()
}

//go:linkname get_slash net/http/internal/http2.getSlash
function get_slash(mutable st: &ServerTester) {
    st.bodyless_req1()
}

//go:linkname test_server_response_no_data net/http/internal/http2.TestServer_Response_NoData
export function test_server_response_no_data(t: &testing::T) {
    synctest::test(t, test_server_response_no_data_inner)
}

//go:linkname test_server_response_no_data_inner net/http/internal/http2.testServer_Response_NoData
function test_server_response_no_data_inner(t: &testing::T) {
    test_server_response(t, function(w: http::ResponseWriter, r: &http::Request) -> Error {
        return nil
    }, function(mutable st: &ServerTester) {
        get_slash(st)
        st.test_conn_framer.want_headers(WantHeader { stream_id: 1, end_stream: true })
    })
}

//go:linkname test_server_response_no_data_header_foo_bar net/http/internal/http2.TestServer_Response_NoData_Header_FooBar
export function test_server_response_no_data_header_foo_bar(t: &testing::T) {
    synctest::test(t, test_server_response_no_data_header_foo_bar_inner)
}

//go:linkname test_server_response_no_data_header_foo_bar_inner net/http/internal/http2.testServer_Response_NoData_Header_FooBar
function test_server_response_no_data_header_foo_bar_inner(t: &testing::T) {
    test_server_response(t, function(w: http::ResponseWriter, r: &http::Request) -> Error {
        w.header().set("Foo-Bar", "some-value")
        return nil
    }, function(mutable st: &ServerTester) {
        get_slash(st)
        st.test_conn_framer.want_headers(WantHeader { stream_id: 1, end_stream: true, header: { ":status": ["200"], "foo-bar": ["some-value"], "content-length": ["0"] } })
    })
}

//go:linkname test_server_ignores_content_length_sign_when_writing_chunks net/http/internal/http2.TestServerIgnoresContentLengthSignWhenWritingChunks
// Reject content-length headers containing a sign.
// See https://golang.org/issue/39017
export function test_server_ignores_content_length_sign_when_writing_chunks(t: &testing::T) {
    synctest::test(t, test_server_ignores_content_length_sign_when_writing_chunks_inner)
}

//go:linkname test_server_ignores_content_length_sign_when_writing_chunks_inner net/http/internal/http2.testServerIgnoresContentLengthSignWhenWritingChunks
function test_server_ignores_content_length_sign_when_writing_chunks_inner(t: &testing::T) {
    let tests: [struct { name: string, cl: string, want_cl: string }] = [
        struct { name: string, cl: string, want_cl: string } { name: "proper content-length", cl: "3", want_cl: "3" },
        struct { name: string, cl: string, want_cl: string } { name: "ignore cl with plus sign", cl: "+3", want_cl: "0" },
        struct { name: string, cl: string, want_cl: string } { name: "ignore cl with minus sign", cl: "-3", want_cl: "0" },
        struct { name: string, cl: string, want_cl: string } { name: "max int64, for safe uint64->int64 conversion", cl: "9223372036854775807", want_cl: "9223372036854775807" },
        struct { name: string, cl: string, want_cl: string } { name: "overflows int64, so ignored", cl: "9223372036854775808", want_cl: "0" }
    ]
    for tt in tests {
        test_server_response(t, function(w: http::ResponseWriter, r: &http::Request) -> Error {
            w.header().set("content-length", tt.cl)
            return nil
        }, function(mutable st: &ServerTester) {
            get_slash(st)
            st.test_conn_framer.want_headers(WantHeader { stream_id: 1, end_stream: true, header: { ":status": ["200"], "content-length": [tt.want_cl] } })
        })
    }
}

//go:linkname test_server_rejects_content_length_with_sign_new_requests net/http/internal/http2.TestServerRejectsContentLengthWithSignNewRequests
// Reject content-length headers containing a sign.
// See https://golang.org/issue/39017
export function test_server_rejects_content_length_with_sign_new_requests(t: &testing::T) {
    let tests: [struct { name: string, cl: string, want_cl: int64 }] = [
        struct { name: string, cl: string, want_cl: int64 } { name: "proper content-length", cl: "3", want_cl: 3 },
        struct { name: string, cl: string, want_cl: int64 } { name: "ignore cl with plus sign", cl: "+3", want_cl: 0 },
        struct { name: string, cl: string, want_cl: int64 } { name: "ignore cl with minus sign", cl: "-3", want_cl: 0 },
        struct { name: string, cl: string, want_cl: int64 } { name: "max int64, for safe uint64->int64 conversion", cl: "9223372036854775807", want_cl: 9223372036854775807 },
        struct { name: string, cl: string, want_cl: int64 } { name: "overflows int64, so ignored", cl: "9223372036854775808", want_cl: 0 }
    ]
    for tt in tests {
        synctest_subtest(t, tt.name, function(mutable t: &testing::T) {
            let write_req = function(mutable st: &ServerTester) {
                st.test_conn_framer.write_headers(HeadersFrameParam {
                    stream_id: 1,
                    block_fragment: st.encode_header("content-length", tt.cl),
                    end_stream: false,
                    end_headers: true,
                })
                st.test_conn_framer.write_data(1, false, "" as [byte])
            }
            let check_req = function(r: &http::Request) {
                if r.content_length != tt.want_cl {
                    t.fatalf("Got: %d\nWant: %d", r.content_length, tt.want_cl)
                }
            }
            test_server_request(t, write_req, check_req)
        })
    }
}

//go:linkname test_server_content_length_duplicates net/http/internal/http2.TestServerContentLengthDuplicates
export function test_server_content_length_duplicates(t: &testing::T) {
    let tests: [struct { name: string, cl_values: [string], want_ok: boolean }] = [struct { name: string, cl_values: [string], want_ok: boolean } { name: "single value", cl_values: ["123"], want_ok: true }, struct { name: string, cl_values: [string], want_ok: boolean } { name: "identical duplicate values", cl_values: ["123", "123", "123"], want_ok: true }, struct { name: string, cl_values: [string], want_ok: boolean } { name: "identical duplicate values with extra whitespace", cl_values: ["123", " 123", "123"], want_ok: false }, struct { name: string, cl_values: [string], want_ok: boolean } { name: "different duplicate values", cl_values: ["123", "321", "123"], want_ok: false }]
    for tt in tests {
        synctest_subtest(t, tt.name, function(t: &testing::T) {
            let mutable st = new_server_tester(t, function(w: http::ResponseWriter, r: &http::Request) {
                w.write_header(200)
            })
            defer st.close()
            st.greet()
            let mutable headers = [":method", "GET"]
            for val in tt.cl_values {
                headers = headers.appending_all(["content-length", val])
            }
            st.test_conn_framer.write_headers(HeadersFrameParam { stream_id: 1, block_fragment: st.encode_header(headers...), end_stream: false, end_headers: true })
            if tt.want_ok {
                st.test_conn_framer.want_headers(WantHeader { stream_id: 1, end_stream: true, header: { ":status": ["200"] } })
            } else {
                st.test_conn_framer.want_rst_stream(1, ERR_CODE_PROTOCOL)
            }
        })
    }
}

//go:linkname test_server_response_data_sniff_doesnt_override net/http/internal/http2.TestServer_Response_Data_Sniff_DoesntOverride
export function test_server_response_data_sniff_doesnt_override(t: &testing::T) {
    synctest::test(t, test_server_response_data_sniff_doesnt_override_inner)
}

//go:linkname test_server_response_data_sniff_doesnt_override_inner net/http/internal/http2.testServer_Response_Data_Sniff_DoesntOverride
function test_server_response_data_sniff_doesnt_override_inner(t: &testing::T) {
    const MSG = "<html>this is HTML."
    test_server_response(t, function(w: http::ResponseWriter, r: &http::Request) -> Error {
        w.header().set("Content-Type", "foo/bar")
        io::write_string(w, MSG)
        return nil
    }, function(mutable st: &ServerTester) {
        get_slash(st)
        st.test_conn_framer.want_headers(WantHeader { stream_id: 1, end_stream: false, header: { ":status": ["200"], "content-type": ["foo/bar"], "content-length": [strconv::itoa(MSG.length())] } })
        st.test_conn_framer.want_data(WantData { stream_id: 1, end_stream: true, data: MSG as [byte] })
    })
}

//go:linkname test_server_response_transfer_encoding_chunked net/http/internal/http2.TestServer_Response_TransferEncoding_chunked
export function test_server_response_transfer_encoding_chunked(t: &testing::T) {
    synctest::test(t, test_server_response_transfer_encoding_chunked_inner)
}

//go:linkname test_server_response_transfer_encoding_chunked_inner net/http/internal/http2.testServer_Response_TransferEncoding_chunked
function test_server_response_transfer_encoding_chunked_inner(t: &testing::T) {
    const MSG = "hi"
    test_server_response(t, function(w: http::ResponseWriter, r: &http::Request) -> Error {
        w.header().set("Transfer-Encoding", "chunked")
        io::write_string(w, MSG)
        return nil
    }, function(mutable st: &ServerTester) {
        get_slash(st)
        st.test_conn_framer.want_headers(WantHeader { stream_id: 1, end_stream: false, header: {
            ":status": ["200"],
            "content-type": ["text/plain; charset=utf-8"],
            "content-length": [strconv::itoa(MSG.length())],
        } })
    })
}

//go:linkname test_server_response_data_ignore_header_after_write_after net/http/internal/http2.TestServer_Response_Data_IgnoreHeaderAfterWrite_After
// Header accessed only after the initial write.
export function test_server_response_data_ignore_header_after_write_after(t: &testing::T) {
    synctest::test(t, test_server_response_data_ignore_header_after_write_after_inner)
}

//go:linkname test_server_response_data_ignore_header_after_write_after_inner net/http/internal/http2.testServer_Response_Data_IgnoreHeaderAfterWrite_After
function test_server_response_data_ignore_header_after_write_after_inner(t: &testing::T) {
    const MSG = "<html>this is HTML."
    test_server_response(t, function(w: http::ResponseWriter, r: &http::Request) -> Error {
        io::write_string(w, MSG)
        w.header().set("foo", "should be ignored")
        return nil
    }, function(mutable st: &ServerTester) {
        get_slash(st)
        st.test_conn_framer.want_headers(WantHeader { stream_id: 1, end_stream: false, header: {
            ":status": ["200"],
            "content-type": ["text/html; charset=utf-8"],
            "content-length": [strconv::itoa(MSG.length())],
        } })
    })
}

//go:linkname test_server_response_data_ignore_header_after_write_overwrite net/http/internal/http2.TestServer_Response_Data_IgnoreHeaderAfterWrite_Overwrite
// Header accessed before the initial write and later mutated.
export function test_server_response_data_ignore_header_after_write_overwrite(t: &testing::T) {
    synctest::test(t, test_server_response_data_ignore_header_after_write_overwrite_inner)
}

//go:linkname test_server_response_data_ignore_header_after_write_overwrite_inner net/http/internal/http2.testServer_Response_Data_IgnoreHeaderAfterWrite_Overwrite
function test_server_response_data_ignore_header_after_write_overwrite_inner(t: &testing::T) {
    const MSG = "<html>this is HTML."
    test_server_response(t, function(w: http::ResponseWriter, r: &http::Request) -> Error {
        w.header().set("foo", "proper value")
        io::write_string(w, MSG)
        w.header().set("foo", "should be ignored")
        return nil
    }, function(mutable st: &ServerTester) {
        get_slash(st)
        st.test_conn_framer.want_headers(WantHeader { stream_id: 1, end_stream: false, header: {
            ":status": ["200"],
            "foo": ["proper value"],
            "content-type": ["text/html; charset=utf-8"],
            "content-length": [strconv::itoa(MSG.length())],
        } })
    })
}

//go:linkname test_server_response_data_sniff_len_type net/http/internal/http2.TestServer_Response_Data_SniffLenType
export function test_server_response_data_sniff_len_type(t: &testing::T) {
    synctest::test(t, test_server_response_data_sniff_len_type_inner)
}

//go:linkname test_server_response_data_sniff_len_type_inner net/http/internal/http2.testServer_Response_Data_SniffLenType
function test_server_response_data_sniff_len_type_inner(t: &testing::T) {
    const MSG = "<html>this is HTML."
    test_server_response(t, function(w: http::ResponseWriter, r: &http::Request) -> Error {
        io::write_string(w, MSG)
        return nil
    }, function(mutable st: &ServerTester) {
        get_slash(st)
        st.test_conn_framer.want_headers(WantHeader { stream_id: 1, end_stream: false, header: {
            ":status": ["200"],
            "content-type": ["text/html; charset=utf-8"],
            "content-length": [strconv::itoa(MSG.length())],
        } })
        st.test_conn_framer.want_data(WantData { stream_id: 1, end_stream: true, data: MSG as [byte] })
    })
}

//go:linkname test_server_response_header_flush_mid_write net/http/internal/http2.TestServer_Response_Header_Flush_MidWrite
export function test_server_response_header_flush_mid_write(t: &testing::T) {
    synctest::test(t, test_server_response_header_flush_mid_write_inner)
}

//go:linkname test_server_response_header_flush_mid_write_inner net/http/internal/http2.testServer_Response_Header_Flush_MidWrite
function test_server_response_header_flush_mid_write_inner(t: &testing::T) {
    const MSG = "<html>this is HTML"
    const MSG2 = ", and this is the next chunk"
    test_server_response(t, function(w: http::ResponseWriter, r: &http::Request) -> Error {
        io::write_string(w, MSG)
        (assert_as<http::Flusher>(w)).flush()
        io::write_string(w, MSG2)
        return nil
    }, function(mutable st: &ServerTester) {
        get_slash(st)
        st.test_conn_framer.want_headers(WantHeader { stream_id: 1, end_stream: false, header: { ":status": ["200"], "content-type": ["text/html; charset=utf-8"] } })
        st.test_conn_framer.want_data(WantData { stream_id: 1, end_stream: false, data: MSG as [byte] })
        st.test_conn_framer.want_data(WantData { stream_id: 1, end_stream: true, data: MSG2 as [byte] })
    })
}

//go:linkname test_server_response_large_write net/http/internal/http2.TestServer_Response_LargeWrite
export function test_server_response_large_write(t: &testing::T) {
    synctest::test(t, test_server_response_large_write_inner)
}

//go:linkname test_server_response_large_write_inner net/http/internal/http2.testServer_Response_LargeWrite
function test_server_response_large_write_inner(mutable t: &testing::T) {
    const SIZE = 1 << 20
    const MAX_FRAME_SIZE = 16 << 10
    test_server_response(t, function(w: http::ResponseWriter, r: &http::Request) -> Error {
        let (n, err) = w.write(bytes::repeat("a" as [byte], SIZE))
        if err != nil {
            return fmt::errorf("Write error: %v", err)
        }
        if n != SIZE {
            return fmt::errorf("wrong size %d from Write", n)
        }
        return nil
    }, function(mutable st: &ServerTester) {
        {
            let err = st.test_conn_framer.fr.write_settings(Setting { id: SETTING_INITIAL_WINDOW_SIZE, val: 0 }, Setting { id: SETTING_MAX_FRAME_SIZE, val: MAX_FRAME_SIZE })
            if err != nil {
                t.fatal(err)
            }
        }
        st.test_conn_framer.want_settings_ack()
        get_slash(st)
        {
            let err = st.test_conn_framer.fr.write_window_update(1, SIZE)
            if err != nil {
                t.fatal(err)
            }
        }
        {
            let err = st.test_conn_framer.fr.write_window_update(0, SIZE)
            if err != nil {
                t.fatal(err)
            }
        }
        st.test_conn_framer.want_headers(WantHeader { stream_id: 1, end_stream: false, header: { ":status": ["200"], "content-type": ["text/plain; charset=utf-8"] } })
        let mutable bytes: integer = 0
        let mutable frames: integer = 0
        loop {
            let mutable df = read_frame<&DataFrame>(t, st)
            bytes += df.data().length()
            frames += 1
            for b in df.data() {
                if b != 'a' {
                    t.fatal("non-'a' byte seen in DATA")
                }
            }
            if df.stream_ended() {
                break
            }
        }
        if bytes != SIZE {
            t.errorf("Got %d bytes; want %d", bytes, SIZE)
        }
        {
            let want = (SIZE / MAX_FRAME_SIZE) as integer
            if frames < want or frames > want * 2 {
                t.errorf("Got %d frames; want %d", frames, SIZE)
            }
        }
    })
}

//go:linkname test_server_response_large_write_flow_controlled net/http/internal/http2.TestServer_Response_LargeWrite_FlowControlled
// Test that the handler can't write more than the client allows
export function test_server_response_large_write_flow_controlled(t: &testing::T) {
    synctest::test(t, test_server_response_large_write_flow_controlled_inner)
}

//go:linkname test_server_response_large_write_flow_controlled_inner net/http/internal/http2.testServer_Response_LargeWrite_FlowControlled
function test_server_response_large_write_flow_controlled_inner(mutable t: &testing::T) {
    let reads = [123, 1, 13, 127]
    let mutable size = 0
    for n in reads {
        size += n
    }
    test_server_response(t, function(w: http::ResponseWriter, r: &http::Request) -> Error {
        (assert_as<http::Flusher>(w)).flush()
        let (n, err) = w.write(bytes::repeat("a" as [byte], size))
        if err != nil {
            return fmt::errorf("Write error: %v", err)
        }
        if n != size {
            return fmt::errorf("wrong size %d from Write", n)
        }
        return nil
    }, function(mutable st: &ServerTester) {
        {
            let err = st.test_conn_framer.fr.write_settings(Setting { id: SETTING_INITIAL_WINDOW_SIZE, val: reads[0] as uint32 })
            if err != nil {
                t.fatal(err)
            }
        }
        st.test_conn_framer.want_settings_ack()
        get_slash(st)
        st.test_conn_framer.want_headers(WantHeader { stream_id: 1, end_stream: false })
        st.test_conn_framer.want_data(WantData { stream_id: 1, end_stream: false, size: reads[0] })
        for (i, quota) in reads[1..] {
            {
                let err = st.test_conn_framer.fr.write_window_update(1, quota as uint32)
                if err != nil {
                    t.fatal(err)
                }
            }
            st.test_conn_framer.want_data(WantData { stream_id: 1, end_stream: i == reads[1..].length() - 1, size: quota })
        }
    })
}

//go:linkname test_server_response_rst_unblocks_large_write net/http/internal/http2.TestServer_Response_RST_Unblocks_LargeWrite
// Test that the handler blocked in a Write is unblocked if the server sends a RST_STREAM.
export function test_server_response_rst_unblocks_large_write(t: &testing::T) {
    synctest::test(t, test_server_response_rst_unblocks_large_write_inner)
}

//go:linkname test_server_response_rst_unblocks_large_write_inner net/http/internal/http2.testServer_Response_RST_Unblocks_LargeWrite
function test_server_response_rst_unblocks_large_write_inner(mutable t: &testing::T) {
    const SIZE = 1 << 20
    const MAX_FRAME_SIZE = 16 << 10
    test_server_response(t, function(w: http::ResponseWriter, r: &http::Request) -> Error {
        (assert_as<http::Flusher>(w)).flush()
        let (_, err) = w.write(bytes::repeat("a" as [byte], SIZE))
        if err == nil {
            return errors::new("unexpected nil error from Write in handler")
        }
        return nil
    }, function(mutable st: &ServerTester) {
        {
            let err = st.test_conn_framer.fr.write_settings(Setting { id: SETTING_INITIAL_WINDOW_SIZE, val: 0 }, Setting { id: SETTING_MAX_FRAME_SIZE, val: MAX_FRAME_SIZE })
            if err != nil {
                t.fatal(err)
            }
        }
        st.test_conn_framer.want_settings_ack()
        get_slash(st)
        st.test_conn_framer.want_headers(WantHeader { stream_id: 1, end_stream: false })
        {
            let err = st.test_conn_framer.fr.write_rst_stream(1, ERR_CODE_CANCEL)
            if err != nil {
                t.fatal(err)
            }
        }
    })
}

//go:linkname test_server_response_empty_data_not_flow_controlled net/http/internal/http2.TestServer_Response_Empty_Data_Not_FlowControlled
export function test_server_response_empty_data_not_flow_controlled(t: &testing::T) {
    synctest::test(t, test_server_response_empty_data_not_flow_controlled_inner)
}

//go:linkname test_server_response_empty_data_not_flow_controlled_inner net/http/internal/http2.testServer_Response_Empty_Data_Not_FlowControlled
function test_server_response_empty_data_not_flow_controlled_inner(mutable t: &testing::T) {
    test_server_response(t, function(w: http::ResponseWriter, r: &http::Request) -> Error {
        (assert_as<http::Flusher>(w)).flush()
        return nil
    }, function(mutable st: &ServerTester) {
        {
            let err = st.test_conn_framer.fr.write_settings(Setting { id: SETTING_INITIAL_WINDOW_SIZE, val: 0 })
            if err != nil {
                t.fatal(err)
            }
        }
        st.test_conn_framer.want_settings_ack()
        get_slash(st)
        st.test_conn_framer.want_headers(WantHeader { stream_id: 1, end_stream: false })
        st.test_conn_framer.want_data(WantData { stream_id: 1, end_stream: true, size: 0 })
    })
}

//go:linkname test_server_response_automatic100_continue net/http/internal/http2.TestServer_Response_Automatic100Continue
export function test_server_response_automatic100_continue(t: &testing::T) {
    synctest::test(t, test_server_response_automatic100_continue_inner)
}

//go:linkname test_server_response_automatic100_continue_inner net/http/internal/http2.testServer_Response_Automatic100Continue
function test_server_response_automatic100_continue_inner(mutable t: &testing::T) {
    const MSG = "foo"
    const REPLY = "bar"
    test_server_response(t, function(w: http::ResponseWriter, r: &http::Request) -> Error {
        {
            let v = r.header.get("Expect")
            if v != "" {
                t.errorf("Expect header = %q; want empty", v)
            }
        }
        let buf = ([byte])::with_length(MSG.length())
        {
            let (n, err) = io::read_full(r.body, buf)
            if err != nil or n != MSG.length() or buf as string != MSG {
                return fmt::errorf("ReadFull = %q, %v; want %q, nil", buf[..<n], err, MSG)
            }
        }
        let (_, err) = io::write_string(w, REPLY)
        return err
    }, function(mutable st: &ServerTester) {
        st.test_conn_framer.write_headers(HeadersFrameParam {
            stream_id: 1,
            block_fragment: st.encode_header(":method", "POST", "expect", "100-Continue"),
            end_stream: false,
            end_headers: true,
        })
        st.test_conn_framer.want_headers(WantHeader { stream_id: 1, end_stream: false, header: { ":status": ["100"] } })
        st.test_conn_framer.write_data(1, true, MSG as [byte])
        st.test_conn_framer.want_headers(WantHeader { stream_id: 1, end_stream: false, header: {
            ":status": ["200"],
            "content-type": ["text/plain; charset=utf-8"],
            "content-length": [strconv::itoa(REPLY.length())],
        } })
        st.test_conn_framer.want_data(WantData { stream_id: 1, end_stream: true, data: REPLY as [byte] })
    })
}

//go:linkname test_server_handler_write_error_on_disconnect net/http/internal/http2.TestServer_HandlerWriteErrorOnDisconnect
export function test_server_handler_write_error_on_disconnect(t: &testing::T) {
    synctest::test(t, test_server_handler_write_error_on_disconnect_inner)
}

//go:linkname test_server_handler_write_error_on_disconnect_inner net/http/internal/http2.testServer_HandlerWriteErrorOnDisconnect
function test_server_handler_write_error_on_disconnect_inner(t: &testing::T) {
    let errc = Channel<Error>::new(1)
    test_server_response(t, function(w: http::ResponseWriter, r: &http::Request) -> Error {
        let p = "some data.\n" as [byte]
        loop {
            let (_, err) = w.write(p)
            if err != nil {
                errc.send(err)
                return nil
            }
        }
    }, function(mutable st: &ServerTester) {
        st.test_conn_framer.write_headers(HeadersFrameParam { stream_id: 1, block_fragment: st.encode_header(), end_stream: false, end_headers: true })
        st.test_conn_framer.want_headers(WantHeader { stream_id: 1, end_stream: false })
        st.cc.close()
        _ = errc.receive()
    })
}

//go:linkname test_server_rejects_too_many_streams net/http/internal/http2.TestServer_Rejects_Too_Many_Streams
export function test_server_rejects_too_many_streams(t: &testing::T) {
    synctest::test(t, test_server_rejects_too_many_streams_inner)
}

//go:linkname test_server_rejects_too_many_streams_inner net/http/internal/http2.testServer_Rejects_Too_Many_Streams
function test_server_rejects_too_many_streams_inner(mutable t: &testing::T) {
    let mutable st = new_server_tester(t, nil)
    st.greet()
    let mutable next_stream_id = 1 as uint32
    let stream_id = function() -> uint32 {
        defer function() {
            next_stream_id += 2
        }()
        return next_stream_id
    }
    let send_req = function(id: uint32) {
        st.test_conn_framer.write_headers(HeadersFrameParam {
            stream_id: id,
            block_fragment: st.encode_header(":path", fmt::sprintf("/%v", id)),
            end_stream: true,
            end_headers: true,
        })
    }
    let mutable calls: [&ServerHandlerCall] = nil
    for _ in default_max_streams {
        send_req(stream_id())
        calls = calls.appending(st.next_handler_call())
    }
    let reject_id = stream_id()
    let header_block = st.encode_header(":path", fmt::sprintf("/%v", reject_id))
    let frag1 = header_block[..<3]
    let frag2 = header_block[3..]
    st.test_conn_framer.write_headers(HeadersFrameParam { stream_id: reject_id, block_fragment: frag1, end_stream: true, end_headers: false })
    {
        let err = st.test_conn_framer.fr.write_continuation(reject_id, true, frag2)
        if err != nil {
            t.fatal(err)
        }
    }
    st.sync()
    st.test_conn_framer.want_rst_stream(reject_id, ERR_CODE_PROTOCOL)
    calls[0].exit()
    st.sync()
    st.test_conn_framer.want_headers(WantHeader { stream_id: 1, end_stream: true })
    let good_id = stream_id()
    send_req(good_id)
    let call = st.next_handler_call()
    {
        let got = call.req.url.path
        let want = fmt::sprintf("/%d", good_id)
        if got != want {
            t.errorf("Got request for %q, want %q", got, want)
        }
    }
}

//go:linkname test_server_response_many_headers_with_continuation net/http/internal/http2.TestServer_Response_ManyHeaders_With_Continuation
// So many response headers that the server needs to use CONTINUATION frames:
export function test_server_response_many_headers_with_continuation(t: &testing::T) {
    synctest::test(t, test_server_response_many_headers_with_continuation_inner)
}

//go:linkname test_server_response_many_headers_with_continuation_inner net/http/internal/http2.testServer_Response_ManyHeaders_With_Continuation
function test_server_response_many_headers_with_continuation_inner(mutable t: &testing::T) {
    test_server_response(t, function(w: http::ResponseWriter, r: &http::Request) -> Error {
        let h = w.header()
        for i in 0..<5000 {
            h.set(fmt::sprintf("x-header-%d", i), fmt::sprintf("x-value-%d", i))
        }
        return nil
    }, function(st: &ServerTester) {
        get_slash(st)
        let mutable hf = read_frame<&HeadersFrame>(t, st)
        if hf.headers_ended() {
            t.fatal("got unwanted END_HEADERS flag")
        }
        let mutable n = 0
        loop {
            n += 1
            let mutable cf = read_frame<&ContinuationFrame>(t, st)
            if cf.headers_ended() {
                break
            }
        }
        if n < 5 {
            t.errorf("Only got %d CONTINUATION frames; expected 5+ (currently 6)", n)
        }
    })
}

//go:linkname test_server_no_crash_handler_close_then_client_close net/http/internal/http2.TestServer_NoCrash_HandlerClose_Then_ClientClose
// This previously crashed (reported by Mathieu Lonjaret as observed
// while using Camlistore) because we got a DATA frame from the client
// after the handler exited and our logic at the time was wrong,
// keeping a stream in the map in stateClosed, which tickled an
// invariant check later when we tried to remove that stream (via
// defer sc.closeAllStreamsOnConnClose) when the serverConn serve loop
// ended.
export function test_server_no_crash_handler_close_then_client_close(t: &testing::T) {
    synctest::test(t, test_server_no_crash_handler_close_then_client_close_inner)
}

//go:linkname test_server_no_crash_handler_close_then_client_close_inner net/http/internal/http2.testServer_NoCrash_HandlerClose_Then_ClientClose
function test_server_no_crash_handler_close_then_client_close_inner(mutable t: &testing::T) {
    test_server_response(t, function(w: http::ResponseWriter, r: &http::Request) -> Error {
        return nil
    }, function(mutable st: &ServerTester) {
        st.test_conn_framer.write_headers(HeadersFrameParam { stream_id: 1, block_fragment: st.encode_header(), end_stream: false, end_headers: true })
        st.test_conn_framer.want_headers(WantHeader { stream_id: 1, end_stream: true })
        st.test_conn_framer.want_rst_stream(1, ERR_CODE_NO)
        st.test_conn_framer.write_data(1, true, "foo" as [byte])
        st.test_conn_framer.want_rst_stream(1, ERR_CODE_STREAM_CLOSED)
        st.want_conn_flow_control_consumed(0)
        let mutable pan_mu = sync::Mutex {}
        let mutable panic_val: any = nil
        set_test_hook_on_panic(t, function(sc: &ServerConn, pv: any) -> boolean {
            pan_mu.lock()
            panic_val = pv
            pan_mu.unlock()
            return true
        })
        st.cc.close()
        synctest::wait()
        pan_mu.lock()
        let got = panic_val
        pan_mu.unlock()
        if got != nil {
            t.errorf("Got panic: %v", got)
        }
    })
}

//go:linkname test_server_rejects_tls10 net/http/internal/http2.TestServer_Rejects_TLS10
export function test_server_rejects_tls10(t: &testing::T) {
    test_reject_tls(t, tls::VERSION_TLS10)
}

//go:linkname test_server_rejects_tls11 net/http/internal/http2.TestServer_Rejects_TLS11
export function test_server_rejects_tls11(t: &testing::T) {
    test_reject_tls(t, tls::VERSION_TLS11)
}

//go:linkname test_reject_tls net/http/internal/http2.testRejectTLS
function test_reject_tls(t: &testing::T, version: uint16) {
    synctest::test(t, function(t: &testing::T) {
        let mutable st = new_server_tester(t, nil, function(mutable state: &tls::ConnectionState) {
            state.version = version
        })
        defer st.close()
        st.test_conn_framer.want_go_away(0, ERR_CODE_INADEQUATE_SECURITY)
    })
}

//go:linkname test_server_rejects_tls_bad_cipher net/http/internal/http2.TestServer_Rejects_TLSBadCipher
export function test_server_rejects_tls_bad_cipher(t: &testing::T) {
    synctest::test(t, test_server_rejects_tls_bad_cipher_inner)
}

//go:linkname test_server_rejects_tls_bad_cipher_inner net/http/internal/http2.testServer_Rejects_TLSBadCipher
function test_server_rejects_tls_bad_cipher_inner(t: &testing::T) {
    let mutable st = new_server_tester(t, nil, function(mutable state: &tls::ConnectionState) {
        state.version = tls::VERSION_TLS12
        state.cipher_suite = tls::TLS_RSA_WITH_RC4_128_SHA
    })
    defer st.close()
    st.test_conn_framer.want_go_away(0, ERR_CODE_INADEQUATE_SECURITY)
}

//go:linkname test_server_advertises_common_cipher net/http/internal/http2.TestServer_Advertises_Common_Cipher
export function test_server_advertises_common_cipher(t: &testing::T) {
    synctest::test(t, test_server_advertises_common_cipher_inner)
}

//go:linkname test_server_advertises_common_cipher_inner net/http/internal/http2.testServer_Advertises_Common_Cipher
function test_server_advertises_common_cipher_inner(mutable t: &testing::T) {
    let ts = new_test_server(t, function(w: http::ResponseWriter, r: &http::Request) {
    }, function(mutable srv: &http::Server) {
        srv.tls_config = nil
    })
    // Have the client only support the one required by the spec.
    const REQUIRED_SUITE = tls::TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256
    let mutable tls_config = tls_config_insecure.clone()
    tls_config.max_version = tls::VERSION_TLS12
    tls_config.cipher_suites = [REQUIRED_SUITE]
    let mutable tr = &http::Transport { tls_client_config: tls_config, protocols: protocols("h2") }
    defer tr.close_idle_connections()
    let (req, mutable err) = http::new_request("GET", ts.url, nil)
    if err != nil {
        t.fatal(err)
    }
    let mutable res: &http::Response = nil
    (res, err) = tr.round_trip(req)
    if err != nil {
        t.fatal(err)
    }
    res.body.close()
}

//go:linkname test_server_response net/http/internal/http2.testServerResponse
// test_server_response sets up an idle HTTP/2 connection. The client function should
// write a single request that must be handled by the handler.
function test_server_response(mutable t: &testing::T, handler: (http::ResponseWriter, &http::Request) -> Error, client: (&ServerTester) -> unit) {
    let errc = Channel<Error>::new(1)
    let mutable st = new_server_tester(t, function(w: http::ResponseWriter, r: &http::Request) {
        if r.body == nil {
            t.fatal("nil Body")
        }
        let err = handler(w, r)
        wait race {
            errc.send(err) => {
            }
            _ => {
                t.errorf("unexpected duplicate request")
            }
        }
    })
    defer st.close()
    st.greet()
    client(st)
    {
        let err = errc.receive()
        if err != nil {
            t.fatalf("Error in handler: %v", err)
        }
    }
}

//go:linkname read_body_handler net/http/internal/http2.readBodyHandler
// read_body_handler returns an http Handler func that reads want.length()
// bytes from r.Body and fails t if the contents read were not
// the value of want.
function read_body_handler(mutable t: &testing::T, want: string) -> (http::ResponseWriter, &http::Request) -> unit {
    return function(w: http::ResponseWriter, r: &http::Request) {
        let buf = ([byte])::with_length(want.length())
        let (_, err) = io::read_full(r.body, buf)
        if err != nil {
            t.error(err)
            return
        }
        if buf as string != want {
            t.errorf("read %q; want %q", buf, want)
        }
    }
}

//go:linkname test_server_max_decoder_header_table_size net/http/internal/http2.TestServer_MaxDecoderHeaderTableSize
export function test_server_max_decoder_header_table_size(t: &testing::T) {
    synctest::test(t, test_server_max_decoder_header_table_size_inner)
}

//go:linkname test_server_max_decoder_header_table_size_inner net/http/internal/http2.testServer_MaxDecoderHeaderTableSize
function test_server_max_decoder_header_table_size_inner(mutable t: &testing::T) {
    let want_header_table_size = (initial_header_table_size * 2) as uint32
    let mutable st = new_server_tester(t, function(w: http::ResponseWriter, r: &http::Request) {
    }, function(mutable h2: &http::HTTP2Config) {
        h2.max_decoder_header_table_size = want_header_table_size as integer
    })
    defer st.close()
    let mutable adv_header_table_size: &uint32 = nil
    st.greet_and_check_settings(function(mutable s: Setting) -> Error {
        when s.id is {
            SETTING_HEADER_TABLE_SIZE => {
                adv_header_table_size = &s.val
            }
        }
        return nil
    })
    if adv_header_table_size == nil {
        t.errorf("server didn't advertise a header table size")
    } else {
        {
            let got = *adv_header_table_size
            let want = want_header_table_size
            if got != want {
                t.errorf("server advertised a header table size of %d, want %d", got, want)
            }
        }
    }
}

//go:linkname test_server_max_encoder_header_table_size net/http/internal/http2.TestServer_MaxEncoderHeaderTableSize
export function test_server_max_encoder_header_table_size(t: &testing::T) {
    synctest::test(t, test_server_max_encoder_header_table_size_inner)
}

//go:linkname test_server_max_encoder_header_table_size_inner net/http/internal/http2.testServer_MaxEncoderHeaderTableSize
function test_server_max_encoder_header_table_size_inner(mutable t: &testing::T) {
    let want_header_table_size = (initial_header_table_size / 2) as uint32
    let mutable st = new_server_tester(t, function(w: http::ResponseWriter, r: &http::Request) {
    }, function(mutable h2: &http::HTTP2Config) {
        h2.max_encoder_header_table_size = want_header_table_size as integer
    })
    defer st.close()
    st.greet()
    {
        let got = st.sc.test_hpack_encoder().max_dynamic_table_size()
        let want = want_header_table_size
        if got != want {
            t.errorf("server encoder is using a header table size of %d, want %d", got, want)
        }
    }
}

//go:linkname test_server_header_table_size_during_write net/http/internal/http2.TestServer_HeaderTableSizeDuringWrite
// test_server_header_table_size_during_write tests that a
// SETTINGS_HEADER_TABLE_SIZE change from the client is not applied to the
// server's HPACK encoder while a frame write, which may be using the encoder
// on another task, is in progress.
export function test_server_header_table_size_during_write(t: &testing::T) {
    synctest::test(t, test_server_header_table_size_during_write_inner)
}

//go:linkname test_server_header_table_size_during_write_inner net/http/internal/http2.testServer_HeaderTableSizeDuringWrite
function test_server_header_table_size_during_write_inner(mutable t: &testing::T) {
    let mutable st = new_server_tester(t, function(w: http::ResponseWriter, r: &http::Request) {
    })
    defer st.close()
    st.greet()
    let enc = st.sc.test_hpack_encoder()
    (assert_as<&SynctestNetConn>((assert_as<&tls::Conn>(st.cc)).net_conn())).set_read_buffer_size(0)
    st.bodyless_req1()
    synctest::wait()
    st.test_conn_framer.write_settings(Setting { id: SETTING_HEADER_TABLE_SIZE, val: 0 })
    st.test_conn_framer.write_settings(Setting { id: SETTING_HEADER_TABLE_SIZE, val: 2048 })
    synctest::wait()
    {
        let got = enc.max_dynamic_table_size()
        let want = initial_header_table_size as uint32
        if got != want {
            t.errorf("during frame write: encoder header table size = %d, want %d", got, want)
        }
    }
    (assert_as<&SynctestNetConn>((assert_as<&tls::Conn>(st.cc)).net_conn())).set_read_buffer_size(math::MAX_INT)
    st.test_conn_framer.want_headers(WantHeader { stream_id: 1, end_stream: true })
    st.test_conn_framer.want_settings_ack()
    st.test_conn_framer.write_headers(HeadersFrameParam { stream_id: 3, block_fragment: st.encode_header(), end_stream: true, end_headers: true })
    synctest::wait()
    let mutable hf = read_frame<&HeadersFrame>(t, st)
    if hf.frame_header.stream_id != 3 {
        t.fatalf("got HEADERS for stream %d, want stream 3", hf.frame_header.stream_id)
    }
    let mutable want = bytes::Buffer {}
    let mutable want_enc = hpack::new_encoder(&want)
    want_enc.set_max_dynamic_table_size(0)
    want_enc.set_max_dynamic_table_size(2048)
    want_enc.write_field(hpack::HeaderField { name: ":status", value: "200" })
    {
        let got = hf.header_block_fragment()
        if not bytes::has_prefix(got, want.bytes()) {
            t.errorf("stream 3 header block = %x, want prefix %x", got, want.bytes())
        }
    }
    {
        let got = enc.max_dynamic_table_size()
        let want = 2048 as uint32
        if got != want {
            t.errorf("after frame write: encoder header table size = %d, want %d", got, want)
        }
    }
}

//go:linkname test_server_do_s_max_header_list_size net/http/internal/http2.TestServerDoS_MaxHeaderListSize
// Issue 12843
export function test_server_do_s_max_header_list_size(t: &testing::T) {
    synctest::test(t, test_server_do_s_max_header_list_size_inner)
}

//go:linkname test_server_do_s_max_header_list_size_inner net/http/internal/http2.testServerDoS_MaxHeaderListSize
function test_server_do_s_max_header_list_size_inner(mutable t: &testing::T) {
    let mutable st = new_server_tester(t, function(w: http::ResponseWriter, r: &http::Request) {
    })
    defer st.close()
    let mutable frame_size = default_max_read_frame_size
    let mutable adv_header_list_size: &uint32 = nil
    st.greet_and_check_settings(function(mutable s: Setting) -> Error {
        when s.id is {
            SETTING_MAX_FRAME_SIZE => {
                if s.val < min_max_frame_size {
                    frame_size = min_max_frame_size
                } else if s.val > max_frame_size {
                    frame_size = max_frame_size
                } else {
                    frame_size = s.val as integer
                }
            }
            SETTING_MAX_HEADER_LIST_SIZE => {
                adv_header_list_size = &s.val
            }
        }
        return nil
    })
    if adv_header_list_size == nil {
        t.errorf("server didn't advertise a max header list size")
    } else if *adv_header_list_size == 0 {
        t.errorf("server advertised a max header list size of 0")
    }
    st.encode_header_field(":method", "GET")
    st.encode_header_field(":path", "/")
    st.encode_header_field(":scheme", "https")
    let cookie = strings::repeat("*", 4058)
    st.encode_header_field("cookie", cookie)
    st.test_conn_framer.write_headers(HeadersFrameParam { stream_id: 1, block_fragment: st.header_buf.bytes(), end_stream: true, end_headers: false })
    st.header_buf.reset()
    st.encode_header_field("cookie", cookie)
    // Now send 1MB of it.
    const SIZE = 1 << 20
    let mutable b = bytes::repeat(st.header_buf.bytes(), SIZE / st.header_buf.len())
    while b.length() > 0 {
        let mutable chunk = b
        if chunk.length() > frame_size {
            chunk = chunk[..<frame_size]
        }
        b = b[chunk.length()..]
        st.test_conn_framer.fr.write_continuation(1, b.length() == 0, chunk)
    }
    st.test_conn_framer.want_headers(WantHeader { stream_id: 1, end_stream: false, header: { ":status": ["431"], "content-type": ["text/html; charset=utf-8"], "content-length": ["63"] } })
}

//go:linkname test_server_response_stream_with_missing_trailer net/http/internal/http2.TestServer_Response_Stream_With_Missing_Trailer
export function test_server_response_stream_with_missing_trailer(t: &testing::T) {
    synctest::test(t, test_server_response_stream_with_missing_trailer_inner)
}

//go:linkname test_server_response_stream_with_missing_trailer_inner net/http/internal/http2.testServer_Response_Stream_With_Missing_Trailer
function test_server_response_stream_with_missing_trailer_inner(t: &testing::T) {
    test_server_response(t, function(w: http::ResponseWriter, r: &http::Request) -> Error {
        w.header().set("Trailer", "test-trailer")
        return nil
    }, function(mutable st: &ServerTester) {
        get_slash(st)
        st.test_conn_framer.want_headers(WantHeader { stream_id: 1, end_stream: false })
        st.test_conn_framer.want_data(WantData { stream_id: 1, end_stream: true, size: 0 })
    })
}

//go:linkname test_compression_error_on_write net/http/internal/http2.TestCompressionErrorOnWrite
export function test_compression_error_on_write(t: &testing::T) {
    synctest::test(t, test_compression_error_on_write_inner)
}

//go:linkname test_compression_error_on_write_inner net/http/internal/http2.testCompressionErrorOnWrite
function test_compression_error_on_write_inner(mutable t: &testing::T) {
    const MAX_STR_LEN = 8 << 10
    let mutable server_config: &http::Server = nil
    let mutable st = new_server_tester(t, function(w: http::ResponseWriter, r: &http::Request) {
    }, function(s: &http::Server) {
        server_config = s
        server_config.max_header_bytes = MAX_STR_LEN
    })
    st.add_log_filter("connection error: COMPRESSION_ERROR")
    defer st.close()
    st.greet()
    let max_allowed = st.sc.test_framer_max_header_string_len()
    server_config.max_header_bytes = 1 << 20
    let mutable hbf = st.encode_header("foo", strings::repeat("a", max_allowed))
    st.test_conn_framer.write_headers(HeadersFrameParam { stream_id: 1, block_fragment: hbf, end_stream: true, end_headers: true })
    st.test_conn_framer.want_headers(WantHeader { stream_id: 1, end_stream: false, header: { ":status": ["431"], "content-type": ["text/html; charset=utf-8"], "content-length": ["63"] } })
    let mutable df = read_frame<&DataFrame>(t, st)
    if not strings::contains(df.data() as string, "HTTP Error 431") {
        t.errorf("Unexpected data body: %q", df.data())
    }
    if not df.stream_ended() {
        t.fatalf("expect data stream end")
    }
    hbf = st.encode_header("bar", strings::repeat("b", max_allowed + 1))
    st.test_conn_framer.write_headers(HeadersFrameParam { stream_id: 3, block_fragment: hbf, end_stream: true, end_headers: true })
    st.test_conn_framer.want_go_away(3, ERR_CODE_COMPRESSION)
}

//go:linkname test_compression_error_on_close net/http/internal/http2.TestCompressionErrorOnClose
export function test_compression_error_on_close(t: &testing::T) {
    synctest::test(t, test_compression_error_on_close_inner)
}

//go:linkname test_compression_error_on_close_inner net/http/internal/http2.testCompressionErrorOnClose
function test_compression_error_on_close_inner(t: &testing::T) {
    let mutable st = new_server_tester(t, function(w: http::ResponseWriter, r: &http::Request) {
    })
    st.add_log_filter("connection error: COMPRESSION_ERROR")
    defer st.close()
    st.greet()
    let mutable hbf = st.encode_header("foo", "bar")
    hbf = hbf[..<hbf.length() - 1]
    st.test_conn_framer.write_headers(HeadersFrameParam { stream_id: 1, block_fragment: hbf, end_stream: true, end_headers: true })
    st.test_conn_framer.want_go_away(1, ERR_CODE_COMPRESSION)
}

//go:linkname test_server_reads_trailers net/http/internal/http2.TestServerReadsTrailers
// test that a server handler can read trailers from a client
export function test_server_reads_trailers(t: &testing::T) {
    synctest::test(t, test_server_reads_trailers_inner)
}

//go:linkname test_server_reads_trailers_inner net/http/internal/http2.testServerReadsTrailers
function test_server_reads_trailers_inner(mutable t: &testing::T) {
    const TEST_BODY = "some test body"
    let write_req = function(mutable st: &ServerTester) {
        st.test_conn_framer.write_headers(HeadersFrameParam {
            stream_id: 1,
            block_fragment: st.encode_header("trailer", "Foo, Bar", "trailer", "Baz"),
            end_stream: false,
            end_headers: true,
        })
        st.test_conn_framer.write_data(1, false, TEST_BODY as [byte])
        st.test_conn_framer.write_headers(HeadersFrameParam {
            stream_id: 1,
            block_fragment: st.encode_header_raw("foo", "foov", "bar", "barv", "baz", "bazv", "surprise", "wasn't declared; shouldn't show up"),
            end_stream: true,
            end_headers: true,
        })
    }
    let check_req = function(r: &http::Request) {
        let want_trailer = { "Foo": nil, "Bar": nil, "Baz": nil }
        if not reflect::deep_equal(r.trailer, want_trailer) {
            t.errorf("initial Trailer = %v; want %v", r.trailer, want_trailer)
        }
        let (slurp, err) = io::read_all(r.body)
        if slurp as string != TEST_BODY {
            t.errorf("read body %q; want %q", slurp, TEST_BODY)
        }
        if err != nil {
            t.fatalf("Body slurp: %v", err)
        }
        let want_trailer_after = { "Foo": ["foov"], "Bar": ["barv"], "Baz": ["bazv"] }
        if not reflect::deep_equal(r.trailer, want_trailer_after) {
            t.errorf("final Trailer = %v; want %v", r.trailer, want_trailer_after)
        }
    }
    test_server_request(t, write_req, check_req)
}

//go:linkname test_server_writes_trailers_with_flush net/http/internal/http2.TestServerWritesTrailers_WithFlush
// test that a server handler can send trailers
export function test_server_writes_trailers_with_flush(t: &testing::T) {
    synctest::test(t, function(t: &testing::T) {
        test_server_writes_trailers(t, true)
    })
}

//go:linkname test_server_writes_trailers_without_flush net/http/internal/http2.TestServerWritesTrailers_WithoutFlush
export function test_server_writes_trailers_without_flush(t: &testing::T) {
    synctest::test(t, function(t: &testing::T) {
        test_server_writes_trailers(t, false)
    })
}

//go:linkname test_server_writes_trailers net/http/internal/http2.testServerWritesTrailers
function test_server_writes_trailers(t: &testing::T, with_flush: boolean) {
    test_server_response(t, function(w: http::ResponseWriter, r: &http::Request) -> Error {
        w.header().set("Trailer", "Server-Trailer-A, Server-Trailer-B")
        w.header().add("Trailer", "Server-Trailer-C")
        w.header().add("Trailer", "Transfer-Encoding, Content-Length, Trailer")
        w.header().set("Foo", "Bar")
        w.header().set("Content-Length", "5")
        io::write_string(w, "Hello")
        if with_flush {
            (assert_as<http::Flusher>(w)).flush()
        }
        w.header().set("Server-Trailer-A", "valuea")
        w.header().set("Server-Trailer-C", "valuec")
        w.header().set("Server-Surpise", "surprise! this isn't predeclared!")
        w.header().set("Trailer:Post-Header-Trailer", "hi1")
        w.header().set("Trailer:post-header-trailer2", "hi2")
        w.header().set("Trailer:Range", "invalid")
        w.header().set("Trailer:Foo\x01Bogus", "invalid")
        w.header().set("Transfer-Encoding", "should not be included; Forbidden by RFC 7230 4.1.2")
        w.header().set("Content-Length", "should not be included; Forbidden by RFC 7230 4.1.2")
        w.header().set("Trailer", "should not be included; Forbidden by RFC 7230 4.1.2")
        return nil
    }, function(mutable st: &ServerTester) {
        st.h1server.error_log = log::new(io::discard, "", 0)
        get_slash(st)
        st.test_conn_framer.want_headers(WantHeader { stream_id: 1, end_stream: false, header: {
            ":status": ["200"],
            "foo": ["Bar"],
            "trailer": ["Server-Trailer-A, Server-Trailer-B", "Server-Trailer-C", "Transfer-Encoding, Content-Length, Trailer"],
            "content-type": ["text/plain; charset=utf-8"],
            "content-length": ["5"],
        } })
        st.test_conn_framer.want_data(WantData { stream_id: 1, end_stream: false, data: "Hello" as [byte] })
        st.test_conn_framer.want_headers(WantHeader { stream_id: 1, end_stream: true, header: {
            "post-header-trailer": ["hi1"],
            "post-header-trailer2": ["hi2"],
            "server-trailer-a": ["valuea"],
            "server-trailer-c": ["valuec"],
        } })
    })
}

//go:linkname test_server_writes_undeclared_trailers net/http/internal/http2.TestServerWritesUndeclaredTrailers
export function test_server_writes_undeclared_trailers(t: &testing::T) {
    synctest::test(t, test_server_writes_undeclared_trailers_inner)
}

//go:linkname test_server_writes_undeclared_trailers_inner net/http/internal/http2.testServerWritesUndeclaredTrailers
function test_server_writes_undeclared_trailers_inner(mutable t: &testing::T) {
    const TRAILER = "Trailer-Header"
    const VALUE = "hi1"
    let ts = new_test_server(t, function(w: http::ResponseWriter, r: &http::Request) {
        w.header().set(http::TRAILER_PREFIX + TRAILER, VALUE)
    })
    let mutable tr = &http::Transport { tls_client_config: tls_config_insecure, protocols: protocols("h2") }
    defer tr.close_idle_connections()
    let mutable cl = &http::Client { transport: tr }
    let (resp, err) = cl.get(ts.url)
    if err != nil {
        t.fatal(err)
    }
    io::copy(io::discard, resp.body)
    resp.body.close()
    {
        let got = resp.trailer.get(TRAILER)
        let want = VALUE
        if got != want {
            t.errorf("trailer %v = %q, want %q", TRAILER, got, want)
        }
    }
}

//go:linkname test_server_doesnt_write_invalid_headers net/http/internal/http2.TestServerDoesntWriteInvalidHeaders
// validate transmitted header field names & values
// golang.org/issue/14048
export function test_server_doesnt_write_invalid_headers(t: &testing::T) {
    synctest::test(t, test_server_doesnt_write_invalid_headers_inner)
}

//go:linkname test_server_doesnt_write_invalid_headers_inner net/http/internal/http2.testServerDoesntWriteInvalidHeaders
function test_server_doesnt_write_invalid_headers_inner(t: &testing::T) {
    test_server_response(t, function(w: http::ResponseWriter, r: &http::Request) -> Error {
        w.header().add("OK1", "x")
        w.header().add("Bad:Colon", "x")
        w.header().add("Bad1\x00", "x")
        w.header().add("Bad2", "x\x00y")
        return nil
    }, function(mutable st: &ServerTester) {
        get_slash(st)
        st.test_conn_framer.want_headers(WantHeader { stream_id: 1, end_stream: true, header: { ":status": ["200"], "ok1": ["x"], "content-length": ["0"] } })
    })
}

//go:linkname test_issue53 net/http/internal/http2.TestIssue53
export function test_issue53(t: &testing::T) {
    synctest::test(t, test_issue53_inner)
}

//go:linkname test_issue53_inner net/http/internal/http2.testIssue53
function test_issue53_inner(t: &testing::T) {
    const DATA = "PRI * HTTP/2.0\r\n\r\nSM" + "\r\n\r\n\x00\x00\x00\x01\ainfinfin\ad"
    let mutable st = new_server_tester(t, function(w: http::ResponseWriter, req: &http::Request) {
        w.write("hello" as [byte])
    })
    st.cc.write(DATA as [byte])
    st.test_conn_framer.want_frame_type(FRAME_SETTINGS)
    st.test_conn_framer.want_frame_type(FRAME_WINDOW_UPDATE)
    st.test_conn_framer.want_frame_type(FRAME_GO_AWAY)
    time::sleep(go_away_timeout)
    st.test_conn_framer.want_closed()
}

//go:linkname test_server_serve_no_banned_ciphers net/http/internal/http2.TestServerServeNoBannedCiphers
export function test_server_serve_no_banned_ciphers(mutable t: &testing::T) {
    let tests: [struct { name: string, tls_config: &tls::Config, want_err: string }] = [
        struct { name: string, tls_config: &tls::Config, want_err: string } { name: "empty CipherSuites", tls_config: &tls::Config {} },
        struct { name: string, tls_config: &tls::Config, want_err: string } { name: "bad CipherSuites but MinVersion TLS 1.3", tls_config: &tls::Config { min_version: tls::VERSION_TLS13, cipher_suites: [tls::TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384] } },
        struct { name: string, tls_config: &tls::Config, want_err: string } { name: "just the required cipher suite", tls_config: &tls::Config { cipher_suites: [tls::TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256] } },
        struct { name: string, tls_config: &tls::Config, want_err: string } { name: "just the alternative required cipher suite", tls_config: &tls::Config { cipher_suites: [tls::TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256] } },
        struct { name: string, tls_config: &tls::Config, want_err: string } { name: "missing required cipher suite", tls_config: &tls::Config { cipher_suites: [tls::TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384] }, want_err: "is missing an HTTP/2-required" },
        struct { name: string, tls_config: &tls::Config, want_err: string } { name: "required after bad", tls_config: &tls::Config { cipher_suites: [tls::TLS_RSA_WITH_RC4_128_SHA, tls::TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256] } },
        struct { name: string, tls_config: &tls::Config, want_err: string } { name: "bad after required", tls_config: &tls::Config { cipher_suites: [tls::TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256, tls::TLS_RSA_WITH_RC4_128_SHA] } }
    ]
    for tt in tests {
        tt.tls_config.certificates = test_server_tls_config.certificates
        let mutable srv = &http::Server { tls_config: tt.tls_config, protocols: protocols("h2") }
        let err = srv.serve_tls(ErrListener {}, "", "")
        if (err != net::err_closed) != (tt.want_err != "") {
            if tt.want_err != "" {
                t.errorf("%s: success, but want error", tt.name)
            } else {
                t.errorf("%s: unexpected error: %v", tt.name, err)
            }
        }
        if err != nil and tt.want_err != "" and not strings::contains(err.error(), tt.want_err) {
            t.errorf("%s: err = %v; want substring %q", tt.name, err, tt.want_err)
        }
        if err == nil and not srv.tls_config.prefer_server_cipher_suites {
            t.errorf("%s: PreferServerCipherSuite is false; want true", tt.name)
        }
    }
}

struct ErrListener {}

export function (li: ErrListener).accept() -> (net::Conn, Error) {
    return (nil, net::err_closed)
}

export function (li: ErrListener).close() -> Error {
    return nil
}

export function (li: ErrListener).addr() -> net::Addr {
    return nil
}

//go:linkname test_server_no_auto_content_length_on_head net/http/internal/http2.TestServerNoAutoContentLengthOnHead
export function test_server_no_auto_content_length_on_head(t: &testing::T) {
    synctest::test(t, test_server_no_auto_content_length_on_head_inner)
}

//go:linkname test_server_no_auto_content_length_on_head_inner net/http/internal/http2.testServerNoAutoContentLengthOnHead
function test_server_no_auto_content_length_on_head_inner(t: &testing::T) {
    let mutable st = new_server_tester(t, function(w: http::ResponseWriter, r: &http::Request) {
    })
    defer st.close()
    st.greet()
    st.test_conn_framer.write_headers(HeadersFrameParam {
        stream_id: 1,
        block_fragment: st.encode_header(":method", "HEAD"),
        end_stream: true,
        end_headers: true,
    })
    st.test_conn_framer.want_headers(WantHeader { stream_id: 1, end_stream: true, header: { ":status": ["200"] } })
}

//go:linkname test_server_no_duplicate_content_type net/http/internal/http2.TestServerNoDuplicateContentType
// golang.org/issue/13495
export function test_server_no_duplicate_content_type(t: &testing::T) {
    synctest::test(t, test_server_no_duplicate_content_type_inner)
}

//go:linkname test_server_no_duplicate_content_type_inner net/http/internal/http2.testServerNoDuplicateContentType
function test_server_no_duplicate_content_type_inner(t: &testing::T) {
    let mutable st = new_server_tester(t, function(w: http::ResponseWriter, r: &http::Request) {
        w.header()["Content-Type"] = [""]
        fmt::fprintf(w, "<html><head></head><body>hi</body></html>")
    })
    defer st.close()
    st.greet()
    st.test_conn_framer.write_headers(HeadersFrameParam { stream_id: 1, block_fragment: st.encode_header(), end_stream: true, end_headers: true })
    st.test_conn_framer.want_headers(WantHeader { stream_id: 1, end_stream: false, header: { ":status": ["200"], "content-type": [""], "content-length": ["41"] } })
}

//go:linkname test_server_content_length_can_be_disabled net/http/internal/http2.TestServerContentLengthCanBeDisabled
export function test_server_content_length_can_be_disabled(t: &testing::T) {
    synctest::test(t, test_server_content_length_can_be_disabled_inner)
}

//go:linkname test_server_content_length_can_be_disabled_inner net/http/internal/http2.testServerContentLengthCanBeDisabled
function test_server_content_length_can_be_disabled_inner(t: &testing::T) {
    let mutable st = new_server_tester(t, function(w: http::ResponseWriter, r: &http::Request) {
        w.header()["Content-Length"] = nil
        fmt::fprintf(w, "OK")
    })
    defer st.close()
    st.greet()
    st.test_conn_framer.write_headers(HeadersFrameParam { stream_id: 1, block_fragment: st.encode_header(), end_stream: true, end_headers: true })
    st.test_conn_framer.want_headers(WantHeader { stream_id: 1, end_stream: false, header: { ":status": ["200"], "content-type": ["text/plain; charset=utf-8"] } })
}

//go:linkname test_server_rejects_conn_headers net/http/internal/http2.TestServer_Rejects_ConnHeaders
// golang.org/issue/14214
export function test_server_rejects_conn_headers(t: &testing::T) {
    synctest::test(t, test_server_rejects_conn_headers_inner)
}

//go:linkname test_server_rejects_conn_headers_inner net/http/internal/http2.testServer_Rejects_ConnHeaders
function test_server_rejects_conn_headers_inner(mutable t: &testing::T) {
    let mutable st = new_server_tester(t, function(w: http::ResponseWriter, r: &http::Request) {
        t.error("should not get to Handler")
    })
    defer st.close()
    st.greet()
    st.bodyless_req1("connection", "foo")
    st.test_conn_framer.want_headers(WantHeader { stream_id: 1, end_stream: false, header: {
        ":status": ["400"],
        "content-type": ["text/plain; charset=utf-8"],
        "x-content-type-options": ["nosniff"],
        "content-length": ["51"],
    } })
}

struct HpackEncoder {
    enc: &hpack::Encoder,
    buf: bytes::Buffer,
}

function (mutable he: &HpackEncoder).encode_header_raw(mutable t: &testing::T, mutable headers: [string]...) -> [byte] {
    if headers.length() % 2 == 1 {
        panic("odd number of kv args")
    }
    he.buf.reset()
    if he.enc == nil {
        he.enc = hpack::new_encoder(&he.buf)
    }
    while headers.length() > 0 {
        let k = headers[0]
        let v = headers[1]
        let err = he.enc.write_field(hpack::HeaderField { name: k, value: v })
        if err != nil {
            t.fatalf("HPACK encoding error for %q/%q: %v", k, v, err)
        }
        headers = headers[2..]
    }
    return he.buf.bytes()
}

//go:linkname test_expect100_continue_after_handler_writes net/http/internal/http2.TestExpect100ContinueAfterHandlerWrites
// golang.org/issue/14030
export function test_expect100_continue_after_handler_writes(t: &testing::T) {
    synctest::test(t, test_expect100_continue_after_handler_writes_inner)
}

//go:linkname test_expect100_continue_after_handler_writes_inner net/http/internal/http2.testExpect100ContinueAfterHandlerWrites
function test_expect100_continue_after_handler_writes_inner(mutable t: &testing::T) {
    const MSG = "Hello"
    const MSG2 = "World"
    let do_read = Channel<boolean>::new(1)
    defer do_read.close()
    let ts = new_test_server(t, function(w: http::ResponseWriter, r: &http::Request) {
        io::write_string(w, MSG)
        (assert_as<http::Flusher>(w)).flush()
        do_read.receive()
        r.body.read(([byte])::with_length(10))
        io::write_string(w, MSG2)
    })
    let mutable tr = &http::Transport { tls_client_config: tls_config_insecure, protocols: protocols("h2") }
    defer tr.close_idle_connections()
    let (req, _) = http::new_request("POST", ts.url, io::limit_reader('A' as NeverEnding, 2 << 20))
    req.header.set("Expect", "100-continue")
    let (res, err) = tr.round_trip(req)
    if err != nil {
        t.fatal(err)
    }
    defer res.body.close()
    let buf = ([byte])::with_length(MSG.length())
    {
        let (_, err) = io::read_full(res.body, buf)
        if err != nil {
            t.fatal(err)
        }
    }
    if buf as string != MSG {
        t.fatalf("msg = %q; want %q", buf, MSG)
    }
    do_read.send(true)
    {
        let (_, err) = io::read_full(res.body, buf)
        if err != nil {
            t.fatal(err)
        }
    }
    if buf as string != MSG2 {
        t.fatalf("second msg = %q; want %q", buf, MSG2)
    }
}

type FuncReader = ([byte]) -> (integer, Error)

export function (f: FuncReader).read(p: [byte]) -> (integer, Error) {
    return f(p)
}

//go:linkname test_unread_flow_control_returned_server net/http/internal/http2.TestUnreadFlowControlReturned_Server
// golang.org/issue/16481 -- return flow control when streams close with unread data.
// (The Server version of the bug. See also TestUnreadFlowControlReturned_Transport)
export function test_unread_flow_control_returned_server(t: &testing::T) {
    for tt in [struct { name: string, req_fn: (&http::Request) -> unit } { name: "body-open", req_fn: function(r: &http::Request) {
    } }, struct { name: string, req_fn: (&http::Request) -> unit } { name: "body-closed", req_fn: function(r: &http::Request) {
        r.body.close()
    } }, struct { name: string, req_fn: (&http::Request) -> unit } { name: "read-1-byte-and-close", req_fn: function(r: &http::Request) {
        let b = ([byte])::with_length(1)
        r.body.read(b)
        r.body.close()
    } }] {
        synctest_subtest(t, tt.name, function(mutable t: &testing::T) {
            let unblock = Channel<boolean>::new(1)
            defer unblock.close()
            let ts = new_test_server(t, function(w: http::ResponseWriter, r: &http::Request) {
                tt.req_fn(r)
                unblock.receive()
            })
            let mutable tr = &http::Transport { tls_client_config: tls_config_insecure, protocols: protocols("h2") }
            defer tr.close_idle_connections()
            let mutable iters = 100
            if testing::short() {
                iters = 20
            }
            {
                let mutable i = 0
                while i < iters {
                    let body = io::multi_reader(io::limit_reader('A' as NeverEnding, 16 << 10), function(_: [byte]) -> (integer, Error) {
                        unblock.send(true)
                        return (0, io::eof)
                    } as FuncReader)
                    let (req, _) = http::new_request("POST", ts.url, body)
                    let (res, err) = tr.round_trip(req)
                    if err != nil {
                        t.fatal(tt.name, err)
                    }
                    res.body.close()
                    i += 1
                }
            }
        })
    }
}

//go:linkname test_server_returns_stream_and_conn_flow_control_on_body_close net/http/internal/http2.TestServerReturnsStreamAndConnFlowControlOnBodyClose
export function test_server_returns_stream_and_conn_flow_control_on_body_close(t: &testing::T) {
    synctest::test(t, test_server_returns_stream_and_conn_flow_control_on_body_close_inner)
}

//go:linkname test_server_returns_stream_and_conn_flow_control_on_body_close_inner net/http/internal/http2.testServerReturnsStreamAndConnFlowControlOnBodyClose
function test_server_returns_stream_and_conn_flow_control_on_body_close_inner(t: &testing::T) {
    let unblock_handler = Channel<struct {}>::new()
    defer unblock_handler.close()
    let mutable st = new_server_tester(t, function(w: http::ResponseWriter, r: &http::Request) {
        r.body.close()
        w.write_header(200)
        (assert_as<http::Flusher>(w)).flush()
        unblock_handler.receive()
    })
    defer st.close()
    st.greet()
    st.test_conn_framer.write_headers(HeadersFrameParam { stream_id: 1, block_fragment: st.encode_header(), end_headers: true })
    st.test_conn_framer.want_headers(WantHeader { stream_id: 1, end_stream: false })
    const SIZE = inflow_min_refresh
    st.test_conn_framer.write_data(1, false, ([byte])::with_length(SIZE))
    st.test_conn_framer.want_window_update(0, SIZE)
    unblock_handler.send(struct {})
    st.test_conn_framer.want_data(WantData { stream_id: 1, end_stream: true })
}

//go:linkname test_server_reset_stream_unread_body net/http/internal/http2.TestServerResetStreamUnreadBody
export function test_server_reset_stream_unread_body(t: &testing::T) {
    synctest_subtest(t, "read_after_reset", function(t: &testing::T) {
        let mutable st = new_server_tester(t, nil)
        defer st.close()
        st.greet()
        st.test_conn_framer.write_headers(HeadersFrameParam { stream_id: 1, block_fragment: st.encode_header(":method", "POST"), end_headers: true })
        let mutable call = st.next_handler_call()
        const SIZE = inflow_min_refresh
        st.test_conn_framer.write_data(1, false, ([byte])::with_length(SIZE))
        st.test_conn_framer.write_rst_stream(1, ERR_CODE_CANCEL)
        st.sync()
        call.do(function(w: http::ResponseWriter, req: &http::Request) {
            io::read_all(req.body)
        })
        st.test_conn_framer.want_window_update(0, SIZE)
        call.exit()
        st.test_conn_framer.want_idle()
    })
    synctest_subtest(t, "exit_without_reading", function(t: &testing::T) {
        let mutable st = new_server_tester(t, nil)
        defer st.close()
        st.greet()
        st.test_conn_framer.write_headers(HeadersFrameParam { stream_id: 1, block_fragment: st.encode_header(":method", "POST"), end_headers: true })
        let mutable call = st.next_handler_call()
        const SIZE = inflow_min_refresh
        st.test_conn_framer.write_data(1, false, ([byte])::with_length(SIZE))
        st.test_conn_framer.write_rst_stream(1, ERR_CODE_CANCEL)
        st.sync()
        call.exit()
        st.test_conn_framer.want_window_update(0, SIZE)
        st.test_conn_framer.want_idle()
    })
    synctest_subtest(t, "read_after_handler_exit", function(t: &testing::T) {
        let mutable st = new_server_tester(t, nil)
        defer st.close()
        st.greet()
        st.test_conn_framer.write_headers(HeadersFrameParam { stream_id: 1, block_fragment: st.encode_header(":method", "POST"), end_headers: true })
        let mutable call = st.next_handler_call()
        const SIZE = inflow_min_refresh
        st.test_conn_framer.write_data(1, false, ([byte])::with_length(SIZE))
        synctest::wait()
        call.exit()
        st.test_conn_framer.want_unordered_frames(function(f: &WindowUpdateFrame) -> boolean {
            return f.frame_header.stream_id == 0 and f.increment == SIZE
        }, function(mutable f: &HeadersFrame) -> boolean {
            return f.frame_header.stream_id == 1 and f.stream_ended()
        }, function(f: &RSTStreamFrame) -> boolean {
            return f.frame_header.stream_id == 1 and f.err_code == ERR_CODE_NO
        })
        io::read_all(call.req.body)
        st.test_conn_framer.want_idle()
    })
    synctest_subtest(t, "unstarted_handler", function(t: &testing::T) {
        let mutable st = new_server_tester(t, nil, function(mutable h2: &http::HTTP2Config) {
            h2.max_concurrent_streams = 1
        })
        defer st.close()
        st.greet()
        st.test_conn_framer.write_headers(HeadersFrameParam { stream_id: 1, block_fragment: st.encode_header(), end_stream: true, end_headers: true })
        let mutable call = st.next_handler_call()
        st.test_conn_framer.write_rst_stream(1, ERR_CODE_CANCEL)
        st.test_conn_framer.write_headers(HeadersFrameParam { stream_id: 3, block_fragment: st.encode_header(":method", "POST"), end_headers: true })
        const SIZE = inflow_min_refresh
        st.test_conn_framer.write_data(3, false, ([byte])::with_length(SIZE))
        st.test_conn_framer.write_rst_stream(3, ERR_CODE_CANCEL)
        st.test_conn_framer.want_idle()
        call.exit()
        st.test_conn_framer.want_window_update(0, SIZE)
        st.test_conn_framer.want_idle()
    })
    synctest_subtest(t, "middleware_replaces_body", function(t: &testing::T) {
        let mutable st = new_server_tester(t, nil)
        defer st.close()
        st.greet()
        st.test_conn_framer.write_headers(HeadersFrameParam { stream_id: 1, block_fragment: st.encode_header(":method", "POST"), end_headers: true })
        let mutable call = st.next_handler_call()
        call.do(function(w: http::ResponseWriter, mutable r: &http::Request) {
            r.body = http::max_bytes_reader(w, r.body, 1000)
        })
        const SIZE = inflow_min_refresh
        st.test_conn_framer.write_data(1, false, ([byte])::with_length(SIZE))
        st.test_conn_framer.write_rst_stream(1, ERR_CODE_CANCEL)
        st.sync()
        call.exit()
        st.test_conn_framer.want_window_update(0, SIZE)
        st.test_conn_framer.want_idle()
    })
}

//go:linkname test_server_idle_timeout net/http/internal/http2.TestServerIdleTimeout
export function test_server_idle_timeout(t: &testing::T) {
    synctest::test(t, test_server_idle_timeout_inner)
}

//go:linkname test_server_idle_timeout_inner net/http/internal/http2.testServerIdleTimeout
function test_server_idle_timeout_inner(mutable t: &testing::T) {
    if testing::short() {
        t.skip("skipping in short mode")
    }
    let mutable st = new_server_tester(t, function(w: http::ResponseWriter, r: &http::Request) {
    }, function(mutable s: &http::Server) {
        s.idle_timeout = 500 * time::MILLISECOND
    })
    defer st.close()
    st.greet()
    st.advance(500 * time::MILLISECOND)
    st.test_conn_framer.want_go_away(0, ERR_CODE_NO)
}

//go:linkname test_server_idle_timeout_after_request net/http/internal/http2.TestServerIdleTimeout_AfterRequest
export function test_server_idle_timeout_after_request(t: &testing::T) {
    synctest::test(t, test_server_idle_timeout_after_request_inner)
}

//go:linkname test_server_idle_timeout_after_request_inner net/http/internal/http2.testServerIdleTimeout_AfterRequest
function test_server_idle_timeout_after_request_inner(mutable t: &testing::T) {
    if testing::short() {
        t.skip("skipping in short mode")
    }
    const REQUEST_TIMEOUT = 2 * time::SECOND
    const IDLE_TIMEOUT = 1 * time::SECOND
    let mutable st: &ServerTester = nil
    st = new_server_tester(t, function(w: http::ResponseWriter, r: &http::Request) {
        time::sleep(REQUEST_TIMEOUT)
    }, function(mutable s: &http::Server) {
        s.idle_timeout = IDLE_TIMEOUT
    })
    defer st.close()
    st.greet()
    st.bodyless_req1()
    st.advance(REQUEST_TIMEOUT)
    st.test_conn_framer.want_headers(WantHeader { stream_id: 1, end_stream: true })
    st.advance(IDLE_TIMEOUT)
    st.test_conn_framer.want_go_away(1, ERR_CODE_NO)
}

//go:linkname test_request_body_read_close_race net/http/internal/http2.TestRequestBodyReadCloseRace
// grpc-go closes the Request.Body currently with a Read.
// Verify that it doesn't race.
// See https://github.com/grpc/grpc-go/pull/938
export function test_request_body_read_close_race(t: &testing::T) {
    synctest::test(t, test_request_body_read_close_race_inner)
}

//go:linkname test_request_body_read_close_race_inner net/http/internal/http2.testRequestBodyReadCloseRace
function test_request_body_read_close_race_inner(mutable t: &testing::T) {
    let mutable st = new_server_tester(t, function(w: http::ResponseWriter, r: &http::Request) {
        concurrently { r.body.close() }
        io::copy(io::discard, r.body)
    })
    st.greet()
    let data = ([byte])::with_length(1024)
    for i in 0..<100 {
        let stream_id = (1 + i * 2) as uint32
        st.test_conn_framer.write_headers(HeadersFrameParam { stream_id: stream_id, block_fragment: st.encode_header(), end_headers: true })
        st.test_conn_framer.write_data(1, false, data)
        loop {
            let fr = st.test_conn_framer.read_frame()
            if fr == nil {
                t.fatalf("got no RSTStreamFrame, want one")
            }
            let (rst, ok) = try_as<&RSTStreamFrame>(fr)
            if not ok {
                continue
            }
            if rst.err_code != ERR_CODE_NO and rst.err_code != ERR_CODE_STREAM_CLOSED {
                t.fatalf("got RSTStreamFrame with error code %v, want ErrCodeNo or ErrCodeStreamClosed", rst.err_code)
            }
            break
        }
    }
}

//go:linkname test_issue20704_race net/http/internal/http2.TestIssue20704Race
export function test_issue20704_race(t: &testing::T) {
    synctest::test(t, test_issue20704_race_inner)
}

//go:linkname test_issue20704_race_inner net/http/internal/http2.testIssue20704Race
function test_issue20704_race_inner(mutable t: &testing::T) {
    if testing::short() and os::getenv("GO_BUILDER_NAME") == "" {
        t.skip("skipping in short mode")
    }
    const ITEM_SIZE = 1 << 10
    const ITEM_COUNT = 100
    let ts = new_test_server(t, function(w: http::ResponseWriter, r: &http::Request) {
        for _ in 0..<ITEM_COUNT {
            let (_, err) = w.write(([byte])::with_length(ITEM_SIZE))
            if err != nil {
                return
            }
        }
    })
    let mutable tr = &http::Transport { tls_client_config: tls_config_insecure, protocols: protocols("h2") }
    defer tr.close_idle_connections()
    let mutable cl = &http::Client { transport: tr }
    for _ in 0..<1000 {
        let (resp, err) = cl.get(ts.url)
        if err != nil {
            t.fatal(err)
        }
        resp.body.close()
    }
}

//go:linkname test_server_rejects_too_small net/http/internal/http2.TestServer_Rejects_TooSmall
export function test_server_rejects_too_small(t: &testing::T) {
    synctest::test(t, test_server_rejects_too_small_inner)
}

//go:linkname test_server_rejects_too_small_inner net/http/internal/http2.testServer_Rejects_TooSmall
function test_server_rejects_too_small_inner(t: &testing::T) {
    test_server_response(t, function(w: http::ResponseWriter, r: &http::Request) -> Error {
        io::read_all(r.body)
        return nil
    }, function(mutable st: &ServerTester) {
        st.test_conn_framer.write_headers(HeadersFrameParam {
            stream_id: 1,
            block_fragment: st.encode_header(":method", "POST", "content-length", "4"),
            end_stream: false,
            end_headers: true,
        })
        st.test_conn_framer.write_data(1, true, "12345" as [byte])
        st.test_conn_framer.want_rst_stream(1, ERR_CODE_PROTOCOL)
        st.want_conn_flow_control_consumed(0)
    })
}

//go:linkname test_server_handler_connection_close net/http/internal/http2.TestServerHandlerConnectionClose
// Tests that a handler setting "Connection: close" results in a GOAWAY being sent,
// and the connection still completing.
export function test_server_handler_connection_close(t: &testing::T) {
    synctest::test(t, test_server_handler_connection_close_inner)
}

//go:linkname test_server_handler_connection_close_inner net/http/internal/http2.testServerHandlerConnectionClose
function test_server_handler_connection_close_inner(mutable t: &testing::T) {
    let unblock_handler = Channel<boolean>::new(1)
    test_server_response(t, function(w: http::ResponseWriter, r: &http::Request) -> Error {
        w.header().set("Connection", "close")
        w.header().set("Foo", "bar")
        (assert_as<http::Flusher>(w)).flush()
        unblock_handler.receive()
        return nil
    }, function(mutable st: &ServerTester) {
        defer unblock_handler.close()
        st.test_conn_framer.write_headers(HeadersFrameParam { stream_id: 1, block_fragment: st.encode_header(), end_stream: true, end_headers: true })
        let mutable saw_go_away: boolean = false
        let mutable saw_res: boolean = false
        let mutable saw_window_update: boolean = false
        loop {
            let f = st.test_conn_framer.read_frame()
            if f == nil {
                break
            }
            {
                let f = f
                when f is {
                    &GoAwayFrame as f => {
                        saw_go_away = true
                        if f.last_stream_id != 1 or f.err_code != ERR_CODE_NO {
                            t.errorf("unexpected GOAWAY frame: %v", summarize_frame(f))
                        }
                        st.test_conn_framer.write_headers(HeadersFrameParam { stream_id: 3, block_fragment: st.encode_header(), end_stream: false, end_headers: true })
                        st.test_conn_framer.fr.write_rst_stream(3, ERR_CODE_CANCEL)
                        st.test_conn_framer.write_headers(HeadersFrameParam { stream_id: 5, block_fragment: st.encode_header(), end_stream: false, end_headers: true })
                        st.test_conn_framer.write_data(5, true, ([byte])::with_length(1 << 19))
                    }
                    &HeadersFrame as f => {
                        let goth = st.test_conn_framer.decode_header(f.header_block_fragment())
                        let wanth: [[string; 2]] = [([string; 2]) { ":status", "200" }, ([string; 2]) { "foo", "bar" }]
                        if not reflect::deep_equal(goth, wanth) {
                            t.errorf("got headers %v; want %v", goth, wanth)
                        }
                        saw_res = true
                    }
                    &DataFrame as f => {
                        if f.frame_header.stream_id != 1 or not f.stream_ended() or f.data().length() != 0 {
                            t.errorf("unexpected DATA frame: %v", summarize_frame(f))
                        }
                    }
                    &WindowUpdateFrame as f => {
                        if not saw_go_away {
                            t.errorf("unexpected WINDOW_UPDATE frame: %v", summarize_frame(f))
                            return
                        }
                        if f.frame_header.stream_id != 0 {
                            st.t.fatalf("WindowUpdate StreamID = %d; want 5", f.frame_header.stream_id)
                            return
                        }
                        saw_window_update = true
                        unblock_handler.send(true)
                        st.sync()
                        st.advance(go_away_timeout)
                    }
                    _ => {
                        t.logf("unexpected frame: %v", summarize_frame(f))
                    }
                }
            }
        }
        if not saw_go_away {
            t.errorf("didn't see GOAWAY")
        }
        if not saw_res {
            t.errorf("didn't see response")
        }
        if not saw_window_update {
            t.errorf("didn't see WINDOW_UPDATE")
        }
    })
}

//go:linkname test_server_headers_half_close_remote net/http/internal/http2.TestServer_Headers_HalfCloseRemote
export function test_server_headers_half_close_remote(t: &testing::T) {
    synctest::test(t, test_server_headers_half_close_remote_inner)
}

//go:linkname test_server_headers_half_close_remote_inner net/http/internal/http2.testServer_Headers_HalfCloseRemote
function test_server_headers_half_close_remote_inner(mutable t: &testing::T) {
    let mutable st: &ServerTester = nil
    let write_data = Channel<boolean>::new()
    let write_headers = Channel<boolean>::new()
    let leave_handler = Channel<boolean>::new()
    st = new_server_tester(t, function(w: http::ResponseWriter, r: &http::Request) {
        if not st.stream_exists(1) {
            t.errorf("stream 1 does not exist in handler")
        }
        {
            let got = st.stream_state(1)
            let want = state_open
            if got != want {
                t.errorf("in handler, state is %v; want %v", got, want)
            }
        }
        write_data.send(true)
        {
            let (n, err) = r.body.read(([byte])::with_length(1))
            if n != 0 or err != io::eof {
                t.errorf("body read = %d, %v; want 0, EOF", n, err)
            }
        }
        {
            let got = st.stream_state(1)
            let want = state_half_closed_remote
            if got != want {
                t.errorf("in handler, state is %v; want %v", got, want)
            }
        }
        write_headers.send(true)
        leave_handler.receive()
    })
    st.greet()
    st.test_conn_framer.write_headers(HeadersFrameParam { stream_id: 1, block_fragment: st.encode_header(), end_stream: false, end_headers: true })
    write_data.receive()
    st.test_conn_framer.write_data(1, true, nil)
    write_headers.receive()
    st.test_conn_framer.write_headers(HeadersFrameParam { stream_id: 1, block_fragment: st.encode_header(), end_stream: false, end_headers: true })
    defer leave_handler.close()
    st.test_conn_framer.want_rst_stream(1, ERR_CODE_STREAM_CLOSED)
}

//go:linkname test_server_graceful_shutdown net/http/internal/http2.TestServerGracefulShutdown
export function test_server_graceful_shutdown(t: &testing::T) {
    synctest::test(t, test_server_graceful_shutdown_inner)
}

//go:linkname test_server_graceful_shutdown_inner net/http/internal/http2.testServerGracefulShutdown
function test_server_graceful_shutdown_inner(mutable t: &testing::T) {
    let handler_done = Channel<struct {}>::new()
    let mutable st = new_server_tester(t, function(w: http::ResponseWriter, r: &http::Request) {
        handler_done.receive()
        w.header().set("x-foo", "bar")
    })
    defer st.close()
    st.greet()
    st.bodyless_req1()
    st.sync()
    let shutdownc = Channel<struct {}>::new()
    concurrently { function() {
        defer shutdownc.close()
        st.h1server.shutdown(context::background())
    }() }
    st.test_conn_framer.want_go_away(1, ERR_CODE_NO)
    handler_done.close()
    st.sync()
    st.test_conn_framer.want_headers(WantHeader { stream_id: 1, end_stream: true, header: { ":status": ["200"], "x-foo": ["bar"], "content-length": ["0"] } })
    let (n, err) = st.cc.read([0])
    if n != 0 or err == nil {
        t.errorf("Read = %v, %v; want 0, non-nil", n, err)
    }
    shutdownc.receive()
}

//go:linkname test_content_encoding_no_sniffing net/http/internal/http2.TestContentEncodingNoSniffing
// Issue 31753: don't sniff when Content-Encoding is set
export function test_content_encoding_no_sniffing(t: &testing::T) {
    struct Resp {
        name: string,
        body: [byte],
        content_encoding: any,
        want_content_type: string,
    }
    let resps: [&Resp] = [&Resp {
        name: "gzip content-encoding, gzipped",
        content_encoding: "application/gzip",
        want_content_type: "",
        body: function() -> [byte] {
            let mutable buf = &bytes::Buffer {}
            let mutable gzw = gzip::new_writer(buf)
            gzw.write("doctype html><p>Hello</p>" as [byte])
            gzw.close()
            return buf.bytes()
        }(),
    }, &Resp {
        name: "zlib content-encoding, zlibbed",
        content_encoding: "application/zlib",
        want_content_type: "",
        body: function() -> [byte] {
            let mutable buf = &bytes::Buffer {}
            let mutable zw = zlib::new_writer(buf)
            zw.write("doctype html><p>Hello</p>" as [byte])
            zw.close()
            return buf.bytes()
        }(),
    }, &Resp { name: "no content-encoding", want_content_type: "application/x-gzip", body: function() -> [byte] {
        let mutable buf = &bytes::Buffer {}
        let mutable gzw = gzip::new_writer(buf)
        gzw.write("doctype html><p>Hello</p>" as [byte])
        gzw.close()
        return buf.bytes()
    }() }, &Resp { name: "phony content-encoding", content_encoding: "foo/bar", body: "doctype html><p>Hello</p>" as [byte] }, &Resp {
        name: "empty but set content-encoding",
        content_encoding: "",
        want_content_type: "audio/mpeg",
        body: "ID3" as [byte],
    }]
    for tt in resps {
        synctest_subtest(t, tt.name, function(mutable t: &testing::T) {
            let ts = new_test_server(t, function(w: http::ResponseWriter, r: &http::Request) {
                if tt.content_encoding != nil {
                    w.header().set("Content-Encoding", assert_as<string>(tt.content_encoding))
                }
                w.write(tt.body)
            })
            let mutable tr = &http::Transport { tls_client_config: tls_config_insecure, protocols: protocols("h2") }
            defer tr.close_idle_connections()
            let (req, _) = http::new_request("GET", ts.url, nil)
            let (res, err) = tr.round_trip(req)
            if err != nil {
                t.fatalf("GET %s: %v", ts.url, err)
            }
            defer res.body.close()
            let mutable g = res.header.get("Content-Encoding")
            t.logf("%s: Content-Encoding: %s", ts.url, g)
            {
                let w = tt.content_encoding
                if g != w {
                    if w != nil {
                        t.errorf("Content-Encoding mismatch\n\tgot:  %q\n\twant: %q", g, w)
                    } else if g != "" {
                        t.errorf("Unexpected Content-Encoding %q", g)
                    }
                }
            }
            g = res.header.get("Content-Type")
            {
                let w = tt.want_content_type
                if g != w {
                    t.errorf("Content-Type mismatch\n\tgot:  %q\n\twant: %q", g, w)
                }
            }
            t.logf("%s: Content-Type: %s", ts.url, g)
        })
    }
}

//go:linkname test_server_window_update_on_body_close net/http/internal/http2.TestServerWindowUpdateOnBodyClose
export function test_server_window_update_on_body_close(t: &testing::T) {
    synctest::test(t, test_server_window_update_on_body_close_inner)
}

//go:linkname test_server_window_update_on_body_close_inner net/http/internal/http2.testServerWindowUpdateOnBodyClose
function test_server_window_update_on_body_close_inner(mutable t: &testing::T) {
    const WINDOW_SIZE = 65535 * 2
    let content = ([byte])::with_length(WINDOW_SIZE)
    let errc = Channel<Error>::new()
    let mutable st = new_server_tester(t, function(w: http::ResponseWriter, r: &http::Request) {
        let buf = ([byte])::with_length(4)
        let (n, err) = io::read_full(r.body, buf)
        if err != nil {
            errc.send(err)
            return
        }
        if n != buf.length() {
            errc.send(fmt::errorf("too few bytes read: %d", n))
            return
        }
        r.body.close()
        errc.send(nil)
    }, function(mutable h2: &http::HTTP2Config) {
        h2.max_receive_buffer_per_connection = WINDOW_SIZE
        h2.max_receive_buffer_per_stream = WINDOW_SIZE
    })
    defer st.close()
    st.greet()
    st.test_conn_framer.write_headers(HeadersFrameParam {
        stream_id: 1,
        block_fragment: st.encode_header(":method", "POST", "content-length", strconv::itoa(content.length())),
        end_stream: false,
        end_headers: true,
    })
    st.test_conn_framer.write_data(1, false, content[..<WINDOW_SIZE / 2])
    {
        let err = errc.receive()
        if err != nil {
            t.fatal(err)
        }
    }
    let mutable increments = WINDOW_SIZE / 2
    loop {
        let f = st.test_conn_framer.read_frame()
        if f == nil {
            break
        }
        {
            let (wu, ok) = try_as<&WindowUpdateFrame>(f)
            if ok and wu.frame_header.stream_id == 0 {
                increments -= wu.increment as integer
                if increments == 0 {
                    break
                }
            }
        }
    }
    st.test_conn_framer.want_headers(WantHeader { stream_id: 1, end_stream: true })
    st.test_conn_framer.write_data(1, false, content[WINDOW_SIZE / 2..])
    st.test_conn_framer.want_unordered_frames(function(f: &WindowUpdateFrame) -> boolean {
        return f.frame_header.stream_id == 0 and f.increment == WINDOW_SIZE / 2
    }, function(f: &RSTStreamFrame) -> boolean {
        return f.frame_header.stream_id == 1 and f.err_code == ERR_CODE_STREAM_CLOSED
    })
}

//go:linkname test_no_error_logged_on_post_after_goaway net/http/internal/http2.TestNoErrorLoggedOnPostAfterGOAWAY
export function test_no_error_logged_on_post_after_goaway(t: &testing::T) {
    synctest::test(t, test_no_error_logged_on_post_after_goaway_inner)
}

//go:linkname test_no_error_logged_on_post_after_goaway_inner net/http/internal/http2.testNoErrorLoggedOnPostAfterGOAWAY
function test_no_error_logged_on_post_after_goaway_inner(mutable t: &testing::T) {
    let mutable st = new_server_tester(t, function(w: http::ResponseWriter, r: &http::Request) {
    })
    defer st.close()
    st.greet()
    let content = "some content"
    st.test_conn_framer.write_headers(HeadersFrameParam {
        stream_id: 1,
        block_fragment: st.encode_header(":method", "POST", "content-length", strconv::itoa(content.length())),
        end_stream: false,
        end_headers: true,
    })
    st.test_conn_framer.want_headers(WantHeader { stream_id: 1, end_stream: true })
    st.sc.start_graceful_shutdown()
    st.test_conn_framer.want_rst_stream(1, ERR_CODE_NO)
    st.test_conn_framer.want_go_away(1, ERR_CODE_NO)
    st.test_conn_framer.write_data(1, true, content as [byte])
    st.close()
    if bytes::contains(st.server_log_buf.bytes(), "PROTOCOL_ERROR" as [byte]) {
        t.error("got protocol error")
    }
}

//go:linkname test_server_sends_processing net/http/internal/http2.TestServerSendsProcessing
export function test_server_sends_processing(t: &testing::T) {
    synctest::test(t, test_server_sends_processing_inner)
}

//go:linkname test_server_sends_processing_inner net/http/internal/http2.testServerSendsProcessing
function test_server_sends_processing_inner(t: &testing::T) {
    test_server_response(t, function(w: http::ResponseWriter, r: &http::Request) -> Error {
        w.write_header(http::STATUS_PROCESSING)
        w.write("stuff" as [byte])
        return nil
    }, function(mutable st: &ServerTester) {
        get_slash(st)
        st.test_conn_framer.want_headers(WantHeader { stream_id: 1, end_stream: false, header: { ":status": ["102"] } })
        st.test_conn_framer.want_headers(WantHeader { stream_id: 1, end_stream: false, header: { ":status": ["200"], "content-type": ["text/plain; charset=utf-8"], "content-length": ["5"] } })
    })
}

//go:linkname test_server_sends_early_hints net/http/internal/http2.TestServerSendsEarlyHints
export function test_server_sends_early_hints(t: &testing::T) {
    synctest::test(t, test_server_sends_early_hints_inner)
}

//go:linkname test_server_sends_early_hints_inner net/http/internal/http2.testServerSendsEarlyHints
function test_server_sends_early_hints_inner(t: &testing::T) {
    test_server_response(t, function(w: http::ResponseWriter, r: &http::Request) -> Error {
        let h = w.header()
        h.add("Content-Length", "123")
        h.add("Link", "</style.css>; rel=preload; as=style")
        h.add("Link", "</script.js>; rel=preload; as=script")
        w.write_header(http::STATUS_EARLY_HINTS)
        h.add("Link", "</foo.js>; rel=preload; as=script")
        w.write_header(http::STATUS_EARLY_HINTS)
        w.write("stuff" as [byte])
        return nil
    }, function(mutable st: &ServerTester) {
        get_slash(st)
        st.test_conn_framer.want_headers(WantHeader { stream_id: 1, end_stream: false, header: { ":status": ["103"], "link": ["</style.css>; rel=preload; as=style", "</script.js>; rel=preload; as=script"] } })
        st.test_conn_framer.want_headers(WantHeader { stream_id: 1, end_stream: false, header: { ":status": ["103"], "link": ["</style.css>; rel=preload; as=style", "</script.js>; rel=preload; as=script", "</foo.js>; rel=preload; as=script"] } })
        st.test_conn_framer.want_headers(WantHeader { stream_id: 1, end_stream: false, header: {
            ":status": ["200"],
            "link": ["</style.css>; rel=preload; as=style", "</script.js>; rel=preload; as=script", "</foo.js>; rel=preload; as=script"],
            "content-type": ["text/plain; charset=utf-8"],
            "content-length": ["123"],
        } })
    })
}

//go:linkname test_protocol_error_after_go_away net/http/internal/http2.TestProtocolErrorAfterGoAway
export function test_protocol_error_after_go_away(t: &testing::T) {
    synctest::test(t, test_protocol_error_after_go_away_inner)
}

//go:linkname test_protocol_error_after_go_away_inner net/http/internal/http2.testProtocolErrorAfterGoAway
function test_protocol_error_after_go_away_inner(mutable t: &testing::T) {
    let mutable st = new_server_tester(t, function(w: http::ResponseWriter, r: &http::Request) {
        io::copy(io::discard, r.body)
    })
    defer st.close()
    st.greet()
    let content = "some content"
    st.test_conn_framer.write_headers(HeadersFrameParam {
        stream_id: 1,
        block_fragment: st.encode_header(":method", "POST", "content-length", strconv::itoa(content.length())),
        end_stream: false,
        end_headers: true,
    })
    st.test_conn_framer.write_data(1, false, content[..<5] as [byte])
    {
        let err = st.test_conn_framer.fr.write_go_away(1, ERR_CODE_NO, nil)
        if err != nil {
            t.fatal(err)
        }
    }
    {
        let err = st.test_conn_framer.fr.write_window_update(0, (1 << 31) - 1)
        if err != nil {
            t.fatal(err)
        }
    }
    st.advance(go_away_timeout)
    st.test_conn_framer.want_go_away(1, ERR_CODE_NO)
    st.test_conn_framer.want_closed()
}

//go:linkname test_server_initial_flow_control_window net/http/internal/http2.TestServerInitialFlowControlWindow
export function test_server_initial_flow_control_window(t: &testing::T) {
    for want in [65535, 1 << 19, 1 << 21, 65535 * 2] {
        synctest_subtest(t, fmt::sprint(want), function(mutable t: &testing::T) {
            let mutable st = new_server_tester(t, function(w: http::ResponseWriter, r: &http::Request) {
            }, function(mutable h2: &http::HTTP2Config) {
                h2.max_receive_buffer_per_connection = want as integer
            })
            st.write_preface()
            st.test_conn_framer.write_settings()
            _ = read_frame<&SettingsFrame>(t, st)
            st.test_conn_framer.write_settings_ack()
            st.test_conn_framer.write_headers(HeadersFrameParam { stream_id: 1, block_fragment: st.encode_header(), end_stream: true, end_headers: true })
            let mutable window = 65535
            label 'frames:
            loop {
                let f = st.test_conn_framer.read_frame()
                when f is {
                    &WindowUpdateFrame as f => {
                        if f.frame_header.stream_id != 0 {
                            t.errorf("WindowUpdate StreamID = %d; want 0", f.frame_header.stream_id)
                            return
                        }
                        window += f.increment as integer
                    }
                    &HeadersFrame => {
                        break 'frames
                    }
                    nil => {
                        break 'frames
                    }
                    _ => {
                    }
                }
            }
            if window != want as integer {
                t.errorf("got initial flow control window = %v, want %v", window, want)
            }
        })
    }
}

//go:linkname test_server_write_does_not_retain_buffer_after_return net/http/internal/http2.TestServerWriteDoesNotRetainBufferAfterReturn
// test_server_write_does_not_retain_buffer_after_return checks for access to
// the slice passed to ResponseWriter.Write after Write returns.
// Terminating the request stream on the client causes Write to return.
// We should not access the slice after this point.
export function test_server_write_does_not_retain_buffer_after_return(t: &testing::T) {
    synctest::test(t, test_server_write_does_not_retain_buffer_after_return_inner)
}

//go:linkname test_server_write_does_not_retain_buffer_after_return_inner net/http/internal/http2.testServerWriteDoesNotRetainBufferAfterReturn
function test_server_write_does_not_retain_buffer_after_return_inner(mutable t: &testing::T) {
    let donec = Channel<struct {}>::new()
    let ts = new_test_server(t, function(w: http::ResponseWriter, r: &http::Request) {
        defer donec.close()
        let mutable buf = ([byte])::with_length(1 << 20)
        let mutable i: byte = 0
        loop {
            i += 1
            let (_, err) = w.write(buf)
            for j in 0..<buf.length() {
                buf[j] = i as byte
            }
            if err != nil {
                return
            }
        }
    })
    let mutable tr = &http::Transport { tls_client_config: tls_config_insecure, protocols: protocols("h2") }
    defer tr.close_idle_connections()
    let (req, _) = http::new_request("GET", ts.url, nil)
    let (res, err) = tr.round_trip(req)
    if err != nil {
        t.fatal(err)
    }
    res.body.close()
    donec.receive()
}

//go:linkname test_server_write_does_not_retain_buffer_after_server_close net/http/internal/http2.TestServerWriteDoesNotRetainBufferAfterServerClose
// test_server_write_does_not_retain_buffer_after_server_close checks for access to
// the slice passed to ResponseWriter.Write after Write returns.
// Shutting down the Server causes Write to return.
// We should not access the slice after this point.
export function test_server_write_does_not_retain_buffer_after_server_close(t: &testing::T) {
    synctest::test(t, test_server_write_does_not_retain_buffer_after_server_close_inner)
}

//go:linkname test_server_write_does_not_retain_buffer_after_server_close_inner net/http/internal/http2.testServerWriteDoesNotRetainBufferAfterServerClose
function test_server_write_does_not_retain_buffer_after_server_close_inner(mutable t: &testing::T) {
    let donec = Channel<struct {}>::new(1)
    let mutable ts = new_test_server(t, function(w: http::ResponseWriter, r: &http::Request) {
        donec.send(struct {})
        defer donec.close()
        let mutable buf = ([byte])::with_length(1 << 20)
        let mutable i: byte = 0
        loop {
            i += 1
            let (_, err) = w.write(buf)
            for j in 0..<buf.length() {
                buf[j] = i as byte
            }
            if err != nil {
                return
            }
        }
    })
    let mutable tr = &http::Transport { tls_client_config: tls_config_insecure, protocols: protocols("h2") }
    defer tr.close_idle_connections()
    let (req, _) = http::new_request("GET", ts.url, nil)
    let (res, err) = tr.round_trip(req)
    if err != nil {
        t.fatal(err)
    }
    defer res.body.close()
    donec.receive()
    ts.config.close()
    donec.receive()
}

//go:linkname test_server_max_handler_goroutines net/http/internal/http2.TestServerMaxHandlerGoroutines
export function test_server_max_handler_goroutines(t: &testing::T) {
    synctest::test(t, test_server_max_handler_goroutines_inner)
}

//go:linkname test_server_max_handler_goroutines_inner net/http/internal/http2.testServerMaxHandlerGoroutines
function test_server_max_handler_goroutines_inner(mutable t: &testing::T) {
    const MAX_HANDLERS = 10
    let handlerc = Channel<Channel<boolean>>::new()
    let donec = Channel<struct {}>::new()
    defer donec.close()
    let mutable st = new_server_tester(t, function(w: http::ResponseWriter, r: &http::Request) {
        let stopc = Channel<boolean>::new(1)
        wait race {
            handlerc.send(stopc) => {
            }
            donec.receive() => {
            }
        }
        wait race {
            let should_panic = stopc.receive() => {
                if should_panic {
                    panic(http::err_abort_handler)
                }
            }
            donec.receive() => {
            }
        }
    }, function(mutable h2: &http::HTTP2Config) {
        h2.max_concurrent_streams = MAX_HANDLERS
    })
    defer st.close()
    st.greet()
    let mutable stops: [Channel<boolean>] = nil
    let mutable stream_id = 1 as uint32
    for _ in 0..<MAX_HANDLERS {
        st.test_conn_framer.write_headers(HeadersFrameParam { stream_id: stream_id, block_fragment: st.encode_header(), end_stream: true, end_headers: true })
        stops = stops.appending(handlerc.receive())
        st.test_conn_framer.fr.write_rst_stream(stream_id, ERR_CODE_CANCEL)
        stream_id += 2
    }
    st.test_conn_framer.write_headers(HeadersFrameParam { stream_id: stream_id, block_fragment: st.encode_header(), end_stream: true, end_headers: true })
    st.test_conn_framer.fr.write_rst_stream(stream_id, ERR_CODE_CANCEL)
    stream_id += 2
    for _ in 0..<2 {
        st.test_conn_framer.write_headers(HeadersFrameParam { stream_id: stream_id, block_fragment: st.encode_header(), end_stream: true, end_headers: true })
        stream_id += 2
    }
    wait race {
        handlerc.receive() => {
            t.errorf("handler unexpectedly started while maxHandlers are already running")
        }
        time::after(1 * time::MILLISECOND).receive() => {
        }
    }
    stops[0].send(false)
    stops[1].send(true)
    stops = stops[2..]
    stops = stops.appending(handlerc.receive())
    stops = stops.appending(handlerc.receive())
    for _ in 0..<5 * MAX_HANDLERS {
        st.test_conn_framer.write_headers(HeadersFrameParam { stream_id: stream_id, block_fragment: st.encode_header(), end_stream: true, end_headers: true })
        st.test_conn_framer.fr.write_rst_stream(stream_id, ERR_CODE_CANCEL)
        stream_id += 2
    }
    let fr = read_frame<&GoAwayFrame>(t, st)
    if fr.err_code != ERR_CODE_ENHANCE_YOUR_CALM {
        t.errorf("err code = %v; want %v", fr.err_code, ERR_CODE_ENHANCE_YOUR_CALM)
    }
    for s in stops {
        s.close()
    }
}

//go:linkname test_server_continuation_flood net/http/internal/http2.TestServerContinuationFlood
export function test_server_continuation_flood(t: &testing::T) {
    synctest::test(t, test_server_continuation_flood_inner)
}

//go:linkname test_server_continuation_flood_inner net/http/internal/http2.testServerContinuationFlood
function test_server_continuation_flood_inner(mutable t: &testing::T) {
    let mutable st = new_server_tester(t, function(w: http::ResponseWriter, r: &http::Request) {
        fmt::println(r.header)
    }, function(mutable s: &http::Server) {
        s.max_header_bytes = 4096
    })
    defer st.close()
    st.greet()
    st.test_conn_framer.write_headers(HeadersFrameParam { stream_id: 1, block_fragment: st.encode_header(), end_stream: true })
    for i in 0..<1000 {
        st.test_conn_framer.fr.write_continuation(1, false, st.encode_header_raw(fmt::sprintf("x-%v", i), "1234567890"))
    }
    st.test_conn_framer.fr.write_continuation(1, true, st.encode_header_raw("x-last-header", "1"))
    loop {
        let f = st.test_conn_framer.read_frame()
        if f == nil {
            break
        }
        when f is {
            &HeadersFrame => {
                t.fatalf("received HEADERS frame; want GOAWAY and a closed connection")
            }
            &GoAwayFrame as f => {
                {
                    let got = f.last_stream_id
                    let want = 1 as uint32
                    if got != want {
                        t.errorf("received GOAWAY with LastStreamId %v, want %v", got, want)
                    }
                }
            }
        }
    }
}

//go:linkname test_server_continuation_after_invalid_header net/http/internal/http2.TestServerContinuationAfterInvalidHeader
export function test_server_continuation_after_invalid_header(t: &testing::T) {
    synctest::test(t, test_server_continuation_after_invalid_header_inner)
}

//go:linkname test_server_continuation_after_invalid_header_inner net/http/internal/http2.testServerContinuationAfterInvalidHeader
function test_server_continuation_after_invalid_header_inner(mutable t: &testing::T) {
    let mutable st = new_server_tester(t, function(w: http::ResponseWriter, r: &http::Request) {
        fmt::println(r.header)
    })
    defer st.close()
    st.greet()
    st.test_conn_framer.write_headers(HeadersFrameParam { stream_id: 1, block_fragment: st.encode_header(), end_stream: true })
    st.test_conn_framer.fr.write_continuation(1, false, st.encode_header_raw("x-invalid-header", "\x00"))
    st.test_conn_framer.fr.write_continuation(1, true, st.encode_header_raw("x-valid-header", "1"))
    let mutable saw_go_away: boolean = false
    loop {
        let f = st.test_conn_framer.read_frame()
        if f == nil {
            break
        }
        when f is {
            &GoAwayFrame => {
                saw_go_away = true
            }
            &HeadersFrame => {
                t.fatalf("received HEADERS frame; want GOAWAY")
            }
        }
    }
    if not saw_go_away {
        t.errorf("connection closed with no GOAWAY frame; want one")
    }
}

//go:linkname test_server_request_cancel_on_error net/http/internal/http2.TestServerRequestCancelOnError
// Issue 67036: A stream error should result in the handler's request context being canceled.
export function test_server_request_cancel_on_error(t: &testing::T) {
    synctest::test(t, test_server_request_cancel_on_error_inner)
}

//go:linkname test_server_request_cancel_on_error_inner net/http/internal/http2.testServerRequestCancelOnError
function test_server_request_cancel_on_error_inner(t: &testing::T) {
    let recvc = Channel<struct {}>::new()
    let donec = Channel<struct {}>::new()
    let mutable st = new_server_tester(t, function(w: http::ResponseWriter, mutable r: &http::Request) {
        recvc.close()
        r.context().done().receive()
        donec.close()
    })
    defer st.close()
    st.greet()
    st.test_conn_framer.write_headers(HeadersFrameParam { stream_id: 1, block_fragment: st.encode_header(), end_stream: true, end_headers: true })
    recvc.receive()
    st.test_conn_framer.write_headers(HeadersFrameParam { stream_id: 1, block_fragment: st.encode_header(), end_stream: true, end_headers: true })
    donec.receive()
}

//go:linkname test_server_set_read_write_deadline_race net/http/internal/http2.TestServerSetReadWriteDeadlineRace
export function test_server_set_read_write_deadline_race(t: &testing::T) {
    synctest::test(t, test_server_set_read_write_deadline_race_inner)
}

//go:linkname test_server_set_read_write_deadline_race_inner net/http/internal/http2.testServerSetReadWriteDeadlineRace
function test_server_set_read_write_deadline_race_inner(mutable t: &testing::T) {
    let mutable ts = new_test_server(t, function(w: http::ResponseWriter, r: &http::Request) {
        let mutable ctl = http::new_response_controller(w)
        ctl.set_read_deadline(time::now().add(3600 * time::SECOND))
        ctl.set_write_deadline(time::now().add(3600 * time::SECOND))
    })
    let (resp, err) = ts.client().get(ts.url)
    if err != nil {
        t.fatal(err)
    }
    resp.body.close()
}

//go:linkname test_server_write_byte_timeout net/http/internal/http2.TestServerWriteByteTimeout
export function test_server_write_byte_timeout(t: &testing::T) {
    synctest::test(t, test_server_write_byte_timeout_inner)
}

//go:linkname test_server_write_byte_timeout_inner net/http/internal/http2.testServerWriteByteTimeout
function test_server_write_byte_timeout_inner(mutable t: &testing::T) {
    const TIMEOUT = 1 * time::SECOND
    let mutable st = new_server_tester(t, function(w: http::ResponseWriter, r: &http::Request) {
        w.write(([byte])::with_length(100))
    }, function(mutable s: &http::Server) {
        s.protocols = protocols("h2c")
    }, function(mutable h2: &http::HTTP2Config) {
        h2.write_byte_timeout = TIMEOUT
    })
    st.greet()
    (assert_as<&SynctestNetConn>(st.cc)).set_read_buffer_size(1)
    st.test_conn_framer.write_headers(HeadersFrameParam { stream_id: 1, block_fragment: st.encode_header(), end_stream: true, end_headers: true })
    for i in 0..<10 {
        st.advance(TIMEOUT - 1)
        {
            let (n, err) = st.cc.read(([byte])::with_length(1))
            if n != 1 or err != nil {
                t.fatalf("read %v: %v, %v; want 1, nil", i, n, err)
            }
        }
    }
    st.advance(1 * time::SECOND)
    st.advance(1 * time::SECOND)
    st.test_conn_framer.want_closed()
}

//go:linkname test_server_ping_sent net/http/internal/http2.TestServerPingSent
export function test_server_ping_sent(t: &testing::T) {
    synctest::test(t, test_server_ping_sent_inner)
}

//go:linkname test_server_ping_sent_inner net/http/internal/http2.testServerPingSent
function test_server_ping_sent_inner(t: &testing::T) {
    const SEND_PING_TIMEOUT = 15 * time::SECOND
    let mutable st = new_server_tester(t, function(w: http::ResponseWriter, r: &http::Request) {
    }, function(mutable h2: &http::HTTP2Config) {
        h2.send_ping_timeout = SEND_PING_TIMEOUT
    })
    st.greet()
    st.test_conn_framer.want_idle()
    st.advance(SEND_PING_TIMEOUT)
    _ = read_frame<&PingFrame>(t, st)
    st.test_conn_framer.want_idle()
    st.advance(14 * time::SECOND)
    st.test_conn_framer.want_idle()
    st.advance(1 * time::SECOND)
    st.test_conn_framer.want_closed()
}

//go:linkname test_server_ping_responded net/http/internal/http2.TestServerPingResponded
export function test_server_ping_responded(t: &testing::T) {
    synctest::test(t, test_server_ping_responded_inner)
}

//go:linkname test_server_ping_responded_inner net/http/internal/http2.testServerPingResponded
function test_server_ping_responded_inner(t: &testing::T) {
    const SEND_PING_TIMEOUT = 15 * time::SECOND
    let mutable st = new_server_tester(t, function(w: http::ResponseWriter, r: &http::Request) {
    }, function(mutable h2: &http::HTTP2Config) {
        h2.send_ping_timeout = SEND_PING_TIMEOUT
    })
    st.greet()
    st.test_conn_framer.want_idle()
    st.advance(SEND_PING_TIMEOUT)
    let pf = read_frame<&PingFrame>(t, st)
    st.test_conn_framer.want_idle()
    st.advance(14 * time::SECOND)
    st.test_conn_framer.want_idle()
    st.test_conn_framer.write_ping(true, pf.data)
    st.advance(2 * time::SECOND)
    st.test_conn_framer.want_idle()
}

//go:linkname test_server_send_data_after_request_body_close net/http/internal/http2.TestServerSendDataAfterRequestBodyClose
// golang.org/issue/15425: test that a handler closing the request
// body doesn't terminate the stream to the peer. (It just stops
// readability from the handler's side, and eventually the client
// runs out of flow control tokens)
export function test_server_send_data_after_request_body_close(t: &testing::T) {
    synctest::test(t, test_server_send_data_after_request_body_close_inner)
}

//go:linkname test_server_send_data_after_request_body_close_inner net/http/internal/http2.testServerSendDataAfterRequestBodyClose
function test_server_send_data_after_request_body_close_inner(t: &testing::T) {
    let mutable st = new_server_tester(t, nil)
    st.greet()
    st.test_conn_framer.write_headers(HeadersFrameParam { stream_id: 1, block_fragment: st.encode_header(), end_stream: false, end_headers: true })
    let mutable call = st.next_handler_call()
    call.do(function(w: http::ResponseWriter, req: &http::Request) {
        w.write("one" as [byte])
        http::new_response_controller(w).flush()
    })
    st.test_conn_framer.want_frame_type(FRAME_HEADERS)
    st.test_conn_framer.want_data(WantData { stream_id: 1, end_stream: false, data: "one" as [byte] })
    st.test_conn_framer.want_idle()
    call.do(function(w: http::ResponseWriter, req: &http::Request) {
        req.body.close()
    })
    st.test_conn_framer.want_idle()
    st.test_conn_framer.write_data(1, false, "client-sent data" as [byte])
    st.test_conn_framer.want_idle()
    call.do(function(w: http::ResponseWriter, req: &http::Request) {
        w.write("two" as [byte])
        http::new_response_controller(w).flush()
    })
    st.test_conn_framer.want_data(WantData { stream_id: 1, end_stream: false, data: "two" as [byte] })
    st.test_conn_framer.want_idle()
}

//go:linkname test_server_setting_no_rfc7540_priorities net/http/internal/http2.TestServerSettingNoRFC7540Priorities
export function test_server_setting_no_rfc7540_priorities(t: &testing::T) {
    synctest::test(t, test_server_setting_no_rfc7540_priorities_inner)
}

//go:linkname test_server_setting_no_rfc7540_priorities_inner net/http/internal/http2.testServerSettingNoRFC7540Priorities
function test_server_setting_no_rfc7540_priorities_inner(mutable t: &testing::T) {
    const WANT_NO_RFC7540_SETTING = true
    let mutable st = new_server_tester(t, nil)
    defer st.close()
    let mutable got_no_rfc7540_setting: boolean = false
    st.greet_and_check_settings(function(s: Setting) -> Error {
        if s.id != SETTING_NO_RFC7540_PRIORITIES {
            return nil
        }
        got_no_rfc7540_setting = s.val == 1
        return nil
    })
    if WANT_NO_RFC7540_SETTING != got_no_rfc7540_setting {
        t.errorf("want SETTINGS_NO_RFC7540_PRIORITIES to be %v, got %v", WANT_NO_RFC7540_SETTING, got_no_rfc7540_setting)
    }
}

//go:linkname test_server_setting_no_rfc7540_priorities_invalid net/http/internal/http2.TestServerSettingNoRFC7540PrioritiesInvalid
export function test_server_setting_no_rfc7540_priorities_invalid(t: &testing::T) {
    synctest::test(t, test_server_setting_no_rfc7540_priorities_invalid_inner)
}

//go:linkname test_server_setting_no_rfc7540_priorities_invalid_inner net/http/internal/http2.testServerSettingNoRFC7540PrioritiesInvalid
function test_server_setting_no_rfc7540_priorities_invalid_inner(t: &testing::T) {
    let mutable st = new_server_tester(t, nil)
    defer st.close()
    st.write_preface()
    st.test_conn_framer.write_settings(Setting { id: SETTING_NO_RFC7540_PRIORITIES, val: 2 })
    synctest::wait()
    st.test_conn_framer.read_frame()
    st.test_conn_framer.read_frame()
    st.test_conn_framer.want_go_away(0, ERR_CODE_PROTOCOL)
}

//go:linkname test_server_rfc9218_priority_small_payload net/http/internal/http2.TestServerRFC9218PrioritySmallPayload
// This test documents current behavior, rather than ideal behavior that we
// would necessarily like to see. Refer to go.dev/issues/75936 for details.
export function test_server_rfc9218_priority_small_payload(t: &testing::T) {
    synctest::test(t, test_server_rfc9218_priority_small_payload_inner)
}

//go:linkname test_server_rfc9218_priority_small_payload_inner net/http/internal/http2.testServerRFC9218PrioritySmallPayload
function test_server_rfc9218_priority_small_payload_inner(mutable t: &testing::T) {
    let mutable end_test = false
    let mutable st = new_server_tester(t, function(w: http::ResponseWriter, r: &http::Request) {
        while not end_test {
            w.write("a" as [byte])
            {
                let (f, ok) = try_as<http::Flusher>(w)
                if ok {
                    f.flush()
                }
            }
        }
    }, function(mutable s: &http::Server) {
        s.protocols = protocols("h2c")
    })
    st.greet()
    {
        let (mutable sync_conn, ok) = try_as<&SynctestNetConn>(st.cc)
        if ok {
            sync_conn.set_read_buffer_size(1)
        } else {
            t.fatal("Server connection is not synctestNetConn")
        }
    }
    defer st.close()
    defer function() {
        end_test = true
    }()
    {
        let mutable i = 1
        while i <= 19 {
            let mutable urgency = 0 as uint8
            if i > 10 {
                urgency = 7
            }
            st.test_conn_framer.write_headers(HeadersFrameParam {
                stream_id: i as uint32,
                block_fragment: st.encode_header("priority", fmt::sprintf("u=%d", urgency)),
                end_stream: true,
                end_headers: true,
            })
            synctest::wait()
            i += 2
        }
    }
    let mutable stream_write_count = ({uint32: integer})::new()
    let total_write_count = 10000
    for _ in 0..<total_write_count {
        let f = st.test_conn_framer.read_frame()
        if f == nil {
            break
        }
        stream_write_count[f.header().stream_id] += 1
    }
    for (stream_id, write_count) in stream_write_count {
        let expected_write_count = total_write_count / stream_write_count.length()
        let error_margin = expected_write_count / 100
        if write_count >= expected_write_count + error_margin or write_count <= expected_write_count - error_margin {
            t.errorf("Expected stream %v to receive %v±%v writes, got %v", stream_id, expected_write_count, error_margin, write_count)
        }
    }
}

//go:linkname test_server_rfc9218_priority net/http/internal/http2.TestServerRFC9218Priority
export function test_server_rfc9218_priority(t: &testing::T) {
    synctest::test(t, test_server_rfc9218_priority_inner)
}

//go:linkname test_server_rfc9218_priority_inner net/http/internal/http2.testServerRFC9218Priority
function test_server_rfc9218_priority_inner(mutable t: &testing::T) {
    let mutable st = new_server_tester(t, function(w: http::ResponseWriter, r: &http::Request) {
        w.write(slices::repeat("a" as [byte], 16 << 20))
        {
            let (f, ok) = try_as<http::Flusher>(w)
            if ok {
                f.flush()
            }
        }
    }, function(mutable s: &http::Server) {
        s.protocols = protocols("h2c")
    })
    defer st.close()
    st.greet()
    {
        let (mutable sync_conn, ok) = try_as<&SynctestNetConn>(st.cc)
        if ok {
            sync_conn.set_read_buffer_size(1)
        } else {
            t.fatal("Server connection is not synctestNetConn")
        }
    }
    st.test_conn_framer.write_window_update(0, 1 << 30)
    synctest::wait()
    for i in 0..<8 {
        let stream_id = (i * 2 + 1) as uint32
        let urgency = 7 - i
        st.test_conn_framer.write_headers(HeadersFrameParam {
            stream_id: stream_id,
            block_fragment: st.encode_header("priority", fmt::sprintf("u=%d", urgency)),
            end_stream: true,
            end_headers: true,
        })
    }
    synctest::wait()
    let mutable last_frame = ({uint32: integer})::new()
    {
        let mutable i = 0
        loop {
            let f = st.test_conn_framer.read_frame()
            if f == nil {
                break
            }
            last_frame[f.header().stream_id] = i
            i += 1
        }
    }
    for i in 0..<7 {
        let stream_id = (i * 2 + 1) as uint32
        let next_stream_id = stream_id + 2
        if last_frame[stream_id] < last_frame[next_stream_id] {
            t.errorf("stream %d finished before stream %d unexpectedly", stream_id, next_stream_id)
        }
    }
}

//go:linkname test_server_rfc9218_priority_ignored_when_proxied net/http/internal/http2.TestServerRFC9218PriorityIgnoredWhenProxied
export function test_server_rfc9218_priority_ignored_when_proxied(t: &testing::T) {
    synctest::test(t, test_server_rfc9218_priority_ignored_when_proxied_inner)
}

//go:linkname test_server_rfc9218_priority_ignored_when_proxied_inner net/http/internal/http2.testServerRFC9218PriorityIgnoredWhenProxied
function test_server_rfc9218_priority_ignored_when_proxied_inner(mutable t: &testing::T) {
    let mutable st = new_server_tester(t, function(w: http::ResponseWriter, r: &http::Request) {
        w.write(slices::repeat("a" as [byte], 16 << 20))
        {
            let (f, ok) = try_as<http::Flusher>(w)
            if ok {
                f.flush()
            }
        }
    }, function(mutable s: &http::Server) {
        s.protocols = protocols("h2c")
    })
    defer st.close()
    st.greet()
    {
        let (mutable sync_conn, ok) = try_as<&SynctestNetConn>(st.cc)
        if ok {
            sync_conn.set_read_buffer_size(1)
        } else {
            t.fatal("Server connection is not synctestNetConn")
        }
    }
    st.test_conn_framer.write_window_update(0, 1 << 30)
    synctest::wait()
    for i in 0..<8 {
        let stream_id = (i * 2 + 1) as uint32
        let urgency = 7 - i
        st.test_conn_framer.write_headers(HeadersFrameParam {
            stream_id: stream_id,
            block_fragment: st.encode_header("priority", fmt::sprintf("u=%d", urgency), "via", "a proxy"),
            end_stream: true,
            end_headers: true,
        })
    }
    synctest::wait()
    let mutable stream_frame_order: [uint32] = nil
    {
        let mutable f = st.test_conn_framer.read_frame()
        while f != nil {
            stream_frame_order = stream_frame_order.appending(f.header().stream_id)
            f = st.test_conn_framer.read_frame()
        }
    }
    let half = stream_frame_order[stream_frame_order.length() / 4..<stream_frame_order.length() * 3 / 4]
    if not slices::equal(slices::compact(half), half) {
        t.errorf("want stream to be processed in round-robin manner when proxied, got: %v", stream_frame_order)
    }
}

//go:linkname test_server_rfc9218_priority_aware net/http/internal/http2.TestServerRFC9218PriorityAware
export function test_server_rfc9218_priority_aware(t: &testing::T) {
    synctest::test(t, test_server_rfc9218_priority_aware_inner)
}

//go:linkname test_server_rfc9218_priority_aware_inner net/http/internal/http2.testServerRFC9218PriorityAware
function test_server_rfc9218_priority_aware_inner(mutable t: &testing::T) {
    let mutable st = new_server_tester(t, function(w: http::ResponseWriter, r: &http::Request) {
        w.write(slices::repeat("a" as [byte], 16 << 20))
        {
            let (f, ok) = try_as<http::Flusher>(w)
            if ok {
                f.flush()
            }
        }
    }, function(mutable s: &http::Server) {
        s.protocols = protocols("h2c")
    })
    defer st.close()
    st.greet()
    {
        let (mutable sync_conn, ok) = try_as<&SynctestNetConn>(st.cc)
        if ok {
            sync_conn.set_read_buffer_size(1)
        } else {
            t.fatal("Server connection is not synctestNetConn")
        }
    }
    st.test_conn_framer.write_window_update(0, 1 << 30)
    synctest::wait()
    let stream_count = 10
    for i in 0..<stream_count {
        let stream_id = (i * 2 + 1) as uint32
        st.test_conn_framer.write_headers(HeadersFrameParam { stream_id: stream_id, block_fragment: st.encode_header(), end_stream: true, end_headers: true })
    }
    synctest::wait()
    let mutable stream_frame_order: [uint32] = nil
    {
        let mutable f = st.test_conn_framer.read_frame()
        while f != nil {
            stream_frame_order = stream_frame_order.appending(f.header().stream_id)
            f = st.test_conn_framer.read_frame()
        }
    }
    let half = stream_frame_order[stream_frame_order.length() / 4..<stream_frame_order.length() * 3 / 4]
    if not slices::equal(slices::compact(half), half) {
        t.errorf("want stream to be processed in round-robin manner when unaware of priority, got: %v", stream_frame_order)
    }
    st.test_conn_framer.write_priority_update(1, "")
    synctest::wait()
    stream_frame_order = []
    for i in 0..<stream_count {
        i += stream_count
        let stream_id = (i * 2 + 1) as uint32
        st.test_conn_framer.write_headers(HeadersFrameParam { stream_id: stream_id, block_fragment: st.encode_header(), end_stream: true, end_headers: true })
    }
    {
        let mutable f = st.test_conn_framer.read_frame()
        while f != nil {
            stream_frame_order = stream_frame_order.appending(f.header().stream_id)
            f = st.test_conn_framer.read_frame()
        }
    }
    if not slices::equal(slices::compact(half), half) {
        t.errorf("want stream to be processed one-by-one to completion when aware of priority, got: %v", stream_frame_order)
    }
}

//go:linkname test_server_invalid_path_header net/http/internal/http2.TestServerInvalidPathHeader
export function test_server_invalid_path_header(t: &testing::T) {
    synctest::test(t, test_server_invalid_path_header_inner)
}

//go:linkname test_server_invalid_path_header_inner net/http/internal/http2.testServerInvalidPathHeader
function test_server_invalid_path_header_inner(t: &testing::T) {
    for path in ["", "\x00", "https://example.com/"] {
        test_server_rejects_stream(t, ERR_CODE_PROTOCOL, function(mutable st: &ServerTester) {
            st.test_conn_framer.fr.allow_illegal_writes = true
            st.test_conn_framer.write_headers(HeadersFrameParam { stream_id: 1, block_fragment: st.encode_header(":path", path), end_stream: true, end_headers: true })
        })
    }
}

//go:linkname test_server_path_initial_slashes net/http/internal/http2.TestServerPathInitialSlashes
export function test_server_path_initial_slashes(t: &testing::T) {
    synctest::test(t, test_server_path_initial_slashes_inner)
}

//go:linkname test_server_path_initial_slashes_inner net/http/internal/http2.testServerPathInitialSlashes
function test_server_path_initial_slashes_inner(mutable t: &testing::T) {
    let mutable st = new_server_tester(t, nil)
    st.greet()
    // This path should be passed through unchanged,
    // and not interpreted as a protocol-relative URL or have initial /s stripped.
    const PATH = "//narf.com/path"
    st.test_conn_framer.write_headers(HeadersFrameParam { stream_id: 1, block_fragment: st.encode_header(":path", PATH), end_stream: true, end_headers: true })
    let call = st.next_handler_call()
    {
        let got = call.req.url.host
        let want = ""
        if got != want {
            t.errorf("got req.URL.Host %q, want %q", got, want)
        }
    }
    {
        let got = call.req.url.path
        let want = PATH
        if got != want {
            t.errorf("got req.URL.Path %q, want %q", got, want)
        }
    }
}

//go:linkname test_server_settings_flow_control_update_beyond_limit net/http/internal/http2.TestServerSettingsFlowControlUpdateBeyondLimit
// "An endpoint MUST treat a change to SETTINGS_INITIAL_WINDOW_SIZE
// that causes any flow-control window to exceed the maximum size as
// a connection error (Section 5.4.1) of type FLOW_CONTROL_ERROR."
// -- https://www.rfc-editor.org/rfc/rfc9113.html#section-6.9.2-7
export function test_server_settings_flow_control_update_beyond_limit(t: &testing::T) {
    synctest::test(t, test_server_settings_flow_control_update_beyond_limit_inner)
}

//go:linkname test_server_settings_flow_control_update_beyond_limit_inner net/http/internal/http2.testServerSettingsFlowControlUpdateBeyondLimit
function test_server_settings_flow_control_update_beyond_limit_inner(t: &testing::T) {
    let mutable st = new_server_tester(t, nil)
    st.greet()
    st.test_conn_framer.write_headers(HeadersFrameParam {
        stream_id: 1,
        block_fragment: st.encode_header(":method", "POST"),
        end_stream: false,
        end_headers: true,
    })
    let call = st.next_handler_call()
    http::new_response_controller(call.w).flush()
    st.test_conn_framer.want_frame_type(FRAME_HEADERS)
    // Give this stream some additional flow control.
    const WINDOW_INCREASE = 1000
    st.test_conn_framer.write_window_update(1, WINDOW_INCREASE)
    st.test_conn_framer.want_idle()
    // Adjust the initial flow control window. The stream is now over the limit.
    const MAX_WINDOW_SIZE = (1 << 31) - 1
    const MAX_INITIAL_WINDOW_SIZE = MAX_WINDOW_SIZE - WINDOW_INCREASE
    st.test_conn_framer.write_settings(Setting { id: SETTING_INITIAL_WINDOW_SIZE, val: MAX_INITIAL_WINDOW_SIZE + 1 })
    st.test_conn_framer.want_settings_ack()
    call.w.write("hello" as [byte])
    http::new_response_controller(call.w).flush()
    st.test_conn_framer.want_go_away(1, ERR_CODE_FLOW_CONTROL)
}

//go:linkname test_server_settings_flow_control_update_within_limit net/http/internal/http2.TestServerSettingsFlowControlUpdateWithinLimit
// Counterpart to TestServerSettingsFlowControlUpdateBeyondLimit:
// A SETTINGS update which doesn't quite put a stream over the flow control limit.
export function test_server_settings_flow_control_update_within_limit(t: &testing::T) {
    synctest::test(t, test_server_settings_flow_control_update_within_limit_inner)
}

//go:linkname test_server_settings_flow_control_update_within_limit_inner net/http/internal/http2.testServerSettingsFlowControlUpdateWithinLimit
function test_server_settings_flow_control_update_within_limit_inner(t: &testing::T) {
    let mutable st = new_server_tester(t, nil)
    st.greet()
    st.test_conn_framer.write_headers(HeadersFrameParam {
        stream_id: 1,
        block_fragment: st.encode_header(":method", "POST"),
        end_stream: false,
        end_headers: true,
    })
    let call = st.next_handler_call()
    http::new_response_controller(call.w).flush()
    st.test_conn_framer.want_frame_type(FRAME_HEADERS)
    // Give this stream some additional flow control.
    const WINDOW_INCREASE = 1000
    st.test_conn_framer.write_window_update(1, WINDOW_INCREASE)
    st.test_conn_framer.want_idle()
    // Adjust the initial flow control window. The stream is just within the limit.
    const MAX_WINDOW_SIZE = (1 << 31) - 1
    const MAX_INITIAL_WINDOW_SIZE = MAX_WINDOW_SIZE - WINDOW_INCREASE
    st.test_conn_framer.write_settings(Setting { id: SETTING_INITIAL_WINDOW_SIZE, val: MAX_INITIAL_WINDOW_SIZE })
    st.test_conn_framer.want_settings_ack()
    call.w.write("hello" as [byte])
    http::new_response_controller(call.w).flush()
    st.test_conn_framer.want_frame_type(FRAME_DATA)
    st.test_conn_framer.want_idle()
}

//go:linkname test_consistent_constants net/http/internal/http2.TestConsistentConstants
export function test_consistent_constants(mutable t: &testing::T) {
    {
        let h1 = http::DEFAULT_MAX_HEADER_BYTES
        let h2 = http2::DEFAULT_MAX_HEADER_BYTES
        if h1 != h2 {
            t.errorf("DefaultMaxHeaderBytes: http (%v) != http2 (%v)", h1, h2)
        }
    }
    {
        let h1 = http::TIME_FORMAT
        let h2 = http2::TIME_FORMAT
        if h1 != h2 {
            t.errorf("TimeFormat: http (%v) != http2 (%v)", h1, h2)
        }
    }
}

//go:linkname test_server_tls_config net/http/internal/http2.testServerTLSConfig
let mutable test_server_tls_config: &tls::Config

//go:linkname test_client_tls_config net/http/internal/http2.testClientTLSConfig
let mutable test_client_tls_config: &tls::Config

function init() {
    let (cert, mutable err) = tls::x509_key_pair(testcert::localhost_cert, testcert::localhost_key)
    if err != nil {
        panic(err)
    }
    test_server_tls_config = &tls::Config { certificates: [cert], next_protos: ["h2"] }
    let mutable x509_cert: &x509::Certificate = nil
    (x509_cert, err) = x509::parse_certificate(cert.certificate[0])
    if err != nil {
        panic(err)
    }
    let mutable certpool = x509::new_cert_pool()
    certpool.add_cert(x509_cert)
    test_client_tls_config = &tls::Config { insecure_skip_verify: true, root_c_as: certpool, next_protos: ["h2"] }
}

function protocols(protos: [string]...) -> &http::Protocols {
    let mutable p = &http::Protocols {}
    for s in protos {
        when s is {
            "h1" => {
                p.set_http1(true)
            }
            "h2" => {
                p.set_http2(true)
            }
            "h2c" => {
                p.set_unencrypted_http2(true)
            }
            _ => {
                panic("unknown protocol: " + s)
            }
        }
    }
    return p
}

//go:linkname transport_from_h1_transport net/http/internal/http2.transportFromH1Transport
extern function transport_from_h1_transport(tr: &http::Transport) -> any
