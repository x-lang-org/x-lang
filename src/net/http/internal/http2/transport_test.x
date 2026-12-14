// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/internal/http2/transport_test.go
module http2_test

import bufio
import bytes
import compress.gzip
import context
import crypto.rand as crand
import crypto.tls
import encoding.hex
import errors
import flag
import fmt
import io
import log
import maps
import math.rand
import net
import net.http
import net.http.httptest
import net.http.httptrace
import net.textproto
import net.url
import os
import reflect
import slices
import sort
import strconv
import strings
import sync
import sync.atomic
import testing
import testing.synctest
import time
import net.http.internal.http2 as .
import net.http.internal.httpcommon
import "golang.org/x/net/http2/hpack"

let ext_net = flag::bool("extnet", false, "do external network tests")

let transport_host = flag::string("transporthost", "go.dev", "hostname to use for TestTransport")

let mutable tls_config_insecure = &tls::Config { insecure_skip_verify: true }

let mutable canceled_ctx: context::Context = nil

function init() {
    let (ctx, cancel) = context::with_cancel(context::background())
    cancel()
    canceled_ctx = ctx
}

// new_transport returns an *http.Transport configured to use HTTP/2.
function new_transport(t: testing::TB, opts: [any]...) -> &http::Transport {
    let tr1 = &http::Transport { tls_client_config: tls_config_insecure, protocols: protocols("h2"), http2: &http::HTTP2Config {} }
    for o in opts {
        when o is {
            (&http::Transport) -> unit as o => {
                o(tr1)
            }
            (&http::HTTP2Config) -> unit as o => {
                o(tr1.http2)
            }
            _ => {
                t.fatalf("unknown newTransport option %T", o)
            }
        }
    }
    t.cleanup(tr1.close_idle_connections)
    return tr1
}

export function test_transport_external(mutable t: &testing::T) {
    if not (*ext_net) {
        t.common.skip("skipping external network test")
    }
    let (req, _) = http::new_request("GET", "https://" + *transport_host + "/", nil)
    let mutable rt = new_transport(t)
    let (mutable res, err) = rt.round_trip(req)
    if err != nil {
        t.common.fatalf("%v", err)
    }
    res.write(os::stdout)
}

export function test_idle_conn_timeout(t: &testing::T) {
    for test in [struct { name: string, idle_conn_timeout: time::Duration, wait: time::Duration, base_transport: &http::Transport, want_new_conn: boolean } {
        name: "NoExpiry",
        idle_conn_timeout: 2 * time::SECOND,
        wait: 1 * time::SECOND,
        base_transport: nil,
        want_new_conn: false,
    }, struct { name: string, idle_conn_timeout: time::Duration, wait: time::Duration, base_transport: &http::Transport, want_new_conn: boolean } {
        name: "H2TransportTimeoutExpires",
        idle_conn_timeout: 1 * time::SECOND,
        wait: 2 * time::SECOND,
        base_transport: nil,
        want_new_conn: true,
    }, struct { name: string, idle_conn_timeout: time::Duration, wait: time::Duration, base_transport: &http::Transport, want_new_conn: boolean } {
        name: "H1TransportTimeoutExpires",
        idle_conn_timeout: 0 * time::SECOND,
        wait: 1 * time::SECOND,
        base_transport: new_transport(t, function(mutable tr1: &http::Transport) {
            tr1.idle_conn_timeout = 2 * time::SECOND
        }),
        want_new_conn: false,
    }] {
        synctest_subtest(t, test.name, function(mutable t: &testing::T) {
            let mutable tt = new_test_transport(t, function(mutable tr: &http::Transport) {
                tr.idle_conn_timeout = test.idle_conn_timeout
            })
            let mutable tc: &TestClientConn = nil
            for i in 0..<3 {
                let (req, _) = http::new_request("GET", "https://dummy.tld/", nil)
                let mutable rt = tt.round_trip(req)
                let want_conn = i == 0 or test.want_new_conn
                {
                    let has = tt.has_conn()
                    if has != want_conn {
                        t.common.fatalf("request %v: hasConn=%v, want %v", i, has, want_conn)
                    }
                }
                if want_conn {
                    tc = tt.get_conn()
                    tc.test_conn_framer.want_frame_type(FRAME_SETTINGS)
                    tc.test_conn_framer.want_frame_type(FRAME_WINDOW_UPDATE)
                    tc.test_conn_framer.write_settings()
                }
                if tt.has_conn() {
                    t.common.fatalf("request %v: Transport has more than one conn", i)
                }
                let hf = read_frame<&HeadersFrame>(t, tc)
                tc.test_conn_framer.write_headers(HeadersFrameParam {
                    stream_id: hf.frame_header.stream_id,
                    end_headers: true,
                    end_stream: true,
                    block_fragment: tc.make_header_block_fragment(":status", "200"),
                })
                rt.want_status(200)
                if want_conn {
                    tc.test_conn_framer.want_frame_type(FRAME_SETTINGS)
                }
                time::sleep(test.wait)
                {
                    let got = tc.is_closed()
                    let want = test.want_new_conn
                    if got != want {
                        t.common.fatalf("after waiting %v, conn closed=%v; want %v", test.wait, got, want)
                    }
                }
            }
        })
    }
}

export function test_transport_h2c(mutable t: &testing::T) {
    let ts = new_test_server(t, function(w: http::ResponseWriter, r: &http::Request) {
        fmt::fprintf(w, "Hello, %v, http: %v", r.url.path, r.tls == nil)
    }, function(mutable s: &http::Server) {
        s.protocols = protocols("h2c")
    })
    let (mutable req, mutable err) = http::new_request("GET", ts.url + "/foobar", nil)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable got_conn_cnt: int32 = 0
    let trace = &httptrace::ClientTrace { got_conn: function(conn_info: httptrace::GotConnInfo) {
        if not conn_info.reused {
            atomic::add_int32(&got_conn_cnt, 1)
        }
    } }
    req = req.with_context(httptrace::with_client_trace(req.context(), trace))
    let mutable tr = new_transport(t)
    tr.dial_context = function(ctx: context::Context, network: string, addr: string) -> (net::Conn, Error) {
        return net::dial(network, addr)
    }
    tr.protocols = protocols("h2c")
    let mutable res: &http::Response = nil
    (res, err) = tr.round_trip(req)
    if err != nil {
        t.common.fatal(err)
    }
    if res.proto_major != 2 {
        t.common.fatal("proto not h2c")
    }
    let mutable body: [byte] = nil
    (body, err) = io::read_all(res.body)
    if err != nil {
        t.common.fatal(err)
    }
    {
        let got = body as string
        let want = "Hello, /foobar, http: true"
        if got != want {
            t.common.fatalf("response got %v, want %v", got, want)
        }
    }
    {
        let got = got_conn_cnt
        let want = 1 as int32
        if got != want {
            t.common.errorf("Too many got connections: %d", got_conn_cnt)
        }
    }
}

export function test_transport(mutable t: &testing::T) {
    const BODY = "sup"
    let mutable ts = new_test_server(t, function(w: http::ResponseWriter, r: &http::Request) {
        io::write_string(w, BODY)
    })
    let mutable tr = assert_as<&http::Transport>(ts.client().transport)
    defer tr.close_idle_connections()
    let (u, err) = url::parse(ts.url)
    if err != nil {
        t.common.fatal(err)
    }
    for (i, m) in ["GET", ""] {
        let req = &http::Request { method: m, url: u, header: http::Header::new() }
        let (res, mutable err) = tr.round_trip(req)
        if err != nil {
            t.common.fatalf("%d: %s", i, err)
        }
        t.common.logf("%d: Got res: %+v", i, res)
        {
            let g = res.status_code
            let w = 200
            if g != w {
                t.common.errorf("%d: StatusCode = %v; want %v", i, g, w)
            }
        }
        {
            let g = res.status
            let w = "200 OK"
            if g != w {
                t.common.errorf("%d: Status = %q; want %q", i, g, w)
            }
        }
        let want_header = { "Content-Length": ["3"], "Content-Type": ["text/plain; charset=utf-8"], "Date": ["XXX"] }
        {
            let mutable d = res.header["Date"]
            if d.length() == 1 {
                d[0] = "XXX"
            }
        }
        if not reflect::deep_equal(res.header, want_header) {
            t.common.errorf("%d: res Header = %v; want %v", i, res.header, want_header)
        }
        if res.request != req {
            t.common.errorf("%d: Response.Request = %p; want %p", i, res.request, req)
        }
        if res.tls == nil {
            t.common.errorf("%d: Response.TLS = nil; want non-nil", i)
        }
        let mutable slurp: [byte] = nil
        (slurp, err) = io::read_all(res.body)
        if err != nil {
            t.common.errorf("%d: Body read: %v", i, err)
        } else if slurp as string != BODY {
            t.common.errorf("%d: Body = %q; want %q", i, slurp, BODY)
        }
        res.body.close()
    }
}

export function test_transport_failure_error_for_http1_response(mutable t: &testing::T) {
    t.common.skip("test is racy")
    const EXPECTED_HTTP1_PAYLOAD_HINT = "frame header looked like an HTTP/1.1 header"
    let ts = httptest::new_server(http::new_serve_mux())
    t.common.cleanup(ts.close)
    for tc in [struct { name: string, max_frame_size: uint32, expected_error_is: Error } { name: "with default max frame size", max_frame_size: 0 }, struct { name: string, max_frame_size: uint32, expected_error_is: Error } { name: "with enough frame size to start reading", max_frame_size: invalid_http1_looking_frame_header().length + 1 }] {
        t.run(tc.name, function(mutable t: &testing::T) {
            let mutable tr = new_transport(t)
            tr.http2.max_read_frame_size = tc.max_frame_size as integer
            tr.protocols = protocols("h2c")
            let (req, mutable err) = http::new_request("GET", ts.url, nil)
            if err != nil {
                t.common.fatal(err)
            }
            (_, err) = tr.round_trip(req)
            if err == nil or not strings::contains(err.error(), EXPECTED_HTTP1_PAYLOAD_HINT) {
                t.common.errorf("expected error to contain %q, got %v", EXPECTED_HTTP1_PAYLOAD_HINT, err)
            }
        })
    }
}

function test_transport_reuses_conns_inner(mutable t: &testing::T, want_same: boolean, mod_req: (&http::Request) -> unit) {
    let ts = new_test_server(t, function(w: http::ResponseWriter, r: &http::Request) {
        io::write_string(w, r.remote_addr)
    }, function(mutable ts: &httptest::Server) {
        ts.config.conn_state = function(c: net::Conn, st: http::ConnState) {
            t.common.logf("conn %v is now state %v", c.remote_addr(), st)
        }
    })
    let mutable tr = new_transport(t)
    let get = function() -> string {
        let (req, mutable err) = http::new_request("GET", ts.url, nil)
        if err != nil {
            t.common.fatal(err)
        }
        mod_req(req)
        let mutable res: &http::Response = nil
        (res, err) = tr.round_trip(req)
        if err != nil {
            t.common.fatal(err)
        }
        defer res.body.close()
        let mutable slurp: [byte] = nil
        (slurp, err) = io::read_all(res.body)
        if err != nil {
            t.common.fatalf("Body read: %v", err)
        }
        let addr = strings::trim_space(slurp as string)
        if addr == "" {
            t.common.fatalf("didn't get an addr in response")
        }
        return addr
    }
    let first = get()
    let second = get()
    {
        let got = first == second
        if got != want_same {
            t.common.errorf("first and second responses on same connection: %v; want %v", got, want_same)
        }
    }
}

export function test_transport_reuses_conns(mutable t: &testing::T) {
    for test in [struct { name: string, mod_req: (&http::Request) -> unit, want_same: boolean } { name: "ReuseConn", mod_req: function(_: &http::Request) {
    }, want_same: true }, struct { name: string, mod_req: (&http::Request) -> unit, want_same: boolean } { name: "RequestClose", mod_req: function(mutable r: &http::Request) {
        r.close = true
    }, want_same: false }, struct { name: string, mod_req: (&http::Request) -> unit, want_same: boolean } { name: "ConnClose", mod_req: function(r: &http::Request) {
        r.header.set("Connection", "close")
    }, want_same: false }] {
        t.run(test.name, function(t: &testing::T) {
            test_transport_reuses_conns_inner(t, test.want_same, test.mod_req)
        })
    }
}

export function test_transport_get_got_conn_hooks_http2_transport(t: &testing::T) {
    test_transport_get_got_conn_hooks(t, false)
}

export function test_transport_get_got_conn_hooks_client(t: &testing::T) {
    test_transport_get_got_conn_hooks(t, true)
}

function test_transport_get_got_conn_hooks(mutable t: &testing::T, use_client: boolean) {
    let mutable ts = new_test_server(t, function(w: http::ResponseWriter, r: &http::Request) {
        io::write_string(w, r.remote_addr)
    })
    let mutable tr = new_transport(t)
    let mutable client = ts.client()
    let mutable get_conns: int32 = 0
    let mutable got_conns: int32 = 0
    for i in 0..<2 {
        let trace = &httptrace::ClientTrace { get_conn: function(hostport: string) {
            atomic::add_int32(&get_conns, 1)
        }, got_conn: function(conn_info: httptrace::GotConnInfo) {
            let got = atomic::add_int32(&got_conns, 1)
            let mutable want_reused = false
            let mutable want_was_idle = false
            if got > 1 {
                (want_reused, want_was_idle) = (true, true)
            }
            if conn_info.reused != want_reused or conn_info.was_idle != want_was_idle {
                t.common.errorf("GotConn %v: Reused=%v (want %v), WasIdle=%v (want %v)", i, conn_info.reused, want_reused, conn_info.was_idle, want_was_idle)
            }
        } }
        let (mutable req, mutable err) = http::new_request("GET", ts.url, nil)
        if err != nil {
            t.common.fatal(err)
        }
        req = req.with_context(httptrace::with_client_trace(req.context(), trace))
        let mutable res: &http::Response = nil
        if use_client {
            (res, err) = client.do(req)
        } else {
            (res, err) = tr.round_trip(req)
        }
        if err != nil {
            t.common.fatal(err)
        }
        res.body.close()
        {
            let get = atomic::load_int32(&get_conns)
            if get != (i + 1) as int32 {
                t.common.errorf("after request %v, %v calls to GetConns: want %v", i, get, i + 1)
            }
        }
        {
            let got = atomic::load_int32(&got_conns)
            if got != (i + 1) as int32 {
                t.common.errorf("after request %v, %v calls to GotConns: want %v", i, got, i + 1)
            }
        }
    }
}

export function test_transport_abort_closes_pipes(mutable t: &testing::T) {
    let shutdown = Channel<struct {}>::new()
    let mutable ts = new_test_server(t, function(w: http::ResponseWriter, r: &http::Request) {
        (assert_as<http::Flusher>(w)).flush()
        shutdown.receive()
    })
    defer shutdown.close()
    let err_ch = Channel<Error>::new()
    concurrently { function() {
        defer err_ch.close()
        let mutable tr = new_transport(t)
        let (req, mutable err) = http::new_request("GET", ts.url, nil)
        if err != nil {
            err_ch.send(err)
            return
        }
        let mutable res: &http::Response = nil
        (res, err) = tr.round_trip(req)
        if err != nil {
            err_ch.send(err)
            return
        }
        defer res.body.close()
        ts.close_client_connections()
        (_, err) = io::read_all(res.body)
        if err == nil {
            err_ch.send(errors::new("expected error from res.Body.Read"))
            return
        }
    }() }
    wait race {
        let err = err_ch.receive() => {
            if err != nil {
                t.common.fatal(err)
            }
        }
        time::after(3 * time::SECOND).receive() => {
            t.common.fatal("timeout")
        }
    }
}

// TODO: merge this with TestTransportBody to make TestTransportRequest? This
// could be a table-driven test with extra goodies.
export function test_transport_path(mutable t: &testing::T) {
    let gotc = Channel<&url::URL>::new(1)
    let ts = new_test_server(t, function(w: http::ResponseWriter, r: &http::Request) {
        gotc.send(r.url)
    })
    let tr = new_transport(t)
    const PATH = "/testpath"
    const QUERY = "q=1"
    let surl = ts.url + PATH + "?" + QUERY
    let (req, mutable err) = http::new_request("POST", surl, nil)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable c = &http::Client { transport: tr }
    let mutable res: &http::Response = nil
    (res, err) = c.do(req)
    if err != nil {
        t.common.fatal(err)
    }
    defer res.body.close()
    let got = gotc.receive()
    if got.path != PATH {
        t.common.errorf("Read Path = %q; want %q", got.path, PATH)
    }
    if got.raw_query != QUERY {
        t.common.errorf("Read RawQuery = %q; want %q", got.raw_query, QUERY)
    }
}

function rand_string(n: integer) -> string {
    let mutable rnd = rand::new(rand::new_source(n as int64))
    let mutable b = ([byte])::with_length(n)
    for i in 0..<b.length() {
        b[i] = rnd.intn(256) as byte
    }
    return b as string
}

export function test_transport_body(mutable t: &testing::T) {
    let body_tests: [struct { body: string, no_content_len: boolean }] = [
        struct { body: string, no_content_len: boolean } { body: "some message" },
        struct { body: string, no_content_len: boolean } { body: "some message", no_content_len: true },
        struct { body: string, no_content_len: boolean } { body: strings::repeat("a", 1 << 20), no_content_len: true },
        struct { body: string, no_content_len: boolean } { body: strings::repeat("a", 1 << 20) },
        struct { body: string, no_content_len: boolean } { body: rand_string((16 << 10) - 1) },
        struct { body: string, no_content_len: boolean } { body: rand_string(16 << 10) },
        struct { body: string, no_content_len: boolean } { body: rand_string((16 << 10) + 1) },
        struct { body: string, no_content_len: boolean } { body: rand_string((512 << 10) - 1) },
        struct { body: string, no_content_len: boolean } { body: rand_string(512 << 10) },
        struct { body: string, no_content_len: boolean } { body: rand_string((512 << 10) + 1) },
        struct { body: string, no_content_len: boolean } { body: rand_string((1 << 20) - 1) },
        struct { body: string, no_content_len: boolean } { body: rand_string(1 << 20) },
        struct { body: string, no_content_len: boolean } { body: rand_string((1 << 20) + 2) }
    ]
    struct ReqInfo {
        req: &http::Request,
        slurp: [byte],
        err: Error,
    }
    let gotc = Channel<ReqInfo>::new(1)
    let ts = new_test_server(t, function(w: http::ResponseWriter, r: &http::Request) {
        let (slurp, err) = io::read_all(r.body)
        if err != nil {
            gotc.send(ReqInfo { err: err })
        } else {
            gotc.send(ReqInfo { req: r, slurp: slurp })
        }
    })
    for (i, tt) in body_tests {
        let tr = new_transport(t)
        let mutable body: io::Reader = strings::new_reader(tt.body)
        if tt.no_content_len {
            body = struct { export reader: io::Reader } { reader: body }
        }
        let (req, mutable err) = http::new_request("POST", ts.url, body)
        if err != nil {
            t.common.fatalf("#%d: %v", i, err)
        }
        let mutable c = &http::Client { transport: tr }
        let mutable res: &http::Response = nil
        (res, err) = c.do(req)
        if err != nil {
            t.common.fatalf("#%d: %v", i, err)
        }
        defer res.body.close()
        let ri = gotc.receive()
        if ri.err != nil {
            t.common.errorf("#%d: read error: %v", i, ri.err)
            continue
        }
        {
            let got = ri.slurp as string
            if got != tt.body {
                t.common.errorf("#%d: Read body mismatch.\n got: %q (len %d)\nwant: %q (len %d)", i, short_string(got), got.length(), short_string(tt.body), tt.body.length())
            }
        }
        let mutable want_len = tt.body.length() as int64
        if tt.no_content_len and tt.body != "" {
            want_len = -1
        }
        if ri.req.content_length != want_len {
            t.common.errorf("#%d. handler got ContentLength = %v; want %v", i, ri.req.content_length, want_len)
        }
    }
}

function short_string(v: string) -> string {
    const MAX_LEN = 100
    if v.length() <= MAX_LEN {
        return v
    }
    return fmt::sprintf("%v[...%d bytes omitted...]%v", v[..<MAX_LEN / 2], v.length() - MAX_LEN, v[v.length() - MAX_LEN / 2..])
}

struct CapitalizeReader {
    r: io::Reader,
}

export function (cr: CapitalizeReader).read(mutable p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    (n, err) = cr.r.read(p)
    for (i, b) in p[..<n] {
        if b >= 'a' and b <= 'z' {
            p[i] = b - ('a' - 'A')
        }
    }
    return (n, err)
}

struct FlushWriter {
    w: io::Writer,
}

export function (fw: FlushWriter).write(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    (n, err) = fw.w.write(p)
    {
        let (f, ok) = try_as<http::Flusher>(fw.w)
        if ok {
            f.flush()
        }
    }
    return (n, err)
}

function new_local_listener(mutable t: &testing::T) -> net::Listener {
    let (mutable ln, mutable err) = net::listen("tcp4", "127.0.0.1:0")
    if err == nil {
        return ln
    }
    (ln, err) = net::listen("tcp6", "[::1]:0")
    if err != nil {
        t.common.fatal(err)
    }
    return ln
}

export function test_transport_req_body_after_response_200(t: &testing::T) {
    synctest::test(t, function(t: &testing::T) {
        test_transport_req_body_after_response(t, 200)
    })
}

export function test_transport_req_body_after_response_403(t: &testing::T) {
    synctest::test(t, function(t: &testing::T) {
        test_transport_req_body_after_response(t, 403)
    })
}

function test_transport_req_body_after_response(mutable t: &testing::T, status: integer) {
    const BODY_SIZE = 1 << 10
    let mutable tc = new_test_client_conn(t)
    tc.greet()
    let mutable body = tc.new_request_body()
    body.write_bytes(BODY_SIZE / 2)
    let (req, _) = http::new_request("PUT", "https://dummy.tld/", body)
    let mutable rt = tc.round_trip(req)
    tc.test_conn_framer.want_headers(WantHeader { stream_id: rt.stream_id(), end_stream: false, header: { ":authority": ["dummy.tld"], ":method": ["PUT"], ":path": ["/"] } })
    tc.test_conn_framer.write_window_update(0, BODY_SIZE)
    tc.test_conn_framer.write_window_update(rt.stream_id(), BODY_SIZE)
    tc.test_conn_framer.want_data(WantData { stream_id: rt.stream_id(), end_stream: false, size: BODY_SIZE / 2 })
    tc.test_conn_framer.write_headers(HeadersFrameParam {
        stream_id: rt.stream_id(),
        end_headers: true,
        end_stream: true,
        block_fragment: tc.make_header_block_fragment(":status", strconv::itoa(status)),
    })
    let res = rt.response()
    if res.status_code != status {
        t.common.fatalf("status code = %v; want %v", res.status_code, status)
    }
    body.write_bytes(BODY_SIZE / 2)
    body.close_with_error(io::eof)
    if status == 200 {
        tc.test_conn_framer.want_data(WantData { stream_id: rt.stream_id(), end_stream: true, size: BODY_SIZE / 2, multiple: true })
    } else {
        tc.test_conn_framer.want_frame_type(FRAME_RST_STREAM)
    }
    rt.want_body(nil)
}

// See golang.org/issue/13444
export function test_transport_full_duplex(mutable t: &testing::T) {
    let ts = new_test_server(t, function(w: http::ResponseWriter, r: &http::Request) {
        w.write_header(200)
        (assert_as<http::Flusher>(w)).flush()
        io::copy(FlushWriter { w: w }, CapitalizeReader { r: r.body })
        fmt::fprintf(w, "bye.\n")
    })
    let tr = new_transport(t)
    let mutable c = &http::Client { transport: tr }
    let (pr, mutable pw) = io::pipe()
    let (mutable req, mutable err) = http::new_request("PUT", ts.url, io::nop_closer(pr))
    if err != nil {
        t.common.fatal(err)
    }
    req.content_length = -1
    let mutable res: &http::Response = nil
    (res, err) = c.do(req)
    if err != nil {
        t.common.fatal(err)
    }
    defer res.body.close()
    if res.status_code != 200 {
        t.common.fatalf("StatusCode = %v; want %v", res.status_code, 200)
    }
    let mutable bs = bufio::new_scanner(res.body)
    let want = function(v: string) {
        if not bs.scan() {
            t.common.fatalf("wanted to read %q but Scan() = false, err = %v", v, bs.err())
        }
    }
    let write = function(v: string) {
        let (_, err) = io::write_string(pw, v)
        if err != nil {
            t.common.fatalf("pipe write: %v", err)
        }
    }
    write("foo\n")
    want("FOO")
    write("bar\n")
    want("BAR")
    pw.close()
    want("bye.")
    {
        let err = bs.err()
        if err != nil {
            t.common.fatal(err)
        }
    }
}

