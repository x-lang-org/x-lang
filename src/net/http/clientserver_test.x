// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Tests that use both the client & server, in both HTTP/1 and HTTP/2 mode.

// Translated from go1.27.5 src/net/http/clientserver_test.go
module http_test

import bytes
import compress.gzip
import context
import crypto.rand
import crypto.sha1
import crypto.tls
import fmt
import hash
import io
import log
import maps
import net
import net.http
import net.http as .
import net.http.httptest
import net.http.httptrace
import net.http.httputil
import net.textproto
import net.url
import os
import reflect
import runtime
import slices
import strconv
import strings
import sync
import sync.atomic
import testing
import testing.synctest
import time
import "golang.org/x/net/quic"
import unsafe as _
import "golang.org/x/net/http3" as _

//go:linkname register_http3_transport net/http.registerHTTP3Transport
extern function register_http3_transport(_: &http::Transport) -> Channel<&quic::Endpoint>

//go:linkname register_http3_server net/http.registerHTTP3Server
extern function register_http3_server(_: &http::Server) -> Channel<&quic::Endpoint>

type TestMode = string

const HTTP1_MODE = "h1" as TestMode

const HTTPS1_MODE = "https1" as TestMode

const HTTP2_MODE = "h2" as TestMode

const HTTP2_UNENCRYPTED_MODE = "h2unencrypted" as TestMode

const HTTP3_MODE = "h3" as TestMode

type TestAddMode = [TestMode]

type TestSkipMode = [TestMode]

//go:linkname http3_skipped_mode net/http.http3SkippedMode
// http3_skipped_mode is a convenient alias for []testMode{http1Mode, http2Mode},
// which was the default test mode used by run and runSynctest prior to HTTP/3
// development.
// As we work on getting net/http tests to pass for our x/net HTTP/3
// implementation, tests that still use http3SkippedMode are essentially a list
// of TODOs on what work needs to be done for our HTTP/3 implementation to
// reach basic feature parity with our HTTP/1 and HTTP/2 implementations
let http3_skipped_mode: [TestMode] = [HTTP1_MODE, HTTP2_MODE]

export function (m: TestMode).scheme() -> string {
    when m is {
        HTTP1_MODE | HTTP2_UNENCRYPTED_MODE => {
            return "http"
        }
        HTTPS1_MODE | HTTP2_MODE | HTTP3_MODE => {
            return "https"
        }
    }
    panic("unknown testMode")
}

struct TestNotParallelOpt {}

//go:linkname test_not_parallel net/http.testNotParallel
let test_not_parallel = TestNotParallelOpt {}

export interface TBRun<T> extends testing::TB {
    function run(_: string, _: (T) -> unit) -> boolean
}

// run runs a client/server test in a variety of test configurations.
// Tests execute in HTTP/1.1 and HTTP/2 modes by default.
// To run in a different set of configurations, pass a []testMode option.
// Tests call t.Parallel() by default.
// To disable parallel execution, pass the testNotParallel option.
function run<T: TBRun<T>>(t: T, f: (T, TestMode) -> unit, opts: [any]...) {
    t.helper()
    let mutable modes: [TestMode] = [HTTP1_MODE, HTTP2_MODE, HTTP3_MODE]
    let mutable parallel = true
    for opt in opts {
        {
            let opt = opt
            when opt is {
                TestAddMode as opt => {
                    for m in opt {
                        if not slices::contains(modes, m) {
                            modes = modes.appending(m)
                        }
                    }
                }
                TestSkipMode as opt => {
                    modes = slices::delete_func(modes, function(m: TestMode) -> boolean {
                        return slices::contains(opt, m)
                    })
                }
                [TestMode] as opt => {
                    modes = opt
                }
                TestNotParallelOpt => {
                    parallel = false
                }
                _ => {
                    t.fatalf("unknown option type %T", opt)
                }
            }
        }
    }
    {
        let (t, ok) = try_as<&testing::T>(t as any)
        if ok and parallel {
            set_parallel(t)
        }
    }
    for mode in modes {
        if mode == HTTP3_MODE {
            continue
        }
        t.run(mode as string, function(t: T) {
            t.helper()
            {
                let (t, ok) = try_as<&testing::T>(t as any)
                if ok and parallel {
                    set_parallel(t)
                }
            }
            t.cleanup(function() {
                after_test(t)
            })
            f(t, mode)
        })
    }
}

//go:linkname run_synctest net/http.runSynctest
// run_synctest is run combined with synctest.Run.
// The TB passed to f arranges for cleanup functions to be run in the synctest bubble.
function run_synctest(t: &testing::T, f: (&testing::T, TestMode) -> unit, opts: [any]...) {
    run(t, function(t: &testing::T, mode: TestMode) {
        synctest::test(t, function(t: &testing::T) {
            f(t, mode)
        })
    }, opts...)
}

struct ClientServerTest {
    t: testing::TB,
    h2: boolean,
    h: Handler,
    ts: &httptest::Server,
    tr: &Transport,
    c: &Client,
    li: &FakeNetListener,
}

function (mutable t: &ClientServerTest).close() {
    t.tr.close_idle_connections()
    t.ts.close()
}

function (mutable t: &ClientServerTest).get_url(u: string) -> string {
    let (res, mutable err) = t.c.get(u)
    if err != nil {
        t.t.fatal(err)
    }
    defer res.body.close()
    let mutable slurp: [byte] = nil
    (slurp, err) = io::read_all(res.body)
    if err != nil {
        t.t.fatal(err)
    }
    return slurp as string
}

function (t: &ClientServerTest).scheme() -> string {
    if t.h2 {
        return "https"
    }
    return "http"
}

//go:linkname opt_quiet_log net/http.optQuietLog
let opt_quiet_log = function(mutable ts: &httptest::Server) {
    ts.config.error_log = quiet_log
}

//go:linkname opt_with_server_log net/http.optWithServerLog
function opt_with_server_log(lg: &log::Logger) -> (&httptest::Server) -> unit {
    return function(mutable ts: &httptest::Server) {
        ts.config.error_log = lg
    }
}

//go:linkname opt_fake_net net/http.optFakeNet
let opt_fake_net = &struct {}

//go:linkname new_client_server_test net/http.newClientServerTest
// new_client_server_test creates and starts an httptest.Server.
// The mode parameter selects the implementation to test:
// HTTP/1, HTTP/2, etc. Tests using newClientServerTest should use
// the 'run' function, which will start a subtests for each tested mode.
// The vararg opts parameter can include functions to configure the
// test server or transport.
// func(*httptest.Server) // run before starting the server
// func(*http.Transport)
// The optFakeNet option configures the server and client to use a fake network implementation,
// suitable for use in testing/synctest tests.
function new_client_server_test(t: testing::TB, mode: TestMode, h: Handler, mutable opts: [any]...) -> &ClientServerTest {
    if mode == HTTP2_MODE or mode == HTTP2_UNENCRYPTED_MODE {
        cond_skip_http2(t)
    }
    let mutable cst = &ClientServerTest { t: t, h2: mode == HTTP2_MODE, h: h }
    let mutable transport_funcs: [(&Transport) -> unit] = nil
    {
        let idx = slices::index(opts, opt_fake_net as any)
        when {
            idx >= 0 => {
                opts = slices::delete(opts, idx, idx + 1)
                cst.li = fake_net_listen()
                cst.ts = &httptest::Server { config: &Server { handler: h }, listener: cst.li }
                transport_funcs = transport_funcs.appending(function(mutable tr: &Transport) {
                    tr.dial_context = function(ctx: context::Context, network: string, addr: string) -> (net::Conn, Error) {
                        return (cst.li.connect(), nil)
                    }
                })
            }
            mode == HTTP3_MODE => {
                cst.ts = &httptest::Server { config: &Server { handler: h } }
            }
            _ => {
                cst.ts = httptest::new_unstarted_server(h)
            }
        }
    }
    for opt in opts {
        {
            let opt = opt
            when opt is {
                (&Transport) -> unit as opt => {
                    transport_funcs = transport_funcs.appending(opt)
                }
                (&httptest::Server) -> unit as opt => {
                    opt(cst.ts)
                }
                (&Server) -> unit as opt => {
                    opt(cst.ts.config)
                }
                _ => {
                    t.fatalf("unhandled option type %T", opt)
                }
            }
        }
    }
    if cst.ts.config.error_log == nil {
        cst.ts.config.error_log = log::new(TestLogWriter { t: t }, "", 0)
    }
    let mutable p = &Protocols {}
    if cst.ts.config.protocols == nil {
        cst.ts.config.protocols = p
    }
    when mode is {
        HTTP1_MODE => {
            p.set_http1(true)
            cst.ts.start()
        }
        HTTPS1_MODE => {
            p.set_http1(true)
            cst.ts.start_tls()
        }
        HTTP2_UNENCRYPTED_MODE => {
            p.set_unencrypted_http2(true)
            cst.ts.start()
        }
        HTTP2_MODE => {
            p.set_http2(true)
            cst.ts.enable_http2 = true
            cst.ts.tls = cst.ts.config.tls_config
            cst.ts.start_tls()
        }
        HTTP3_MODE => {
            http::protocol_set_http3(p)
            cst.ts.tls = cst.ts.config.tls_config
            cst.ts.start_tls()
            let endpoint_ch = register_http3_server(cst.ts.config)
            cst.ts.config.tls_config = cst.ts.tls
            cst.ts.config.addr = ":0"
            concurrently { cst.ts.config.listen_and_serve_tls("", "") }
            let mutable endpoint = endpoint_ch.receive()
            let port = strconv::itoa(endpoint.local_addr().port() as integer)
            {
                let addr = endpoint.local_addr().addr()
                when {
                    not addr.is_unspecified() => {
                        cst.ts.url = "https://" + endpoint.local_addr().string()
                    }
                    addr.is4() => {
                        cst.ts.url = "https://" + net::join_host_port("127.0.0.1", port)
                    }
                    addr.is6() => {
                        cst.ts.url = "https://" + net::join_host_port("::1", port)
                    }
                    _ => {
                        t.fatalf("unknown address family for %v", endpoint.local_addr())
                    }
                }
            }
            t.cleanup(function() {
                let (ctx, cancel) = context::with_timeout(context::background(), time::SECOND)
                defer cancel()
                cst.ts.config.shutdown(ctx)
            })
        }
        _ => {
            t.fatalf("unknown test mode %v", mode)
        }
    }
    cst.c = cst.ts.client()
    cst.tr = assert_as<&Transport>(cst.c.transport)
    for f in transport_funcs {
        f(cst.tr)
    }
    if cst.tr.protocols == nil {
        cst.tr.protocols = p
    }
    if mode == HTTP3_MODE {
        let endpoint_ch = register_http3_transport(cst.tr)
        let test_done_ch = Channel<any>::new()
        let mutable wg = sync::WaitGroup {}
        t.cleanup(function() {
            test_done_ch.close()
            wg.wait()
        })
        wg.go(function() {
            loop {
                wait race {
                    let mutable e = endpoint_ch.receive() => {
                        t.cleanup(function() {
                            let (ctx, cancel) = context::with_timeout(context::background(), time::SECOND)
                            defer cancel()
                            if e != nil {
                                e.close(ctx)
                            }
                        })
                    }
                    test_done_ch.receive() => {
                        return
                    }
                }
            }
        })
    }
    t.cleanup(function() {
        cst.close()
    })
    return cst
}