export function test_transport_connect_request(mutable t: &testing::T) {
    let gotc = Channel<&http::Request>::new(1)
    let ts = new_test_server(t, function(w: http::ResponseWriter, r: &http::Request) {
        gotc.send(r)
    })
    let (u, err) = url::parse(ts.url)
    if err != nil {
        t.common.fatal(err)
    }
    let tr = new_transport(t)
    let mutable c = &http::Client { transport: tr }
    let tests: [struct { req: &http::Request, want: string }] = [struct { req: &http::Request, want: string } { req: &http::Request { method: "CONNECT", header: http::Header::new(), url: u }, want: u.host }, struct { req: &http::Request, want: string } { req: &http::Request { method: "CONNECT", header: http::Header::new(), url: u, host: "example.com:123" }, want: "example.com:123" }]
    for (i, tt) in tests {
        let (res, err) = c.do(tt.req)
        if err != nil {
            t.common.errorf("%d. RoundTrip = %v", i, err)
            continue
        }
        res.body.close()
        let req = gotc.receive()
        if req.method != "CONNECT" {
            t.common.errorf("method = %q; want CONNECT", req.method)
        }
        if req.host != tt.want {
            t.common.errorf("Host = %q; want %q", req.host, tt.want)
        }
        if req.url.host != tt.want {
            t.common.errorf("URL.Host = %q; want %q", req.url.host, tt.want)
        }
    }
}

type HeaderType = integer

const NO_HEADER: HeaderType = 0

const ONE_HEADER: HeaderType = 1

const SPLIT_HEADER: HeaderType = 2

const F0 = NO_HEADER

const F1 = ONE_HEADER

const F2 = SPLIT_HEADER

const D0 = false

const D1 = true

// Test all 36 combinations of response frame orders:
// (3 ways of 100-continue) * (2 ways of headers) * (2 ways of data) * (3 ways of trailers):func TestTransportResponsePattern_00f0(t *testing.T) { testTransportResponsePattern(h0, h1, false, h0) }
// Generated by http://play.golang.org/p/SScqYKJYXd
export function test_transport_res_pattern_c0h1d0t0(t: &testing::T) {
    test_transport_res_pattern(t, F0, F1, D0, F0)
}

export function test_transport_res_pattern_c0h1d0t1(t: &testing::T) {
    test_transport_res_pattern(t, F0, F1, D0, F1)
}

export function test_transport_res_pattern_c0h1d0t2(t: &testing::T) {
    test_transport_res_pattern(t, F0, F1, D0, F2)
}

export function test_transport_res_pattern_c0h1d1t0(t: &testing::T) {
    test_transport_res_pattern(t, F0, F1, D1, F0)
}

export function test_transport_res_pattern_c0h1d1t1(t: &testing::T) {
    test_transport_res_pattern(t, F0, F1, D1, F1)
}

export function test_transport_res_pattern_c0h1d1t2(t: &testing::T) {
    test_transport_res_pattern(t, F0, F1, D1, F2)
}

export function test_transport_res_pattern_c0h2d0t0(t: &testing::T) {
    test_transport_res_pattern(t, F0, F2, D0, F0)
}

export function test_transport_res_pattern_c0h2d0t1(t: &testing::T) {
    test_transport_res_pattern(t, F0, F2, D0, F1)
}

export function test_transport_res_pattern_c0h2d0t2(t: &testing::T) {
    test_transport_res_pattern(t, F0, F2, D0, F2)
}

export function test_transport_res_pattern_c0h2d1t0(t: &testing::T) {
    test_transport_res_pattern(t, F0, F2, D1, F0)
}

export function test_transport_res_pattern_c0h2d1t1(t: &testing::T) {
    test_transport_res_pattern(t, F0, F2, D1, F1)
}

export function test_transport_res_pattern_c0h2d1t2(t: &testing::T) {
    test_transport_res_pattern(t, F0, F2, D1, F2)
}

export function test_transport_res_pattern_c1h1d0t0(t: &testing::T) {
    test_transport_res_pattern(t, F1, F1, D0, F0)
}

export function test_transport_res_pattern_c1h1d0t1(t: &testing::T) {
    test_transport_res_pattern(t, F1, F1, D0, F1)
}

export function test_transport_res_pattern_c1h1d0t2(t: &testing::T) {
    test_transport_res_pattern(t, F1, F1, D0, F2)
}

export function test_transport_res_pattern_c1h1d1t0(t: &testing::T) {
    test_transport_res_pattern(t, F1, F1, D1, F0)
}

export function test_transport_res_pattern_c1h1d1t1(t: &testing::T) {
    test_transport_res_pattern(t, F1, F1, D1, F1)
}

export function test_transport_res_pattern_c1h1d1t2(t: &testing::T) {
    test_transport_res_pattern(t, F1, F1, D1, F2)
}

export function test_transport_res_pattern_c1h2d0t0(t: &testing::T) {
    test_transport_res_pattern(t, F1, F2, D0, F0)
}

export function test_transport_res_pattern_c1h2d0t1(t: &testing::T) {
    test_transport_res_pattern(t, F1, F2, D0, F1)
}

export function test_transport_res_pattern_c1h2d0t2(t: &testing::T) {
    test_transport_res_pattern(t, F1, F2, D0, F2)
}

export function test_transport_res_pattern_c1h2d1t0(t: &testing::T) {
    test_transport_res_pattern(t, F1, F2, D1, F0)
}

export function test_transport_res_pattern_c1h2d1t1(t: &testing::T) {
    test_transport_res_pattern(t, F1, F2, D1, F1)
}

export function test_transport_res_pattern_c1h2d1t2(t: &testing::T) {
    test_transport_res_pattern(t, F1, F2, D1, F2)
}

export function test_transport_res_pattern_c2h1d0t0(t: &testing::T) {
    test_transport_res_pattern(t, F2, F1, D0, F0)
}

export function test_transport_res_pattern_c2h1d0t1(t: &testing::T) {
    test_transport_res_pattern(t, F2, F1, D0, F1)
}

export function test_transport_res_pattern_c2h1d0t2(t: &testing::T) {
    test_transport_res_pattern(t, F2, F1, D0, F2)
}

export function test_transport_res_pattern_c2h1d1t0(t: &testing::T) {
    test_transport_res_pattern(t, F2, F1, D1, F0)
}

export function test_transport_res_pattern_c2h1d1t1(t: &testing::T) {
    test_transport_res_pattern(t, F2, F1, D1, F1)
}

export function test_transport_res_pattern_c2h1d1t2(t: &testing::T) {
    test_transport_res_pattern(t, F2, F1, D1, F2)
}

export function test_transport_res_pattern_c2h2d0t0(t: &testing::T) {
    test_transport_res_pattern(t, F2, F2, D0, F0)
}

export function test_transport_res_pattern_c2h2d0t1(t: &testing::T) {
    test_transport_res_pattern(t, F2, F2, D0, F1)
}

export function test_transport_res_pattern_c2h2d0t2(t: &testing::T) {
    test_transport_res_pattern(t, F2, F2, D0, F2)
}

export function test_transport_res_pattern_c2h2d1t0(t: &testing::T) {
    test_transport_res_pattern(t, F2, F2, D1, F0)
}

export function test_transport_res_pattern_c2h2d1t1(t: &testing::T) {
    test_transport_res_pattern(t, F2, F2, D1, F1)
}

export function test_transport_res_pattern_c2h2d1t2(t: &testing::T) {
    test_transport_res_pattern(t, F2, F2, D1, F2)
}

function test_transport_res_pattern(t: &testing::T, expect100_continue: HeaderType, res_header: HeaderType, with_data: boolean, trailers: HeaderType) {
    synctest::test(t, function(t: &testing::T) {
        test_transport_res_pattern_bubble(t, expect100_continue, res_header, with_data, trailers)
    })
}

function test_transport_res_pattern_bubble(t: &testing::T, expect100_continue: HeaderType, res_header: HeaderType, with_data: boolean, trailers: HeaderType) {
    const REQ_BODY = "some request body"
    const RES_BODY = "some response body"
    if res_header == NO_HEADER {
        panic("invalid combination")
    }
    let mutable tc = new_test_client_conn(t)
    tc.greet()
    let (req, _) = http::new_request("POST", "https://dummy.tld/", strings::new_reader(REQ_BODY))
    if expect100_continue != NO_HEADER {
        req.header.set("Expect", "100-continue")
    }
    let mutable rt = tc.round_trip(req)
    tc.test_conn_framer.want_frame_type(FRAME_HEADERS)
    tc.test_conn_framer.write_headers_mode(expect100_continue, HeadersFrameParam {
        stream_id: rt.stream_id(),
        end_headers: true,
        end_stream: false,
        block_fragment: tc.make_header_block_fragment(":status", "100"),
    })
    tc.test_conn_framer.want_data(WantData { stream_id: rt.stream_id(), end_stream: true, size: REQ_BODY.length() })
    let mutable hdr = [":status", "200", "x-foo", "blah", "x-bar", "more"]
    if trailers != NO_HEADER {
        hdr = hdr.appending_all(["trailer", "some-trailer"])
    }
    tc.test_conn_framer.write_headers_mode(res_header, HeadersFrameParam {
        stream_id: rt.stream_id(),
        end_headers: true,
        end_stream: with_data == false and trailers == NO_HEADER,
        block_fragment: tc.make_header_block_fragment(hdr...),
    })
    if with_data {
        let end_stream = trailers == NO_HEADER
        tc.test_conn_framer.write_data(rt.stream_id(), end_stream, RES_BODY as [byte])
    }
    tc.test_conn_framer.write_headers_mode(trailers, HeadersFrameParam {
        stream_id: rt.stream_id(),
        end_headers: true,
        end_stream: true,
        block_fragment: tc.make_header_block_fragment("some-trailer", "some-value"),
    })
    rt.want_status(200)
    if not with_data {
        rt.want_body(nil)
    } else {
        rt.want_body(RES_BODY as [byte])
    }
    if trailers == NO_HEADER {
        rt.want_trailers(nil)
    } else {
        rt.want_trailers({ "Some-Trailer": ["some-value"] })
    }
}

// Issue 26189, Issue 17739: ignore unknown 1xx responses
export function test_transport_unknown1xx(t: &testing::T) {
    synctest::test(t, test_transport_unknown1xx_inner)
}

function test_transport_unknown1xx_inner(mutable t: &testing::T) {
    let mutable buf = bytes::Buffer {}
    set_test_hook_got1xx(t, function(code: integer, header: textproto::MIMEHeader) -> Error {
        fmt::fprintf(&buf, "code=%d header=%v\n", code, header)
        return nil
    })
    let mutable tc = new_test_client_conn(t)
    tc.greet()
    let (req, _) = http::new_request("GET", "https://dummy.tld/", nil)
    let mutable rt = tc.round_trip(req)
    {
        let mutable i = 110
        while i <= 114 {
            tc.test_conn_framer.write_headers(HeadersFrameParam {
                stream_id: rt.stream_id(),
                end_headers: true,
                end_stream: false,
                block_fragment: tc.make_header_block_fragment(":status", fmt::sprint(i), "foo-bar", fmt::sprint(i)),
            })
            i += 1
        }
    }
    tc.test_conn_framer.write_headers(HeadersFrameParam {
        stream_id: rt.stream_id(),
        end_headers: true,
        end_stream: true,
        block_fragment: tc.make_header_block_fragment(":status", "204"),
    })
    let res = rt.response()
    if res.status_code != 204 {
        t.common.fatalf("status code = %v; want 204", res.status_code)
    }
    let want = "code=110 header=map[Foo-Bar:[110]]\ncode=111 header=map[Foo-Bar:[111]]\ncode=112 header=map[Foo-Bar:[112]]\ncode=113 header=map[Foo-Bar:[113]]\ncode=114 header=map[Foo-Bar:[114]]\n"
    {
        let got = buf.string()
        if got != want {
            t.common.errorf("Got trace:\n%s\nWant:\n%s", got, want)
        }
    }
}

export function test_transport_receive_undeclared_trailer(t: &testing::T) {
    synctest::test(t, test_transport_receive_undeclared_trailer_inner)
}

function test_transport_receive_undeclared_trailer_inner(t: &testing::T) {
    let mutable tc = new_test_client_conn(t)
    tc.greet()
    let (req, _) = http::new_request("GET", "https://dummy.tld/", nil)
    let mutable rt = tc.round_trip(req)
    tc.test_conn_framer.write_headers(HeadersFrameParam {
        stream_id: rt.stream_id(),
        end_headers: true,
        end_stream: false,
        block_fragment: tc.make_header_block_fragment(":status", "200"),
    })
    tc.test_conn_framer.write_headers(HeadersFrameParam {
        stream_id: rt.stream_id(),
        end_headers: true,
        end_stream: true,
        block_fragment: tc.make_header_block_fragment("some-trailer", "I'm an undeclared Trailer!"),
    })
    rt.want_status(200)
    rt.want_body(nil)
    rt.want_trailers({ "Some-Trailer": ["I'm an undeclared Trailer!"] })
}

export function test_transport_invalid_trailer_pseudo1(t: &testing::T) {
    test_transport_invalid_trailer_pseudo(t, ONE_HEADER)
}

export function test_transport_invalid_trailer_pseudo2(t: &testing::T) {
    test_transport_invalid_trailer_pseudo(t, SPLIT_HEADER)
}

function test_transport_invalid_trailer_pseudo(t: &testing::T, trailers: HeaderType) {
    test_invalid_trailer(t, trailers, pseudo_header_error(":colon"), ":colon", "foo", "foo", "bar")
}

export function test_transport_invalid_trailer_capital1(t: &testing::T) {
    test_transport_invalid_trailer_capital(t, ONE_HEADER)
}

export function test_transport_invalid_trailer_capital2(t: &testing::T) {
    test_transport_invalid_trailer_capital(t, SPLIT_HEADER)
}

function test_transport_invalid_trailer_capital(t: &testing::T, trailers: HeaderType) {
    test_invalid_trailer(t, trailers, header_field_name_error("Capital"), "foo", "bar", "Capital", "bad")
}

export function test_transport_invalid_trailer_empty_field_name(t: &testing::T) {
    test_invalid_trailer(t, ONE_HEADER, header_field_name_error(""), "", "bad")
}

export function test_transport_invalid_trailer_binary_field_value(t: &testing::T) {
    test_invalid_trailer(t, ONE_HEADER, header_field_value_error("x"), "x", "has\nnewline")
}

function test_invalid_trailer(t: &testing::T, mode: HeaderType, want_err: Error, trailers: [string]...) {
    synctest::test(t, function(t: &testing::T) {
        test_invalid_trailer_bubble(t, mode, want_err, trailers...)
    })
}

function test_invalid_trailer_bubble(mutable t: &testing::T, mode: HeaderType, want_err: Error, trailers: [string]...) {
    let mutable tc = new_test_client_conn(t)
    tc.greet()
    let (req, _) = http::new_request("GET", "https://dummy.tld/", nil)
    let mutable rt = tc.round_trip(req)
    tc.test_conn_framer.write_headers(HeadersFrameParam {
        stream_id: rt.stream_id(),
        end_headers: true,
        end_stream: false,
        block_fragment: tc.make_header_block_fragment(":status", "200", "trailer", "declared"),
    })
    tc.test_conn_framer.write_headers_mode(mode, HeadersFrameParam {
        stream_id: rt.stream_id(),
        end_headers: true,
        end_stream: true,
        block_fragment: tc.make_header_block_fragment(trailers...),
    })
    rt.want_status(200)
    let (body, err) = rt.read_body()
    let (se, ok) = try_as<StreamError>(err)
    if not ok or se.cause != want_err {
        t.common.fatalf("res.Body ReadAll error = %q, %#v; want StreamError with cause %T, %#v", body, err, want_err, want_err)
    }
    if body.length() > 0 {
        t.common.fatalf("body = %q; want nothing", body)
    }
}

// header_list_size returns the HTTP2 header list size of h.
// http://httpwg.org/specs/rfc7540.html#SETTINGS_MAX_HEADER_LIST_SIZE
// http://httpwg.org/specs/rfc7540.html#MaxHeaderBlock
function header_list_size(h: http::Header) -> uint32 {
    let mutable size: uint32 = 0
    for (k, vv) in h {
        for v in vv {
            let hf = hpack::HeaderField { name: k, value: v }
            size += hf.size()
        }
    }
    return size
}

// pad_headers adds data to an http.Header until headerListSize(h) ==
// limit. Due to the way header list sizes are calculated, padHeaders
// cannot add fewer than len("Pad-Headers") + 32 bytes to h, and will
// call t.Fatal if asked to do so. PadHeaders first reserves enough
// space for an empty "Pad-Headers" key, then adds as many copies of
// filler as possible. Any remaining bytes necessary to push the
// header list size up to limit are added to h["Pad-Headers"].
function pad_headers(mutable t: &testing::T, h: http::Header, mutable limit: uint64, filler: string) {
    if limit > 0xffffffff {
        t.common.fatalf("padHeaders: refusing to pad to more than 2^32-1 bytes. limit = %v", limit)
    }
    let mutable hf = hpack::HeaderField { name: "Pad-Headers", value: "" }
    let min_padding = hf.size() as uint64
    let mutable size = header_list_size(h) as uint64
    let minlimit = size + min_padding
    if limit < minlimit {
        t.common.fatalf("padHeaders: limit %v < %v", limit, minlimit)
    }
    let name_fmt = "Pad-Headers-%06d"
    hf = hpack::HeaderField { name: fmt::sprintf(name_fmt, 1), value: filler }
    let field_size = hf.size() as uint64
    limit = limit - min_padding
    {
        let mutable i = 0
        while size + field_size < limit {
            let name = fmt::sprintf(name_fmt, i)
            h.add(name, filler)
            size += field_size
            i += 1
        }
    }
    let remain = limit - size
    let last_value = strings::repeat("*", remain as integer)
    h.add("Pad-Headers", last_value)
}

export function test_pad_headers(mutable t: &testing::T) {
    let check = function(mutable h: http::Header, limit: uint32, filler_len: integer) {
        if h == nil {
            h = http::Header::new()
        }
        let filler = strings::repeat("f", filler_len)
        pad_headers(t, h, limit as uint64, filler)
        let got_size = header_list_size(h)
        if got_size != limit {
            t.common.errorf("Got size = %v; want %v", got_size, limit)
        }
    }
    let hf = hpack::HeaderField { name: "Pad-Headers", value: "" }
    let min_limit = hf.size()
    {
        let mutable limit = min_limit
        while limit <= 128 {
            {
                let mutable filler_len = 0
                while filler_len as uint32 <= limit {
                    check(nil, limit, filler_len)
                    filler_len += 1
                }
            }
            limit += 1
        }
    }
    let tests: [struct { filler_len: integer, limit: uint32 }] = [
        struct { filler_len: integer, limit: uint32 } { filler_len: 64, limit: 1024 },
        struct { filler_len: integer, limit: uint32 } { filler_len: 1024, limit: 1286 },
        struct { filler_len: integer, limit: uint32 } { filler_len: 256, limit: 2048 },
        struct { filler_len: integer, limit: uint32 } { filler_len: 1024, limit: 10 * 1024 },
        struct { filler_len: integer, limit: uint32 } { filler_len: 1023, limit: 11 * 1024 }
    ]
    let h = http::Header::new()
    for tc in tests {
        check(nil, tc.limit, tc.filler_len)
        check(h, tc.limit, tc.filler_len)
    }
}

export function test_transport_checks_request_header_list_size(t: &testing::T) {
    synctest::test(t, test_transport_checks_request_header_list_size_inner)
}

function test_transport_checks_request_header_list_size_inner(mutable t: &testing::T) {
    const PEER_SIZE = 16 << 10
    let mutable tc = new_test_client_conn(t)
    tc.greet(Setting { id: SETTING_MAX_HEADER_LIST_SIZE, val: PEER_SIZE })
    let check_round_trip = function(req: &http::Request, want_err: Error, desc: string) {
        t.common.helper()
        let mutable rt = tc.round_trip(req)
        if want_err != nil {
            {
                let err = rt.err()
                if not errors::is(err, want_err) {
                    t.common.errorf("%v: RoundTrip err = %v; want %v", desc, err, want_err)
                }
            }
            return
        }
        tc.test_conn_framer.want_frame_type(FRAME_HEADERS)
        tc.test_conn_framer.write_headers(HeadersFrameParam {
            stream_id: rt.stream_id(),
            end_headers: true,
            end_stream: true,
            block_fragment: tc.make_header_block_fragment(":status", "200"),
        })
        rt.want_status(http::STATUS_OK)
    }
    let header_list_size_for_request = function(req: &http::Request) -> uint64 {
        let mutable size: uint64 = 0
        let (_, err) = httpcommon::encode_headers(context::background(), httpcommon::EncodeHeadersParam { request: httpcommon::Request {
            header: req.header,
            trailer: req.trailer,
            url: req.url,
            host: req.host,
            method: req.method,
            actual_content_length: req.content_length,
        }, add_gzip_header: true, peer_max_header_list_size: 0xffffffffffffffff }, function(name: string, value: string) {
            let hf = hpack::HeaderField { name: name, value: value }
            size += hf.size() as uint64
        })
        if err != nil {
            t.common.fatal(err)
        }
        return size
    }
    let new_request = function() -> &http::Request {
        // Body must be non-nil to enable writing trailers.
        const BODYTEXT = "hello"
        let body = strings::new_reader(BODYTEXT)
        let (mutable req, err) = http::new_request("POST", "https://example.tld/", body)
        if err != nil {
            t.common.fatalf("newRequest: NewRequest: %v", err)
        }
        req.content_length = BODYTEXT.length() as int64
        req.header = { "User-Agent": nil }
        return req
    }
    let mutable req = new_request()
    req.trailer = http::Header::new()
    let mutable filler = strings::repeat("*", 1024)
    pad_headers(t, req.trailer, PEER_SIZE, filler)
    let default_bytes = header_list_size_for_request(req)
    pad_headers(t, req.header, PEER_SIZE - default_bytes, filler)
    check_round_trip(req, nil, "Headers & Trailers under limit")
    req = new_request()
    pad_headers(t, req.header, PEER_SIZE, filler)
    check_round_trip(req, err_request_header_list_size, "Headers over limit")
    req = new_request()
    req.trailer = http::Header::new()
    pad_headers(t, req.trailer, PEER_SIZE + 1, filler)
    check_round_trip(req, err_request_header_list_size, "Trailers over limit")
    req = new_request()
    filler = strings::repeat("*", PEER_SIZE as integer)
    req.header.set("Big", filler)
    check_round_trip(req, err_request_header_list_size, "Single large header")
    req = new_request()
    req.trailer = http::Header::new()
    req.trailer.set("Big", filler)
    check_round_trip(req, err_request_header_list_size, "Single large trailer")
}

export function test_transport_checks_response_header_list_size(mutable t: &testing::T) {
    t.run("headers", function(t: &testing::T) {
        synctest::test(t, test_transport_checks_response_header_list_size_inner)
    })
    t.run("trailers", function(t: &testing::T) {
        synctest::test(t, test_transport_checks_response_trailer_header_list_size)
    })
}

function test_transport_checks_response_header_list_size_inner(mutable t: &testing::T) {
    let mutable tc = new_test_client_conn(t)
    tc.greet()
    let (req, _) = http::new_request("GET", "https://dummy.tld/", nil)
    let mutable rt = tc.round_trip(req)
    tc.test_conn_framer.want_frame_type(FRAME_HEADERS)
    let mutable hdr = [":status", "200"]
    let large = strings::repeat("a", 1 << 10)
    for _ in 0..<5042 {
        hdr = hdr.appending_all([large, large])
    }
    let hbf = tc.make_header_block_fragment(hdr...)
    {
        let size = hbf.length()
        let want = 6329
        if size != want {
            t.common.fatalf("encoding over 10MB of duplicate keypairs took %d bytes; expected %d", size, want)
        }
    }
    tc.test_conn_framer.write_headers(HeadersFrameParam { stream_id: rt.stream_id(), end_headers: true, end_stream: true, block_fragment: hbf })
    let (res, mutable err) = rt.result()
    {
        let (e, ok) = try_as<StreamError>(err)
        if ok {
            err = e.cause
        }
    }
    if err != err_response_header_list_size {
        let mutable size = 0 as int64
        if res != nil {
            res.body.close()
            for (k, vv) in res.header {
                for v in vv {
                    size += (k.length() as int64) + (v.length() as int64) + 32
                }
            }
        }
        t.common.fatalf("RoundTrip Error = %v (and %d bytes of response headers); want errResponseHeaderListSize", err, size)
    }
}

function test_transport_checks_response_trailer_header_list_size(mutable t: &testing::T) {
    let mutable tc = new_test_client_conn(t)
    tc.greet()
    let (req, _) = http::new_request("GET", "https://dummy.tld/", nil)
    let mutable rt = tc.round_trip(req)
    tc.test_conn_framer.want_frame_type(FRAME_HEADERS)
    tc.test_conn_framer.write_headers(HeadersFrameParam {
        stream_id: rt.stream_id(),
        end_headers: true,
        end_stream: false,
        block_fragment: tc.make_header_block_fragment(":status", "200", "trailer", "x-trailer"),
    })
    rt.want_status(200)
    let mutable hdr: [string] = nil
    let large = strings::repeat("a", 1 << 10)
    for _ in 0..<5042 {
        hdr = hdr.appending_all([large, large])
    }
    let hbf = tc.make_header_block_fragment(hdr...)
    {
        let size = hbf.length()
        let want = 6328
        if size != want {
            t.common.fatalf("encoding over 10MB of duplicate keypairs took %d bytes; expected %d", size, want)
        }
    }
    tc.test_conn_framer.write_headers(HeadersFrameParam { stream_id: rt.stream_id(), end_headers: true, end_stream: true, block_fragment: hbf })
    let (_, mutable err) = rt.read_body()
    {
        let (e, ok) = try_as<StreamError>(err)
        if ok {
            err = e.cause
        }
    }
    if err != err_response_header_list_size {
        t.common.errorf("Read = %v, want %v", err, err_response_header_list_size)
    }
    tc.test_conn_framer.want_frame_type(FRAME_RST_STREAM)
    tc.test_conn_framer.want_idle()
}

export function test_transport_cookie_header_split(t: &testing::T) {
    synctest::test(t, test_transport_cookie_header_split_inner)
}

function test_transport_cookie_header_split_inner(mutable t: &testing::T) {
    let mutable tc = new_test_client_conn(t)
    tc.greet()
    let (req, _) = http::new_request("GET", "https://dummy.tld/", nil)
    req.header.add("Cookie", "a=b;c=d;  e=f;")
    req.header.add("Cookie", "e=f;g=h; ")
    req.header.add("Cookie", "i=j")
    let mutable rt = tc.round_trip(req)
    tc.test_conn_framer.want_headers(WantHeader { stream_id: rt.stream_id(), end_stream: true, header: { "cookie": ["a=b", "c=d", "e=f", "e=f", "g=h", "i=j"] } })
    tc.test_conn_framer.write_headers(HeadersFrameParam {
        stream_id: rt.stream_id(),
        end_headers: true,
        end_stream: true,
        block_fragment: tc.make_header_block_fragment(":status", "204"),
    })
    {
        let err = rt.err()
        if err != nil {
            t.common.fatalf("RoundTrip = %v, want success", err)
        }
    }
}

// Test that the Transport returns a typed error from Response.Body.Read calls
// when the server sends an error. (here we use a panic, since that should generate
// a stream error, but others like cancel should be similar)
export function test_transport_body_read_error_type(mutable t: &testing::T) {
    let do_panic = Channel<boolean>::new(1)
    let ts = new_test_server(t, function(w: http::ResponseWriter, r: &http::Request) {
        (assert_as<http::Flusher>(w)).flush()
        do_panic.receive()
        panic("boom")
    }, opt_quiet)
    let tr = new_transport(t)
    let mutable c = &http::Client { transport: tr }
    let (res, mutable err) = c.get(ts.url)
    if err != nil {
        t.common.fatal(err)
    }
    defer res.body.close()
    do_panic.send(true)
    let buf = ([byte])::with_length(100)
    let mutable n: integer = 0
    (n, err) = res.body.read(buf)
    let (got, ok) = try_as<StreamError>(err)
    let want = StreamError { stream_id: 0x1, code: 0x2 }
    if not ok or got.stream_id != want.stream_id or got.code != want.code {
        t.common.errorf("Read = %v, %#v; want error %#v", n, err, want)
    }
}

// golang.org/issue/13924
// This used to fail after many iterations, especially with -race:
// go test -v -run=TestTransportDoubleCloseOnWriteError -count=500 -race
export function test_transport_double_close_on_write_error(t: &testing::T) {
    let mutable mu = sync::Mutex {}
    let mutable conn: net::Conn = nil
    let ts = new_test_server(t, function(w: http::ResponseWriter, r: &http::Request) {
        mu.lock()
        defer mu.unlock()
        if conn != nil {
            conn.close()
        }
    })
    let mutable tr = new_transport(t)
    tr.dial_tls = function(network: string, addr: string) -> (net::Conn, Error) {
        let (tc, err) = tls::dial(network, addr, tls_config_insecure)
        if err != nil {
            return (nil, err)
        }
        mu.lock()
        defer mu.unlock()
        conn = tc
        return (tc, nil)
    }
    let mutable c = &http::Client { transport: tr }
    c.get(ts.url)
}

// Test that the http1 Transport.DisableKeepAlives option is respected
// and connections are closed as soon as idle.
// See golang.org/issue/14008
export function test_transport_disable_keep_alives(mutable t: &testing::T) {
    let ts = new_test_server(t, function(w: http::ResponseWriter, r: &http::Request) {
        io::write_string(w, "hi")
    })
    let conn_closed = Channel<struct {}>::new()
    let mutable tr = new_transport(t)
    tr.dial = function(network: string, addr: string) -> (net::Conn, Error) {
        let (tc, err) = net::dial(network, addr)
        if err != nil {
            return (nil, err)
        }
        return (&NoteCloseConn { conn: tc, closefn: function() {
            conn_closed.close()
        } }, nil)
    }
    tr.disable_keep_alives = true
    let mutable c = &http::Client { transport: tr }
    let (res, err) = c.get(ts.url)
    if err != nil {
        t.common.fatal(err)
    }
    {
        let (_, err) = io::read_all(res.body)
        if err != nil {
            t.common.fatal(err)
        }
    }
    defer res.body.close()
    wait race {
        conn_closed.receive() => {
        }
        time::after(1 * time::SECOND).receive() => {
            t.common.errorf("timeout")
        }
    }
}

// Test concurrent requests with Transport.DisableKeepAlives. We can share connections,
// but when things are totally idle, it still needs to close.
export function test_transport_disable_keep_alives_concurrency(mutable t: &testing::T) {
    const D = 25 * time::MILLISECOND
    let ts = new_test_server(t, function(w: http::ResponseWriter, r: &http::Request) {
        time::sleep(D)
        io::write_string(w, "hi")
    })
    let mutable dials: int32 = 0
    let mutable conns = sync::WaitGroup {}
    let mutable tr = new_transport(t)
    tr.dial = function(network: string, addr: string) -> (net::Conn, Error) {
        let (tc, err) = net::dial(network, addr)
        if err != nil {
            return (nil, err)
        }
        atomic::add_int32(&dials, 1)
        conns.add(1)
        return (&NoteCloseConn { conn: tc, closefn: function() {
            conns.done()
        } }, nil)
    }
    tr.disable_keep_alives = true
    let mutable c = &http::Client { transport: tr }
    let mutable reqs = sync::WaitGroup {}
    const N = 20
    for i in 0..<N {
        reqs.add(1)
        if i == N - 1 {
            time::sleep(D * 2)
        }
        concurrently { function() {
            defer reqs.done()
            let (res, err) = c.get(ts.url)
            if err != nil {
                t.common.error(err)
                return
            }
            {
                let (_, err) = io::read_all(res.body)
                if err != nil {
                    t.common.error(err)
                    return
                }
            }
            res.body.close()
        }() }
    }
    reqs.wait()
    conns.wait()
    t.common.logf("did %d dials, %d requests", atomic::load_int32(&dials), N)
}