struct TestLogWriter {
    t: testing::TB,
}

export function (w: TestLogWriter).write(b: [byte]) -> (integer, Error) {
    w.t.logf("server log: %v", strings::trim_space(b as string))
    return (b.length(), nil)
}

//go:linkname test_new_client_server_test net/http.TestNewClientServerTest
// Testing the newClientServerTest helper itself.
export function test_new_client_server_test(mutable t: &testing::T) {
    let modes: [TestMode] = [HTTP1_MODE, HTTPS1_MODE, HTTP2_MODE]
    t.run("realnet", function(t: &testing::T) {
        run(t, function(t: &testing::T, mode: TestMode) {
            test_new_client_server_test_inner(t, mode)
        }, modes)
    })
    t.run("synctest", function(t: &testing::T) {
        run_synctest(t, function(t: &testing::T, mode: TestMode) {
            test_new_client_server_test_inner(t, mode, opt_fake_net)
        }, modes)
    })
}

//go:linkname test_new_client_server_test_inner net/http.testNewClientServerTest
function test_new_client_server_test_inner(mutable t: &testing::T, mode: TestMode, opts: [any]...) {
    let mutable got = struct { export mutex: sync::Mutex, proto: string, has_tls: boolean } {}
    let h = function(w: ResponseWriter, r: &Request) {
        got.mutex.lock()
        defer got.mutex.unlock()
        got.proto = r.proto
        got.has_tls = r.tls != nil
    } as HandlerFunc
    let mutable cst = new_client_server_test(t, mode, h, opts...)
    {
        let (_, err) = cst.c.head(cst.ts.url)
        if err != nil {
            t.fatal(err)
        }
    }
    let mutable want_proto: string = ""
    let mutable want_tls: boolean = false
    when mode is {
        HTTP1_MODE => {
            want_proto = "HTTP/1.1"
            want_tls = false
        }
        HTTPS1_MODE => {
            want_proto = "HTTP/1.1"
            want_tls = true
        }
        HTTP2_MODE => {
            want_proto = "HTTP/2.0"
            want_tls = true
        }
    }
    if got.proto != want_proto {
        t.errorf("req.Proto = %q, want %q", got.proto, want_proto)
    }
    if got.has_tls != want_tls {
        t.errorf("req.TLS set: %v, want %v", got.has_tls, want_tls)
    }
}

//go:linkname test_chunked_response_headers net/http.TestChunkedResponseHeaders
export function test_chunked_response_headers(t: &testing::T) {
    run(t, test_chunked_response_headers_inner, http3_skipped_mode)
}

//go:linkname test_chunked_response_headers_inner net/http.testChunkedResponseHeaders
function test_chunked_response_headers_inner(mutable t: &testing::T, mode: TestMode) {
    log::set_output(io::discard)
    defer log::set_output(os::stderr)
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        w.header().set("Content-Length", "intentional gibberish")
        (assert_as<Flusher>(w)).flush()
        fmt::fprintf(w, "I am a chunked response.")
    } as HandlerFunc)
    let (res, err) = cst.c.get(cst.ts.url)
    if err != nil {
        t.fatalf("Get error: %v", err)
    }
    defer res.body.close()
    {
        let g = res.content_length
        let e = (-1) as int64
        if g != e {
            t.errorf("expected ContentLength of %d; got %d", e, g)
        }
    }
    let mutable want_te = ["chunked"]
    if mode == HTTP2_MODE {
        want_te = nil
    }
    if not slices::equal(res.transfer_encoding, want_te) {
        t.errorf("TransferEncoding = %v; want %v", res.transfer_encoding, want_te)
    }
    {
        let (got, have_cl) = res.header["Content-Length"]
        if have_cl {
            t.errorf("Unexpected Content-Length: %q", got)
        }
    }
}

type ReqFunc = (&Client, string) -> (&Response, Error)

// H12Compare is a test that compares HTTP/1 and HTTP/2 behavior
// against each other.
struct H12Compare {
    export handler: (ResponseWriter, &Request) -> unit,
    export req_func: ReqFunc,
    export check_response: (string, &Response) -> unit,
    export early_check_response: (string, &Response) -> unit,
    export opts: [any],
}

function (tt: H12Compare).req_func_inner() -> ReqFunc {
    if tt.req_func == nil {
        return (&Client)::get
    }
    return tt.req_func
}

function (tt: H12Compare).run(mutable t: &testing::T) {
    set_parallel(t)
    let mutable cst1 = new_client_server_test(t, HTTP1_MODE, tt.handler as HandlerFunc, tt.opts...)
    defer cst1.close()
    let mutable cst2 = new_client_server_test(t, HTTP2_MODE, tt.handler as HandlerFunc, tt.opts...)
    defer cst2.close()
    let (mutable res1, mutable err) = tt.req_func_inner()(cst1.c, cst1.ts.url)
    if err != nil {
        t.errorf("HTTP/1 request: %v", err)
        return
    }
    let mutable res2: &http::Response = nil
    (res2, err) = tt.req_func_inner()(cst2.c, cst2.ts.url)
    if err != nil {
        t.errorf("HTTP/2 request: %v", err)
        return
    }
    {
        let fn = tt.early_check_response
        if fn != nil {
            fn("HTTP/1.1", res1)
            fn("HTTP/2.0", res2)
        }
    }
    tt.normalize_res(t, res1, "HTTP/1.1")
    tt.normalize_res(t, res2, "HTTP/2.0")
    let res1body = res1.body
    let res2body = res2.body
    let eres1 = mostly_copy(res1)
    let eres2 = mostly_copy(res2)
    if not reflect::deep_equal(eres1, eres2) {
        t.errorf("Response headers to handler differed:\nhttp/1 (%v):\n\t%#v\nhttp/2 (%v):\n\t%#v", cst1.ts.url, eres1, cst2.ts.url, eres2)
    }
    if not reflect::deep_equal(res1body, res2body) {
        t.errorf("Response bodies to handler differed.\nhttp1: %v\nhttp2: %v\n", res1body, res2body)
    }
    {
        let fn = tt.check_response
        if fn != nil {
            (res1.body, res2.body) = (res1body, res2body)
            fn("HTTP/1.1", res1)
            fn("HTTP/2.0", res2)
        }
    }
}

//go:linkname mostly_copy net/http.mostlyCopy
function mostly_copy(r: &Response) -> &Response {
    let mutable c = *r
    c.body = nil
    c.transfer_encoding = nil
    c.tls = nil
    c.request = nil
    return &c
}

struct SlurpResult {
    export read_closer: io::ReadCloser,
    body: [byte],
    err: Error,
}

export function (self_recv: SlurpResult).close() -> Error {
    return self_recv.read_closer.close()
}

export function (self_recv: SlurpResult).read(p: [byte]) -> (integer, Error) {
    return self_recv.read_closer.read(p)
}

export function (sr: SlurpResult).string() -> string {
    return fmt::sprintf("body %q; err %v", sr.body, sr.err)
}

function (tt: H12Compare).normalize_res(mutable t: &testing::T, mutable res: &Response, want_proto: string) {
    if res.proto == want_proto or res.proto == "HTTP/IGNORE" {
        (res.proto, res.proto_major, res.proto_minor) = ("", 0, 0)
    } else {
        t.errorf("got %q response; want %q", res.proto, want_proto)
    }
    let (slurp, err) = io::read_all(res.body)
    res.body.close()
    res.body = SlurpResult { read_closer: io::nop_closer(bytes::new_reader(slurp)), body: slurp, err: err }
    for (i, v) in res.header["Date"] {
        res.header["Date"][i] = strings::repeat("x", v.length())
    }
    if res.request == nil {
        t.errorf("for %s, no request", want_proto)
    }
    if (res.tls != nil) != (want_proto == "HTTP/2.0") {
        t.errorf("TLS set = %v; want %v", res.tls != nil, res.tls == nil)
    }
}

//go:linkname test_h12_head_content_length_no_body net/http.TestH12_HeadContentLengthNoBody
// Issue 13532
export function test_h12_head_content_length_no_body(t: &testing::T) {
    H12Compare { req_func: (&Client)::head, handler: function(w: ResponseWriter, r: &Request) {
    } }.run(t)
}

//go:linkname test_h12_head_content_length_small_body net/http.TestH12_HeadContentLengthSmallBody
export function test_h12_head_content_length_small_body(t: &testing::T) {
    H12Compare { req_func: (&Client)::head, handler: function(w: ResponseWriter, r: &Request) {
        io::write_string(w, "small")
    } }.run(t)
}

//go:linkname test_h12_head_content_length_large_body net/http.TestH12_HeadContentLengthLargeBody
export function test_h12_head_content_length_large_body(t: &testing::T) {
    H12Compare { req_func: (&Client)::head, handler: function(w: ResponseWriter, r: &Request) {
        let chunk = strings::repeat("x", 512 << 10)
        {
            let mutable i = 0
            while i < 10 {
                io::write_string(w, chunk)
                i += 1
            }
        }
    } }.run(t)
}

//go:linkname test_h12_200_no_body net/http.TestH12_200NoBody
export function test_h12_200_no_body(t: &testing::T) {
    H12Compare { handler: function(w: ResponseWriter, r: &Request) {
    } }.run(t)
}

//go:linkname test_h2_204_no_body net/http.TestH2_204NoBody
export function test_h2_204_no_body(t: &testing::T) {
    test_h12_no_body(t, 204)
}

//go:linkname test_h2_304_no_body net/http.TestH2_304NoBody
export function test_h2_304_no_body(t: &testing::T) {
    test_h12_no_body(t, 304)
}

//go:linkname test_h2_404_no_body net/http.TestH2_404NoBody
export function test_h2_404_no_body(t: &testing::T) {
    test_h12_no_body(t, 404)
}

//go:linkname test_h12_no_body net/http.testH12_noBody
function test_h12_no_body(t: &testing::T, status: integer) {
    H12Compare { handler: function(w: ResponseWriter, r: &Request) {
        w.write_header(status)
    } }.run(t)
}

//go:linkname test_h12_small_body net/http.TestH12_SmallBody
export function test_h12_small_body(t: &testing::T) {
    H12Compare { handler: function(w: ResponseWriter, r: &Request) {
        io::write_string(w, "small body")
    } }.run(t)
}

//go:linkname test_h12_explicit_content_length net/http.TestH12_ExplicitContentLength
export function test_h12_explicit_content_length(t: &testing::T) {
    H12Compare { handler: function(w: ResponseWriter, r: &Request) {
        w.header().set("Content-Length", "3")
        io::write_string(w, "foo")
    } }.run(t)
}

//go:linkname test_h12_flush_before_body net/http.TestH12_FlushBeforeBody
export function test_h12_flush_before_body(t: &testing::T) {
    H12Compare { handler: function(w: ResponseWriter, r: &Request) {
        (assert_as<Flusher>(w)).flush()
        io::write_string(w, "foo")
    } }.run(t)
}

//go:linkname test_h12_flush_mid_body net/http.TestH12_FlushMidBody
export function test_h12_flush_mid_body(t: &testing::T) {
    H12Compare { handler: function(w: ResponseWriter, r: &Request) {
        io::write_string(w, "foo")
        (assert_as<Flusher>(w)).flush()
        io::write_string(w, "bar")
    } }.run(t)
}

//go:linkname test_h12_head_explicit_len net/http.TestH12_Head_ExplicitLen
export function test_h12_head_explicit_len(mutable t: &testing::T) {
    H12Compare { req_func: (&Client)::head, handler: function(w: ResponseWriter, r: &Request) {
        if r.method != "HEAD" {
            t.errorf("unexpected method %q", r.method)
        }
        w.header().set("Content-Length", "1235")
    } }.run(t)
}

//go:linkname test_h12_head_implicit_len net/http.TestH12_Head_ImplicitLen
export function test_h12_head_implicit_len(mutable t: &testing::T) {
    H12Compare { req_func: (&Client)::head, handler: function(w: ResponseWriter, r: &Request) {
        if r.method != "HEAD" {
            t.errorf("unexpected method %q", r.method)
        }
        io::write_string(w, "foo")
    } }.run(t)
}

//go:linkname test_h12_handler_writes_too_little net/http.TestH12_HandlerWritesTooLittle
export function test_h12_handler_writes_too_little(mutable t: &testing::T) {
    H12Compare { handler: function(w: ResponseWriter, r: &Request) {
        w.header().set("Content-Length", "3")
        io::write_string(w, "12")
    }, check_response: function(proto: string, res: &Response) {
        let (sr, ok) = try_as<SlurpResult>(res.body)
        if not ok {
            t.errorf("%s body is %T; want slurpResult", proto, res.body)
            return
        }
        if sr.err != io::err_unexpected_eof {
            t.errorf("%s read error = %v; want io.ErrUnexpectedEOF", proto, sr.err)
        }
        if sr.body as string != "12" {
            t.errorf("%s body = %q; want %q", proto, sr.body, "12")
        }
    } }.run(t)
}

//go:linkname test_handler_writes_too_much net/http.TestHandlerWritesTooMuch
// Tests that the HTTP/1 and HTTP/2 servers prevent handlers from
// writing more than they declared. This test does not test whether
// the transport deals with too much data, though, since the server
// doesn't make it possible to send bogus data. For those tests, see
// transport_test.go (for HTTP/1) or x/net/http2/transport_test.go
// (for HTTP/2).
export function test_handler_writes_too_much(t: &testing::T) {
    run(t, test_handler_writes_too_much_inner)
}

//go:linkname test_handler_writes_too_much_inner net/http.testHandlerWritesTooMuch
function test_handler_writes_too_much_inner(mutable t: &testing::T, mode: TestMode) {
    let want_body = "123" as [byte]
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        let mutable rc = new_response_controller(w)
        w.header().set("Content-Length", fmt::sprintf("%v", want_body.length()))
        rc.flush()
        w.write(want_body)
        rc.flush()
        let (n, mutable err) = io::write_string(w, "x")
        if err == nil {
            err = rc.flush()
        }
        if err == nil {
            t.errorf("for proto %q, final write = %v, %v; want _, some error", r.proto, n, err)
        }
    } as HandlerFunc)
    let (res, err) = cst.c.get(cst.ts.url)
    if err != nil {
        t.fatal(err)
    }
    defer res.body.close()
    let (got_body, _) = io::read_all(res.body)
    if not bytes::equal(got_body, want_body) {
        t.fatalf("got response body: %q; want %q", got_body, want_body)
    }
}

//go:linkname test_h12_auto_gzip net/http.TestH12_AutoGzip
// Verify that both our HTTP/1 and HTTP/2 request and auto-decompress gzip.
// Some hosts send gzip even if you don't ask for it; see golang.org/issue/13298
export function test_h12_auto_gzip(mutable t: &testing::T) {
    H12Compare { handler: function(w: ResponseWriter, r: &Request) {
        {
            let ae = r.header.get("Accept-Encoding")
            if ae != "gzip" {
                t.errorf("%s Accept-Encoding = %q; want gzip", r.proto, ae)
            }
        }
        w.header().set("Content-Encoding", "gzip")
        let mutable gz = gzip::new_writer(w)
        io::write_string(gz, "I am some gzipped content. Go go go go go go go go go go go go should compress well.")
        gz.close()
    } }.run(t)
}

//go:linkname test_h12_auto_gzip_disabled net/http.TestH12_AutoGzip_Disabled
export function test_h12_auto_gzip_disabled(mutable t: &testing::T) {
    H12Compare { opts: [function(mutable tr: &Transport) {
        tr.disable_compression = true
    }], handler: function(w: ResponseWriter, r: &Request) {
        fmt::fprintf(w, "%q", r.header["Accept-Encoding"])
        {
            let ae = r.header.get("Accept-Encoding")
            if ae != "" {
                t.errorf("%s Accept-Encoding = %q; want empty", r.proto, ae)
            }
        }
    } }.run(t)
}

//go:linkname test304_responses net/http.Test304Responses
// test304_responses verifies that 304s don't declare that they're
// chunking in their response headers and aren't allowed to produce
// output.
export function test304_responses(t: &testing::T) {
    run(t, test304_responses_inner)
}

//go:linkname test304_responses_inner net/http.test304Responses
function test304_responses_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        w.write_header(STATUS_NOT_MODIFIED)
        let (_, err) = w.write("illegal body" as [byte])
        if err != err_body_not_allowed {
            t.errorf("on Write, expected ErrBodyNotAllowed, got %v", err)
        }
    } as HandlerFunc)
    defer cst.close()
    let (res, mutable err) = cst.c.get(cst.ts.url)
    if err != nil {
        t.fatal(err)
    }
    if res.transfer_encoding.length() > 0 {
        t.errorf("expected no TransferEncoding; got %v", res.transfer_encoding)
    }
    let mutable body: [byte] = nil
    (body, err) = io::read_all(res.body)
    if err != nil {
        t.error(err)
    }
    if body.length() > 0 {
        t.errorf("got unexpected body %q", body as string)
    }
}

//go:linkname test_h12_server_empty_content_length net/http.TestH12_ServerEmptyContentLength
export function test_h12_server_empty_content_length(t: &testing::T) {
    H12Compare { handler: function(w: ResponseWriter, r: &Request) {
        w.header()["Content-Type"] = [""]
        io::write_string(w, "<html><body>hi</body></html>")
    } }.run(t)
}

//go:linkname test_h12_request_content_length_known_non_zero net/http.TestH12_RequestContentLength_Known_NonZero
export function test_h12_request_content_length_known_non_zero(t: &testing::T) {
    h12request_content_length(t, function() -> io::Reader {
        return strings::new_reader("FOUR")
    }, 4)
}

//go:linkname test_h12_request_content_length_known_zero net/http.TestH12_RequestContentLength_Known_Zero
export function test_h12_request_content_length_known_zero(t: &testing::T) {
    h12request_content_length(t, function() -> io::Reader {
        return nil
    }, 0)
}

//go:linkname test_h12_request_content_length_unknown net/http.TestH12_RequestContentLength_Unknown
export function test_h12_request_content_length_unknown(t: &testing::T) {
    h12request_content_length(t, function() -> io::Reader {
        return Anon_clientserver_test_0 { reader: strings::new_reader("Stuff") }
    }, -1)
}

//go:linkname h12request_content_length net/http.h12requestContentLength
function h12request_content_length(mutable t: &testing::T, bodyfn: () -> io::Reader, want_len: int64) {
    H12Compare { handler: function(w: ResponseWriter, r: &Request) {
        w.header().set("Got-Length", fmt::sprint(r.content_length))
        fmt::fprintf(w, "Req.ContentLength=%v", r.content_length)
    }, req_func: function(mutable c: &Client, url: string) -> (&Response, Error) {
        return c.post(url, "text/plain", bodyfn())
    }, check_response: function(proto: string, res: &Response) {
        {
            let got = res.header.get("Got-Length")
            let want = fmt::sprint(want_len)
            if got != want {
                t.errorf("Proto %q got length %q; want %q", proto, got, want)
            }
        }
    } }.run(t)
}