struct NoteCloseConn {
    export conn: net::Conn,
    once_close: sync::Once,
    closefn: () -> unit,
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

export function (mutable c: &NoteCloseConn).close() -> Error {
    c.once_close.do(c.closefn)
    return c.conn.close()
}

function is_timeout(err: Error) -> boolean {
    when err is {
        nil => {
            return false
        }
        &url::ErrorValue as err => {
            return is_timeout(err.err)
        }
        net::ErrorValue as err => {
            return err.timeout()
        }
    }
    return false
}

// Test that the http1 Transport.ResponseHeaderTimeout option and cancel is sent.
export function test_transport_response_header_timeout_no_body(t: &testing::T) {
    synctest::test(t, function(t: &testing::T) {
        test_transport_response_header_timeout(t, false)
    })
}

export function test_transport_response_header_timeout_body(t: &testing::T) {
    synctest::test(t, function(t: &testing::T) {
        test_transport_response_header_timeout(t, true)
    })
}

function test_transport_response_header_timeout(mutable t: &testing::T, body: boolean) {
    const BODY_SIZE = 4 << 20
    let mutable tc = new_test_client_conn(t, function(mutable t1: &http::Transport) {
        t1.response_header_timeout = 5 * time::MILLISECOND
    })
    tc.greet()
    let mutable req: &http::Request = nil
    let mutable req_body: &TestRequestBody = nil
    if body {
        req_body = tc.new_request_body()
        req_body.write_bytes(BODY_SIZE)
        req_body.close_with_error(io::eof)
        (req, _) = http::new_request("POST", "https://dummy.tld/", req_body)
        req.header.set("Content-Type", "text/foo")
    } else {
        (req, _) = http::new_request("GET", "https://dummy.tld/", nil)
    }
    let mutable rt = tc.round_trip(req)
    tc.test_conn_framer.want_frame_type(FRAME_HEADERS)
    tc.test_conn_framer.write_window_update(0, BODY_SIZE)
    tc.test_conn_framer.write_window_update(rt.stream_id(), BODY_SIZE)
    if body {
        tc.test_conn_framer.want_data(WantData { end_stream: true, size: BODY_SIZE, multiple: true })
    }
    time::sleep(4 * time::MILLISECOND)
    if rt.done() {
        t.common.fatalf("RoundTrip is done after 4ms; want still waiting")
    }
    time::sleep(1 * time::MILLISECOND)
    {
        let err = rt.err()
        if not is_timeout(err) {
            t.common.fatalf("RoundTrip error: %v; want timeout error", err)
        }
    }
}

// "An endpoint MUST treat a change to SETTINGS_INITIAL_WINDOW_SIZE
// that causes any flow-control window to exceed the maximum size as
// a connection error (Section 5.4.1) of type FLOW_CONTROL_ERROR."
// -- https://www.rfc-editor.org/rfc/rfc9113.html#section-6.9.2-7
export function test_transport_settings_flow_control_update_beyond_limit(t: &testing::T) {
    synctest::test(t, test_transport_settings_flow_control_update_beyond_limit_inner)
}

function test_transport_settings_flow_control_update_beyond_limit_inner(t: &testing::T) {
    let mutable tc = new_test_client_conn(t)
    tc.greet()
    let mutable body = tc.new_request_body()
    let (req, _) = http::new_request("GET", "https://dummy.tld/", body)
    let mutable rt = tc.round_trip(req)
    tc.test_conn_framer.want_frame_type(FRAME_HEADERS)
    // Give this stream some additional flow control.
    const WINDOW_INCREASE = 1000
    tc.test_conn_framer.write_window_update(rt.stream_id(), WINDOW_INCREASE)
    tc.test_conn_framer.want_idle()
    // Adjust the initial flow control window. The stream is now over the limit.
    const MAX_WINDOW_SIZE = (1 << 31) - 1
    const MAX_INITIAL_WINDOW_SIZE = MAX_WINDOW_SIZE - WINDOW_INCREASE
    tc.test_conn_framer.write_settings(Setting { id: SETTING_INITIAL_WINDOW_SIZE, val: MAX_INITIAL_WINDOW_SIZE + 1 })
    tc.test_conn_framer.want_settings_ack()
    body.write_bytes(1)
    body.close_with_error(io::eof)
    tc.test_conn_framer.want_go_away(0, ERR_CODE_FLOW_CONTROL)
}

// Counterpart to TestTransportSettingsFlowControlUpdateBeyondLimit:
// A SETTINGS update which doesn't quite put a stream over the flow control limit.
export function test_transport_settings_flow_control_update_within_limit(t: &testing::T) {
    synctest::test(t, test_transport_settings_flow_control_update_within_limit_inner)
}

function test_transport_settings_flow_control_update_within_limit_inner(t: &testing::T) {
    let mutable tc = new_test_client_conn(t)
    tc.greet()
    let mutable body = tc.new_request_body()
    let (req, _) = http::new_request("GET", "https://dummy.tld/", body)
    let mutable rt = tc.round_trip(req)
    tc.test_conn_framer.want_frame_type(FRAME_HEADERS)
    // Give this stream some additional flow control.
    const WINDOW_INCREASE = 1000
    tc.test_conn_framer.write_window_update(rt.stream_id(), WINDOW_INCREASE)
    tc.test_conn_framer.want_idle()
    // Adjust the initial flow control window. The stream is just within the limit.
    const MAX_WINDOW_SIZE = (1 << 31) - 1
    const MAX_INITIAL_WINDOW_SIZE = MAX_WINDOW_SIZE - WINDOW_INCREASE
    tc.test_conn_framer.write_settings(Setting { id: SETTING_INITIAL_WINDOW_SIZE, val: MAX_INITIAL_WINDOW_SIZE })
    tc.test_conn_framer.want_settings_ack()
    body.write_bytes(1)
    body.close_with_error(io::eof)
    tc.test_conn_framer.want_data(WantData { stream_id: 1, end_stream: true, size: 1, multiple: true })
    tc.test_conn_framer.want_idle()
}

// https://go.dev/issue/77331
export function test_transport_window_update_beyond_limit(t: &testing::T) {
    synctest::test(t, test_transport_window_update_beyond_limit_inner)
}

function test_transport_window_update_beyond_limit_inner(t: &testing::T) {
    const WINDOW_INCREASE: uint32 = (1 << 31) - 1
    let mutable tc = new_test_client_conn(t)
    tc.greet()
    let (req, _) = http::new_request("GET", "https://dummy.tld/", nil)
    let mutable rt = tc.round_trip(req)
    tc.test_conn_framer.want_headers(WantHeader { stream_id: rt.stream_id(), end_stream: true })
    tc.test_conn_framer.write_window_update(rt.stream_id(), WINDOW_INCREASE)
    tc.test_conn_framer.want_rst_stream(rt.stream_id(), ERR_CODE_FLOW_CONTROL)
    tc.test_conn_framer.write_window_update(0, WINDOW_INCREASE)
    tc.test_conn_framer.want_closed()
}

export function test_transport_disable_compression(mutable t: &testing::T) {
    const BODY = "sup"
    let ts = new_test_server(t, function(w: http::ResponseWriter, r: &http::Request) {
        let want = { "User-Agent": ["Go-http-client/2.0"] }
        if not reflect::deep_equal(r.header, want) {
            t.common.errorf("request headers = %v; want %v", r.header, want)
        }
    })
    let mutable tr = new_transport(t)
    tr.disable_compression = true
    let (req, mutable err) = http::new_request("GET", ts.url, nil)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable res: &http::Response = nil
    (res, err) = tr.round_trip(req)
    if err != nil {
        t.common.fatal(err)
    }
    defer res.body.close()
}

// RFC 7540 section 8.1.2.2
export function test_transport_rejects_conn_headers(mutable t: &testing::T) {
    let ts = new_test_server(t, function(w: http::ResponseWriter, r: &http::Request) {
        let mutable got: [string] = nil
        for k in r.header.keys() {
            got = got.appending(k)
        }
        sort::strings(got)
        w.header().set("Got-Header", strings::join(got, ","))
    })
    let mutable tr = new_transport(t)
    let tests: [struct { key: string, value: [string], want: string }] = [
        struct { key: string, value: [string], want: string } { key: "Upgrade", value: ["anything"], want: "ERROR: http2: invalid Upgrade request header: [\"anything\"]" },
        struct { key: string, value: [string], want: string } { key: "Connection", value: ["foo"], want: "ERROR: http2: invalid Connection request header: [\"foo\"]" },
        struct { key: string, value: [string], want: string } { key: "Connection", value: ["close"], want: "Accept-Encoding,User-Agent" },
        struct { key: string, value: [string], want: string } { key: "Connection", value: ["CLoSe"], want: "Accept-Encoding,User-Agent" },
        struct { key: string, value: [string], want: string } { key: "Connection", value: ["close", "something-else"], want: "ERROR: http2: invalid Connection request header: [\"close\" \"something-else\"]" },
        struct { key: string, value: [string], want: string } { key: "Connection", value: ["keep-alive"], want: "Accept-Encoding,User-Agent" },
        struct { key: string, value: [string], want: string } { key: "Connection", value: ["Keep-ALIVE"], want: "Accept-Encoding,User-Agent" },
        struct { key: string, value: [string], want: string } { key: "Proxy-Connection", value: ["keep-alive"], want: "Accept-Encoding,User-Agent" },
        struct { key: string, value: [string], want: string } { key: "Transfer-Encoding", value: [""], want: "Accept-Encoding,User-Agent" },
        struct { key: string, value: [string], want: string } { key: "Transfer-Encoding", value: ["foo"], want: "ERROR: http2: invalid Transfer-Encoding request header: [\"foo\"]" },
        struct { key: string, value: [string], want: string } { key: "Transfer-Encoding", value: ["chunked"], want: "Accept-Encoding,User-Agent" },
        struct { key: string, value: [string], want: string } { key: "Transfer-Encoding", value: ["chunKed"], want: "ERROR: http2: invalid Transfer-Encoding request header: [\"chunKed\"]" },
        struct { key: string, value: [string], want: string } { key: "Transfer-Encoding", value: ["chunked", "other"], want: "ERROR: http2: invalid Transfer-Encoding request header: [\"chunked\" \"other\"]" },
        struct { key: string, value: [string], want: string } { key: "Content-Length", value: ["123"], want: "Accept-Encoding,User-Agent" },
        struct { key: string, value: [string], want: string } { key: "Keep-Alive", value: ["doop"], want: "Accept-Encoding,User-Agent" }
    ]
    for tt in tests {
        let (mutable req, _) = http::new_request("GET", ts.url, nil)
        req.header[tt.key] = tt.value
        let (res, err) = tr.round_trip(req)
        let mutable got: string = ""
        if err != nil {
            got = fmt::sprintf("ERROR: %v", err)
        } else {
            got = res.header.get("Got-Header")
            res.body.close()
        }
        if got != tt.want {
            t.common.errorf("For key %q, value %q, got = %q; want %q", tt.key, tt.value, got, tt.want)
        }
    }
}

// Reject content-length headers containing a sign.
// See https://golang.org/issue/39017
export function test_transport_rejects_content_length_with_sign(mutable t: &testing::T) {
    let tests: [struct { name: string, cl: [string], want_cl: string }] = [
        struct { name: string, cl: [string], want_cl: string } { name: "proper content-length", cl: ["3"], want_cl: "3" },
        struct { name: string, cl: [string], want_cl: string } { name: "ignore cl with plus sign", cl: ["+3"], want_cl: "" },
        struct { name: string, cl: [string], want_cl: string } { name: "ignore cl with minus sign", cl: ["-3"], want_cl: "" },
        struct { name: string, cl: [string], want_cl: string } { name: "max int64, for safe uint64->int64 conversion", cl: ["9223372036854775807"], want_cl: "9223372036854775807" },
        struct { name: string, cl: [string], want_cl: string } { name: "overflows int64, so ignored", cl: ["9223372036854775808"], want_cl: "" }
    ]
    for tt in tests {
        t.run(tt.name, function(mutable t: &testing::T) {
            let ts = new_test_server(t, function(w: http::ResponseWriter, r: &http::Request) {
                w.header().set("Content-Length", tt.cl[0])
            })
            let mutable tr = new_transport(t)
            let (req, _) = http::new_request("HEAD", ts.url, nil)
            let (res, err) = tr.round_trip(req)
            let mutable got: string = ""
            if err != nil {
                got = fmt::sprintf("ERROR: %v", err)
            } else {
                got = res.header.get("Content-Length")
                res.body.close()
            }
            if got != tt.want_cl {
                t.common.fatalf("Got: %q\nWant: %q", got, tt.want_cl)
            }
        })
    }
}

// test_transport_response_content_length checks that a Content-Length we cannot
// validate is dropped from the response rather than passed on to the caller,
// who may be forwarding it to an HTTP/1 endpoint.
export function test_transport_response_content_length(t: &testing::T) {
    let tests: [struct { name: string, cl_values: [string], want_len: integer }] = [
        struct { name: string, cl_values: [string], want_len: integer } { name: "single value", cl_values: ["3"], want_len: 3 },
        struct { name: string, cl_values: [string], want_len: integer } { name: "identical duplicate values", cl_values: ["3", "3", "3"], want_len: 3 },
        struct { name: string, cl_values: [string], want_len: integer } { name: "different duplicate values", cl_values: ["3", "1", "3"], want_len: -1 },
        struct { name: string, cl_values: [string], want_len: integer } { name: "extraneous whitespace", cl_values: [" 3"], want_len: -1 },
        struct { name: string, cl_values: [string], want_len: integer } { name: "identical duplicate values with extraneous whitespace", cl_values: ["3", "3", " 3"], want_len: -1 },
        struct { name: string, cl_values: [string], want_len: integer } { name: "plus sign", cl_values: ["+3"], want_len: -1 },
        struct { name: string, cl_values: [string], want_len: integer } { name: "non-numeric", cl_values: ["abc"], want_len: -1 },
        struct { name: string, cl_values: [string], want_len: integer } { name: "empty value", cl_values: [""], want_len: -1 },
        struct { name: string, cl_values: [string], want_len: integer } { name: "no header", want_len: -1 }
    ]
    for tt in tests {
        synctest_subtest(t, tt.name, function(mutable t: &testing::T) {
            let mutable tc = new_test_client_conn(t)
            tc.greet()
            let (req, _) = http::new_request("GET", "https://dummy.tld/", nil)
            let mutable rt = tc.round_trip(req)
            let mutable headers = [":status", "200"]
            for val in tt.cl_values {
                headers = headers.appending_all(["content-length", val])
            }
            tc.test_conn_framer.want_frame_type(FRAME_HEADERS)
            tc.test_conn_framer.write_headers(HeadersFrameParam { stream_id: rt.stream_id(), end_headers: true, block_fragment: tc.make_header_block_fragment(headers...) })
            let body = slices::repeat("a" as [byte], max(tt.want_len, 1))
            tc.test_conn_framer.write_data(rt.stream_id(), true, body)
            let res = rt.response()
            rt.want_body(body)
            if res.content_length != tt.want_len as int64 {
                t.common.errorf("got ContentLength = %d, want %d", res.content_length, tt.want_len)
            }
            let mutable want_header: [string] = nil
            if tt.want_len >= 0 {
                want_header = [strconv::format_int(tt.want_len as int64, 10)]
            }
            {
                let got = res.header["Content-Length"]
                if not slices::equal(got, want_header) {
                    t.common.errorf("got Header[%q] = %q, want %q", "Content-Length", got, want_header)
                }
            }
        })
    }
}

// test_transport_response_conn_headers checks that connection-related headers,
// which are not valid in HTTP/2 and which an HTTP/1 endpoint may use for
// framing, are dropped from the response.
export function test_transport_response_conn_headers(t: &testing::T) {
    let tests: [struct { name: string, fields: [string], want_header: http::Header }] = [
        struct { name: string, fields: [string], want_header: http::Header } { name: "unaffected header", fields: ["content-type", "text/plain"], want_header: { "Content-Type": ["text/plain"] } },
        struct { name: string, fields: [string], want_header: http::Header } { name: "transfer-encoding", fields: ["transfer-encoding", "chunked"] },
        struct { name: string, fields: [string], want_header: http::Header } { name: "transfer-encoding alongside content-length", fields: ["content-length", "-1", "transfer-encoding", "chunked"] },
        struct { name: string, fields: [string], want_header: http::Header } { name: "connection and keep-alive", fields: ["connection", "keep-alive", "keep-alive", "timeout=5"] },
        struct { name: string, fields: [string], want_header: http::Header } { name: "proxy-connection", fields: ["proxy-connection", "keep-alive"] },
        struct { name: string, fields: [string], want_header: http::Header } { name: "upgrade", fields: ["upgrade", "websocket"] }
    ]
    for tt in tests {
        synctest_subtest(t, tt.name, function(mutable t: &testing::T) {
            let mutable tc = new_test_client_conn(t)
            tc.greet()
            let (req, _) = http::new_request("GET", "https://dummy.tld/", nil)
            let mutable rt = tc.round_trip(req)
            let mutable headers = [":status", "200"]
            headers = headers.extend(tt.fields)
            tc.test_conn_framer.want_frame_type(FRAME_HEADERS)
            tc.test_conn_framer.write_headers(HeadersFrameParam { stream_id: rt.stream_id(), end_headers: true, block_fragment: tc.make_header_block_fragment(headers...) })
            tc.test_conn_framer.write_data(rt.stream_id(), true, "body" as [byte])
            let res = rt.response()
            rt.want_body("body" as [byte])
            if not maps::equal_func(res.header, tt.want_header, slices::equal) {
                t.common.errorf("got Header = %q, want %q", res.header, tt.want_header)
            }
        })
    }
}

// golang.org/issue/14048
// golang.org/issue/64766
export function test_transport_fails_on_invalid_headers_and_trailers(mutable t: &testing::T) {
    let ts = new_test_server(t, function(w: http::ResponseWriter, r: &http::Request) {
        let mutable got: [string] = nil
        for k in r.header.keys() {
            got = got.appending(k)
        }
        sort::strings(got)
        w.header().set("Got-Header", strings::join(got, ","))
    })
    let tests: [struct { h: http::Header, t: http::Header, want_err: string }; 6] = [
        struct { h: http::Header, t: http::Header, want_err: string } { h: { "with space": ["foo"] }, want_err: "net/http: invalid header field name \"with space\"" },
        struct { h: http::Header, t: http::Header, want_err: string } { h: { "name": ["Брэд"] }, want_err: "" },
        struct { h: http::Header, t: http::Header, want_err: string } { h: { "имя": ["Brad"] }, want_err: "net/http: invalid header field name \"имя\"" },
        struct { h: http::Header, t: http::Header, want_err: string } { h: { "foo": ["foo\x01bar"] }, want_err: "net/http: invalid header field value for \"foo\"" },
        struct { h: http::Header, t: http::Header, want_err: string } { t: { "foo": ["foo\x01bar"] }, want_err: "net/http: invalid trailer field value for \"foo\"" },
        struct { h: http::Header, t: http::Header, want_err: string } { t: { "x-\r\nda": ["foo\x01bar"] }, want_err: "net/http: invalid trailer field name \"x-\\r\\nda\"" }
    ]
    let mutable tr = new_transport(t)
    for (i, tt) in tests {
        let (mutable req, _) = http::new_request("GET", ts.url, nil)
        req.header = tt.h
        if req.header == nil {
            req.header = http::Header::new()
        }
        req.trailer = tt.t
        let (res, err) = tr.round_trip(req)
        let mutable bad: boolean = false
        if tt.want_err == "" {
            if err != nil {
                bad = true
                t.common.errorf("case %d: error = %v; want no error", i, err)
            }
        } else {
            if not strings::contains(fmt::sprint(err), tt.want_err) {
                bad = true
                t.common.errorf("case %d: error = %v; want error %q", i, err, tt.want_err)
            }
        }
        if err == nil {
            if bad {
                t.common.logf("case %d: server got headers %q", i, res.header.get("Got-Header"))
            }
            res.body.close()
        }
    }
}

// The Google GFE responds to HEAD requests with a HEADERS frame
// without END_STREAM, followed by a 0-length DATA frame with
// END_STREAM. Make sure we don't get confused by that. (We did.)
export function test_transport_read_head_response(t: &testing::T) {
    synctest::test(t, test_transport_read_head_response_inner)
}

function test_transport_read_head_response_inner(mutable t: &testing::T) {
    let mutable tc = new_test_client_conn(t)
    tc.greet()
    let (req, _) = http::new_request("HEAD", "https://dummy.tld/", nil)
    let mutable rt = tc.round_trip(req)
    tc.test_conn_framer.want_frame_type(FRAME_HEADERS)
    tc.test_conn_framer.write_headers(HeadersFrameParam {
        stream_id: rt.stream_id(),
        end_headers: true,
        end_stream: false,
        block_fragment: tc.make_header_block_fragment(":status", "200", "content-length", "123"),
    })
    tc.test_conn_framer.write_data(rt.stream_id(), true, nil)
    let res = rt.response()
    if res.content_length != 123 {
        t.common.fatalf("Content-Length = %d; want 123", res.content_length)
    }
    rt.want_body(nil)
}

export function test_transport_read_head_response_with_body(t: &testing::T) {
    synctest::test(t, test_transport_read_head_response_with_body_inner)
}

function test_transport_read_head_response_with_body_inner(mutable t: &testing::T) {
    log::set_output(io::discard)
    defer log::set_output(os::stderr)
    let response = "redirecting to /elsewhere"
    let mutable tc = new_test_client_conn(t)
    tc.greet()
    let (req, _) = http::new_request("HEAD", "https://dummy.tld/", nil)
    let mutable rt = tc.round_trip(req)
    tc.test_conn_framer.want_frame_type(FRAME_HEADERS)
    tc.test_conn_framer.write_headers(HeadersFrameParam {
        stream_id: rt.stream_id(),
        end_headers: true,
        end_stream: false,
        block_fragment: tc.make_header_block_fragment(":status", "200", "content-length", strconv::itoa(response.length())),
    })
    tc.test_conn_framer.write_data(rt.stream_id(), true, response as [byte])
    let res = rt.response()
    if res.content_length != response.length() as int64 {
        t.common.fatalf("Content-Length = %d; want %d", res.content_length, response.length())
    }
    rt.want_body(nil)
}

type NeverEnding = byte

export function (b: NeverEnding).read(mutable p: [byte]) -> (integer, Error) {
    for i in 0..<p.length() {
        p[i] = b as byte
    }
    return (p.length(), nil)
}

// #15425: Transport task leak while the transport is still trying to
// write its body after the stream has completed.
export function test_transport_stream_ends_while_body_is_being_written(t: &testing::T) {
    synctest::test(t, test_transport_stream_ends_while_body_is_being_written_inner)
}

function test_transport_stream_ends_while_body_is_being_written_inner(t: &testing::T) {
    let body = "this is the client request body"
    const WINDOW_SIZE = 10
    let mutable tc = new_test_client_conn(t)
    tc.greet(Setting { id: SETTING_INITIAL_WINDOW_SIZE, val: WINDOW_SIZE })
    let (req, _) = http::new_request("PUT", "https://dummy.tld/", strings::new_reader(body))
    let mutable rt = tc.round_trip(req)
    tc.test_conn_framer.want_frame_type(FRAME_HEADERS)
    tc.test_conn_framer.want_data(WantData { stream_id: rt.stream_id(), end_stream: false, size: WINDOW_SIZE })
    tc.test_conn_framer.write_headers(HeadersFrameParam {
        stream_id: rt.stream_id(),
        end_headers: true,
        end_stream: true,
        block_fragment: tc.make_header_block_fragment(":status", "413"),
    })
    rt.want_status(413)
}

export function test_transport_flow_control(t: &testing::T) {
    synctest::test(t, test_transport_flow_control_inner)
}

function test_transport_flow_control_inner(mutable t: &testing::T) {
    const MAX_BUFFER = 64 << 10
    let mutable tc = new_test_client_conn(t, function(mutable tr: &http::Transport) {
        tr.http2 = &http::HTTP2Config { max_receive_buffer_per_connection: MAX_BUFFER, max_receive_buffer_per_stream: MAX_BUFFER, max_read_frame_size: 16 << 20 }
    })
    tc.greet()
    let (req, _) = http::new_request("GET", "https://dummy.tld/", nil)
    let mutable rt = tc.round_trip(req)
    tc.test_conn_framer.want_frame_type(FRAME_HEADERS)
    tc.test_conn_framer.write_headers(HeadersFrameParam {
        stream_id: rt.stream_id(),
        end_headers: true,
        end_stream: false,
        block_fragment: tc.make_header_block_fragment(":status", "200"),
    })
    rt.want_status(200)
    tc.test_conn_framer.write_data(rt.stream_id(), false, ([byte])::with_length(MAX_BUFFER))
    tc.test_conn_framer.want_idle()
    let resp = rt.response()
    {
        let (_, err) = io::read_full(resp.body, ([byte])::with_length(MAX_BUFFER))
        if err != nil {
            t.common.fatalf("io.Body.Read: %v", err)
        }
    }
    let mutable conn_tokens: uint32 = 0
    let mutable stream_tokens: uint32 = 0
    loop {
        let f = tc.test_conn_framer.read_frame()
        if f == nil {
            break
        }
        let (wu, ok) = try_as<&WindowUpdateFrame>(f)
        if not ok {
            t.common.fatalf("received unexpected frame %T (want WINDOW_UPDATE)", f)
        }
        when wu.frame_header.stream_id is {
            0 => {
                conn_tokens += wu.increment
            }
            wu.frame_header.stream_id => {
                stream_tokens += wu.increment
            }
            _ => {
                t.common.fatalf("received unexpected WINDOW_UPDATE for stream %v", wu.frame_header.stream_id)
            }
        }
    }
    {
        let got = conn_tokens
        let want = MAX_BUFFER as uint32
        if got != want {
            t.common.errorf("transport provided %v bytes of connection WINDOW_UPDATE, want %v", got, want)
        }
    }
    {
        let got = stream_tokens
        let want = MAX_BUFFER as uint32
        if got != want {
            t.common.errorf("transport provided %v bytes of stream WINDOW_UPDATE, want %v", got, want)
        }
    }
}

// golang.org/issue/14627 -- if the server sends a GOAWAY frame, make
// the Transport remember it and return it back to users (via
// RoundTrip or request body reads) if needed (e.g. if the server
// proceeds to close the TCP connection before the client gets its
// response)
export function test_transport_uses_go_away_debug_error_round_trip(t: &testing::T) {
    synctest::test(t, function(t: &testing::T) {
        test_transport_uses_go_away_debug_error(t, false)
    })
}

export function test_transport_uses_go_away_debug_error_body(t: &testing::T) {
    synctest::test(t, function(t: &testing::T) {
        test_transport_uses_go_away_debug_error(t, true)
    })
}

function test_transport_uses_go_away_debug_error(mutable t: &testing::T, fail_mid_body: boolean) {
    let mutable tc = new_test_client_conn(t)
    tc.greet()
    const GO_AWAY_ERR_CODE = ERR_CODE_HTTP11_REQUIRED
    const GO_AWAY_DEBUG_DATA = "some debug data"
    let (req, _) = http::new_request("GET", "https://dummy.tld/", nil)
    let mutable rt = tc.round_trip(req)
    tc.test_conn_framer.want_frame_type(FRAME_HEADERS)
    if fail_mid_body {
        tc.test_conn_framer.write_headers(HeadersFrameParam {
            stream_id: rt.stream_id(),
            end_headers: true,
            end_stream: false,
            block_fragment: tc.make_header_block_fragment(":status", "200", "content-length", "123"),
        })
    }
    tc.test_conn_framer.write_go_away(5, ERR_CODE_NO, GO_AWAY_DEBUG_DATA as [byte])
    tc.test_conn_framer.write_go_away(5, GO_AWAY_ERR_CODE, nil)
    tc.close_write()
    let (res, mutable err) = rt.result()
    let mutable whence = "RoundTrip"
    if fail_mid_body {
        whence = "Body.Read"
        if err != nil {
            t.common.fatalf("RoundTrip error = %v, want success", err)
        }
        (_, err) = res.body.read(([byte])::with_length(1))
    }
    let want = GoAwayError { last_stream_id: 5, err_code: GO_AWAY_ERR_CODE, debug_data: GO_AWAY_DEBUG_DATA }
    if not reflect::deep_equal(err, want) {
        t.common.errorf("%v error = %T: %#v, want %T (%#v)", whence, err, err, want, want)
    }
}

// https://go.dev/issue/68440 -- receiving a GoAway when there are no outstanding requests
// should immediately close the connection.
export function test_transport_go_away_with_no_conns(t: &testing::T) {
    synctest::test(t, test_transport_go_away_with_no_conns_inner)
}

function test_transport_go_away_with_no_conns_inner(t: &testing::T) {
    let mutable tt = new_test_transport_with_unused_conn(t)
    let mutable tc = tt.get_conn()
    tc.greet()
    tc.test_conn_framer.write_go_away(1, ERR_CODE_NO, nil)
    tc.test_conn_framer.want_closed()
}

function test_transport_returns_unused_flow_control(mutable t: &testing::T, one_data_frame: boolean) {
    let mutable tc = new_test_client_conn(t)
    tc.greet()
    let (req, _) = http::new_request("GET", "https://dummy.tld/", nil)
    let mutable rt = tc.round_trip(req)
    tc.test_conn_framer.want_frame_type(FRAME_HEADERS)
    tc.test_conn_framer.write_headers(HeadersFrameParam {
        stream_id: rt.stream_id(),
        end_headers: true,
        end_stream: false,
        block_fragment: tc.make_header_block_fragment(":status", "200", "content-length", "5000"),
    })
    let initial_inflow = tc.inflow_window(0)
    // Two cases:
    // - Send one DATA frame with 5000 bytes.
    // - Send two DATA frames with 1 and 4999 bytes each.
    // In both cases, the client should consume one byte of data,
    // refund that byte, then refund the following 4999 bytes.
    // In the second case, the server waits for the client to reset the
    // stream before sending the second DATA frame. This tests the case
    // where the client receives a DATA frame after it has reset the stream.
    const STREAM_NOT_ENDED = false
    if one_data_frame {
        tc.test_conn_framer.write_data(rt.stream_id(), STREAM_NOT_ENDED, ([byte])::with_length(5000))
    } else {
        tc.test_conn_framer.write_data(rt.stream_id(), STREAM_NOT_ENDED, ([byte])::with_length(1))
    }
    let res = rt.response()
    {
        let (n, err) = res.body.read(([byte])::with_length(1))
        if err != nil or n != 1 {
            t.common.fatalf("body read = %v, %v; want 1, nil", n, err)
        }
    }
    res.body.close()
    synctest::wait()
    let mutable sent_additional_data = false
    tc.test_conn_framer.want_unordered_frames(function(f: &RSTStreamFrame) -> boolean {
        if f.err_code != ERR_CODE_CANCEL {
            t.common.fatalf("Expected a RSTStreamFrame with code cancel; got %v", summarize_frame(f))
        }
        if not one_data_frame {
            tc.test_conn_framer.write_data(rt.stream_id(), STREAM_NOT_ENDED, ([byte])::with_length(4999))
            sent_additional_data = true
        }
        return true
    }, function(f: &WindowUpdateFrame) -> boolean {
        if not one_data_frame and not sent_additional_data {
            t.common.fatalf("Got WindowUpdateFrame, don't expect one yet")
        }
        if f.increment != 5000 {
            t.common.fatalf("Expected WindowUpdateFrames for 5000 bytes; got %v", summarize_frame(f))
        }
        return true
    })
    {
        let got = tc.inflow_window(0)
        let want = initial_inflow
        if got != want {
            t.common.fatalf("connection flow tokens = %v, want %v", got, want)
        }
    }
}

// See golang.org/issue/16481
export function test_transport_returns_unused_flow_control_single_write(t: &testing::T) {
    synctest::test(t, function(t: &testing::T) {
        test_transport_returns_unused_flow_control(t, true)
    })
}

// See golang.org/issue/20469
export function test_transport_returns_unused_flow_control_multiple_writes(t: &testing::T) {
    synctest::test(t, function(t: &testing::T) {
        test_transport_returns_unused_flow_control(t, false)
    })
}

// Issue 16612: adjust flow control on open streams when transport
// receives SETTINGS with INITIAL_WINDOW_SIZE from server.
export function test_transport_adjusts_flow_control(t: &testing::T) {
    synctest::test(t, test_transport_adjusts_flow_control_inner)
}

function test_transport_adjusts_flow_control_inner(mutable t: &testing::T) {
    const BODY_SIZE = 1 << 20
    let mutable tc = new_test_client_conn(t)
    tc.test_conn_framer.want_frame_type(FRAME_SETTINGS)
    tc.test_conn_framer.want_frame_type(FRAME_WINDOW_UPDATE)
    let mutable body = tc.new_request_body()
    body.write_bytes(BODY_SIZE)
    body.close_with_error(io::eof)
    let (req, _) = http::new_request("POST", "https://dummy.tld/", body)
    let mutable rt = tc.round_trip(req)
    tc.test_conn_framer.want_frame_type(FRAME_HEADERS)
    let mutable got_bytes = 0 as int64
    loop {
        let mutable f = read_frame<&DataFrame>(t, tc)
        got_bytes += f.data().length() as int64
        if got_bytes >= initial_window_size / 2 {
            break
        }
    }
    tc.test_conn_framer.write_settings(Setting { id: SETTING_INITIAL_WINDOW_SIZE, val: BODY_SIZE })
    tc.test_conn_framer.write_window_update(0, BODY_SIZE)
    tc.test_conn_framer.write_settings_ack()
    tc.test_conn_framer.want_unordered_frames(function(f: &SettingsFrame) -> boolean {
        return true
    }, function(mutable f: &DataFrame) -> boolean {
        got_bytes += f.data().length() as int64
        return f.stream_ended()
    })
    if got_bytes != BODY_SIZE {
        t.common.fatalf("server received %v bytes of body, want %v", got_bytes, BODY_SIZE)
    }
    tc.test_conn_framer.write_headers(HeadersFrameParam {
        stream_id: rt.stream_id(),
        end_headers: true,
        end_stream: true,
        block_fragment: tc.make_header_block_fragment(":status", "200"),
    })
    rt.want_status(200)
}

// See golang.org/issue/16556
export function test_transport_returns_data_padding_flow_control(t: &testing::T) {
    synctest::test(t, test_transport_returns_data_padding_flow_control_inner)
}

function test_transport_returns_data_padding_flow_control_inner(mutable t: &testing::T) {
    let mutable tc = new_test_client_conn(t)
    tc.greet()
    let (req, _) = http::new_request("GET", "https://dummy.tld/", nil)
    let mutable rt = tc.round_trip(req)
    tc.test_conn_framer.want_frame_type(FRAME_HEADERS)
    tc.test_conn_framer.write_headers(HeadersFrameParam {
        stream_id: rt.stream_id(),
        end_headers: true,
        end_stream: false,
        block_fragment: tc.make_header_block_fragment(":status", "200", "content-length", "5000"),
    })
    let initial_conn_window = tc.inflow_window(0)
    let initial_stream_window = tc.inflow_window(rt.stream_id())
    let pad = ([byte])::with_length(5)
    tc.test_conn_framer.write_data_padded(rt.stream_id(), false, ([byte])::with_length(5000), pad)
    synctest::wait()
    {
        let got = tc.inflow_window(0)
        let want = initial_conn_window - 5000
        if got != want {
            t.common.errorf("conn inflow window = %v, want %v", got, want)
        }
    }
    {
        let got = tc.inflow_window(rt.stream_id())
        let want = initial_stream_window - 5000
        if got != want {
            t.common.errorf("stream inflow window = %v, want %v", got, want)
        }
    }
}

// golang.org/issue/16572 -- RoundTrip shouldn't hang when it gets a
// StreamError as a result of the response HEADERS
export function test_transport_returns_error_on_bad_response_headers(t: &testing::T) {
    synctest::test(t, test_transport_returns_error_on_bad_response_headers_inner)
}

function test_transport_returns_error_on_bad_response_headers_inner(mutable t: &testing::T) {
    let mutable tc = new_test_client_conn(t)
    tc.greet()
    let (req, _) = http::new_request("GET", "https://dummy.tld/", nil)
    let mutable rt = tc.round_trip(req)
    tc.test_conn_framer.want_frame_type(FRAME_HEADERS)
    tc.test_conn_framer.write_headers(HeadersFrameParam {
        stream_id: rt.stream_id(),
        end_headers: true,
        end_stream: false,
        block_fragment: tc.make_header_block_fragment(":status", "200", "  content-type", "bogus"),
    })
    let err = rt.err()
    let want = StreamError { stream_id: 1, code: ERR_CODE_PROTOCOL, cause: header_field_name_error("  content-type") }
    if not reflect::deep_equal(err, want) {
        t.common.fatalf("RoundTrip error = %#v; want %#v", err, want)
    }
    let fr = read_frame<&RSTStreamFrame>(t, tc)
    if fr.frame_header.stream_id != 1 or fr.err_code != ERR_CODE_PROTOCOL {
        t.common.errorf("Frame = %v; want RST_STREAM for stream 1 with ErrCodeProtocol", summarize_frame(fr))
    }
}

// ByteAndEOFReader returns is in an io.Reader which reads one byte
// (the underlying byte) and io.EOF at once in its Read call.
type ByteAndEOFReader = byte

export function (b: ByteAndEOFReader).read(mutable p: [byte]) -> (integer, Error) {
    if p.length() == 0 {
        panic("unexpected useless call")
    }
    p[0] = b as byte
    return (1, io::eof)
}

// Issue 16788: the Transport had a regression where it started
// sending a spurious DATA frame with a duplicate END_STREAM bit after
// the request body writer task had already read an EOF from the
// Request.Body and included the END_STREAM on a data-carrying DATA
// frame.
// Notably, to trigger this, the requests need to use a Request.Body
// which returns (non-0, io.EOF) and also needs to set the ContentLength
// explicitly.
export function test_transport_body_double_end_stream(t: &testing::T) {
    synctest::test(t, test_transport_body_double_end_stream_inner)
}

function test_transport_body_double_end_stream_inner(mutable t: &testing::T) {
    let ts = new_test_server(t, function(w: http::ResponseWriter, r: &http::Request) {
    })
    let mutable tr = new_transport(t)
    for i in 0..<2 {
        let (mutable req, _) = http::new_request("POST", ts.url, 'a' as ByteAndEOFReader)
        req.content_length = 1
        let (res, err) = tr.round_trip(req)
        if err != nil {
            t.common.fatalf("failure on req %d: %v", i + 1, err)
        }
        defer res.body.close()
    }
}

// golang.org/issue/16847, golang.org/issue/19103
export function test_transport_request_path_pseudo(mutable t: &testing::T) {
    struct Result {
        path: string,
        err: string,
    }
    let tests: [struct { req: &http::Request, want: Result }] = [
        struct { req: &http::Request, want: Result } { req: &http::Request { method: "GET", url: &url::URL { host: "foo.com", path: "/foo" } }, want: Result { path: "/foo" } },
        struct { req: &http::Request, want: Result } { req: &http::Request { method: "GET", url: &url::URL { host: "foo.com", path: "//foo" } }, want: Result { path: "//foo" } },
        struct { req: &http::Request, want: Result } { req: &http::Request { method: "GET", url: &url::URL { scheme: "https", opaque: "//foo.com/path", host: "foo.com", path: "/ignored" } }, want: Result { path: "/path" } },
        struct { req: &http::Request, want: Result } { req: &http::Request { method: "GET", host: "bar.com", url: &url::URL { scheme: "https", opaque: "//bar.com/path", host: "foo.com", path: "/ignored" } }, want: Result { path: "/path" } },
        struct { req: &http::Request, want: Result } { req: &http::Request { method: "GET", url: &url::URL { opaque: "/path", host: "foo.com", path: "/ignored" } }, want: Result { path: "/path" } },
        struct { req: &http::Request, want: Result } { req: &http::Request { method: "GET", url: &url::URL { scheme: "https", opaque: "//unknown_host/path", host: "foo.com", path: "/ignored" } }, want: Result { err: "invalid request :path \"https://unknown_host/path\" from URL.Opaque = \"//unknown_host/path\"" } },
        struct { req: &http::Request, want: Result } { req: &http::Request { method: "CONNECT", url: &url::URL { host: "foo.com" } }, want: Result {} }
    ]
    for (i, tt) in tests {
        let mutable hbuf = &bytes::Buffer {}
        let mutable henc = hpack::new_encoder(hbuf)
        let (_, err) = httpcommon::encode_headers(context::background(), httpcommon::EncodeHeadersParam { request: httpcommon::Request {
            header: tt.req.header,
            trailer: tt.req.trailer,
            url: tt.req.url,
            host: tt.req.host,
            method: tt.req.method,
            actual_content_length: tt.req.content_length,
        }, add_gzip_header: false, peer_max_header_list_size: 0xffffffffffffffff }, function(name: string, value: string) {
            henc.write_field(hpack::HeaderField { name: name, value: value })
        })
        let hdrs = hbuf.bytes()
        let mutable got = Result {}
        let mutable hpack_dec = hpack::new_decoder(initial_header_table_size, function(f: hpack::HeaderField) {
            if f.name == ":path" {
                got.path = f.value
            }
        })
        if err != nil {
            got.err = err.error()
        } else if hdrs.length() > 0 {
            {
                let (_, err) = hpack_dec.write(hdrs)
                if err != nil {
                    t.common.errorf("%d. bogus hpack: %v", i, err)
                    continue
                }
            }
        }
        if got != tt.want {
            t.common.errorf("%d. got %+v; want %+v", i, got, tt.want)
        }
    }
}

// golang.org/issue/17071 -- don't sniff the first byte of the request body
// before we've determined that the ClientConn is usable.
export function test_round_trip_doesnt_consume_request_body_early(t: &testing::T) {
    synctest::test(t, test_round_trip_doesnt_consume_request_body_early_inner)
}

function test_round_trip_doesnt_consume_request_body_early_inner(mutable t: &testing::T) {
    let mutable tc = new_test_client_conn(t)
    tc.greet()
    tc.close_write()
    synctest::wait()
    const BODY = "foo"
    let (req, _) = http::new_request("POST", "http://foo.com/", io::nop_closer(strings::new_reader(BODY)))
    let mutable rt = tc.round_trip(req)
    {
        let err = rt.err()
        if err != err_client_conn_not_established {
            t.common.fatalf("RoundTrip = %v; want errClientConnNotEstablished", err)
        }
    }
    let (slurp, err) = io::read_all(req.body)
    if err != nil {
        t.common.errorf("ReadAll = %v", err)
    }
    if slurp as string != BODY {
        t.common.errorf("Body = %q; want %q", slurp, BODY)
    }
}

// Issue 16974: if the server sent a DATA frame after the user
// canceled the Transport's Request, the Transport previously wrote to a
// closed pipe, got an error, and ended up closing the whole TCP
// connection.
export function test_transport_cancel_data_response_race(mutable t: &testing::T) {
    let cancel = Channel<struct {}>::new()
    let client_got_response = Channel<boolean>::new(1)
    const MSG = "Hello."
    let ts = new_test_server(t, function(w: http::ResponseWriter, r: &http::Request) {
        if strings::contains(r.url.path, "/hello") {
            time::sleep(50 * time::MILLISECOND)
            io::write_string(w, MSG)
            return
        }
        for i in 0..<50 {
            io::write_string(w, "Some data.")
            (assert_as<http::Flusher>(w)).flush()
            if i == 2 {
                client_got_response.receive()
                cancel.close()
            }
            time::sleep(10 * time::MILLISECOND)
        }
    })
    let tr = new_transport(t)
    let mutable c = &http::Client { transport: tr }
    let (mutable req, _) = http::new_request("GET", ts.url, nil)
    req.cancel = cancel
    let (mutable res, mutable err) = c.do(req)
    client_got_response.send(true)
    if err != nil {
        t.common.fatal(err)
    }
    {
        (_, err) = io::copy(io::discard, res.body)
        if err == nil {
            t.common.fatal("unexpected success")
        }
    }
    (res, err) = c.get(ts.url + "/hello")
    if err != nil {
        t.common.fatal(err)
    }
    let mutable slurp: [byte] = nil
    (slurp, err) = io::read_all(res.body)
    if err != nil {
        t.common.fatal(err)
    }
    if slurp as string != MSG {
        t.common.errorf("Got = %q; want %q", slurp, MSG)
    }
}

// Issue 21316: It should be safe to reuse an http.Request after the
// request has completed.
export function test_transport_no_race_on_request_object_after_request_complete(mutable t: &testing::T) {
    let ts = new_test_server(t, function(w: http::ResponseWriter, r: &http::Request) {
        w.write_header(200)
        io::write_string(w, "body")
    })
    let mutable tr = new_transport(t)
    let (mutable req, _) = http::new_request("GET", ts.url, nil)
    let (resp, mutable err) = tr.round_trip(req)
    if err != nil {
        t.common.fatal(err)
    }
    {
        (_, err) = io::copy(io::discard, resp.body)
        if err != nil {
            t.common.fatalf("error reading response body: %v", err)
        }
    }
    {
        let err = resp.body.close()
        if err != nil {
            t.common.fatalf("error closing response body: %v", err)
        }
    }
    req.header = http::Header::new()
}

export function test_transport_close_after_lost_ping(t: &testing::T) {
    synctest::test(t, test_transport_close_after_lost_ping_inner)
}

function test_transport_close_after_lost_ping_inner(mutable t: &testing::T) {
    let mutable tc = new_test_client_conn(t, function(mutable h2: &http::HTTP2Config) {
        h2.ping_timeout = 1 * time::SECOND
        h2.send_ping_timeout = 1 * time::SECOND
    })
    tc.greet()
    let (req, _) = http::new_request("GET", "https://dummy.tld/", nil)
    let mutable rt = tc.round_trip(req)
    tc.test_conn_framer.want_frame_type(FRAME_HEADERS)
    time::sleep(1 * time::SECOND)
    tc.test_conn_framer.want_frame_type(FRAME_PING)
    time::sleep(1 * time::SECOND)
    let err = rt.err()
    if err == nil or not strings::contains(err.error(), "client connection lost") {
        t.common.fatalf("expected to get error about \"connection lost\", got %v", err)
    }
}

export function test_transport_ping_write_blocks(mutable t: &testing::T) {
    let ts = new_test_server(t, function(w: http::ResponseWriter, r: &http::Request) {
    })
    let mutable tr = new_transport(t)
    tr.dial = function(network: string, addr: string) -> (net::Conn, Error) {
        let (s, c) = net::pipe()
        concurrently { function() {
            let mutable srv = tls::server(s, tls_config_insecure)
            srv.handshake()
            let buf: [byte; 1024] = ([byte; 1024])::zero()
            s.read(buf[..])
        }() }
        return (c, nil)
    }
    tr.http2.ping_timeout = 1 * time::MILLISECOND
    tr.http2.send_ping_timeout = 1 * time::MILLISECOND
    let mutable c = &http::Client { transport: tr }
    let (_, err) = c.get(ts.url)
    if err == nil {
        t.common.fatalf("Get = nil, want error")
    }
}

export function test_transport_ping_when_reading_multiple_pings(t: &testing::T) {
    synctest::test(t, test_transport_ping_when_reading_multiple_pings_inner)
}

function test_transport_ping_when_reading_multiple_pings_inner(mutable t: &testing::T) {
    let mutable tc = new_test_client_conn(t, function(mutable h2: &http::HTTP2Config) {
        h2.send_ping_timeout = 1000 * time::MILLISECOND
    })
    tc.greet()
    let (ctx, cancel) = context::with_cancel(context::background())
    let (req, _) = http::new_request_with_context(ctx, "GET", "https://dummy.tld/", nil)
    let mutable rt = tc.round_trip(req)
    tc.test_conn_framer.want_frame_type(FRAME_HEADERS)
    tc.test_conn_framer.write_headers(HeadersFrameParam {
        stream_id: rt.stream_id(),
        end_headers: true,
        end_stream: false,
        block_fragment: tc.make_header_block_fragment(":status", "200"),
    })
    for _ in 0..<5 {
        time::sleep(999 * time::MILLISECOND)
        {
            let f = tc.test_conn_framer.read_frame()
            if f != nil {
                t.common.fatalf("unexpected frame: %v", f)
            }
        }
        time::sleep(1 * time::MILLISECOND)
        let f = read_frame<&PingFrame>(t, tc)
        tc.test_conn_framer.write_ping(true, f.data)
    }
    cancel()
    synctest::wait()
    tc.test_conn_framer.want_frame_type(FRAME_RST_STREAM)
    let (_, err) = rt.read_body()
    if err == nil {
        t.common.fatalf("Response.Body.Read() = %v, want error", err)
    }
}

export function test_transport_ping_when_reading_ping_disabled(t: &testing::T) {
    synctest::test(t, test_transport_ping_when_reading_ping_disabled_inner)
}

function test_transport_ping_when_reading_ping_disabled_inner(mutable t: &testing::T) {
    let mutable tc = new_test_client_conn(t, function(mutable h2: &http::HTTP2Config) {
        h2.send_ping_timeout = 0
    })
    tc.greet()
    let (req, _) = http::new_request("GET", "https://dummy.tld/", nil)
    let mutable rt = tc.round_trip(req)
    tc.test_conn_framer.want_frame_type(FRAME_HEADERS)
    tc.test_conn_framer.write_headers(HeadersFrameParam {
        stream_id: rt.stream_id(),
        end_headers: true,
        end_stream: false,
        block_fragment: tc.make_header_block_fragment(":status", "200"),
    })
    time::sleep(1 * time::MINUTE)
    {
        let f = tc.test_conn_framer.read_frame()
        if f != nil {
            t.common.fatalf("unexpected frame: %v", f)
        }
    }
}

export function test_transport_retry_after_goaway_no_retry(t: &testing::T) {
    synctest::test(t, test_transport_retry_after_goaway_no_retry_inner)
}

function test_transport_retry_after_goaway_no_retry_inner(mutable t: &testing::T) {
    let mutable tt = new_test_transport(t)
    let (req, _) = http::new_request("GET", "https://dummy.tld/", nil)
    let mutable rt = tt.round_trip(req)
    let mutable tc = tt.get_conn()
    tc.test_conn_framer.want_frame_type(FRAME_SETTINGS)
    tc.test_conn_framer.want_frame_type(FRAME_WINDOW_UPDATE)
    tc.test_conn_framer.want_headers(WantHeader { stream_id: 1, end_stream: true })
    tc.test_conn_framer.write_settings()
    tc.test_conn_framer.write_go_away(0, ERR_CODE_INTERNAL, nil)
    if rt.err() == nil {
        t.common.fatalf("after GOAWAY, RoundTrip is not done, want error")
    }
}

export function test_transport_retry_after_goaway_retry(t: &testing::T) {
    synctest::test(t, test_transport_retry_after_goaway_retry_inner)
}

function test_transport_retry_after_goaway_retry_inner(mutable t: &testing::T) {
    let mutable tt = new_test_transport(t)
    let (req, _) = http::new_request("GET", "https://dummy.tld/", nil)
    let mutable rt = tt.round_trip(req)
    let mutable tc = tt.get_conn()
    tc.test_conn_framer.want_frame_type(FRAME_SETTINGS)
    tc.test_conn_framer.want_frame_type(FRAME_WINDOW_UPDATE)
    tc.test_conn_framer.want_headers(WantHeader { stream_id: 1, end_stream: true })
    tc.test_conn_framer.write_settings()
    tc.test_conn_framer.write_go_away(0, ERR_CODE_NO, nil)
    if rt.done() {
        t.common.fatalf("after GOAWAY, RoundTrip is done; want it to be retrying")
    }
    tc = tt.get_conn()
    tc.test_conn_framer.want_frame_type(FRAME_SETTINGS)
    tc.test_conn_framer.want_frame_type(FRAME_WINDOW_UPDATE)
    tc.test_conn_framer.want_headers(WantHeader { stream_id: 1, end_stream: true })
    tc.test_conn_framer.write_settings()
    tc.test_conn_framer.write_headers(HeadersFrameParam {
        stream_id: 1,
        end_headers: true,
        end_stream: true,
        block_fragment: tc.make_header_block_fragment(":status", "200"),
    })
    rt.want_status(200)
}

export function test_transport_retry_after_goaway_second_request(t: &testing::T) {
    synctest::test(t, test_transport_retry_after_goaway_second_request_inner)
}

function test_transport_retry_after_goaway_second_request_inner(mutable t: &testing::T) {
    let mutable tt = new_test_transport(t)
    let (mutable req, _) = http::new_request("GET", "https://dummy.tld/", nil)
    let mutable rt1 = tt.round_trip(req)
    let mutable tc = tt.get_conn()
    tc.test_conn_framer.want_frame_type(FRAME_SETTINGS)
    tc.test_conn_framer.want_frame_type(FRAME_WINDOW_UPDATE)
    tc.test_conn_framer.want_headers(WantHeader { stream_id: 1, end_stream: true })
    tc.test_conn_framer.write_settings()
    tc.test_conn_framer.want_frame_type(FRAME_SETTINGS)
    tc.test_conn_framer.write_headers(HeadersFrameParam {
        stream_id: 1,
        end_headers: true,
        end_stream: true,
        block_fragment: tc.make_header_block_fragment(":status", "200"),
    })
    rt1.want_status(200)
    (req, _) = http::new_request("GET", "https://dummy.tld/", nil)
    let mutable rt2 = tt.round_trip(req)
    tc.test_conn_framer.want_headers(WantHeader { stream_id: 3, end_stream: true })
    tc.test_conn_framer.write_settings()
    tc.test_conn_framer.write_go_away(1, ERR_CODE_PROTOCOL, nil)
    if rt2.done() {
        t.common.fatalf("after GOAWAY, RoundTrip is done; want it to be retrying")
    }
    tc = tt.get_conn()
    tc.test_conn_framer.want_frame_type(FRAME_SETTINGS)
    tc.test_conn_framer.want_frame_type(FRAME_WINDOW_UPDATE)
    tc.test_conn_framer.want_headers(WantHeader { stream_id: 1, end_stream: true })
    tc.test_conn_framer.write_settings()
    tc.test_conn_framer.write_headers(HeadersFrameParam {
        stream_id: 1,
        end_headers: true,
        end_stream: true,
        block_fragment: tc.make_header_block_fragment(":status", "200"),
    })
    rt2.want_status(200)
}

export function test_transport_retry_after_refused_stream(t: &testing::T) {
    synctest::test(t, test_transport_retry_after_refused_stream_inner)
}

function test_transport_retry_after_refused_stream_inner(mutable t: &testing::T) {
    let mutable tt = new_test_transport(t)
    let (req, _) = http::new_request("GET", "https://dummy.tld/", nil)
    let mutable rt = tt.round_trip(req)
    let mutable tc = tt.get_conn()
    tc.test_conn_framer.want_frame_type(FRAME_SETTINGS)
    tc.test_conn_framer.want_frame_type(FRAME_WINDOW_UPDATE)
    tc.test_conn_framer.want_headers(WantHeader { stream_id: 1, end_stream: true })
    tc.test_conn_framer.write_settings()
    tc.test_conn_framer.want_frame_type(FRAME_SETTINGS)
    tc.test_conn_framer.write_rst_stream(1, ERR_CODE_REFUSED_STREAM)
    if rt.done() {
        t.common.fatalf("after RST_STREAM, RoundTrip is done; want it to be retrying")
    }
    tc.test_conn_framer.want_headers(WantHeader { stream_id: 3, end_stream: true })
    tc.test_conn_framer.write_settings()
    tc.test_conn_framer.write_headers(HeadersFrameParam {
        stream_id: 3,
        end_headers: true,
        end_stream: true,
        block_fragment: tc.make_header_block_fragment(":status", "204"),
    })
    rt.want_status(204)
}

export function test_transport_retry_has_limit(t: &testing::T) {
    synctest::test(t, test_transport_retry_has_limit_inner)
}

function test_transport_retry_has_limit_inner(mutable t: &testing::T) {
    let mutable tt = new_test_transport(t)
    let (req, _) = http::new_request("GET", "https://dummy.tld/", nil)
    let mutable rt = tt.round_trip(req)
    let mutable tc = tt.get_conn()
    tc.netconn.set_read_deadline(time::Time {})
    tc.test_conn_framer.want_frame_type(FRAME_SETTINGS)
    tc.test_conn_framer.want_frame_type(FRAME_WINDOW_UPDATE)
    let mutable count = 0
    let start = time::now()
    {
        let mutable stream_id = 1 as uint32
        while not rt.done() {
            count += 1
            tc.test_conn_framer.want_headers(WantHeader { stream_id: stream_id, end_stream: true })
            if stream_id == 1 {
                tc.test_conn_framer.write_settings()
                tc.test_conn_framer.want_frame_type(FRAME_SETTINGS)
            }
            tc.test_conn_framer.write_rst_stream(stream_id, ERR_CODE_REFUSED_STREAM)
            {
                let total_delay = time::since(start)
                if total_delay > 5 * time::MINUTE {
                    t.common.fatalf("RoundTrip still retrying after %v, should have given up", total_delay)
                }
            }
            synctest::wait()
            stream_id += 2
        }
    }
    {
        let got = count
        let want = 5
        if got < count {
            t.common.errorf("RoundTrip made %v attempts, want at least %v", got, want)
        }
    }
    if rt.err() == nil {
        t.common.errorf("RoundTrip succeeded, want error")
    }
}

export function test_transport_response_data_before_headers(t: &testing::T) {
    synctest::test(t, test_transport_response_data_before_headers_inner)
}

function test_transport_response_data_before_headers_inner(mutable t: &testing::T) {
    log::set_output(io::discard)
    t.common.cleanup(function() {
        log::set_output(os::stderr)
    })
    let mutable tc = new_test_client_conn(t)
    tc.greet()
    let (req, _) = http::new_request("GET", "https://dummy.tld/", nil)
    let mutable rt1 = tc.round_trip(req)
    tc.test_conn_framer.want_frame_type(FRAME_HEADERS)
    tc.test_conn_framer.write_headers(HeadersFrameParam {
        stream_id: rt1.stream_id(),
        end_headers: true,
        end_stream: true,
        block_fragment: tc.make_header_block_fragment(":status", "200"),
    })
    rt1.want_status(200)
    let mutable rt2 = tc.round_trip(req)
    tc.test_conn_framer.want_frame_type(FRAME_HEADERS)
    tc.test_conn_framer.write_data(rt2.stream_id(), true, "payload" as [byte])
    {
        let (err, ok) = try_as<StreamError>(rt2.err())
        if not ok or err.code != ERR_CODE_PROTOCOL {
            t.common.fatalf("expected stream PROTOCOL_ERROR, got: %v", err)
        }
    }
}

export function test_transport_max_frame_read_size(t: &testing::T) {
    for test in [struct { max_read_frame_size: uint32, want: uint32 } { max_read_frame_size: 64000, want: 64000 }, struct { max_read_frame_size: uint32, want: uint32 } { max_read_frame_size: 1024, want: default_max_read_frame_size }] {
        synctest_subtest(t, fmt::sprint(test.max_read_frame_size), function(mutable t: &testing::T) {
            let tc = new_test_client_conn(t, function(mutable h2: &http::HTTP2Config) {
                h2.max_read_frame_size = test.max_read_frame_size as integer
            })
            let mutable fr = read_frame<&SettingsFrame>(t, tc)
            let (got, ok) = fr.value(SETTING_MAX_FRAME_SIZE)
            if not ok {
                t.common.errorf("Transport.MaxReadFrameSize = %v; server got no setting, want %v", test.max_read_frame_size, test.want)
            } else if got != test.want {
                t.common.errorf("Transport.MaxReadFrameSize = %v; server got %v, want %v", test.max_read_frame_size, got, test.want)
            }
        })
    }
}

export function test_transport_requests_low_server_limit(mutable t: &testing::T) {
    let ts = new_test_server(t, function(w: http::ResponseWriter, r: &http::Request) {
    }, function(mutable h2: &http::HTTP2Config) {
        h2.max_concurrent_streams = 1
    })
    let mutable conn_count_mu = sync::Mutex {}
    let mutable conn_count: integer = 0
    let mutable tr = new_transport(t)
    tr.dial_tls = function(network: string, addr: string) -> (net::Conn, Error) {
        conn_count_mu.lock()
        defer conn_count_mu.unlock()
        conn_count += 1
        return tls::dial(network, addr, tls_config_insecure)
    }
    const REQ_COUNT = 3
    for _ in 0..<REQ_COUNT {
        let (req, mutable err) = http::new_request("GET", ts.url, nil)
        if err != nil {
            t.common.fatal(err)
        }
        let mutable res: &http::Response = nil
        (res, err) = tr.round_trip(req)
        if err != nil {
            t.common.fatal(err)
        }
        {
            let got = res.status_code
            let want = 200
            if got != want {
                t.common.errorf("StatusCode = %v; want %v", got, want)
            }
        }
        if res != nil and res.body != nil {
            res.body.close()
        }
    }
    if conn_count != 1 {
        t.common.errorf("created %v connections for %v requests, want 1", conn_count, REQ_COUNT)
    }
}

// tests Transport.HTTP2.StrictMaxConcurrentRequests
export function test_transport_requests_stall_at_server_limit(t: &testing::T) {
    synctest::test(t, test_transport_requests_stall_at_server_limit_inner)
}

function test_transport_requests_stall_at_server_limit_inner(mutable t: &testing::T) {
    const MAX_CONCURRENT = 2
    let mutable tc = new_test_client_conn(t, function(mutable h2: &http::HTTP2Config) {
        h2.strict_max_concurrent_requests = true
    })
    tc.greet(Setting { id: SETTING_MAX_CONCURRENT_STREAMS, val: MAX_CONCURRENT })
    let cancel_client_request = Channel<struct {}>::new()
    let mutable rts: [&TestRoundTrip] = nil
    for k in 0..<MAX_CONCURRENT + 2 {
        let (mutable req, _) = http::new_request("GET", fmt::sprintf("https://dummy.tld/%d", k), nil)
        if k == MAX_CONCURRENT {
            req.cancel = cancel_client_request
        }
        let mutable rt = tc.round_trip(req)
        rts = rts.appending(rt)
        if k < MAX_CONCURRENT {
            tc.test_conn_framer.want_headers(WantHeader { stream_id: rt.stream_id(), end_stream: true, header: { ":authority": ["dummy.tld"], ":method": ["GET"], ":path": [fmt::sprintf("/%d", k)] } })
        } else {
            {
                let fr = tc.test_conn_framer.read_frame()
                if fr != nil {
                    t.common.fatalf("after making new request while at stream limit, got unexpected frame: %v", fr)
                }
            }
        }
        if rt.done() {
            t.common.fatalf("rt %v done", k)
        }
    }
    cancel_client_request.close()
    synctest::wait()
    {
        let err = rts[MAX_CONCURRENT].err()
        if err == nil {
            t.common.fatalf("RoundTrip(%d) should have failed due to cancel, did not", MAX_CONCURRENT)
        }
    }
    for (i, rt) in rts {
        if i != MAX_CONCURRENT and rt.done() {
            t.common.fatalf("RoundTrip(%d) is done, but should not be", i)
        }
    }
    tc.test_conn_framer.write_headers(HeadersFrameParam {
        stream_id: rts[0].stream_id(),
        end_headers: true,
        end_stream: true,
        block_fragment: tc.make_header_block_fragment(":status", "200"),
    })
    synctest::wait()
    tc.test_conn_framer.want_headers(WantHeader { stream_id: rts[MAX_CONCURRENT + 1].stream_id(), end_stream: true, header: {
        ":authority": ["dummy.tld"],
        ":method": ["GET"],
        ":path": [fmt::sprintf("/%d", MAX_CONCURRENT + 1)],
    } })
    rts[0].want_status(200)
}

export function test_transport_max_decoder_header_table_size(t: &testing::T) {
    synctest::test(t, test_transport_max_decoder_header_table_size_inner)
}

function test_transport_max_decoder_header_table_size_inner(mutable t: &testing::T) {
    let req_size: uint32 = 8192
    let res_size: uint32 = 16384
    let mutable tc = new_test_client_conn(t, function(mutable h2: &http::HTTP2Config) {
        h2.max_decoder_header_table_size = req_size as integer
    })
    let mutable fr = read_frame<&SettingsFrame>(t, tc)
    {
        let (v, ok) = fr.value(SETTING_HEADER_TABLE_SIZE)
        if not ok {
            t.common.fatalf("missing SETTINGS_HEADER_TABLE_SIZE setting")
        } else if v != req_size {
            t.common.fatalf("received SETTINGS_HEADER_TABLE_SIZE = %d, want %d", v, req_size)
        }
    }
    tc.test_conn_framer.write_settings(Setting { id: SETTING_HEADER_TABLE_SIZE, val: res_size })
    synctest::wait()
    {
        let got = tc.cc.test_peer_max_header_table_size()
        let want = res_size
        if got != want {
            t.common.fatalf("peerHeaderTableSize = %d, want %d", got, want)
        }
    }
}

export function test_transport_max_encoder_header_table_size(t: &testing::T) {
    synctest::test(t, test_transport_max_encoder_header_table_size_inner)
}

function test_transport_max_encoder_header_table_size_inner(mutable t: &testing::T) {
    let peer_advertised_max_header_table_size: uint32 = 16384
    const WANT_MAX_ENCODER_HEADER_TABLE_SIZE = 8192
    let mutable tc = new_test_client_conn(t, function(mutable h2: &http::HTTP2Config) {
        h2.max_encoder_header_table_size = WANT_MAX_ENCODER_HEADER_TABLE_SIZE
    })
    tc.greet(Setting { id: SETTING_HEADER_TABLE_SIZE, val: peer_advertised_max_header_table_size })
    {
        let got = tc.cc.test_hpack_encoder().max_dynamic_table_size()
        let want = WANT_MAX_ENCODER_HEADER_TABLE_SIZE as uint32
        if got != want {
            t.common.fatalf("henc.MaxDynamicTableSize() = %d, want %d", got, want)
        }
    }
}

// Issue 20448: stop allocating for DATA frames' payload after
// Response.Body.Close is called.
export function test_transport_allocations_after_response_body_close(t: &testing::T) {
    synctest::test(t, test_transport_allocations_after_response_body_close_inner)
}

function test_transport_allocations_after_response_body_close_inner(mutable t: &testing::T) {
    let mutable tc = new_test_client_conn(t)
    tc.greet()
    let (req, _) = http::new_request("PUT", "https://dummy.tld/", nil)
    let mutable rt = tc.round_trip(req)
    tc.test_conn_framer.want_frame_type(FRAME_HEADERS)
    tc.test_conn_framer.write_headers(HeadersFrameParam {
        stream_id: rt.stream_id(),
        end_headers: true,
        end_stream: false,
        block_fragment: tc.make_header_block_fragment(":status", "200"),
    })
    tc.test_conn_framer.write_data(rt.stream_id(), false, ([byte])::with_length(64))
    tc.test_conn_framer.want_idle()
    let resp_body = rt.response().body
    let buf: [byte; 1] = ([byte; 1])::zero()
    {
        let (_, err) = resp_body.read(buf[..])
        if err != nil {
            t.common.error(err)
        }
    }
    {
        let err = resp_body.close()
        if err != nil {
            t.common.error(err)
        }
    }
    tc.test_conn_framer.want_frame_type(FRAME_RST_STREAM)
    tc.test_conn_framer.write_data(rt.stream_id(), false, ([byte])::with_length(64))
    {
        let (_, err) = resp_body.read(buf[..])
        if err == nil {
            t.common.error("read from closed body unexpectedly succeeded")
        }
    }
}

// Issue 18891: make sure Request.Body == NoBody means no DATA frame
// is ever sent, even if empty.
export function test_transport_no_body_means_no_data(t: &testing::T) {
    synctest::test(t, test_transport_no_body_means_no_data_inner)
}

function test_transport_no_body_means_no_data_inner(mutable t: &testing::T) {
    let mutable tc = new_test_client_conn(t)
    tc.greet()
    let (req, _) = http::new_request("GET", "https://dummy.tld/", http::no_body)
    let mutable rt = tc.round_trip(req)
    tc.test_conn_framer.want_headers(WantHeader { stream_id: rt.stream_id(), end_stream: true, header: { ":authority": ["dummy.tld"], ":method": ["GET"], ":path": ["/"] } })
    {
        let fr = tc.test_conn_framer.read_frame()
        if fr != nil {
            t.common.fatalf("unexpected frame after headers: %v", fr)
        }
    }
}

function bench_simple_round_trip(mutable b: &testing::B, n_req_headers: integer, n_res_header: integer) {
    disable_goroutine_tracking(b)
    b.report_allocs()
    let mutable ts = new_test_server(b, function(w: http::ResponseWriter, r: &http::Request) {
        for i in 0..<n_res_header {
            let name = fmt::sprint("A-", i)
            w.header().set(name, "*")
        }
    }, opt_quiet)
    ts.config.max_header_value_count = 30 + n_req_headers
    let mutable tr = new_transport(b)
    let (req, err) = http::new_request("GET", ts.url, nil)
    if err != nil {
        b.common.fatal(err)
    }
    for i in 0..<n_req_headers {
        let name = fmt::sprint("A-", i)
        req.header.set(name, "*")
    }
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            let (res, err) = tr.round_trip(req)
            if err != nil {
                if res != nil {
                    res.body.close()
                }
                b.common.fatalf("RoundTrip err = %v; want nil", err)
            }
            res.body.close()
            if res.status_code != http::STATUS_OK {
                b.common.fatalf("Response code = %v; want %v", res.status_code, http::STATUS_OK)
            }
            i += 1
        }
    }
}