//go:linkname test_cancel_request_mid_body net/http.TestCancelRequestMidBody
// Tests that closing the Request.Cancel channel also while still
// reading the response body. Issue 13159.
export function test_cancel_request_mid_body(t: &testing::T) {
    run(t, test_cancel_request_mid_body_inner, http3_skipped_mode)
}

//go:linkname test_cancel_request_mid_body_inner net/http.testCancelRequestMidBody
function test_cancel_request_mid_body_inner(mutable t: &testing::T, mode: TestMode) {
    let unblock = Channel<boolean>::new()
    let did_flush = Channel<boolean>::new(1)
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        io::write_string(w, "Hello")
        (assert_as<Flusher>(w)).flush()
        did_flush.send(true)
        unblock.receive()
        io::write_string(w, ", world.")
    } as HandlerFunc)
    defer unblock.close()
    let (mutable req, _) = new_request("GET", cst.ts.url, nil)
    let cancel = Channel<struct {}>::new()
    req.cancel = cancel
    let (res, mutable err) = cst.c.do(req)
    if err != nil {
        t.fatal(err)
    }
    defer res.body.close()
    did_flush.receive()
    let mutable first_read = ([byte])::with_length(10)
    let mutable n: integer = 0
    (n, err) = res.body.read(first_read)
    if err != nil {
        t.fatal(err)
    }
    first_read = first_read[..<n]
    cancel.close()
    let mutable rest: [byte] = nil
    (rest, err) = io::read_all(res.body)
    let all = (first_read as string) + (rest as string)
    if all != "Hello" {
        t.errorf("Read %q (%q + %q); want Hello", all, first_read, rest)
    }
    if err != export_err_request_canceled {
        t.errorf("ReadAll error = %v; want %v", err, export_err_request_canceled)
    }
}

//go:linkname test_trailers_client_to_server net/http.TestTrailersClientToServer
// Tests that clients can send trailers to a server and that the server can read them.
export function test_trailers_client_to_server(t: &testing::T) {
    run(t, test_trailers_client_to_server_inner)
}

//go:linkname test_trailers_client_to_server_inner net/http.testTrailersClientToServer
function test_trailers_client_to_server_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        let (slurp, err) = io::read_all(r.body)
        if err != nil {
            t.errorf("Server reading request body: %v", err)
        }
        if slurp as string != "foo" {
            t.errorf("Server read request body %q; want foo", slurp)
        }
        if r.trailer == nil {
            io::write_string(w, "nil Trailer")
        } else {
            let decl = slices::sorted(maps::keys(r.trailer))
            fmt::fprintf(w, "decl: %v, vals: %s, %s", decl, r.trailer.get("Client-Trailer-A"), r.trailer.get("Client-Trailer-B"))
        }
    } as HandlerFunc)
    let mutable req: &Request = nil
    (req, _) = new_request("POST", cst.ts.url, io::multi_reader(function() {
        req.trailer["Client-Trailer-A"] = ["valuea"]
    } as EofReaderFunc, strings::new_reader("foo"), function() {
        req.trailer["Client-Trailer-B"] = ["valueb"]
    } as EofReaderFunc))
    req.trailer = { "Client-Trailer-A": nil, "Client-Trailer-B": nil }
    req.content_length = -1
    let (res, err) = cst.c.do(req)
    if err != nil {
        t.fatal(err)
    }
    {
        let err = want_body(res, err, "decl: [Client-Trailer-A Client-Trailer-B], vals: valuea, valueb")
        if err != nil {
            t.error(err)
        }
    }
}

//go:linkname test_trailers_server_to_client net/http.TestTrailersServerToClient
// Tests that servers send trailers to a client and that the client can read them.
export function test_trailers_server_to_client(t: &testing::T) {
    run(t, function(t: &testing::T, mode: TestMode) {
        test_trailers_server_to_client_inner(t, mode, false)
    }, http3_skipped_mode)
}

//go:linkname test_trailers_server_to_client_flush net/http.TestTrailersServerToClientFlush
export function test_trailers_server_to_client_flush(t: &testing::T) {
    run(t, function(t: &testing::T, mode: TestMode) {
        test_trailers_server_to_client_inner(t, mode, true)
    })
}

//go:linkname test_trailers_server_to_client_inner net/http.testTrailersServerToClient
function test_trailers_server_to_client_inner(mutable t: &testing::T, mode: TestMode, flush: boolean) {
    const BODY = "Some body"
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        w.header().set("Trailer", "Server-Trailer-A, Server-Trailer-B")
        w.header().add("Trailer", "Server-Trailer-C")
        io::write_string(w, BODY)
        if flush {
            (assert_as<Flusher>(w)).flush()
        }
        w.header().set("Server-Trailer-A", "valuea")
        w.header().set("Server-Trailer-C", "valuec")
        w.header().set("Server-Trailer-NotDeclared", "should be omitted")
    } as HandlerFunc)
    let (res, err) = cst.c.get(cst.ts.url)
    if err != nil {
        t.fatal(err)
    }
    let mutable want_header = { "Content-Type": ["text/plain; charset=utf-8"] }
    let mutable want_len = -1
    if mode == HTTP2_MODE and not flush {
        want_len = BODY.length()
        want_header["Content-Length"] = [fmt::sprint(want_len)]
    }
    if res.content_length != want_len as int64 {
        t.errorf("ContentLength = %v; want %v", res.content_length, want_len)
    }
    res.header.remove("Date")
    if not reflect::deep_equal(res.header, want_header) {
        t.errorf("Header = %v; want %v", res.header, want_header)
    }
    {
        let got = res.trailer
        let want = { "Server-Trailer-A": nil, "Server-Trailer-B": nil, "Server-Trailer-C": nil }
        if not reflect::deep_equal(got, want) {
            t.errorf("Trailer before body read = %v; want %v", got, want)
        }
    }
    {
        let err = want_body(res, nil, BODY)
        if err != nil {
            t.fatal(err)
        }
    }
    {
        let got = res.trailer
        let want = { "Server-Trailer-A": ["valuea"], "Server-Trailer-B": nil, "Server-Trailer-C": ["valuec"] }
        if not reflect::deep_equal(got, want) {
            t.errorf("Trailer after body read = %v; want %v", got, want)
        }
    }
}

//go:linkname test_response_body_read_after_close net/http.TestResponseBodyReadAfterClose
// Don't allow a Body.Read after Body.Close. Issue 13648.
export function test_response_body_read_after_close(t: &testing::T) {
    run(t, test_response_body_read_after_close_inner)
}

//go:linkname test_response_body_read_after_close_inner net/http.testResponseBodyReadAfterClose
function test_response_body_read_after_close_inner(mutable t: &testing::T, mode: TestMode) {
    const BODY = "Some body"
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        io::write_string(w, BODY)
    } as HandlerFunc)
    let (res, mutable err) = cst.c.get(cst.ts.url)
    if err != nil {
        t.fatal(err)
    }
    res.body.close()
    let mutable data: [byte] = nil
    (data, err) = io::read_all(res.body)
    if data.length() != 0 or err == nil {
        t.fatalf("ReadAll returned %q, %v; want error", data, err)
    }
}

//go:linkname test_concurrent_read_write_req_body net/http.TestConcurrentReadWriteReqBody
export function test_concurrent_read_write_req_body(t: &testing::T) {
    run(t, test_concurrent_read_write_req_body_inner)
}

//go:linkname test_concurrent_read_write_req_body_inner net/http.testConcurrentReadWriteReqBody
function test_concurrent_read_write_req_body_inner(mutable t: &testing::T, mode: TestMode) {
    const REQ_BODY = "some request body"
    const RES_BODY = "some response body"
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        let mutable wg = sync::WaitGroup {}
        wg.add(2)
        let did_read = Channel<boolean>::new(1)
        concurrently { function() {
            defer wg.done()
            let (data, err) = io::read_all(r.body)
            if data as string != REQ_BODY {
                t.errorf("Handler read %q; want %q", data, REQ_BODY)
            }
            if err != nil {
                t.errorf("Handler Read: %v", err)
            }
            did_read.send(true)
        }() }
        concurrently { function() {
            defer wg.done()
            if mode != HTTP2_MODE {
                did_read.receive()
            }
            io::write_string(w, RES_BODY)
        }() }
        wg.wait()
    } as HandlerFunc)
    let (req, _) = new_request("POST", cst.ts.url, strings::new_reader(REQ_BODY))
    req.header.add("Expect", "100-continue")
    let (res, mutable err) = cst.c.do(req)
    if err != nil {
        t.fatal(err)
    }
    let mutable data: [byte] = nil
    (data, err) = io::read_all(res.body)
    defer res.body.close()
    if err != nil {
        t.fatal(err)
    }
    if data as string != RES_BODY {
        t.errorf("read %q; want %q", data, RES_BODY)
    }
}

//go:linkname test_connect_request net/http.TestConnectRequest
export function test_connect_request(t: &testing::T) {
    run(t, test_connect_request_inner)
}

//go:linkname test_connect_request_inner net/http.testConnectRequest
function test_connect_request_inner(mutable t: &testing::T, mode: TestMode) {
    let gotc = Channel<&Request>::new(1)
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        gotc.send(r)
    } as HandlerFunc)
    let (u, err) = url::parse(cst.ts.url)
    if err != nil {
        t.fatal(err)
    }
    let tests: [struct { req: &Request, want: string }] = [struct { req: &http::Request, want: string } { req: &Request { method: "CONNECT", header: Header::new(), url: u }, want: u.host }, struct { req: &http::Request, want: string } { req: &Request { method: "CONNECT", header: Header::new(), url: u, host: "example.com:123" }, want: "example.com:123" }]
    for (i, tt) in tests {
        let (res, err) = cst.c.do(tt.req)
        if err != nil {
            t.errorf("%d. RoundTrip = %v", i, err)
            continue
        }
        res.body.close()
        let req = gotc.receive()
        if req.method != "CONNECT" {
            t.errorf("method = %q; want CONNECT", req.method)
        }
        if req.host != tt.want {
            t.errorf("Host = %q; want %q", req.host, tt.want)
        }
        if req.url.host != tt.want {
            t.errorf("URL.Host = %q; want %q", req.url.host, tt.want)
        }
    }
}

//go:linkname test_transport_user_agent net/http.TestTransportUserAgent
export function test_transport_user_agent(t: &testing::T) {
    run(t, test_transport_user_agent_inner, http3_skipped_mode)
}

//go:linkname test_transport_user_agent_inner net/http.testTransportUserAgent
function test_transport_user_agent_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        fmt::fprintf(w, "%q", r.header["User-Agent"])
    } as HandlerFunc)
    let either = function(a: string, b: string) -> string {
        if mode == HTTP2_MODE {
            return b
        }
        return a
    }
    let tests: [struct { setup: (&Request) -> unit, want: string }] = [struct { setup: (&http::Request) -> unit, want: string } { setup: function(r: &Request) {
    }, want: either("[\"Go-http-client/1.1\"]", "[\"Go-http-client/2.0\"]") }, struct { setup: (&http::Request) -> unit, want: string } { setup: function(r: &Request) {
        r.header.set("User-Agent", "foo/1.2.3")
    }, want: "[\"foo/1.2.3\"]" }, struct { setup: (&http::Request) -> unit, want: string } { setup: function(mutable r: &Request) {
        r.header["User-Agent"] = ["single", "or", "multiple"]
    }, want: "[\"single\"]" }, struct { setup: (&http::Request) -> unit, want: string } { setup: function(r: &Request) {
        r.header.set("User-Agent", "")
    }, want: "[]" }, struct { setup: (&http::Request) -> unit, want: string } { setup: function(mutable r: &Request) {
        r.header["User-Agent"] = nil
    }, want: "[]" }]
    for (i, tt) in tests {
        let (req, _) = new_request("GET", cst.ts.url, nil)
        tt.setup(req)
        let (res, mutable err) = cst.c.do(req)
        if err != nil {
            t.errorf("%d. RoundTrip = %v", i, err)
            continue
        }
        let mutable slurp: [byte] = nil
        (slurp, err) = io::read_all(res.body)
        res.body.close()
        if err != nil {
            t.errorf("%d. read body = %v", i, err)
            continue
        }
        if slurp as string != tt.want {
            t.errorf("%d. body mismatch.\n got: %s\nwant: %s\n", i, slurp, tt.want)
        }
    }
}

//go:linkname test_star_request_method net/http.TestStarRequestMethod
export function test_star_request_method(mutable t: &testing::T) {
    for method in ["FOO", "OPTIONS"] {
        t.run(method, function(t: &testing::T) {
            run(t, function(t: &testing::T, mode: TestMode) {
                test_star_request_inner(t, method, mode)
            })
        })
    }
}

//go:linkname test_star_request_inner net/http.testStarRequest
function test_star_request_inner(mutable t: &testing::T, method: string, mode: TestMode) {
    let gotc = Channel<&Request>::new(1)
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        w.header().set("foo", "bar")
        gotc.send(r)
        (assert_as<Flusher>(w)).flush()
    } as HandlerFunc)
    let (mutable u, mutable err) = url::parse(cst.ts.url)
    if err != nil {
        t.fatal(err)
    }
    u.path = "*"
    let mutable req = &Request { method: method, header: Header::new(), url: u }
    let mutable res: &http::Response = nil
    (res, err) = cst.c.do(req)
    if err != nil {
        t.fatalf("RoundTrip = %v", err)
    }
    res.body.close()
    let mutable want_foo = "bar"
    let mutable want_len = (-1) as int64
    if method == "OPTIONS" {
        want_foo = ""
        want_len = 0
    }
    if res.status_code != 200 {
        t.errorf("status code = %v; want %d", res.status, 200)
    }
    if res.content_length != want_len {
        t.errorf("content length = %v; want %d", res.content_length, want_len)
    }
    {
        let got = res.header.get("foo")
        if got != want_foo {
            t.errorf("response \"foo\" header = %q; want %q", got, want_foo)
        }
    }
    wait race {
        req = gotc.receive() => {
        }
        _ => {
            req = nil
        }
    }
    if req == nil {
        if method != "OPTIONS" {
            t.fatalf("handler never got request")
        }
        return
    }
    if req.method != method {
        t.errorf("method = %q; want %q", req.method, method)
    }
    if req.url.path != "*" {
        t.errorf("URL.Path = %q; want *", req.url.path)
    }
    if req.request_uri != "*" {
        t.errorf("RequestURI = %q; want *", req.request_uri)
    }
}

//go:linkname test_transport_discards_unneeded_conns net/http.TestTransportDiscardsUnneededConns
// Issue 13957
export function test_transport_discards_unneeded_conns(t: &testing::T) {
    run(t, test_transport_discards_unneeded_conns_inner, ([TestMode]) { HTTP2_MODE })
}

//go:linkname test_transport_discards_unneeded_conns_inner net/http.testTransportDiscardsUnneededConns
function test_transport_discards_unneeded_conns_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        fmt::fprintf(w, "Hello, %v", r.remote_addr)
    } as HandlerFunc)
    defer cst.close()
    let mutable num_open: int32 = 0
    let mutable num_close: int32 = 0
    let tls_config = &tls::Config { insecure_skip_verify: true }
    let mutable tr = &Transport { tls_client_config: tls_config, dial_tls: function(_: string, addr: string) -> (net::Conn, Error) {
        time::sleep(10 * time::MILLISECOND)
        let (rc, err) = net::dial("tcp", addr)
        if err != nil {
            return (nil, err)
        }
        atomic::add_int32(&num_open, 1)
        let c = NoteCloseConn { conn: rc, close_func: function() {
            atomic::add_int32(&num_close, 1)
        } }
        return (tls::client(c, tls_config), nil)
    }, protocols: &Protocols {} }
    tr.protocols.set_http2(true)
    defer tr.close_idle_connections()
    let mutable c = &Client { transport: tr }
    const N = 10
    let got_body = Channel<string>::new(N)
    let mutable wg = sync::WaitGroup {}
    {
        let mutable i = 0
        while i < N {
            wg.add(1)
            concurrently { function() {
                defer wg.done()
                let (mutable resp, mutable err) = c.get(cst.ts.url)
                if err != nil {
                    time::sleep(10 * time::MILLISECOND)
                    (resp, err) = c.get(cst.ts.url)
                    if err != nil {
                        t.errorf("Get: %v", err)
                        return
                    }
                }
                defer resp.body.close()
                let mutable slurp: [byte] = nil
                (slurp, err) = io::read_all(resp.body)
                if err != nil {
                    t.error(err)
                }
                got_body.send(slurp as string)
            }() }
            i += 1
        }
    }
    wg.wait()
    got_body.close()
    let mutable last: string = ""
    for got in got_body {
        if last == "" {
            last = got
            continue
        }
        if got != last {
            t.errorf("Response body changed: %q -> %q", last, got)
        }
    }
    let mutable open: int32 = 0
    let mutable close: int32 = 0
    {
        let mutable i = 0
        while i < 150 {
            (open, close) = (atomic::load_int32(&num_open), atomic::load_int32(&num_close))
            if open < 1 {
                t.fatalf("open = %d; want at least", open)
            }
            if close == open - 1 {
                return
            }
            time::sleep(10 * time::MILLISECOND)
            i += 1
        }
    }
    t.errorf("%d connections opened, %d closed; want %d to close", open, close, open - 1)
}

//go:linkname test_transport_gc_request net/http.TestTransportGCRequest
// tests that Transport doesn't retain a pointer to the provided request.
export function test_transport_gc_request(t: &testing::T) {
    run(t, function(mutable t: &testing::T, mode: TestMode) {
        t.run("Body", function(t: &testing::T) {
            test_transport_gc_request_inner(t, mode, true)
        })
        t.run("NoBody", function(t: &testing::T) {
            test_transport_gc_request_inner(t, mode, false)
        })
    })
}

//go:linkname test_transport_gc_request_inner net/http.testTransportGCRequest
function test_transport_gc_request_inner(mutable t: &testing::T, mode: TestMode, body: boolean) {
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        io::read_all(r.body)
        if body {
            io::write_string(w, "Hello.")
        }
    } as HandlerFunc)
    let did_gc = Channel<struct {}>::new()
    function() {
        let body = strings::new_reader("some body")
        let (req, _) = new_request("POST", cst.ts.url, body)
        runtime::add_cleanup(req, function(ch: Channel<struct {}>) {
            ch.close()
        }, did_gc)
        let (res, err) = cst.c.do(req)
        if err != nil {
            t.fatal(err)
        }
        {
            let (_, err) = io::read_all(res.body)
            if err != nil {
                t.fatal(err)
            }
        }
        {
            let err = res.body.close()
            if err != nil {
                t.fatal(err)
            }
        }
    }()
    loop {
        wait race {
            did_gc.receive() => {
                return
            }
            time::after(1 * time::MILLISECOND).receive() => {
                runtime::gc()
            }
        }
    }
}

//go:linkname test_transport_rejects_invalid_headers net/http.TestTransportRejectsInvalidHeaders
export function test_transport_rejects_invalid_headers(t: &testing::T) {
    run(t, test_transport_rejects_invalid_headers_inner, http3_skipped_mode)
}