struct InfiniteReader {}

export function (r: InfiniteReader).read(b: [byte]) -> (integer, Error) {
    return (b.length(), nil)
}

// Issue 20521: it is not an error to receive a response and end stream
// from the server without the body being consumed.
export function test_transport_response_and_reset_without_consuming_body_race(mutable t: &testing::T) {
    let ts = new_test_server(t, function(w: http::ResponseWriter, r: &http::Request) {
        w.write_header(http::STATUS_OK)
    })
    let mutable tr = new_transport(t)
    let (req, _) = http::new_request("PUT", ts.url, InfiniteReader {})
    let (res, err) = tr.round_trip(req)
    if err != nil {
        t.common.fatal(err)
    }
    if res.status_code != http::STATUS_OK {
        t.common.fatalf("Response code = %v; want %v", res.status_code, http::STATUS_OK)
    }
}

// Verify transport doesn't crash when receiving bogus response lacking a :status header.
// Issue 22880.
export function test_transport_handles_invalid_statusless_response(t: &testing::T) {
    synctest::test(t, test_transport_handles_invalid_statusless_response_inner)
}

function test_transport_handles_invalid_statusless_response_inner(t: &testing::T) {
    let mutable tc = new_test_client_conn(t)
    tc.greet()
    let (req, _) = http::new_request("GET", "https://dummy.tld/", nil)
    let mutable rt = tc.round_trip(req)
    tc.test_conn_framer.want_frame_type(FRAME_HEADERS)
    tc.test_conn_framer.write_headers(HeadersFrameParam {
        stream_id: rt.stream_id(),
        end_headers: true,
        end_stream: false,
        block_fragment: tc.make_header_block_fragment("content-type", "text/html"),
    })
    tc.test_conn_framer.write_data(rt.stream_id(), true, "payload" as [byte])
}