//go:linkname test_transport_rejects_invalid_headers_inner net/http.testTransportRejectsInvalidHeaders
function test_transport_rejects_invalid_headers_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        fmt::fprintf(w, "Handler saw headers: %q", r.header)
    } as HandlerFunc, opt_quiet_log)
    cst.tr.disable_keep_alives = true
    let tests: [struct { key: string, val: string, ok: boolean }] = [
        struct { key: string, val: string, ok: boolean } { key: "Foo", val: "capital-key", ok: true },
        struct { key: string, val: string, ok: boolean } { key: "Foo", val: "foo\x00bar", ok: false },
        struct { key: string, val: string, ok: boolean } { key: "Foo", val: "two\nlines", ok: false },
        struct { key: string, val: string, ok: boolean } { key: "bogus\nkey", val: "v", ok: false },
        struct { key: string, val: string, ok: boolean } { key: "A space", val: "v", ok: false },
        struct { key: string, val: string, ok: boolean } { key: "имя", val: "v", ok: false },
        struct { key: string, val: string, ok: boolean } { key: "name", val: "валю", ok: true },
        struct { key: string, val: string, ok: boolean } { key: "", val: "v", ok: false },
        struct { key: string, val: string, ok: boolean } { key: "k", val: "", ok: true }
    ]
    for tt in tests {
        let dialedc = Channel<boolean>::new(1)
        cst.tr.dial = function(netw: string, addr: string) -> (net::Conn, Error) {
            dialedc.send(true)
            return net::dial(netw, addr)
        }
        let (mutable req, _) = new_request("GET", cst.ts.url, nil)
        req.header[tt.key] = [tt.val]
        let (res, err) = cst.c.do(req)
        let mutable body: [byte] = nil
        if err == nil {
            (body, _) = io::read_all(res.body)
            res.body.close()
        }
        let mutable dialed: boolean = false
        wait race {
            dialedc.receive() => {
                dialed = true
            }
            _ => {
            }
        }
        if not tt.ok and dialed {
            t.errorf("For key %q, value %q, transport dialed. Expected local failure. Response was: (%v, %v)\nServer replied with: %s", tt.key, tt.val, res, err, body)
        } else if (err == nil) != tt.ok {
            t.errorf("For key %q, value %q; got err = %v; want ok=%v", tt.key, tt.val, err, tt.ok)
        }
    }
}

//go:linkname test_interrupt_with_panic net/http.TestInterruptWithPanic
export function test_interrupt_with_panic(t: &testing::T) {
    run(t, function(mutable t: &testing::T, mode: TestMode) {
        t.run("boom", function(t: &testing::T) {
            test_interrupt_with_panic_inner(t, mode, "boom")
        })
        t.run("nil", function(mutable t: &testing::T) {
            t.setenv("GODEBUG", "panicnil=1")
            test_interrupt_with_panic_inner(t, mode, nil)
        })
        t.run("ErrAbortHandler", function(t: &testing::T) {
            test_interrupt_with_panic_inner(t, mode, err_abort_handler)
        })
    }, test_not_parallel, http3_skipped_mode)
}

//go:linkname test_interrupt_with_panic_inner net/http.testInterruptWithPanic
function test_interrupt_with_panic_inner(mutable t: &testing::T, mode: TestMode, panic_value: any) {
    const MSG = "hello"
    let test_done = Channel<struct {}>::new()
    defer test_done.close()
    let mutable error_log = LockedBytesBuffer {}
    let got_headers = Channel<boolean>::new(1)
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        io::write_string(w, MSG)
        (assert_as<Flusher>(w)).flush()
        wait race {
            got_headers.receive() => {
            }
            test_done.receive() => {
            }
        }
        panic(panic_value)
    } as HandlerFunc, function(mutable ts: &httptest::Server) {
        ts.config.error_log = log::new(&error_log, "", 0)
    })
    let (res, mutable err) = cst.c.get(cst.ts.url)
    if err != nil {
        t.fatal(err)
    }
    got_headers.send(true)
    defer res.body.close()
    let mutable slurp: [byte] = nil
    (slurp, err) = io::read_all(res.body)
    if slurp as string != MSG {
        t.errorf("client read %q; want %q", slurp, MSG)
    }
    if err == nil {
        t.errorf("client read all successfully; want some error")
    }
    let log_output = function() -> string {
        error_log.mutex.lock()
        defer error_log.mutex.unlock()
        return error_log.buffer.string()
    }
    let want_stack_logged = panic_value != nil and panic_value != err_abort_handler
    wait_condition(t, 10 * time::MILLISECOND, function(d: time::Duration) -> boolean {
        let got_log = log_output()
        if not want_stack_logged {
            if got_log == "" {
                return true
            }
            t.fatalf("want no log output; got: %s", got_log)
        }
        if got_log == "" {
            if d > 0 {
                t.logf("wanted a stack trace logged; got nothing after %v", d)
            }
            return false
        }
        if not strings::contains(got_log, "created by ") and strings::count(got_log, "\n") < 6 {
            if d > 0 {
                t.logf("output doesn't look like a panic stack trace after %v. Got: %s", d, got_log)
            }
            return false
        }
        return true
    })
}

struct LockedBytesBuffer {
    export mutex: sync::Mutex,
    export buffer: bytes::Buffer,
}

export function (self_recv: &LockedBytesBuffer).available() -> integer {
    return self_recv.buffer.available()
}

export function (self_recv: &LockedBytesBuffer).available_buffer() -> [byte] {
    return self_recv.buffer.available_buffer()
}

export function (self_recv: &LockedBytesBuffer).bytes() -> [byte] {
    return self_recv.buffer.bytes()
}

export function (self_recv: &LockedBytesBuffer).cap() -> integer {
    return self_recv.buffer.cap()
}

export function (self_recv: &LockedBytesBuffer).grow(n: integer) {
    self_recv.buffer.grow(n)
}

export function (self_recv: &LockedBytesBuffer).len() -> integer {
    return self_recv.buffer.len()
}

export function (self_recv: &LockedBytesBuffer).lock() {
    self_recv.mutex.lock()
}

export function (self_recv: &LockedBytesBuffer).next(n: integer) -> [byte] {
    return self_recv.buffer.next(n)
}

export function (self_recv: &LockedBytesBuffer).peek(n: integer) -> ([byte], Error) {
    return self_recv.buffer.peek(n)
}

export function (self_recv: &LockedBytesBuffer).read(p: [byte]) -> (integer, Error) {
    return self_recv.buffer.read(p)
}

export function (self_recv: &LockedBytesBuffer).read_byte() -> (byte, Error) {
    return self_recv.buffer.read_byte()
}

export function (self_recv: &LockedBytesBuffer).read_bytes(delim: byte) -> ([byte], Error) {
    return self_recv.buffer.read_bytes(delim)
}

export function (self_recv: &LockedBytesBuffer).read_from(r: io::Reader) -> (int64, Error) {
    return self_recv.buffer.read_from(r)
}

export function (self_recv: &LockedBytesBuffer).read_rune() -> (int32, integer, Error) {
    return self_recv.buffer.read_rune()
}

export function (self_recv: &LockedBytesBuffer).read_string(delim: byte) -> (string, Error) {
    return self_recv.buffer.read_string(delim)
}

export function (self_recv: &LockedBytesBuffer).reset() {
    self_recv.buffer.reset()
}

export function (self_recv: &LockedBytesBuffer).string() -> string {
    return self_recv.buffer.string()
}

export function (self_recv: &LockedBytesBuffer).truncate(n: integer) {
    self_recv.buffer.truncate(n)
}

export function (self_recv: &LockedBytesBuffer).try_lock() -> boolean {
    return self_recv.mutex.try_lock()
}

export function (self_recv: &LockedBytesBuffer).unlock() {
    self_recv.mutex.unlock()
}

export function (self_recv: &LockedBytesBuffer).unread_byte() -> Error {
    return self_recv.buffer.unread_byte()
}

export function (self_recv: &LockedBytesBuffer).unread_rune() -> Error {
    return self_recv.buffer.unread_rune()
}

export function (self_recv: &LockedBytesBuffer).write_byte(c: byte) -> Error {
    return self_recv.buffer.write_byte(c)
}

export function (self_recv: &LockedBytesBuffer).write_rune(r: int32) -> (integer, Error) {
    return self_recv.buffer.write_rune(r)
}

export function (self_recv: &LockedBytesBuffer).write_string(s: string) -> (integer, Error) {
    return self_recv.buffer.write_string(s)
}

export function (self_recv: &LockedBytesBuffer).write_to(w: io::Writer) -> (int64, Error) {
    return self_recv.buffer.write_to(w)
}

export function (mutable b: &LockedBytesBuffer).write(p: [byte]) -> (integer, Error) {
    b.mutex.lock()
    defer b.mutex.unlock()
    return b.buffer.write(p)
}

//go:linkname test_h12_auto_gzip_with_dump_response net/http.TestH12_AutoGzipWithDumpResponse
// Issue 15366
export function test_h12_auto_gzip_with_dump_response(mutable t: &testing::T) {
    H12Compare { handler: function(w: ResponseWriter, r: &Request) {
        let h = w.header()
        h.set("Content-Encoding", "gzip")
        h.set("Content-Length", "23")
        io::write_string(w, "\x1f\x8b\b\x00\x00\x00\x00\x00\x00\x00s\xf3\xf7\a\x00\xab'\xd4\x1a\x03\x00\x00\x00")
    }, early_check_response: function(proto: string, res: &Response) {
        if not res.uncompressed {
            t.errorf("%s: expected Uncompressed to be set", proto)
        }
        let (dump, err) = httputil::dump_response(res, true)
        if err != nil {
            t.errorf("%s: DumpResponse: %v", proto, err)
            return
        }
        if strings::contains(dump as string, "Connection: close") {
            t.errorf("%s: should not see \"Connection: close\" in dump; got:\n%s", proto, dump)
        }
        if not strings::contains(dump as string, "FOO") {
            t.errorf("%s: should see \"FOO\" in response; got:\n%s", proto, dump)
        }
    } }.run(t)
}

//go:linkname test_close_idle_connections net/http.TestCloseIdleConnections
// Issue 14607
export function test_close_idle_connections(t: &testing::T) {
    run(t, test_close_idle_connections_inner)
}

//go:linkname test_close_idle_connections_inner net/http.testCloseIdleConnections
function test_close_idle_connections_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        w.header().set("X-Addr", r.remote_addr)
    } as HandlerFunc)
    let get = function() -> string {
        let (res, err) = cst.c.get(cst.ts.url)
        if err != nil {
            t.fatal(err)
        }
        res.body.close()
        let v = res.header.get("X-Addr")
        if v == "" {
            t.fatal("didn't get X-Addr")
        }
        return v
    }
    let a1 = get()
    cst.tr.close_idle_connections()
    let a2 = get()
    if a1 == a2 {
        t.errorf("didn't close connection")
    }
}