export function benchmark_client_request_headers(mutable b: &testing::B) {
    b.run("   0 Headers", function(b: &testing::B) {
        bench_simple_round_trip(b, 0, 0)
    })
    b.run("  10 Headers", function(b: &testing::B) {
        bench_simple_round_trip(b, 10, 0)
    })
    b.run(" 100 Headers", function(b: &testing::B) {
        bench_simple_round_trip(b, 100, 0)
    })
    b.run("1000 Headers", function(b: &testing::B) {
        bench_simple_round_trip(b, 1000, 0)
    })
}

export function benchmark_client_response_headers(mutable b: &testing::B) {
    b.run("   0 Headers", function(b: &testing::B) {
        bench_simple_round_trip(b, 0, 0)
    })
    b.run("  10 Headers", function(b: &testing::B) {
        bench_simple_round_trip(b, 0, 10)
    })
    b.run(" 100 Headers", function(b: &testing::B) {
        bench_simple_round_trip(b, 0, 100)
    })
    b.run("1000 Headers", function(b: &testing::B) {
        bench_simple_round_trip(b, 0, 1000)
    })
}

export function benchmark_download_frame_size(mutable b: &testing::B) {
    b.run(" 16k Frame", function(b: &testing::B) {
        bench_large_download_round_trip(b, 16 * 1024)
    })
    b.run(" 64k Frame", function(b: &testing::B) {
        bench_large_download_round_trip(b, 64 * 1024)
    })
    b.run("128k Frame", function(b: &testing::B) {
        bench_large_download_round_trip(b, 128 * 1024)
    })
    b.run("256k Frame", function(b: &testing::B) {
        bench_large_download_round_trip(b, 256 * 1024)
    })
    b.run("512k Frame", function(b: &testing::B) {
        bench_large_download_round_trip(b, 512 * 1024)
    })
}

function bench_large_download_round_trip(mutable b: &testing::B, frame_size: uint32) {
    disable_goroutine_tracking(b)
    const TRANSFER_SIZE = 1024 * 1024 * 1024
    b.report_allocs()
    let ts = new_test_server(b, function(w: http::ResponseWriter, r: &http::Request) {
        w.header().set("Content-Length", strconv::itoa(TRANSFER_SIZE))
        w.header().set("Content-Transfer-Encoding", "binary")
        let data: [byte; 1048576] = ([byte; 1048576])::zero()
        for _ in 0..<TRANSFER_SIZE / (1024 * 1024) {
            w.write(data[..])
        }
    }, opt_quiet)
    let mutable tr = new_transport(b)
    tr.http2.max_read_frame_size = frame_size as integer
    let (req, err) = http::new_request("GET", ts.url, nil)
    if err != nil {
        b.common.fatal(err)
    }
    b.n = 3
    b.set_bytes(TRANSFER_SIZE)
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            let (res, err) = tr.round_trip(req)
            if err != nil {
                if res != nil {
                    res.body.close()
                }
                b.common.fatalf("RoundTrip err = %v; want nil", err)
            }
            let (data, _) = io::read_all(res.body)
            if data.length() != TRANSFER_SIZE {
                b.common.fatalf("Response length invalid")
            }
            res.body.close()
            if res.status_code != http::STATUS_OK {
                b.common.fatalf("Response code = %v; want %v", res.status_code, http::STATUS_OK)
            }
            i += 1
        }
    }
}

export function benchmark_client_gzip(mutable b: &testing::B) {
    disable_goroutine_tracking(b)
    b.report_allocs()
    const RESPONSE_SIZE = 1024 * 1024
    let mutable buf = bytes::Buffer {}
    let mutable gz = gzip::new_writer(&buf)
    {
        let (_, err) = io::copy_n(gz, crand::reader, RESPONSE_SIZE)
        if err != nil {
            b.common.fatal(err)
        }
    }
    gz.close()
    let data = buf.bytes()
    let ts = new_test_server(b, function(w: http::ResponseWriter, r: &http::Request) {
        w.header().set("Content-Encoding", "gzip")
        w.write(data)
    }, opt_quiet)
    let mutable tr = new_transport(b)
    let (req, err) = http::new_request("GET", ts.url, nil)
    if err != nil {
        b.common.fatal(err)
    }
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            let (res, mutable err) = tr.round_trip(req)
            if err != nil {
                b.common.fatalf("RoundTrip err = %v; want nil", err)
            }
            if res.status_code != http::STATUS_OK {
                b.common.fatalf("Response code = %v; want %v", res.status_code, http::STATUS_OK)
            }
            let mutable n: int64 = 0
            (n, err) = io::copy(io::discard, res.body)
            res.body.close()
            if err != nil {
                b.common.fatalf("RoundTrip err = %v; want nil", err)
            }
            if n != RESPONSE_SIZE {
                b.common.fatalf("RoundTrip expected %d bytes, got %d", RESPONSE_SIZE, n)
            }
            i += 1
        }
    }
}

// The client closes the connection just after the server got the client's HEADERS
// frame, but before the server sends its HEADERS response back. The expected
// result is an error on RoundTrip explaining the client closed the connection.
export function test_client_conn_close_at_headers(t: &testing::T) {
    synctest::test(t, test_client_conn_close_at_headers_inner)
}

function test_client_conn_close_at_headers_inner(mutable t: &testing::T) {
    let mutable tc = new_test_client_conn(t)
    tc.greet()
    let (req, _) = http::new_request("GET", "https://dummy.tld/", nil)
    let mutable rt = tc.round_trip(req)
    tc.test_conn_framer.want_frame_type(FRAME_HEADERS)
    tc.cc.close()
    synctest::wait()
    {
        let err = rt.err()
        if err != err_client_conn_force_closed {
            t.common.fatalf("RoundTrip error = %v, want errClientConnForceClosed", err)
        }
    }
}

// The client closes the connection while reading the response.
// The expected behavior is a response body io read error on the client.
export function test_client_conn_close_at_body(t: &testing::T) {
    synctest::test(t, test_client_conn_close_at_body_inner)
}

function test_client_conn_close_at_body_inner(mutable t: &testing::T) {
    let mutable tc = new_test_client_conn(t)
    tc.greet()
    let (req, _) = http::new_request("GET", "https://dummy.tld/", nil)
    let mutable rt = tc.round_trip(req)
    tc.test_conn_framer.want_frame_type(FRAME_HEADERS)
    tc.test_conn_framer.write_headers(HeadersFrameParam {
        stream_id: rt.stream_id(),
        end_headers: true,
        end_stream: false,
        block_fragment: tc.make_header_block_fragment(":status", "200"),
    })
    tc.test_conn_framer.write_data(rt.stream_id(), false, ([byte])::with_length(64))
    let resp = rt.response()
    tc.cc.close()
    synctest::wait()
    {
        let (_, err) = io::copy(io::discard, resp.body)
        if err == nil {
            t.common.error("expected a Copy error, got nil")
        }
    }
}

// The client sends a GOAWAY frame before the server finished processing a request.
// We expect the connection not to close until the request is completed.
export function test_client_conn_shutdown(t: &testing::T) {
    synctest::test(t, test_client_conn_shutdown_inner)
}

function test_client_conn_shutdown_inner(t: &testing::T) {
    let mutable tc = new_test_client_conn(t)
    tc.greet()
    let (req, _) = http::new_request("GET", "https://dummy.tld/", nil)
    let mutable rt = tc.round_trip(req)
    tc.test_conn_framer.want_frame_type(FRAME_HEADERS)
    concurrently { tc.cc.shutdown(context::background()) }
    synctest::wait()
    tc.test_conn_framer.want_frame_type(FRAME_GO_AWAY)
    tc.test_conn_framer.want_idle()
    let body = "body" as [byte]
    tc.test_conn_framer.write_headers(HeadersFrameParam {
        stream_id: rt.stream_id(),
        end_headers: true,
        end_stream: false,
        block_fragment: tc.make_header_block_fragment(":status", "200"),
    })
    tc.test_conn_framer.write_data(rt.stream_id(), true, body)
    rt.want_status(200)
    rt.want_body(body)
    tc.test_conn_framer.want_closed()
}

// The client sends a GOAWAY frame before the server finishes processing a request,
// but cancels the passed context before the request is completed. The expected
// behavior is the client closing the connection after the context is canceled.
export function test_client_conn_shutdown_cancel(t: &testing::T) {
    synctest::test(t, test_client_conn_shutdown_cancel_inner)
}

function test_client_conn_shutdown_cancel_inner(mutable t: &testing::T) {
    let mutable tc = new_test_client_conn(t)
    tc.greet()
    let (req, _) = http::new_request("GET", "https://dummy.tld/", nil)
    let mutable rt = tc.round_trip(req)
    tc.test_conn_framer.want_frame_type(FRAME_HEADERS)
    let (ctx, cancel) = context::with_cancel(t.common.context())
    let mutable shutdown_err: Error = nil
    concurrently { function() {
        shutdown_err = tc.cc.shutdown(ctx)
    }() }
    synctest::wait()
    tc.test_conn_framer.want_frame_type(FRAME_GO_AWAY)
    tc.test_conn_framer.want_idle()
    cancel()
    synctest::wait()
    if shutdown_err != context::canceled {
        t.common.fatalf("ClientConn.Shutdown(ctx) did not return context.Canceled after cancelling context")
    }
    if rt.done() {
        t.common.fatal("RoundTrip unexpectedly returned during shutdown")
    }
}

struct ErrReader {
    body: [byte],
    err: Error,
}

export function (mutable r: &ErrReader).read(p: [byte]) -> (integer, Error) {
    if r.body.length() > 0 {
        let n = p.copy_from(r.body)
        r.body = r.body[n..]
        return (n, nil)
    }
    return (0, r.err)
}

function test_transport_body_read_error(t: &testing::T, body: [byte]) {
    synctest::test(t, function(t: &testing::T) {
        test_transport_body_read_error_bubble(t, body)
    })
}

function test_transport_body_read_error_bubble(mutable t: &testing::T, body: [byte]) {
    let mutable tc = new_test_client_conn(t)
    tc.greet()
    let body_read_error = errors::new("body read error")
    let mutable b = tc.new_request_body()
    b.write(body)
    b.close_with_error(body_read_error)
    let (req, _) = http::new_request("PUT", "https://dummy.tld/", b)
    let mutable rt = tc.round_trip(req)
    tc.test_conn_framer.want_frame_type(FRAME_HEADERS)
    let mutable received_body: [byte] = nil
    label 'read_frames:
    loop {
        when tc.test_conn_framer.read_frame() is {
            &DataFrame as f => {
                received_body = received_body.extend(f.data())
            }
            &RSTStreamFrame => {
                break 'read_frames
            }
            _ => {
                t.common.fatalf("unexpected frame: %v", f)
            }
            nil => {
                t.common.fatalf("transport is idle, want RST_STREAM")
            }
        }
    }
    if not bytes::equal(received_body, body) {
        t.common.fatalf("body: %q; expected %q", received_body, body)
    }
    {
        let err = rt.err()
        if err != body_read_error {
            t.common.fatalf("err = %v; want %v", err, body_read_error)
        }
    }
}

export function test_transport_body_read_error_immediately(t: &testing::T) {
    test_transport_body_read_error(t, nil)
}

export function test_transport_body_read_error_some(t: &testing::T) {
    test_transport_body_read_error(t, "123" as [byte])
}

// Issue 32254: verify that the client sends END_STREAM flag eagerly with the last
// (or in this test-case the only one) request body data frame, and does not send
// extra zero-len data frames.
export function test_transport_body_eager_end_stream(t: &testing::T) {
    synctest::test(t, test_transport_body_eager_end_stream_inner)
}

function test_transport_body_eager_end_stream_inner(mutable t: &testing::T) {
    const REQ_BODY = "some request body"
    const RES_BODY = "some response body"
    let mutable tc = new_test_client_conn(t)
    tc.greet()
    let body = strings::new_reader(REQ_BODY)
    let (req, _) = http::new_request("PUT", "https://dummy.tld/", body)
    tc.round_trip(req)
    tc.test_conn_framer.want_frame_type(FRAME_HEADERS)
    let mutable f = read_frame<&DataFrame>(t, tc)
    if not f.stream_ended() {
        t.common.fatalf("data frame without END_STREAM %v", f)
    }
}

struct ChunkReader {
    chunks: [[byte]],
}

export function (mutable r: &ChunkReader).read(p: [byte]) -> (integer, Error) {
    if r.chunks.length() > 0 {
        let n = p.copy_from(r.chunks[0])
        r.chunks = r.chunks[1..]
        return (n, nil)
    }
    panic("shouldn't read this many times")
}

// Issue 32254: if the request body is larger than the specified
// content length, the client should refuse to send the extra part
// and abort the stream.
// In _len3 case, the first Read() matches the expected content length
// but the second read returns more data.
// In _len2 case, the first Read() exceeds the expected content length.
export function test_transport_body_larger_than_specified_content_length_len3(t: &testing::T) {
    let body = &ChunkReader { chunks: ["123" as [byte], "456" as [byte]] }
    synctest::test(t, function(t: &testing::T) {
        test_transport_body_larger_than_specified_content_length(t, body, 3)
    })
}

export function test_transport_body_larger_than_specified_content_length_len2(t: &testing::T) {
    let body = &ChunkReader { chunks: ["123" as [byte]] }
    synctest::test(t, function(t: &testing::T) {
        test_transport_body_larger_than_specified_content_length(t, body, 2)
    })
}

function test_transport_body_larger_than_specified_content_length(mutable t: &testing::T, body: &ChunkReader, content_len: int64) {
    let ts = new_test_server(t, function(w: http::ResponseWriter, r: &http::Request) {
        r.body.read(([byte])::with_length(6))
    })
    let mutable tr = new_transport(t)
    let (mutable req, _) = http::new_request("POST", ts.url, body)
    req.content_length = content_len
    let (_, err) = tr.round_trip(req)
    if err != err_req_body_too_long {
        t.common.fatalf("expected %v, got %v", err_req_body_too_long, err)
    }
}

// issue 39337: close the connection on a failed write
export function test_transport_new_client_conn_close_on_write_error(t: &testing::T) {
    synctest::test(t, test_transport_new_client_conn_close_on_write_error_inner)
}

function test_transport_new_client_conn_close_on_write_error_inner(mutable t: &testing::T) {
    t.common.skip("TODO: test fails because write errors don't cause the conn to close")
    let mutable tc = new_test_client_conn(t)
    synctest::wait()
    let write_err = errors::new("write error")
    tc.netconn.loc.set_write_error(write_err)
    tc.test_conn_framer.write_settings()
    tc.test_conn_framer.want_idle()
    tc.test_conn_framer.want_frame_type(FRAME_SETTINGS)
    tc.test_conn_framer.want_frame_type(FRAME_WINDOW_UPDATE)
    tc.test_conn_framer.want_idle()
    synctest::wait()
    if not tc.netconn.is_closed_by_peer() {
        t.common.error("expected closed conn")
    }
}

export function test_transport_roundtrip_close_on_write_error(t: &testing::T) {
    synctest::test(t, test_transport_roundtrip_close_on_write_error_inner)
}

function test_transport_roundtrip_close_on_write_error_inner(mutable t: &testing::T) {
    let mutable tc = new_test_client_conn(t)
    tc.greet()
    let mutable body = tc.new_request_body()
    body.write_bytes(1)
    let (req, _) = http::new_request("GET", "https://dummy.tld/", body)
    let mutable rt = tc.round_trip(req)
    let write_err = errors::new("write error")
    tc.close_write_with_error(write_err)
    body.write_bytes(1)
    {
        let err = rt.err()
        if err != write_err {
            t.common.fatalf("RoundTrip error %v, want %v", err, write_err)
        }
    }
    let mutable rt2 = tc.round_trip(req)
    {
        let err = rt2.err()
        if err != err_client_conn_unusable {
            t.common.fatalf("RoundTrip error %v, want errClientConnUnusable", err)
        }
    }
}

// Issue 31192: A failed request may be retried if the body has not been read
// already. If the request body has started to be sent, one must wait until it
// is completed.
export function test_transport_body_rewind_race(mutable t: &testing::T) {
    let ts = new_test_server(t, function(w: http::ResponseWriter, r: &http::Request) {
        w.header().set("Connection", "close")
        w.write_header(http::STATUS_OK)
        return
    })
    let mutable tr = new_transport(t)
    tr.max_conns_per_host = 1
    let mutable client = &http::Client { transport: tr }
    const CLIENTS = 50
    let mutable wg = sync::WaitGroup {}
    wg.add(CLIENTS)
    for _ in 0..<CLIENTS {
        let (req, err) = http::new_request("POST", ts.url, bytes::new_buffer_string("abcdef"))
        if err != nil {
            t.common.fatalf("unexpected new request error: %v", err)
        }
        concurrently { function() {
            defer wg.done()
            let (res, err) = client.do(req)
            if err == nil {
                res.body.close()
            }
        }() }
    }
    wg.wait()
}

struct ErrorReader {
    err: Error,
}

export function (r: ErrorReader).read(p: [byte]) -> (integer, Error) {
    return (0, r.err)
}

// Issue 42498: A request with a body will never be sent if the stream is
// reset prior to sending any data.
export function test_transport_server_reset_stream_at_headers(mutable t: &testing::T) {
    let ts = new_test_server(t, function(w: http::ResponseWriter, r: &http::Request) {
        w.write_header(http::STATUS_UNAUTHORIZED)
        return
    })
    let mutable tr = new_transport(t)
    tr.max_conns_per_host = 1
    tr.expect_continue_timeout = 10 * time::SECOND
    let mutable client = &http::Client { transport: tr }
    let (mutable req, mutable err) = http::new_request("POST", ts.url, ErrorReader { err: io::eof })
    if err != nil {
        t.common.fatalf("unexpected new request error: %v", err)
    }
    req.content_length = 0
    req.header.set("Expect", "100-continue")
    let mutable res: &http::Response = nil
    (res, err) = client.do(req)
    if err != nil {
        t.common.fatal(err)
    }
    res.body.close()
}

struct TrackingReader {
    rdr: io::Reader,
    was_read_field: uint32,
}

export function (mutable tr: &TrackingReader).read(p: [byte]) -> (integer, Error) {
    atomic::store_uint32(&tr.was_read_field, 1)
    return tr.rdr.read(p)
}

export function (mutable tr: &TrackingReader).was_read() -> boolean {
    return atomic::load_uint32(&tr.was_read_field) != 0
}

export function test_transport_expect_continue(mutable t: &testing::T) {
    let ts = new_test_server(t, function(w: http::ResponseWriter, r: &http::Request) {
        when r.url.path is {
            "/reject" => {
                w.write_header(403)
            }
            _ => {
                io::copy(io::discard, r.body)
            }
        }
    })
    let mutable tr = new_transport(t)
    tr.max_conns_per_host = 1
    tr.expect_continue_timeout = 10 * time::SECOND
    let mutable client = &http::Client { transport: tr }
    let test_cases: [struct { export name: string, export path: string, export body: &TrackingReader, export expected_code: integer, export should_read: boolean }] = [struct { export name: string, export path: string, export body: &TrackingReader, export expected_code: integer, export should_read: boolean } {
        name: "read-all",
        path: "/",
        body: &TrackingReader { rdr: strings::new_reader("hello") },
        expected_code: 200,
        should_read: true,
    }, struct { export name: string, export path: string, export body: &TrackingReader, export expected_code: integer, export should_read: boolean } {
        name: "reject",
        path: "/reject",
        body: &TrackingReader { rdr: strings::new_reader("hello") },
        expected_code: 403,
        should_read: false,
    }]
    for tc in test_cases {
        t.run(tc.name, function(mutable t: &testing::T) {
            let start_time = time::now()
            let (req, mutable err) = http::new_request("POST", ts.url + tc.path, tc.body)
            if err != nil {
                t.common.fatal(err)
            }
            req.header.set("Expect", "100-continue")
            let mutable res: &http::Response = nil
            (res, err) = client.do(req)
            if err != nil {
                t.common.fatal(err)
            }
            res.body.close()
            {
                let delta = time::since(start_time)
                if delta >= tr.expect_continue_timeout {
                    t.common.error("Request didn't finish before expect continue timeout")
                }
            }
            if res.status_code != tc.expected_code {
                t.common.errorf("Unexpected status code, got %d, expected %d", res.status_code, tc.expected_code)
            }
            if tc.body.was_read() != tc.should_read {
                t.common.errorf("Unexpected read status, got %v, expected %v", tc.body.was_read(), tc.should_read)
            }
        })
    }
}

struct CloseChecker {
    export read_closer: io::ReadCloser,
    closed: Channel<struct {}>,
}

function new_close_checker(r: io::ReadCloser) -> &CloseChecker {
    return &CloseChecker { read_closer: r, closed: Channel<struct {}>::new() }
}

function new_static_close_checker(body: string) -> &CloseChecker {
    return new_close_checker(io::nop_closer(strings::new_reader("body")))
}

export function (rc: &CloseChecker).read(b: [byte]) -> (integer, Error) {
    wait race {
        _ => {
        }
        rc.closed.receive() => {
            return (0, errors::new("read after Body.Close"))
        }
    }
    return rc.read_closer.read(b)
}