struct NoteCloseConn {
    export conn: net::Conn,
    close_func: () -> unit,
}

export function (self_recv: NoteCloseConn).local_addr() -> net::Addr {
    return self_recv.conn.local_addr()
}

export function (self_recv: NoteCloseConn).read(b: [byte]) -> (integer, Error) {
    return self_recv.conn.read(b)
}

export function (self_recv: NoteCloseConn).remote_addr() -> net::Addr {
    return self_recv.conn.remote_addr()
}

export function (self_recv: NoteCloseConn).set_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_deadline(t)
}

export function (self_recv: NoteCloseConn).set_read_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_read_deadline(t)
}

export function (self_recv: NoteCloseConn).set_write_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_write_deadline(t)
}

export function (self_recv: NoteCloseConn).write(b: [byte]) -> (integer, Error) {
    return self_recv.conn.write(b)
}

export function (x: NoteCloseConn).close() -> Error {
    x.close_func()
    return x.conn.close()
}

struct TestErrorReader {
    t: &testing::T,
}

export function (mutable r: TestErrorReader).read(p: [byte]) -> (integer, Error) {
    r.t.error("unexpected Read call")
    return (0, io::eof)
}

//go:linkname test_no_sniff_expect_request_body net/http.TestNoSniffExpectRequestBody
export function test_no_sniff_expect_request_body(t: &testing::T) {
    run(t, test_no_sniff_expect_request_body_inner)
}

//go:linkname test_no_sniff_expect_request_body_inner net/http.testNoSniffExpectRequestBody
function test_no_sniff_expect_request_body_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        w.write_header(STATUS_UNAUTHORIZED)
    } as HandlerFunc)
    cst.tr.expect_continue_timeout = 10 * time::SECOND
    let (mutable req, mutable err) = new_request("POST", cst.ts.url, TestErrorReader { t: t })
    if err != nil {
        t.fatal(err)
    }
    req.content_length = 0
    req.header.set("Expect", "100-continue")
    let mutable res: &http::Response = nil
    (res, err) = cst.tr.round_trip(req)
    if err != nil {
        t.fatal(err)
    }
    defer res.body.close()
    if res.status_code != STATUS_UNAUTHORIZED {
        t.errorf("status code = %v; want %v", res.status_code, STATUS_UNAUTHORIZED)
    }
}

//go:linkname test_server_undeclared_trailers net/http.TestServerUndeclaredTrailers
export function test_server_undeclared_trailers(t: &testing::T) {
    run(t, test_server_undeclared_trailers_inner, http3_skipped_mode)
}

//go:linkname test_server_undeclared_trailers_inner net/http.testServerUndeclaredTrailers
function test_server_undeclared_trailers_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        w.header().set("Foo", "Bar")
        w.header().set("Trailer:Foo", "Baz")
        (assert_as<Flusher>(w)).flush()
        w.header().add("Trailer:Foo", "Baz2")
        w.header().set("Trailer:Bar", "Quux")
    } as HandlerFunc)
    let (res, err) = cst.c.get(cst.ts.url)
    if err != nil {
        t.fatal(err)
    }
    {
        let (_, err) = io::copy(io::discard, res.body)
        if err != nil {
            t.fatal(err)
        }
    }
    res.body.close()
    res.header.remove("Date")
    res.header.remove("Content-Type")
    {
        let want = { "Foo": ["Bar"] }
        if not reflect::deep_equal(res.header, want) {
            t.errorf("Header = %#v; want %#v", res.header, want)
        }
    }
    {
        let want = { "Foo": ["Baz", "Baz2"], "Bar": ["Quux"] }
        if not reflect::deep_equal(res.trailer, want) {
            t.errorf("Trailer = %#v; want %#v", res.trailer, want)
        }
    }
}

//go:linkname test_bad_response_after_reading_body net/http.TestBadResponseAfterReadingBody
export function test_bad_response_after_reading_body(t: &testing::T) {
    run(t, test_bad_response_after_reading_body_inner, ([TestMode]) { HTTP1_MODE })
}

//go:linkname test_bad_response_after_reading_body_inner net/http.testBadResponseAfterReadingBody
function test_bad_response_after_reading_body_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        let (_, mutable err) = io::copy(io::discard, r.body)
        if err != nil {
            t.fatal(err)
        }
        let mutable c: net::Conn = nil
        (c, _, err) = (assert_as<Hijacker>(w)).hijack()
        if err != nil {
            t.fatal(err)
        }
        defer c.close()
        fmt::fprintln(c, "some bogus crap")
    } as HandlerFunc)
    let mutable closes = 0
    let (res, err) = cst.c.post(cst.ts.url, "text/plain", CountCloseReader { n: &closes, reader: strings::new_reader("hello") })
    if err == nil {
        res.body.close()
        t.fatal("expected an error to be returned from Post")
    }
    if closes != 1 {
        t.errorf("closes = %d; want 1", closes)
    }
}

//go:linkname test_write_header0 net/http.TestWriteHeader0
export function test_write_header0(t: &testing::T) {
    run(t, test_write_header0_inner)
}

//go:linkname test_write_header0_inner net/http.testWriteHeader0
function test_write_header0_inner(mutable t: &testing::T, mode: TestMode) {
    let gotpanic = Channel<boolean>::new(1)
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        defer gotpanic.close()
        defer function() {
            {
                let e = recover()
                if e != nil {
                    let got = fmt::sprintf("%T, %v", e, e)
                    let want = "string, invalid WriteHeader code 0"
                    if got != want {
                        t.errorf("unexpected panic value:\n got: %v\nwant: %v\n", got, want)
                    }
                    gotpanic.send(true)
                    w.write_header(503)
                }
            }
        }()
        w.write_header(0)
    } as HandlerFunc)
    let (res, err) = cst.c.get(cst.ts.url)
    if err != nil {
        t.fatal(err)
    }
    if res.status_code != 503 {
        t.errorf("Response: %v %q; want 503", res.status_code, res.status)
    }
    if not (gotpanic.receive()) {
        t.error("expected panic in handler")
    }
}

//go:linkname test_write_header_no_code_check net/http.TestWriteHeaderNoCodeCheck
// Issue 23010: don't be super strict checking WriteHeader's code if
// it's not even valid to call WriteHeader then anyway.
export function test_write_header_no_code_check(t: &testing::T) {
    run(t, function(t: &testing::T, mode: TestMode) {
        test_write_header_after_write(t, mode, false)
    }, http3_skipped_mode)
}

//go:linkname test_write_header_no_code_check_h1hijack net/http.TestWriteHeaderNoCodeCheck_h1hijack
export function test_write_header_no_code_check_h1hijack(t: &testing::T) {
    test_write_header_after_write(t, HTTP1_MODE, true)
}

//go:linkname test_write_header_after_write net/http.testWriteHeaderAfterWrite
function test_write_header_after_write(mutable t: &testing::T, mode: TestMode, hijack: boolean) {
    let mutable error_log = LockedBytesBuffer {}
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        if hijack {
            let (conn, _, _) = (assert_as<Hijacker>(w)).hijack()
            defer conn.close()
            conn.write("HTTP/1.1 200 OK\r\nContent-Length: 6\r\n\r\nfoo" as [byte])
            w.write_header(0)
            conn.write("bar" as [byte])
            return
        }
        io::write_string(w, "foo")
        (assert_as<Flusher>(w)).flush()
        w.write_header(0)
        io::write_string(w, "bar")
    } as HandlerFunc, function(mutable ts: &httptest::Server) {
        ts.config.error_log = log::new(&error_log, "", 0)
    })
    let (res, mutable err) = cst.c.get(cst.ts.url)
    if err != nil {
        t.fatal(err)
    }
    defer res.body.close()
    let mutable body: [byte] = nil
    (body, err) = io::read_all(res.body)
    if err != nil {
        t.fatal(err)
    }
    {
        let got = body as string
        let want = "foobar"
        if got != want {
            t.errorf("got = %q; want %q", got, want)
        }
    }
    if mode == HTTP2_MODE {
        return
    }
    let got_log = strings::trim_space(error_log.buffer.string())
    let mutable want_log = "http: superfluous response.WriteHeader call from net/http_test.testWriteHeaderAfterWrite.func1 (clientserver_test.go:"
    if hijack {
        want_log = "http: response.WriteHeader on hijacked connection from net/http_test.testWriteHeaderAfterWrite.func1 (clientserver_test.go:"
    }
    if not strings::has_prefix(got_log, want_log) {
        t.errorf("stderr output = %q; want %q", got_log, want_log)
    }
}

//go:linkname test_bidi_stream_reverse_proxy net/http.TestBidiStreamReverseProxy
export function test_bidi_stream_reverse_proxy(t: &testing::T) {
    run(t, test_bidi_stream_reverse_proxy_inner, ([TestMode]) { HTTP2_MODE })
}

//go:linkname test_bidi_stream_reverse_proxy_inner net/http.testBidiStreamReverseProxy
function test_bidi_stream_reverse_proxy_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable backend = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        {
            let (_, err) = io::copy(w, r.body)
            if err != nil {
                log::printf("bidi backend copy: %v", err)
            }
        }
    } as HandlerFunc)
    let (back_url, mutable err) = url::parse(backend.ts.url)
    if err != nil {
        t.fatal(err)
    }
    let mutable rp = httputil::new_single_host_reverse_proxy(back_url)
    rp.transport = backend.tr
    let proxy = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        rp.serve_http(w, r)
    } as HandlerFunc)
    let body_res = Channel<any>::new(1)
    let (pr, mutable pw) = io::pipe()
    let (req, _) = new_request("PUT", proxy.ts.url, pr)
    const SIZE = 4 << 20
    concurrently { function() {
        let h = sha1::new()
        let (_, err) = io::copy_n(io::multi_writer(h, pw), rand::reader, SIZE)
        concurrently { pw.close() }
        if err != nil {
            t.errorf("body copy: %v", err)
            body_res.send(err)
        } else {
            body_res.send(h)
        }
    }() }
    let mutable res: &http::Response = nil
    (res, err) = backend.c.do(req)
    if err != nil {
        t.fatal(err)
    }
    defer res.body.close()
    let hgot = sha1::new()
    let mutable n: int64 = 0
    (n, err) = io::copy(hgot, res.body)
    if err != nil {
        t.fatal(err)
    }
    if n != SIZE {
        t.fatalf("got %d bytes; want %d", n, SIZE)
    }
    wait race {
        let v = body_res.receive() => {
            when v is {
                _ => {
                    t.fatalf("body copy: %v", err)
                }
                hash::Hash as v => {
                    if not bytes::equal(v.sum(nil), hgot.sum(nil)) {
                        t.errorf("written bytes didn't match received bytes")
                    }
                }
            }
        }
        time::after(10 * time::SECOND).receive() => {
            t.fatal("timeout")
        }
    }
}