export function (rc: &CloseChecker).close() -> Error {
    rc.closed.close()
    return rc.read_closer.close()
}

function (rc: &CloseChecker).is_closed() -> Error {
    let timeout = (10 * time::SECOND) as time::Duration
    wait race {
        rc.closed.receive() => {
        }
        time::after(timeout).receive() => {
            return fmt::errorf("body not closed after %v", timeout)
        }
    }
    return nil
}

// A blockingWriteConn is a net.Conn that blocks in Write after some number of bytes are written.
struct BlockingWriteConn {
    export conn: net::Conn,
    write_once: sync::Once,
    writec: Channel<struct {}>,
    unblockc: Channel<struct {}>,
    count: integer,
    limit: integer,
}

export function (self_recv: BlockingWriteConn).close() -> Error {
    return self_recv.conn.close()
}

export function (self_recv: BlockingWriteConn).local_addr() -> net::Addr {
    return self_recv.conn.local_addr()
}

export function (self_recv: BlockingWriteConn).read(b: [byte]) -> (integer, Error) {
    return self_recv.conn.read(b)
}

export function (self_recv: BlockingWriteConn).remote_addr() -> net::Addr {
    return self_recv.conn.remote_addr()
}

export function (self_recv: BlockingWriteConn).set_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_deadline(t)
}

export function (self_recv: BlockingWriteConn).set_read_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_read_deadline(t)
}

export function (self_recv: BlockingWriteConn).set_write_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_write_deadline(t)
}

function new_blocking_write_conn(conn: net::Conn, limit: integer) -> &BlockingWriteConn {
    return &BlockingWriteConn { conn: conn, limit: limit, writec: Channel<struct {}>::new(), unblockc: Channel<struct {}>::new() }
}

// BlockingWriteConn.wait waits until the conn blocks writing the limit+1st byte.
function (c: &BlockingWriteConn).wait() {
    c.writec.receive()
}

// BlockingWriteConn.unblock unblocks writes to the conn.
function (c: &BlockingWriteConn).unblock() {
    c.unblockc.close()
}

export function (mutable c: &BlockingWriteConn).write(b: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    if c.count + b.length() > c.limit {
        c.write_once.do(function() {
            c.writec.close()
        })
        c.unblockc.receive()
    }
    (n, err) = c.conn.write(b)
    c.count += n
    return (n, err)
}

// Write several requests to a ClientConn at the same time, looking for race conditions.
// See golang.org/issue/48340
export function test_transport_frame_buffer_reuse(mutable t: &testing::T) {
    let filler = hex::encode_to_string(rand_string(2048) as [byte])
    let ts = new_test_server(t, function(w: http::ResponseWriter, r: &http::Request) {
        {
            let got = r.header.get("Big")
            let want = filler
            if got != want {
                t.common.errorf("r.Header.Get(\"Big\") = %q, want %q", got, want)
            }
        }
        let (b, err) = io::read_all(r.body)
        if err != nil {
            t.common.errorf("error reading request body: %v", err)
        }
        {
            let got = b as string
            let want = filler
            if got != want {
                t.common.errorf("request body = %q, want %q", got, want)
            }
        }
        {
            let got = r.trailer.get("Big")
            let want = filler
            if got != want {
                t.common.errorf("r.Trailer.Get(\"Big\") = %q, want %q", got, want)
            }
        }
    })
    let mutable tr = new_transport(t)
    let mutable wg = sync::WaitGroup {}
    defer wg.wait()
    for _ in 0..<10 {
        wg.go(function() {
            let (mutable req, mutable err) = http::new_request("POST", ts.url, strings::new_reader(filler))
            if err != nil {
                t.common.error(err)
                return
            }
            req.header.set("Big", filler)
            req.trailer = http::Header::new()
            req.trailer.set("Big", filler)
            let mutable res: &http::Response = nil
            (res, err) = tr.round_trip(req)
            if err != nil {
                t.common.error(err)
                return
            }
            {
                let got = res.status_code
                let want = 200
                if got != want {
                    t.common.errorf("StatusCode = %v; want %v", got, want)
                }
            }
            if res != nil and res.body != nil {
                res.body.close()
            }
        })
    }
}

// Ensure that a request blocking while being written to the underlying net.Conn doesn't
// block access to the ClientConn pool. Test requests blocking while writing headers, the body,
// and trailers.
// See golang.org/issue/32388
export function test_transport_blocking_request_write(mutable t: &testing::T) {
    let filler = hex::encode_to_string(rand_string(2048) as [byte])
    for test in [struct { name: string, req: &http::Request } { name: "headers", req: function() -> &http::Request {
        let (req, _) = http::new_request("POST", "https://dummy.tld/", nil)
        req.header.set("Big", filler)
        return req
    }() }, struct { name: string, req: &http::Request } { name: "body", req: function() -> &http::Request {
        let (req, _) = http::new_request("POST", "https://dummy.tld/", strings::new_reader(filler))
        return req
    }() }, struct { name: string, req: &http::Request } { name: "trailer", req: function() -> &http::Request {
        let (mutable req, _) = http::new_request("POST", "https://dummy.tld/", strings::new_reader("body"))
        req.trailer = http::Header::new()
        req.trailer.set("Big", filler)
        return req
    }() }] {
        t.run(test.name, function(t: &testing::T) {
            synctest::test(t, function(t: &testing::T) {
                test_transport_blocking_request_write_inner(t, test.req)
            })
        })
    }
}

function test_transport_blocking_request_write_inner(mutable t: &testing::T, mutable req2: &http::Request) {
    let mutable tt = new_test_transport(t)
    let small_req = function() -> &http::Request {
        let (req, _) = http::new_request("GET", req2.url.string(), nil)
        return req
    }
    let mutable rt1 = tt.round_trip(small_req())
    let mutable tc1 = tt.get_conn()
    tc1.test_conn_framer.want_frame_type(FRAME_SETTINGS)
    tc1.test_conn_framer.want_frame_type(FRAME_WINDOW_UPDATE)
    tc1.test_conn_framer.want_headers(WantHeader { stream_id: 1, end_stream: true })
    tc1.test_conn_framer.write_settings(Setting { id: SETTING_MAX_CONCURRENT_STREAMS, val: 1 })
    tc1.test_conn_framer.write_headers(HeadersFrameParam {
        stream_id: 1,
        end_headers: true,
        end_stream: true,
        block_fragment: tc1.make_header_block_fragment(":status", "200"),
    })
    rt1.want_status(200)
    tc1.test_conn_framer.want_frame_type(FRAME_SETTINGS)
    tc1.netconn.set_read_buffer_size(1024)
    let mutable rt2 = tt.round_trip(req2)
    let mutable rt3 = tt.round_trip(small_req())
    let mutable tc2 = tt.get_conn()
    tc2.test_conn_framer.want_frame_type(FRAME_SETTINGS)
    tc2.test_conn_framer.want_frame_type(FRAME_WINDOW_UPDATE)
    tc2.test_conn_framer.want_headers(WantHeader { stream_id: 1, end_stream: true })
    tc2.test_conn_framer.write_settings()
    tc2.test_conn_framer.write_headers(HeadersFrameParam {
        stream_id: 1,
        end_headers: true,
        end_stream: true,
        block_fragment: tc1.make_header_block_fragment(":status", "200"),
    })
    rt3.want_status(200)
    tc2.test_conn_framer.want_frame_type(FRAME_SETTINGS)
    if rt2.done() {
        t.common.errorf("RoundTrip 2 is done, expect it to be still pending")
    }
}

export function test_transport_close_request_body(mutable t: &testing::T) {
    let mutable status_code: integer = 0
    let ts = new_test_server(t, function(w: http::ResponseWriter, r: &http::Request) {
        w.write_header(status_code)
    })
    let mutable tr = new_transport(t)
    let ctx = context::background()
    let (mutable cc, err) = tr.new_client_conn(ctx, "https", ts.listener.addr().string())
    if err != nil {
        t.common.fatal(err)
    }
    defer cc.close()
    for status in [200, 401] {
        t.run(fmt::sprintf("status=%d", status), function(mutable t: &testing::T) {
            status_code = status
            let (pr, mutable pw) = io::pipe()
            let mutable body = new_close_checker(pr)
            let (req, mutable err) = http::new_request("PUT", "https://dummy.tld/", body)
            if err != nil {
                t.common.fatal(err)
            }
            let mutable res: &http::Response = nil
            (res, err) = cc.round_trip(req)
            if err != nil {
                t.common.fatal(err)
            }
            res.body.close()
            pw.close()
            {
                let err = body.is_closed()
                if err != nil {
                    t.common.fatal(err)
                }
            }
        })
    }
}

export function test_transport_no_retry_on_stream_protocol_error(t: &testing::T) {
    synctest::test(t, test_transport_no_retry_on_stream_protocol_error_inner)
}

function test_transport_no_retry_on_stream_protocol_error_inner(mutable t: &testing::T) {
    let mutable tt = new_test_transport(t)
    let (req1, _) = http::new_request("GET", "https://dummy.tld/", nil)
    let mutable rt1 = tt.round_trip(req1)
    let mutable tc1 = tt.get_conn()
    tc1.test_conn_framer.want_frame_type(FRAME_SETTINGS)
    tc1.test_conn_framer.want_frame_type(FRAME_WINDOW_UPDATE)
    tc1.test_conn_framer.want_headers(WantHeader { stream_id: 1, end_stream: true })
    tc1.test_conn_framer.write_settings()
    tc1.test_conn_framer.want_frame_type(FRAME_SETTINGS)
    let (req2, _) = http::new_request("GET", "https://dummy.tld/", nil)
    let mutable rt2 = tt.round_trip(req2)
    tc1.test_conn_framer.want_headers(WantHeader { stream_id: 3, end_stream: true })
    tc1.test_conn_framer.write_rst_stream(3, ERR_CODE_PROTOCOL)
    if rt1.done() {
        t.common.fatalf("After protocol error on RoundTrip #2, RoundTrip #1 is done; want still in progress")
    }
    if not rt2.done() {
        t.common.fatalf("After protocol error on RoundTrip #2, RoundTrip #2 is in progress; want done")
    }
    if tt.has_conn() {
        t.common.fatalf("After protocol error on RoundTrip #2, RoundTrip #2 is unexpectedly retried")
    }
    tc1.test_conn_framer.write_headers(HeadersFrameParam {
        stream_id: 1,
        end_headers: true,
        end_stream: true,
        block_fragment: tc1.make_header_block_fragment(":status", "200"),
    })
    rt1.want_status(200)
}

export function test_client_conn_reservations(t: &testing::T) {
    synctest::test(t, test_client_conn_reservations_inner)
}

function test_client_conn_reservations_inner(mutable t: &testing::T) {
    let mutable tc = new_test_client_conn(t)
    tc.greet(Setting { id: SETTING_MAX_CONCURRENT_STREAMS, val: initial_max_concurrent_streams })
    let do_round_trip = function() {
        let (req, _) = http::new_request("GET", "https://dummy.tld/", nil)
        let mutable rt = tc.round_trip(req)
        tc.test_conn_framer.want_frame_type(FRAME_HEADERS)
        tc.test_conn_framer.write_headers(HeadersFrameParam {
            stream_id: rt.stream_id(),
            end_headers: true,
            end_stream: true,
            block_fragment: tc.make_header_block_fragment(":status", "200"),
        })
        rt.want_status(200)
    }
    let mutable n = 0
    while n <= initial_max_concurrent_streams and tc.cc.reserve_new_request() {
        n += 1
    }
    if n != initial_max_concurrent_streams {
        t.common.errorf("did %v reservations; want %v", n, initial_max_concurrent_streams)
    }
    do_round_trip()
    let mutable n2 = 0
    while n2 <= 5 and tc.cc.reserve_new_request() {
        n2 += 1
    }
    if n2 != 1 {
        t.common.fatalf("after one RoundTrip, did %v reservations; want 1", n2)
    }
    {
        let mutable i = 0
        while i < n {
            do_round_trip()
            i += 1
        }
    }
    n2 = 0
    while n2 <= initial_max_concurrent_streams and tc.cc.reserve_new_request() {
        n2 += 1
    }
    if n2 != n {
        t.common.errorf("after reset, reservations = %v; want %v", n2, n)
    }
}

export function test_transport_timeout_server_hangs(t: &testing::T) {
    synctest::test(t, test_transport_timeout_server_hangs_inner)
}

function test_transport_timeout_server_hangs_inner(mutable t: &testing::T) {
    let mutable tc = new_test_client_conn(t)
    tc.greet()
    let (ctx, cancel) = context::with_cancel(context::background())
    let (req, _) = http::new_request_with_context(ctx, "PUT", "https://dummy.tld/", nil)
    let mutable rt = tc.round_trip(req)
    tc.test_conn_framer.want_frame_type(FRAME_HEADERS)
    time::sleep(5 * time::SECOND)
    {
        let f = tc.test_conn_framer.read_frame()
        if f != nil {
            t.common.fatalf("unexpected frame: %v", f)
        }
    }
    if rt.done() {
        t.common.fatalf("after 5 seconds with no response, RoundTrip unexpectedly returned")
    }
    cancel()
    synctest::wait()
    if rt.err() != context::canceled {
        t.common.fatalf("RoundTrip error: %v; want context.Canceled", rt.err())
    }
}

export function test_transport_content_length_without_body(t: &testing::T) {
    for test in [struct { name: string, content_length: string, want_body: string, want_err: Error, want_content_length: int64 } {
        name: "non-zero content length",
        content_length: "42",
        want_err: io::err_unexpected_eof,
        want_content_length: 42,
    }, struct { name: string, content_length: string, want_body: string, want_err: Error, want_content_length: int64 } {
        name: "zero content length",
        content_length: "0",
        want_err: nil,
        want_content_length: 0,
    }] {
        synctest_subtest(t, test.name, function(mutable t: &testing::T) {
            let mutable content_length = ""
            let ts = new_test_server(t, function(w: http::ResponseWriter, r: &http::Request) {
                w.header().set("Content-Length", content_length)
            })
            let mutable tr = new_transport(t)
            content_length = test.content_length
            let (req, _) = http::new_request("GET", ts.url, nil)
            let (res, mutable err) = tr.round_trip(req)
            if err != nil {
                t.common.fatal(err)
            }
            defer res.body.close()
            let mutable body: [byte] = nil
            (body, err) = io::read_all(res.body)
            if err != test.want_err {
                t.common.errorf("Expected error %v, got: %v", test.want_err, err)
            }
            if body.length() > 0 {
                t.common.errorf("Expected empty body, got: %v", body)
            }
            if res.content_length != test.want_content_length {
                t.common.errorf("Expected content length %d, got: %d", test.want_content_length, res.content_length)
            }
        })
    }
}

export function test_transport_close_response_body_while_request_body_hangs(t: &testing::T) {
    synctest::test(t, test_transport_close_response_body_while_request_body_hangs_inner)
}

function test_transport_close_response_body_while_request_body_hangs_inner(mutable t: &testing::T) {
    let ts = new_test_server(t, function(w: http::ResponseWriter, r: &http::Request) {
        w.write_header(200)
        (assert_as<http::Flusher>(w)).flush()
        io::copy(io::discard, r.body)
    })
    let mutable tr = new_transport(t)
    let (pr, pw) = net::pipe()
    let (req, mutable err) = http::new_request("GET", ts.url, pr)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable res: &http::Response = nil
    (res, err) = tr.round_trip(req)
    if err != nil {
        t.common.fatal(err)
    }
    res.body.close()
    pw.close()
}

export function test_transport300_response_body(t: &testing::T) {
    synctest::test(t, test_transport300_response_body_inner)
}

function test_transport300_response_body_inner(mutable t: &testing::T) {
    let reqc = Channel<struct {}>::new()
    let body = "response body" as [byte]
    let ts = new_test_server(t, function(w: http::ResponseWriter, r: &http::Request) {
        w.write_header(300)
        (assert_as<http::Flusher>(w)).flush()
        reqc.receive()
        w.write(body)
    })
    let mutable tr = new_transport(t)
    let (pr, pw) = net::pipe()
    let (req, mutable err) = http::new_request("GET", ts.url, pr)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable res: &http::Response = nil
    (res, err) = tr.round_trip(req)
    if err != nil {
        t.common.fatal(err)
    }
    reqc.close()
    let mutable got: [byte] = nil
    (got, err) = io::read_all(res.body)
    if err != nil {
        t.common.fatalf("error reading response body: %v", err)
    }
    if not bytes::equal(got, body) {
        t.common.errorf("got response body %q, want %q", got as string, body as string)
    }
    res.body.close()
    pw.close()
}

export function test_transport_write_byte_timeout(mutable t: &testing::T) {
    let ts = new_test_server(t, nil, function(mutable s: &http::Server) {
        s.protocols = protocols("h2c")
    })
    let mutable tr = new_transport(t)
    tr.protocols = protocols("h2c")
    tr.dial = function(network: string, addr: string) -> (net::Conn, Error) {
        let (_, c) = net::pipe()
        return (c, nil)
    }
    tr.http2.write_byte_timeout = 1 * time::MILLISECOND
    defer tr.close_idle_connections()
    let mutable c = &http::Client { transport: tr }
    let (_, err) = c.get(ts.url)
    if not errors::is(err, os::err_deadline_exceeded) {
        t.common.fatalf("Get on unresponsive connection: got %q; want ErrDeadlineExceeded", err)
    }
}

struct SlowWriteConn {
    export conn: net::Conn,
    has_write_deadline: boolean,
}

export function (self_recv: SlowWriteConn).close() -> Error {
    return self_recv.conn.close()
}

export function (self_recv: SlowWriteConn).local_addr() -> net::Addr {
    return self_recv.conn.local_addr()
}

export function (self_recv: SlowWriteConn).read(b: [byte]) -> (integer, Error) {
    return self_recv.conn.read(b)
}

export function (self_recv: SlowWriteConn).remote_addr() -> net::Addr {
    return self_recv.conn.remote_addr()
}

export function (self_recv: SlowWriteConn).set_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_deadline(t)
}

export function (self_recv: SlowWriteConn).set_read_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_read_deadline(t)
}

export function (mutable c: &SlowWriteConn).set_write_deadline(t: time::Time) -> Error {
    c.has_write_deadline = not t.is_zero()
    return nil
}

export function (c: &SlowWriteConn).write(b: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    if c.has_write_deadline and b.length() > 1 {
        (n, err) = c.conn.write(b[..<1])
        if err != nil {
            return (n, err)
        }
        return (n, fmt::errorf("slow write: %w", os::err_deadline_exceeded))
    }
    return c.conn.write(b)
}

export function test_transport_slow_writes(t: &testing::T) {
    synctest::test(t, test_transport_slow_writes_inner)
}

function test_transport_slow_writes_inner(mutable t: &testing::T) {
    let ts = new_test_server(t, nil, function(mutable s: &http::Server) {
        s.protocols = protocols("h2c")
    })
    let mutable tr = new_transport(t)
    tr.protocols = protocols("h2c")
    tr.dial = function(network: string, addr: string) -> (net::Conn, Error) {
        let (c, err) = net::dial(network, addr)
        return (&SlowWriteConn { conn: c }, err)
    }
    tr.http2.write_byte_timeout = 1 * time::MILLISECOND
    let mutable c = &http::Client { transport: tr }
    const BODY_SIZE = 1 << 20
    let (resp, err) = c.post(ts.url, "text/foo", io::limit_reader('A' as NeverEnding, BODY_SIZE))
    if err != nil {
        t.common.fatal(err)
    }
    resp.body.close()
}

export function test_transport_closes_conn_after_go_away_no_streams(t: &testing::T) {
    synctest::test(t, function(t: &testing::T) {
        test_transport_closes_conn_after_go_away(t, 0)
    })
}

export function test_transport_closes_conn_after_go_away_last_stream(t: &testing::T) {
    synctest::test(t, function(t: &testing::T) {
        test_transport_closes_conn_after_go_away(t, 1)
    })
}

// test_transport_closes_conn_after_go_away verifies that the transport
// closes a connection after reading a GOAWAY from it.
// lastStream is the last stream ID in the GOAWAY frame.
// When 0, the transport (unsuccessfully) retries the request (stream 1);
// when 1, the transport reads the response after receiving the GOAWAY.
function test_transport_closes_conn_after_go_away(mutable t: &testing::T, last_stream: uint32) {
    let mutable tc = new_test_client_conn(t)
    tc.greet()
    let (req, _) = http::new_request("GET", "https://dummy.tld/", nil)
    let mutable rt = tc.round_trip(req)
    tc.test_conn_framer.want_frame_type(FRAME_HEADERS)
    tc.test_conn_framer.write_go_away(last_stream, ERR_CODE_NO, nil)
    if last_stream > 0 {
        tc.test_conn_framer.write_headers(HeadersFrameParam {
            stream_id: rt.stream_id(),
            end_headers: true,
            end_stream: true,
            block_fragment: tc.make_header_block_fragment(":status", "200"),
        })
    }
    tc.close_write()
    let err = rt.err()
    {
        let got_err = err != nil
        let want_err = last_stream == 0
        if got_err != want_err {
            t.common.errorf("RoundTrip got error %v (want error: %v)", err, want_err)
        }
    }
    if not tc.is_closed() {
        t.common.errorf("ClientConn did not close its net.Conn, expected it to")
    }
}

struct SlowCloser {
    closing: Channel<struct {}>,
    closed: Channel<struct {}>,
}

export function (r: &SlowCloser).read(_: [byte]) -> (integer, Error) {
    return (0, io::eof)
}

export function (r: &SlowCloser).close() -> Error {
    r.closing.close()
    r.closed.receive()
    return nil
}

export function test_transport_slow_close(mutable t: &testing::T) {
    let mutable ts = new_test_server(t, function(w: http::ResponseWriter, r: &http::Request) {
    })
    let mutable client = ts.client()
    let body = &SlowCloser { closing: Channel<struct {}>::new(), closed: Channel<struct {}>::new() }
    let reqc = Channel<struct {}>::new()
    concurrently { function() {
        defer reqc.close()
        let (res, err) = client.post(ts.url, "text/plain", body)
        if err != nil {
            t.common.error(err)
        }
        res.body.close()
    }() }
    defer function() {
        body.closed.close()
        reqc.receive()
    }()
    body.closing.receive()
    let (res, err) = client.get(ts.url)
    if err != nil {
        t.common.fatal(err)
    }
    res.body.close()
}

export function test_transport_dial_tls_context(mutable t: &testing::T) {
    let block_ch = Channel<struct {}>::new()
    let server_tls_config_func = function(mutable ts: &httptest::Server) {
        ts.config.tls_config = &tls::Config { client_auth: tls::REQUEST_CLIENT_CERT }
    }
    let ts = new_test_server(t, function(w: http::ResponseWriter, r: &http::Request) {
    }, server_tls_config_func)
    let mutable tr = new_transport(t)
    tr.tls_client_config = &tls::Config { get_client_certificate: function(mutable cri: &tls::CertificateRequestInfo) -> (&tls::Certificate, Error) {
        block_ch.close()
        cri.context().done().receive()
        return (nil, cri.context().err())
    }, insecure_skip_verify: true }
    let (mutable req, mutable err) = http::new_request(http::METHOD_GET, ts.url, nil)
    if err != nil {
        t.common.fatal(err)
    }
    let (ctx, cancel) = context::with_cancel(context::background())
    defer cancel()
    req = req.with_context(ctx)
    let err_ch = Channel<Error>::new()
    concurrently { function() {
        defer err_ch.close()
        let (res, err) = tr.round_trip(req)
        if err != nil {
            err_ch.send(err)
            return
        }
        res.body.close()
    }() }
    block_ch.receive()
    cancel()
    err = err_ch.receive()
    if err == nil {
        t.common.fatal("cancelling context during client certificate fetch did not error as expected")
        return
    }
    if not errors::is(err, context::canceled) {
        t.common.fatalf("unexpected error returned after cancellation: %v", err)
    }
}