//go:linkname test_h12_web_socket_upgrade net/http.TestH12_WebSocketUpgrade
// Always use HTTP/1.1 for WebSocket upgrades.
export function test_h12_web_socket_upgrade(mutable t: &testing::T) {
    H12Compare {
        handler: function(w: ResponseWriter, r: &Request) {
            let h = w.header()
            h.set("Foo", "bar")
        },
        req_func: function(mutable c: &Client, url: string) -> (&Response, Error) {
            let (req, _) = new_request("GET", url, nil)
            req.header.set("Connection", "Upgrade")
            req.header.set("Upgrade", "WebSocket")
            return c.do(req)
        },
        early_check_response: function(proto: string, mutable res: &Response) {
            if res.proto != "HTTP/1.1" {
                t.errorf("%s: expected HTTP/1.1, got %q", proto, res.proto)
            }
            res.proto = "HTTP/IGNORE"
        },
        opts: [function(mutable s: &Server) {
            s.protocols = &Protocols {}
            s.protocols.set_http1(true)
            s.protocols.set_http2(true)
        }],
    }.run(t)
}

//go:linkname test_identity_transfer_encoding net/http.TestIdentityTransferEncoding
export function test_identity_transfer_encoding(t: &testing::T) {
    run(t, test_identity_transfer_encoding_inner)
}

//go:linkname test_identity_transfer_encoding_inner net/http.testIdentityTransferEncoding
function test_identity_transfer_encoding_inner(mutable t: &testing::T, mode: TestMode) {
    const BODY = "body"
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        let (got_body, _) = io::read_all(r.body)
        {
            let got = got_body as string
            let want = BODY
            if got != want {
                t.errorf("got request body = %q; want %q", got, want)
            }
        }
        w.header().set("Transfer-Encoding", "identity")
        w.write_header(STATUS_OK)
        (assert_as<Flusher>(w)).flush()
        io::write_string(w, BODY)
    } as HandlerFunc)
    let (req, _) = new_request("GET", cst.ts.url, strings::new_reader(BODY))
    let (res, mutable err) = cst.c.do(req)
    if err != nil {
        t.fatal(err)
    }
    defer res.body.close()
    let mutable got_body: [byte] = nil
    (got_body, err) = io::read_all(res.body)
    if err != nil {
        t.fatal(err)
    }
    {
        let got = got_body as string
        let want = BODY
        if got != want {
            t.errorf("got response body = %q; want %q", got, want)
        }
    }
}

//go:linkname test_early_hints_request net/http.TestEarlyHintsRequest
export function test_early_hints_request(t: &testing::T) {
    run(t, test_early_hints_request_inner)
}

//go:linkname test_early_hints_request_inner net/http.testEarlyHintsRequest
function test_early_hints_request_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable wg = sync::WaitGroup {}
    wg.add(1)
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        let h = w.header()
        h.add("Content-Length", "123")
        h.add("Link", "</style.css>; rel=preload; as=style")
        h.add("Link", "</script.js>; rel=preload; as=script")
        w.write_header(STATUS_EARLY_HINTS)
        wg.wait()
        h.add("Link", "</foo.js>; rel=preload; as=script")
        w.write_header(STATUS_EARLY_HINTS)
        w.write("Hello" as [byte])
    } as HandlerFunc)
    let check_link_headers = function(mutable t: &testing::T, expected: [string], got: [string]) {
        t.helper()
        if expected.length() != got.length() {
            t.errorf("got %d expected %d", got.length(), expected.length())
        }
        for i in 0..<expected.length() {
            if expected[i] != got[i] {
                t.errorf("got %q expected %q", got[i], expected[i])
            }
        }
    }
    let check_excluded_headers = function(mutable t: &testing::T, header: textproto::MIMEHeader) {
        t.helper()
        for h in ["Content-Length", "Transfer-Encoding"] {
            {
                let (v, ok) = header[h]
                if ok {
                    t.errorf("%s is %q; must not be sent", h, v)
                }
            }
        }
    }
    let mutable resp_counter: uint8 = 0
    let trace = &httptrace::ClientTrace { got1xx_response: function(code: integer, header: textproto::MIMEHeader) -> Error {
        when resp_counter is {
            0 => {
                check_link_headers(t, ["</style.css>; rel=preload; as=style", "</script.js>; rel=preload; as=script"], header["Link"])
                check_excluded_headers(t, header)
                wg.done()
            }
            1 => {
                check_link_headers(t, ["</style.css>; rel=preload; as=style", "</script.js>; rel=preload; as=script", "</foo.js>; rel=preload; as=script"], header["Link"])
                check_excluded_headers(t, header)
            }
            _ => {
                t.error("Unexpected 1xx response")
            }
        }
        resp_counter += 1
        return nil
    } }
    let (req, _) = new_request_with_context(httptrace::with_client_trace(context::background(), trace), "GET", cst.ts.url, nil)
    let (res, err) = cst.c.do(req)
    if err != nil {
        t.fatal(err)
    }
    defer res.body.close()
    check_link_headers(t, ["</style.css>; rel=preload; as=style", "</script.js>; rel=preload; as=script", "</foo.js>; rel=preload; as=script"], res.header["Link"])
    {
        let cl = res.header.get("Content-Length")
        if cl != "123" {
            t.errorf("Content-Length is %q; want 123", cl)
        }
    }
    let (body, _) = io::read_all(res.body)
    if body as string != "Hello" {
        t.errorf("Read body %q; want Hello", body)
    }
}

//go:linkname test_client_server_tls_conn_wrapper net/http.TestClientServerTLSConnWrapper
// test_client_server_tls_conn_wrapper verifies that the Transport and Server can
// negotiate an HTTP/2 connection using a net.Conn that has a
// "ConnectionState() tls.ConnectionState" method but is not a *tls.Conn.
export function test_client_server_tls_conn_wrapper(t: &testing::T) {
    synctest::test(t, function(mutable t: &testing::T) {
        let mutable protocols = &Protocols {}
        protocols.set_http1(true)
        protocols.set_http2(true)
        let mutable li = fake_net_listen()
        let mutable server = &Server { handler: function(w: ResponseWriter, r: &Request) {
            if r.tls == nil {
                t.fatal("server request has no TLS ConnectionState")
            }
        } as HandlerFunc, protocols: protocols }
        defer server.close()
        concurrently { server.serve(&TestListener { accept_field: function() -> (net::Conn, Error) {
            let (conn, err) = li.accept()
            if err != nil {
                return (nil, err)
            }
            return (&TestTLSConn { conn: conn, state: tls::ConnectionState { version: tls::VERSION_TLS13, cipher_suite: tls::TLS_AES_128_GCM_SHA256, negotiated_protocol: "h2" } }, nil)
        }, close_field: li.close, addr_field: li.addr() }) }
        let mutable tr = &Transport { dial_tls: function(network: string, address: string) -> (net::Conn, Error) {
            return (&TestTLSConn { conn: li.connect(), state: tls::ConnectionState { version: tls::VERSION_TLS13, cipher_suite: tls::TLS_AES_128_GCM_SHA256, negotiated_protocol: "h2" } }, nil)
        }, protocols: protocols }
        let (req, _) = new_request("GET", "https://example.tld", nil)
        let (resp, err) = tr.round_trip(req)
        if err != nil {
            t.fatal(err)
        }
        resp.body.close()
        if resp.status_code != 200 {
            t.errorf("response status %v, want 200", resp.status_code)
        }
        if resp.tls == nil {
            t.fatal("server request has no TLS ConnectionState")
        }
    })
}

struct TestListener {
    accept_field: () -> (net::Conn, Error),
    close_field: () -> Error,
    addr_field: net::Addr,
}

export function (li: &TestListener).accept() -> (net::Conn, Error) {
    return li.accept_field()
}

export function (li: &TestListener).close() -> Error {
    return li.close_field()
}

export function (li: &TestListener).addr() -> net::Addr {
    return li.addr_field
}

struct TestTLSConn {
    export conn: net::Conn,
    state: tls::ConnectionState,
}

export function (self_recv: TestTLSConn).close() -> Error {
    return self_recv.conn.close()
}

export function (self_recv: TestTLSConn).local_addr() -> net::Addr {
    return self_recv.conn.local_addr()
}

export function (self_recv: TestTLSConn).read(b: [byte]) -> (integer, Error) {
    return self_recv.conn.read(b)
}

export function (self_recv: TestTLSConn).remote_addr() -> net::Addr {
    return self_recv.conn.remote_addr()
}

export function (self_recv: TestTLSConn).set_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_deadline(t)
}

export function (self_recv: TestTLSConn).set_read_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_read_deadline(t)
}

export function (self_recv: TestTLSConn).set_write_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_write_deadline(t)
}

export function (self_recv: TestTLSConn).write(b: [byte]) -> (integer, Error) {
    return self_recv.conn.write(b)
}

export function (c: &TestTLSConn).handshake() -> Error {
    return nil
}

export function (c: &TestTLSConn).connection_state() -> tls::ConnectionState {
    return c.state
}

struct Anon_clientserver_test_0 {
    export reader: io::Reader,
}

export function (self_recv: Anon_clientserver_test_0).read(p: [byte]) -> (integer, Error) {
    return self_recv.reader.read(p)
}