// test_dial_race_resumes_dial tests that, given two concurrent requests
// to the same address, when the first Dial is interrupted because
// the first request's context is cancelled, the second request
// resumes the dial automatically.
export function test_dial_race_resumes_dial(mutable t: &testing::T) {
    t.common.skip("https://go.dev/issue/77908: test fails when using an http.Transport")
    let block_ch = Channel<struct {}>::new()
    let server_tls_config_func = function(mutable ts: &httptest::Server) {
        ts.config.tls_config = &tls::Config { client_auth: tls::REQUEST_CLIENT_CERT }
    }
    let ts = new_test_server(t, function(w: http::ResponseWriter, r: &http::Request) {
    }, server_tls_config_func)
    let mutable tr = new_transport(t)
    tr.tls_client_config = &tls::Config { get_client_certificate: function(mutable cri: &tls::CertificateRequestInfo) -> (&tls::Certificate, Error) {
        wait race {
            block_ch.receive() => {
                return (&tls::Certificate {}, nil)
            }
            _ => {
            }
        }
        block_ch.close()
        cri.context().done().receive()
        return (nil, cri.context().err())
    }, insecure_skip_verify: true }
    let (mutable req, mutable err) = http::new_request(http::METHOD_GET, ts.url, nil)
    if err != nil {
        t.common.fatal(err)
    }
    let (ctx1, cancel1) = context::with_cancel(context::background())
    defer cancel1()
    let req1 = req.with_context(ctx1)
    let ctx2 = t.common.context()
    let req2 = req.with_context(ctx2)
    let err_ch = Channel<Error>::new()
    concurrently { function() {
        let (res, err) = tr.round_trip(req1)
        if err != nil {
            err_ch.send(err)
            return
        }
        res.body.close()
    }() }
    let success_ch = Channel<struct {}>::new()
    concurrently { function() {
        block_ch.receive()
        let (res, err) = tr.round_trip(req2)
        if err != nil {
            err_ch.send(err)
            return
        }
        res.body.close()
        success_ch.close()
    }() }
    block_ch.receive()
    cancel1()
    err = err_ch.receive()
    if err == nil {
        t.common.fatal("cancelling context during client certificate fetch did not error as expected")
        return
    }
    if not errors::is(err, context::canceled) {
        t.common.fatalf("unexpected error returned after cancellation: %v", err)
    }
    wait race {
        let err = err_ch.receive() => {
            t.common.fatalf("unexpected second error: %v", err)
        }
        success_ch.receive() => {
        }
    }
}

export function test_transport_data_after1xx_header(t: &testing::T) {
    synctest::test(t, test_transport_data_after1xx_header_inner)
}

function test_transport_data_after1xx_header_inner(mutable t: &testing::T) {
    log::set_output(io::discard)
    defer log::set_output(os::stderr)
    let mutable tc = new_test_client_conn(t)
    tc.greet()
    let (req, _) = http::new_request("GET", "https://dummy.tld/", nil)
    let mutable rt = tc.round_trip(req)
    tc.test_conn_framer.want_frame_type(FRAME_HEADERS)
    tc.test_conn_framer.write_headers(HeadersFrameParam {
        stream_id: rt.stream_id(),
        end_headers: true,
        end_stream: false,
        block_fragment: tc.make_header_block_fragment(":status", "100"),
    })
    tc.test_conn_framer.write_data(rt.stream_id(), true, [0])
    let err = rt.err()
    {
        let (err, ok) = try_as<StreamError>(err)
        if not ok or err.code != ERR_CODE_PROTOCOL {
            t.common.errorf("RoundTrip error: %v; want ErrCodeProtocol", err)
        }
    }
    tc.test_conn_framer.want_frame_type(FRAME_RST_STREAM)
}

export function test_issue66763_race(mutable t: &testing::T) {
    let ts = new_test_server(t, function(w: http::ResponseWriter, r: &http::Request) {
    }, function(mutable s: &http::Server) {
        s.protocols = protocols("h2c")
    })
    let mutable tr = new_transport(t)
    tr.idle_conn_timeout = 1 * time::NANOSECOND
    tr.protocols = protocols("h2c")
    let donec = Channel<struct {}>::new()
    concurrently { function() {
        let (mutable conn, err) = tr.new_client_conn(t.common.context(), "http", ts.url)
        donec.close()
        if err == nil {
            conn.close()
        }
    }() }
    donec.receive()
}

// Issue 67671: Sending a Connection: close request on a Transport with AllowHTTP
// set caused a the transport to wedge.
export function test_issue67671(mutable t: &testing::T) {
    let ts = new_test_server(t, function(w: http::ResponseWriter, r: &http::Request) {
    }, function(mutable s: &http::Server) {
        s.protocols = protocols("h2c")
    })
    let mutable tr = new_transport(t)
    tr.protocols = protocols("h2c")
    let (mutable req, _) = http::new_request("GET", ts.url, nil)
    req.close = true
    for _ in 0..<2 {
        let (res, err) = tr.round_trip(req)
        if err != nil {
            t.common.fatal(err)
        }
        res.body.close()
    }
}

export function test_transport1xx_limits(t: &testing::T) {
    for test in [struct { name: string, opt: any, ctxfn: (context::Context) -> context::Context, hcount: integer, limited: boolean } { name: "default", hcount: 10, limited: false }, struct { name: string, opt: any, ctxfn: (context::Context) -> context::Context, hcount: integer, limited: boolean } {
        name: "MaxResponseHeaderBytes",
        opt: function(mutable tr: &http::Transport) {
            tr.max_response_header_bytes = 10000
        },
        hcount: 10,
        limited: true,
    }, struct { name: string, opt: any, ctxfn: (context::Context) -> context::Context, hcount: integer, limited: boolean } {
        name: "limit by client trace",
        ctxfn: function(ctx: context::Context) -> context::Context {
            let mutable count = 0
            return httptrace::with_client_trace(ctx, &httptrace::ClientTrace { got1xx_response: function(code: integer, header: textproto::MIMEHeader) -> Error {
                count += 1
                if count >= 10 {
                    return errors::new("too many 1xx")
                }
                return nil
            } })
        },
        hcount: 10,
        limited: true,
    }, struct { name: string, opt: any, ctxfn: (context::Context) -> context::Context, hcount: integer, limited: boolean } {
        name: "limit disabled by client trace",
        opt: function(mutable tr: &http::Transport) {
            tr.max_response_header_bytes = 10000
        },
        ctxfn: function(ctx: context::Context) -> context::Context {
            return httptrace::with_client_trace(ctx, &httptrace::ClientTrace { got1xx_response: function(code: integer, header: textproto::MIMEHeader) -> Error {
                return nil
            } })
        },
        hcount: 20,
        limited: false,
    }] {
        synctest_subtest(t, test.name, function(mutable t: &testing::T) {
            let mutable tc = new_test_client_conn(t, test.opt)
            tc.greet()
            let mutable ctx = context::background()
            if test.ctxfn != nil {
                ctx = test.ctxfn(ctx)
            }
            let (req, _) = http::new_request_with_context(ctx, "GET", "https://dummy.tld/", nil)
            let mutable rt = tc.round_trip(req)
            tc.test_conn_framer.want_frame_type(FRAME_HEADERS)
            {
                let mutable i = 0
                while i < test.hcount {
                    {
                        let (fr, err) = tc.fr.read_frame()
                        if err != os::err_deadline_exceeded {
                            t.common.fatalf("after writing %v 1xx headers: read %v, %v; want idle", i, fr, err)
                        }
                    }
                    tc.test_conn_framer.write_headers(HeadersFrameParam {
                        stream_id: rt.stream_id(),
                        end_headers: true,
                        end_stream: false,
                        block_fragment: tc.make_header_block_fragment(":status", "103", "x-field", strings::repeat("a", 1000)),
                    })
                    i += 1
                }
            }
            if test.limited {
                tc.test_conn_framer.want_frame_type(FRAME_RST_STREAM)
            } else {
                tc.test_conn_framer.want_idle()
            }
        })
    }
}

// test_transport_send_ping_with_reset verifies that when a request to an unresponsive server
// is canceled, it continues to consume a concurrency slot until the server responds to a PING.
export function test_transport_send_ping_with_reset(t: &testing::T) {
    synctest::test(t, test_transport_send_ping_with_reset_inner)
}

function test_transport_send_ping_with_reset_inner(t: &testing::T) {
    let mutable tc = new_test_client_conn(t, function(mutable h2: &http::HTTP2Config) {
        h2.strict_max_concurrent_requests = true
    })
    const MAX_CONCURRENT = 3
    tc.greet(Setting { id: SETTING_MAX_CONCURRENT_STREAMS, val: MAX_CONCURRENT })
    let mutable rts: [&TestRoundTrip] = nil
    for i in 0..<MAX_CONCURRENT + 1 {
        let req = must(http::new_request("GET", "https://dummy.tld/", nil))
        let rt = tc.round_trip(req)
        if i >= MAX_CONCURRENT {
            tc.test_conn_framer.want_idle()
            continue
        }
        tc.test_conn_framer.want_frame_type(FRAME_HEADERS)
        rts = rts.appending(rt)
    }
    rts[0].cancel()
    tc.test_conn_framer.want_rst_stream(rts[0].stream_id(), ERR_CODE_CANCEL)
    let pf = read_frame<&PingFrame>(t, tc)
    tc.test_conn_framer.want_idle()
    rts[1].cancel()
    tc.test_conn_framer.want_rst_stream(rts[1].stream_id(), ERR_CODE_CANCEL)
    tc.test_conn_framer.want_idle()
    tc.test_conn_framer.write_ping(true, pf.data)
    tc.test_conn_framer.want_frame_type(FRAME_HEADERS)
    tc.test_conn_framer.want_idle()
}

// test_transport_no_ping_after_reset_with_frames verifies that when a request to a responsive
// server is canceled (specifically: when frames have been received from the server
// in the time since the request was first sent), the request is immediately canceled and
// does not continue to consume a concurrency slot.
export function test_transport_no_ping_after_reset_with_frames(t: &testing::T) {
    synctest::test(t, test_transport_no_ping_after_reset_with_frames_inner)
}

function test_transport_no_ping_after_reset_with_frames_inner(t: &testing::T) {
    let mutable tc = new_test_client_conn(t, function(mutable h2: &http::HTTP2Config) {
        h2.strict_max_concurrent_requests = true
    })
    const MAX_CONCURRENT = 1
    tc.greet(Setting { id: SETTING_MAX_CONCURRENT_STREAMS, val: MAX_CONCURRENT })
    let req1 = must(http::new_request("GET", "https://dummy.tld/", nil))
    let mutable rt1 = tc.round_trip(req1)
    tc.test_conn_framer.want_frame_type(FRAME_HEADERS)
    tc.test_conn_framer.write_headers(HeadersFrameParam { stream_id: rt1.stream_id(), end_headers: true, block_fragment: tc.make_header_block_fragment(":status", "200") })
    rt1.want_status(200)
    let req2 = must(http::new_request("GET", "https://dummy.tld/", nil))
    let mutable rt2 = tc.round_trip(req2)
    tc.test_conn_framer.want_idle()
    rt1.cancel()
    tc.test_conn_framer.want_rst_stream(rt1.stream_id(), ERR_CODE_CANCEL)
    tc.test_conn_framer.want_frame_type(FRAME_HEADERS)
    rt2.cancel()
    tc.test_conn_framer.want_rst_stream(rt2.stream_id(), ERR_CODE_CANCEL)
    tc.test_conn_framer.want_frame_type(FRAME_PING)
}

// Issue #70505: gRPC gets upset if we send more than 2 pings per HEADERS/DATA frame
// sent by the server.
export function test_transport_send_no_more_than_one_ping_with_reset(t: &testing::T) {
    synctest::test(t, test_transport_send_no_more_than_one_ping_with_reset_inner)
}

function test_transport_send_no_more_than_one_ping_with_reset_inner(mutable t: &testing::T) {
    let mutable tc = new_test_client_conn(t)
    tc.greet()
    let make_and_reset_request = function() {
        t.common.helper()
        let (ctx, cancel) = context::with_cancel(context::background())
        let req = must(http::new_request_with_context(ctx, "GET", "https://dummy.tld/", nil))
        let mutable rt = tc.round_trip(req)
        tc.test_conn_framer.want_frame_type(FRAME_HEADERS)
        cancel()
        tc.test_conn_framer.want_rst_stream(rt.stream_id(), ERR_CODE_CANCEL)
    }
    make_and_reset_request()
    let pf1 = read_frame<&PingFrame>(t, tc)
    tc.test_conn_framer.want_idle()
    make_and_reset_request()
    tc.test_conn_framer.want_idle()
    tc.test_conn_framer.write_headers(HeadersFrameParam {
        stream_id: 1,
        end_headers: true,
        end_stream: true,
        block_fragment: tc.make_header_block_fragment(":status", "200"),
    })
    tc.test_conn_framer.want_idle()
    make_and_reset_request()
    tc.test_conn_framer.want_idle()
    tc.test_conn_framer.write_ping(true, pf1.data)
    tc.test_conn_framer.want_idle()
    make_and_reset_request()
    tc.test_conn_framer.want_idle()
    tc.test_conn_framer.write_headers(HeadersFrameParam {
        stream_id: 3,
        end_headers: true,
        end_stream: true,
        block_fragment: tc.make_header_block_fragment(":status", "200"),
    })
    tc.test_conn_framer.want_idle()
    make_and_reset_request()
    tc.test_conn_framer.want_frame_type(FRAME_PING)
}

export function test_transport_conn_becomes_unresponsive(t: &testing::T) {
    synctest::test(t, test_transport_conn_becomes_unresponsive_inner)
}

function test_transport_conn_becomes_unresponsive_inner(mutable t: &testing::T) {
    let mutable tt = new_test_transport(t)
    const MAX_CONCURRENT = 3
    t.common.logf("first request opens a new connection and succeeds")
    let req1 = must(http::new_request("GET", "https://dummy.tld/", nil))
    let mutable rt1 = tt.round_trip(req1)
    let mutable tc1 = tt.get_conn()
    tc1.test_conn_framer.want_frame_type(FRAME_SETTINGS)
    tc1.test_conn_framer.want_frame_type(FRAME_WINDOW_UPDATE)
    let hf1 = read_frame<&HeadersFrame>(t, tc1)
    tc1.test_conn_framer.write_settings(Setting { id: SETTING_MAX_CONCURRENT_STREAMS, val: MAX_CONCURRENT })
    tc1.test_conn_framer.want_frame_type(FRAME_SETTINGS)
    tc1.test_conn_framer.write_headers(HeadersFrameParam {
        stream_id: hf1.frame_header.stream_id,
        end_headers: true,
        end_stream: true,
        block_fragment: tc1.make_header_block_fragment(":status", "200"),
    })
    rt1.want_status(200)
    rt1.response().body.close()
    for i in 0..<MAX_CONCURRENT {
        t.common.logf("request %v receives no response and is canceled", i)
        let (ctx, cancel) = context::with_cancel(context::background())
        let req = must(http::new_request_with_context(ctx, "GET", "https://dummy.tld/", nil))
        tt.round_trip(req)
        if tt.has_conn() {
            t.common.fatalf("new connection created; expect existing conn to be reused")
        }
        tc1.test_conn_framer.want_frame_type(FRAME_HEADERS)
        cancel()
        tc1.test_conn_framer.want_frame_type(FRAME_RST_STREAM)
        if i == 0 {
            tc1.test_conn_framer.want_frame_type(FRAME_PING)
        }
        tc1.test_conn_framer.want_idle()
    }
    let req2 = must(http::new_request("GET", "https://dummy.tld/", nil))
    let mutable rt2 = tt.round_trip(req2)
    let mutable tc2 = tt.get_conn()
    tc2.test_conn_framer.want_frame_type(FRAME_SETTINGS)
    tc2.test_conn_framer.want_frame_type(FRAME_WINDOW_UPDATE)
    let hf = read_frame<&HeadersFrame>(t, tc2)
    tc2.test_conn_framer.write_settings(Setting { id: SETTING_MAX_CONCURRENT_STREAMS, val: MAX_CONCURRENT })
    tc2.test_conn_framer.want_frame_type(FRAME_SETTINGS)
    tc2.test_conn_framer.write_headers(HeadersFrameParam {
        stream_id: hf.frame_header.stream_id,
        end_headers: true,
        end_stream: true,
        block_fragment: tc2.make_header_block_fragment(":status", "200"),
    })
    rt2.want_status(200)
    rt2.response().body.close()
}

// new_test_transport_with_unused_conn creates a Transport,
// sends a request on the Transport,
// and then cancels the request before the resulting dial completes.
// It then waits for the dial to finish
// and returns the Transport with an unused conn in its pool.
function new_test_transport_with_unused_conn(mutable t: &testing::T, opts: [any]...) -> &TestTransport {
    let mutable tt = new_test_transport(t, opts...)
    let waitc = Channel<struct {}>::new()
    let dial_context = tt.tr1.dial_context
    tt.tr1.dial_context = function(ctx: context::Context, network: string, address: string) -> (net::Conn, Error) {
        waitc.receive()
        return dial_context(ctx, network, address)
    }
    let req = must(http::new_request("GET", "https://dummy.tld/", nil))
    let mutable rt = tt.round_trip(req)
    rt.cancel()
    if rt.err() == nil {
        t.common.fatalf("RoundTrip still running after request is canceled")
    }
    waitc.close()
    synctest::wait()
    return tt
}

// Test that the Transport can use a conn created for one request, but never used by it.
export function test_transport_unused_conn_ok(t: &testing::T) {
    synctest::test(t, test_transport_unused_conn_ok_inner)
}

function test_transport_unused_conn_ok_inner(t: &testing::T) {
    let mutable tt = new_test_transport_with_unused_conn(t)
    let req = must(http::new_request("GET", "https://dummy.tld/", nil))
    let mutable tc = tt.get_conn()
    tc.test_conn_framer.want_frame_type(FRAME_SETTINGS)
    tc.test_conn_framer.want_frame_type(FRAME_WINDOW_UPDATE)
    let mutable rt = tt.round_trip(req)
    tc.test_conn_framer.want_headers(WantHeader { stream_id: 1, end_stream: true, header: { ":authority": ["dummy.tld"], ":method": ["GET"], ":path": ["/"] } })
    tc.test_conn_framer.write_settings()
    tc.test_conn_framer.write_settings_ack()
    tc.test_conn_framer.want_frame_type(FRAME_SETTINGS)
    tc.test_conn_framer.write_headers(HeadersFrameParam {
        stream_id: 1,
        end_headers: true,
        end_stream: true,
        block_fragment: tc.make_header_block_fragment(":status", "200"),
    })
    rt.want_status(200)
    rt.want_body(nil)
}

// Test the case where an unused conn immediately encounters an error.
export function test_transport_unused_conn_immediate_failure_used(t: &testing::T) {
    synctest::test(t, test_transport_unused_conn_immediate_failure_used_inner)
}

function test_transport_unused_conn_immediate_failure_used_inner(mutable t: &testing::T) {
    let mutable tt = new_test_transport_with_unused_conn(t)
    let mutable tc1 = tt.get_conn()
    tc1.close_write()
    let req = must(http::new_request("GET", "https://dummy.tld/", nil))
    let mutable rt = tt.round_trip(req)
    {
        let err = rt.err()
        if err == nil or errors::is(err, err_no_cached_conn) {
            t.common.fatalf("RoundTrip with broken conn: got %v, want an error other than ErrNoCachedConn", err)
        }
    }
    _ = tt.round_trip(req)
    let mutable tc2 = tt.get_conn()
    tc2.test_conn_framer.want_frame_type(FRAME_SETTINGS)
    tc2.test_conn_framer.want_frame_type(FRAME_WINDOW_UPDATE)
    tc2.test_conn_framer.want_frame_type(FRAME_HEADERS)
}

// Test the case where an unused conn is closed for idleness before we use it.
export function test_transport_unused_conn_idle_timout_before_use(t: &testing::T) {
    synctest::test(t, test_transport_unused_conn_idle_timout_before_use_inner)
}

function test_transport_unused_conn_idle_timout_before_use_inner(t: &testing::T) {
    let mutable tt = new_test_transport_with_unused_conn(t, function(mutable t1: &http::Transport) {
        t1.idle_conn_timeout = 1 * time::SECOND
    })
    _ = tt.get_conn()
    time::sleep(2 * time::SECOND)
    synctest::wait()
    let req = must(http::new_request("GET", "https://dummy.tld/", nil))
    _ = tt.round_trip(req)
    let mutable tc2 = tt.get_conn()
    tc2.test_conn_framer.want_frame_type(FRAME_SETTINGS)
    tc2.test_conn_framer.want_frame_type(FRAME_WINDOW_UPDATE)
    tc2.test_conn_framer.want_frame_type(FRAME_HEADERS)
}

// Test the case where a conn provided via a TLSNextProto hook immediately encounters an error,
// but no requests are sent which would use the bad connection.
export function test_transport_tls_next_proto_conn_immediate_failure_unused(t: &testing::T) {
    synctest::test(t, test_transport_tls_next_proto_conn_immediate_failure_unused_inner)
}

function test_transport_tls_next_proto_conn_immediate_failure_unused_inner(t: &testing::T) {
    let mutable tt = new_test_transport_with_unused_conn(t, function(mutable t1: &http::Transport) {
        t1.idle_conn_timeout = 1 * time::SECOND
    })
    let mutable tc1 = tt.get_conn()
    tc1.close_write()
    time::sleep(10 * time::SECOND)
    let req = must(http::new_request("GET", "https://dummy.tld/", nil))
    _ = tt.round_trip(req)
    let mutable tc2 = tt.get_conn()
    tc2.test_conn_framer.want_frame_type(FRAME_SETTINGS)
    tc2.test_conn_framer.want_frame_type(FRAME_WINDOW_UPDATE)
    tc2.test_conn_framer.want_frame_type(FRAME_HEADERS)
}

export function test_transport_do_not_hang_on_zero_max_frame_size(t: &testing::T) {
    synctest::test(t, test_transport_do_not_hang_on_zero_max_frame_size_inner)
}

function test_transport_do_not_hang_on_zero_max_frame_size_inner(t: &testing::T) {
    let mutable tc = new_test_client_conn(t)
    tc.test_conn_framer.write_settings(Setting { id: SETTING_MAX_FRAME_SIZE, val: 0 })
    tc.test_conn_framer.want_frame_type(FRAME_SETTINGS)
    let (req, _) = http::new_request("POST", "https://dummy.tld/", strings::new_reader("body"))
    tc.round_trip(req)
}

export function test_extended_connect_client_with_server_support(mutable t: &testing::T) {
    t.common.skip("https://go.dev/issue/53208 -- net/http needs to support the :protocol header")
    set_disable_extended_connect_protocol(t, false)
    let ts = new_test_server(t, function(w: http::ResponseWriter, r: &http::Request) {
        if r.header.get(":protocol") != "extended-connect" {
            t.common.fatalf("unexpected :protocol header received")
        }
        t.common.log(io::copy(w, r.body))
    })
    let mutable tr = new_transport(t)
    let (pr, mutable pw) = io::pipe()
    let pw_done = Channel<struct {}>::new()
    let (req, _) = http::new_request("CONNECT", ts.url, pr)
    req.header.set(":protocol", "extended-connect")
    req.header.set("X-A", "A")
    req.header.set("X-B", "B")
    req.header.set("X-C", "C")
    concurrently { function() {
        pw.write("hello, extended connect" as [byte])
        pw.close()
        pw_done.close()
    }() }
    let (res, mutable err) = tr.round_trip(req)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable body: [byte] = nil
    (body, err) = io::read_all(res.body)
    if err != nil {
        t.common.fatal(err)
    }
    if not bytes::equal(body, "hello, extended connect" as [byte]) {
        t.common.fatal("unexpected body received")
    }
}

export function test_extended_connect_client_without_server_support(mutable t: &testing::T) {
    t.common.skip("https://go.dev/issue/53208 -- net/http needs to support the :protocol header")
    set_disable_extended_connect_protocol(t, true)
    let ts = new_test_server(t, function(w: http::ResponseWriter, r: &http::Request) {
        io::copy(w, r.body)
    })
    let mutable tr = new_transport(t)
    let (pr, mutable pw) = io::pipe()
    let pw_done = Channel<struct {}>::new()
    let (req, _) = http::new_request("CONNECT", ts.url, pr)
    req.header.set(":protocol", "extended-connect")
    req.header.set("X-A", "A")
    req.header.set("X-B", "B")
    req.header.set("X-C", "C")
    concurrently { function() {
        pw.write("hello, extended connect" as [byte])
        pw.close()
        pw_done.close()
    }() }
    let (_, err) = tr.round_trip(req)
    if not errors::is(err, err_extended_connect_not_supported) {
        t.common.fatalf("expected error errExtendedConnectNotSupported, got: %v", err)
    }
}

// Issue #70658: Make sure extended CONNECT requests don't get stuck if a
// connection fails early in its lifetime.
export function test_extended_connect_read_frame_error(t: &testing::T) {
    synctest::test(t, test_extended_connect_read_frame_error_inner)
}

function test_extended_connect_read_frame_error_inner(mutable t: &testing::T) {
    t.common.skip("https://go.dev/issue/53208 -- net/http needs to support the :protocol header")
    let mutable tc = new_test_client_conn(t)
    tc.test_conn_framer.want_frame_type(FRAME_SETTINGS)
    tc.test_conn_framer.want_frame_type(FRAME_WINDOW_UPDATE)
    let (req, _) = http::new_request("CONNECT", "https://dummy.tld/", nil)
    req.header.set(":protocol", "extended-connect")
    let mutable rt = tc.round_trip(req)
    tc.test_conn_framer.want_idle()
    tc.close_write()
    if not rt.done() {
        t.common.fatalf("after connection closed: RoundTrip still running; want done")
    }
    if rt.err() == nil {
        t.common.fatalf("after connection closed: RoundTrip succeeded; want error")
    }
}
