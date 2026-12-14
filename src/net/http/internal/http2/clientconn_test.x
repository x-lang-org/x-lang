// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Infrastructure for testing ClientConn.RoundTrip.
// Put actual tests in transport_test.go.

// Translated from go1.27.5 src/net/http/internal/http2/clientconn_test.go
module http2_test

import bytes
import context
import crypto.tls
import fmt
import internal.gate
import io
import net
import net.http
import net.http.internal.http2 as .
import reflect
import sync.atomic
import testing
import testing.synctest
import time
import unsafe as _
import "golang.org/x/net/http2/hpack"

// test_test_client_conn demonstrates usage of testClientConn.
export function test_test_client_conn(t: &testing::T) {
    synctest::test(t, test_test_client_conn_inner)
}

function test_test_client_conn_inner(t: &testing::T) {
    let mutable tc = new_test_client_conn(t)
    tc.greet()
    let mutable body = tc.new_request_body()
    body.write_bytes(10)
    body.close_with_error(io::eof)
    let (req, _) = http::new_request("PUT", "https://dummy.tld/", body)
    let mutable rt = tc.round_trip(req)
    tc.test_conn_framer.want_headers(WantHeader { stream_id: rt.stream_id(), end_stream: false, header: { ":authority": ["dummy.tld"], ":method": ["PUT"], ":path": ["/"] } })
    tc.test_conn_framer.want_data(WantData { stream_id: rt.stream_id(), end_stream: true, size: 10, multiple: true })
    tc.test_conn_framer.write_headers(HeadersFrameParam {
        stream_id: rt.stream_id(),
        end_headers: true,
        end_stream: true,
        block_fragment: tc.make_header_block_fragment(":status", "200"),
    })
    rt.want_status(200)
    rt.want_body(nil)
}

// A testClientConn allows testing ClientConn.RoundTrip against a fake server.
// A test using testClientConn consists of:
// - actions on the client (calling RoundTrip, making data available to Request.Body);
// - validation of frames sent by the client to the server; and
// - providing frames from the server to the client.
// testClientConn manages synchronization, so tests can generally be written as
// a linear sequence of actions and validations without additional synchronization.
struct TestClientConn {
    t: &testing::T,
    tr: &Transport,
    fr: &Framer,
    cc: &ClientConn,
    test_conn_framer: TestConnFramer,
    encbuf: bytes::Buffer,
    enc: &hpack::Encoder,
    roundtrips: [&TestRoundTrip],
    netconn: &SynctestNetConn,
}

function (self_recv: &TestClientConn).decode_header(header_block: [byte]) -> [[string; 2]] {
    return self_recv.test_conn_framer.decode_header(header_block)
}

function (self_recv: &TestClientConn).read_frame() -> http2::Frame {
    return self_recv.test_conn_framer.read_frame()
}

function (self_recv: &TestClientConn).want_closed() {
    self_recv.test_conn_framer.want_closed()
}

function (self_recv: &TestClientConn).want_data(want: WantData) {
    self_recv.test_conn_framer.want_data(want)
}

function (self_recv: &TestClientConn).want_frame_type(want: http2::FrameType) {
    self_recv.test_conn_framer.want_frame_type(want)
}

function (self_recv: &TestClientConn).want_go_away(max_stream_id: uint32, code: http2::ErrCode) {
    self_recv.test_conn_framer.want_go_away(max_stream_id, code)
}

function (self_recv: &TestClientConn).want_headers(want: WantHeader) {
    self_recv.test_conn_framer.want_headers(want)
}

function (self_recv: &TestClientConn).want_idle() {
    self_recv.test_conn_framer.want_idle()
}

function (self_recv: &TestClientConn).want_rst_stream(stream_id: uint32, code: http2::ErrCode) {
    self_recv.test_conn_framer.want_rst_stream(stream_id, code)
}

function (self_recv: &TestClientConn).want_settings(want: {http2::SettingID: uint32}) {
    self_recv.test_conn_framer.want_settings(want)
}

function (self_recv: &TestClientConn).want_settings_ack() {
    self_recv.test_conn_framer.want_settings_ack()
}

function (self_recv: &TestClientConn).want_unordered_frames(want: any...) {
    self_recv.test_conn_framer.want_unordered_frames(want...)
}

function (self_recv: &TestClientConn).want_window_update(stream_id: uint32, incr: uint32) {
    self_recv.test_conn_framer.want_window_update(stream_id, incr)
}

function (self_recv: &TestClientConn).write_continuation(stream_id: uint32, end_headers: boolean, header_block_fragment: [byte]) {
    self_recv.test_conn_framer.write_continuation(stream_id, end_headers, header_block_fragment)
}

function (self_recv: &TestClientConn).write_data(stream_id: uint32, end_stream: boolean, data: [byte]) {
    self_recv.test_conn_framer.write_data(stream_id, end_stream, data)
}

function (self_recv: &TestClientConn).write_data_padded(stream_id: uint32, end_stream: boolean, data: [byte], pad: [byte]) {
    self_recv.test_conn_framer.write_data_padded(stream_id, end_stream, data, pad)
}

function (self_recv: &TestClientConn).write_go_away(max_stream_id: uint32, code: http2::ErrCode, debug_data: [byte]) {
    self_recv.test_conn_framer.write_go_away(max_stream_id, code, debug_data)
}

function (self_recv: &TestClientConn).write_headers(p: http2::HeadersFrameParam) {
    self_recv.test_conn_framer.write_headers(p)
}

function (self_recv: &TestClientConn).write_headers_mode(mode: HeaderType, p: http2::HeadersFrameParam) {
    self_recv.test_conn_framer.write_headers_mode(mode, p)
}

function (self_recv: &TestClientConn).write_ping(ack: boolean, data: [byte; 8]) {
    self_recv.test_conn_framer.write_ping(ack, data)
}

function (self_recv: &TestClientConn).write_priority(id: uint32, p: http2::PriorityParam) {
    self_recv.test_conn_framer.write_priority(id, p)
}

function (self_recv: &TestClientConn).write_priority_update(id: uint32, p: string) {
    self_recv.test_conn_framer.write_priority_update(id, p)
}

function (self_recv: &TestClientConn).write_rst_stream(stream_id: uint32, code: http2::ErrCode) {
    self_recv.test_conn_framer.write_rst_stream(stream_id, code)
}

function (self_recv: &TestClientConn).write_settings(settings: http2::Setting...) {
    self_recv.test_conn_framer.write_settings(settings...)
}

function (self_recv: &TestClientConn).write_settings_ack() {
    self_recv.test_conn_framer.write_settings_ack()
}

function (self_recv: &TestClientConn).write_window_update(stream_id: uint32, incr: uint32) {
    self_recv.test_conn_framer.write_window_update(stream_id, incr)
}

function new_test_client_conn_from_client_conn(mutable t: &testing::T, tr: &Transport, cc: &ClientConn) -> &TestClientConn {
    let mutable tc = &TestClientConn { t: t, tr: tr, cc: cc }
    let (cli, mutable srv) = synctest_net_pipe()
    cc.test_set_net_conn(cli)
    srv.set_read_deadline(time::now())
    tc.netconn = srv
    tc.enc = hpack::new_encoder(&tc.encbuf)
    tc.fr = new_framer(srv, srv)
    tc.test_conn_framer = TestConnFramer { t: t, fr: tc.fr, dec: hpack::new_decoder(initial_header_table_size, nil) }
    tc.fr.set_max_read_frame_size(10 << 20)
    t.common.cleanup(function() {
        tc.close_write()
    })
    return tc
}

function (mutable tc: &TestClientConn).read_client_preface() {
    tc.t.common.helper()
    let buf = ([byte])::with_length(CLIENT_PREFACE.length())
    {
        let (_, err) = io::read_full(tc.netconn, buf)
        if err != nil {
            tc.t.common.fatalf("reading preface: %v", err)
        }
    }
    if not bytes::equal(buf, CLIENT_PREFACE as [byte]) {
        tc.t.common.fatalf("client preface: %q, want %q", buf, CLIENT_PREFACE)
    }
}

function new_test_client_conn(mutable t: &testing::T, opts: [any]...) -> &TestClientConn {
    t.common.helper()
    let mutable tt = new_test_transport(t, opts...)
    const SINGLE_USE = false
    let tr = assert_as<&Transport>(transport_from_h1_transport(tt.tr1))
    let (_, err) = tr.test_new_client_conn(nil, SINGLE_USE, nil)
    if err != nil {
        t.common.fatalf("newClientConn: %v", err)
    }
    return tt.get_conn()
}

// TestClientConn.has_frame reports whether a frame is available to be read.
function (mutable tc: &TestClientConn).has_frame() -> boolean {
    synctest::wait()
    return tc.netconn.peek().length() > 0
}

// TestClientConn.is_closed reports whether the peer has closed the connection.
function (mutable tc: &TestClientConn).is_closed() -> boolean {
    synctest::wait()
    return tc.netconn.is_closed_by_peer()
}

// TestClientConn.close_write causes the net.Conn used by the ClientConn to return a error
// from Read calls.
function (mutable tc: &TestClientConn).close_write() {
    tc.netconn.close()
}

// closeWrite causes the net.Conn used by the ClientConn to return a error
// from Write calls.
function (mutable tc: &TestClientConn).close_write_with_error(err: Error) {
    tc.netconn.loc.set_read_error(io::eof)
    tc.netconn.loc.set_write_error(err)
}

// TestRequestBody is a Request.Body for use in tests.
struct TestRequestBody {
    tc: &TestClientConn,
    gate: gate::Gate,
    buf: bytes::Buffer,
    bytes: integer,
    err: Error,
}

function (tc: &TestClientConn).new_request_body() -> &TestRequestBody {
    let b = &TestRequestBody { tc: tc, gate: gate::new(false) }
    return b
}

function (mutable b: &TestRequestBody).unlock() {
    b.gate.unlock(b.buf.len() > 0 or b.bytes > 0 or b.err != nil)
}

// TestRequestBody.read is called by the ClientConn to read from a request body.
export function (mutable b: &TestRequestBody).read(mutable p: [byte]) -> (integer, Error) {
    {
        let err = b.gate.wait_and_lock(context::background())
        if err != nil {
            return (0, err)
        }
    }
    defer b.unlock()
    when {
        b.buf.len() > 0 => {
            return b.buf.read(p)
        }
        b.bytes > 0 => {
            if p.length() > b.bytes {
                p = p[..<b.bytes]
            }
            b.bytes -= p.length()
            for i in 0..<p.length() {
                p[i] = 'A'
            }
            return (p.length(), nil)
        }
        _ => {
            return (0, b.err)
        }
    }
}

// TestRequestBody.close is called by the ClientConn when it is done reading from a request body.
export function (b: &TestRequestBody).close() -> Error {
    return nil
}

// TestRequestBody.write_bytes adds n arbitrary bytes to the body.
function (mutable b: &TestRequestBody).write_bytes(n: integer) {
    defer synctest::wait()
    b.gate.lock()
    defer b.unlock()
    b.bytes += n
    b.check_write()
    synctest::wait()
}

// TestRequestBody.write adds bytes to the body.
export function (mutable b: &TestRequestBody).write(p: [byte]) -> (integer, Error) {
    defer synctest::wait()
    b.gate.lock()
    defer b.unlock()
    let (n, err) = b.buf.write(p)
    b.check_write()
    return (n, err)
}

function (mutable b: &TestRequestBody).check_write() {
    if b.bytes > 0 and b.buf.len() > 0 {
        b.tc.t.common.fatalf("can't interleave Write and writeBytes on request body")
    }
    if b.err != nil {
        b.tc.t.common.fatalf("can't write to request body after closeWithError")
    }
}

// TestRequestBody.close_with_error sets an error which will be returned by Read.
function (mutable b: &TestRequestBody).close_with_error(err: Error) {
    defer synctest::wait()
    b.gate.lock()
    defer b.unlock()
    b.err = err
}

// TestClientConn.round_trip starts a RoundTrip call.
// (Note that the RoundTrip won't complete until response headers are received,
// the request times out, or some other terminal condition is reached.)
function (mutable tc: &TestClientConn).round_trip(mutable req: &http::Request) -> &TestRoundTrip {
    let (ctx, cancel) = context::with_cancel(req.context())
    req = req.with_context(ctx)
    let mutable rt = &TestRoundTrip { t: tc.t, donec: Channel<struct {}>::new(), cancel: cancel }
    tc.roundtrips = tc.roundtrips.appending(rt)
    concurrently { function() {
        defer rt.donec.close()
        let mutable cresp = &http::Response {}
        let creq = &ClientRequest {
            context: req.context(),
            method: req.method,
            url: req.url,
            header: req.header as Header,
            trailer: req.trailer as Header,
            body: req.body,
            host: req.host,
            get_body: req.get_body,
            content_length: req.content_length,
            cancel: req.cancel,
            close: req.close,
            res_trailer: (&cresp.trailer) as &Header,
        }
        let (resp, err) = tc.cc.test_round_trip(creq, function(id: uint32) {
            rt.id.store(id)
        })
        rt.resp_err = err
        if resp != nil {
            cresp.status = resp.status + " " + http::status_text(resp.status_code)
            cresp.status_code = resp.status_code
            cresp.proto = "HTTP/2.0"
            cresp.proto_major = 2
            cresp.proto_minor = 0
            cresp.content_length = resp.content_length
            cresp.uncompressed = resp.uncompressed
            cresp.header = resp.header as http::Header
            cresp.trailer = resp.trailer as http::Header
            cresp.body = resp.body
            cresp.tls = resp.tls
            cresp.request = req
            rt.resp = cresp
        }
    }() }
    synctest::wait()
    tc.t.common.cleanup(function() {
        if not rt.done() {
            return
        }
        let (res, _) = rt.result()
        if res != nil {
            res.body.close()
        }
    })
    return rt
}

function (mutable tc: &TestClientConn).greet(settings: [Setting]...) {
    tc.test_conn_framer.want_frame_type(FRAME_SETTINGS)
    tc.test_conn_framer.want_frame_type(FRAME_WINDOW_UPDATE)
    tc.test_conn_framer.write_settings(settings...)
    tc.test_conn_framer.write_settings_ack()
    tc.test_conn_framer.want_frame_type(FRAME_SETTINGS)
}

// TestClientConn.make_header_block_fragment encodes headers in a form suitable for inclusion
// in a HEADERS or CONTINUATION frame.
// It takes a list of alternating names and values.
function (mutable tc: &TestClientConn).make_header_block_fragment(s: [string]...) -> [byte] {
    if s.length() % 2 != 0 {
        tc.t.common.fatalf("uneven list of header name/value pairs")
    }
    tc.encbuf.reset()
    {
        let mutable i = 0
        while i < s.length() {
            tc.enc.write_field(hpack::HeaderField { name: s[i], value: s[i + 1] })
            i += 2
        }
    }
    return tc.encbuf.bytes()
}

// TestClientConn.inflow_window returns the amount of inbound flow control available for a stream,
// or for the connection if streamID is 0.
function (mutable tc: &TestClientConn).inflow_window(stream_id: uint32) -> int32 {
    let (w, err) = tc.cc.test_inflow_window(stream_id)
    if err != nil {
        tc.t.common.error(err)
    }
    return w
}

// TestRoundTrip manages a RoundTrip in progress.
struct TestRoundTrip {
    t: &testing::T,
    resp: &http::Response,
    resp_err: Error,
    donec: Channel<struct {}>,
    id: atomic::Uint32,
    cancel: context::CancelFunc,
}

// TestRoundTrip.stream_id returns the HTTP/2 stream ID of the request.
function (mutable rt: &TestRoundTrip).stream_id() -> uint32 {
    let id = rt.id.load()
    if id == 0 {
        panic("stream ID unknown")
    }
    return id
}

// TestRoundTrip.done reports whether RoundTrip has returned.
function (rt: &TestRoundTrip).done() -> boolean {
    synctest::wait()
    wait race {
        rt.donec.receive() => {
            return true
        }
        _ => {
            return false
        }
    }
}

// TestRoundTrip.result returns the result of the RoundTrip.
function (rt: &TestRoundTrip).result() -> (&http::Response, Error) {
    let mutable t = rt.t
    t.common.helper()
    synctest::wait()
    wait race {
        rt.donec.receive() => {
        }
        _ => {
            t.common.fatalf("RoundTrip is not done; want it to be")
        }
    }
    return (rt.resp, rt.resp_err)
}

// TestRoundTrip.response returns the response of a successful RoundTrip.
// If the RoundTrip unexpectedly failed, it calls t.Fatal.
function (mutable rt: &TestRoundTrip).response() -> &http::Response {
    let mutable t = rt.t
    t.common.helper()
    let (resp, err) = rt.result()
    if err != nil {
        t.common.fatalf("RoundTrip returned unexpected error: %v", rt.resp_err)
    }
    if resp == nil {
        t.common.fatalf("RoundTrip returned nil *Response and nil error")
    }
    return resp
}

// TestRoundTrip.err returns the (possibly nil) error result of RoundTrip.
function (mutable rt: &TestRoundTrip).err() -> Error {
    let mutable t = rt.t
    t.common.helper()
    let (_, err) = rt.result()
    return err
}

// TestRoundTrip.want_status indicates the expected response StatusCode.
function (mutable rt: &TestRoundTrip).want_status(want: integer) {
    let mutable t = rt.t
    t.common.helper()
    {
        let got = rt.response().status_code
        if got != want {
            t.common.fatalf("got response status %v, want %v", got, want)
        }
    }
}

// TestRoundTrip.read_body reads the contents of the response body.
function (mutable rt: &TestRoundTrip).read_body() -> ([byte], Error) {
    let mutable t = rt.t
    t.common.helper()
    return io::read_all(rt.response().body)
}

// TestRoundTrip.want_body indicates the expected response body.
// (Note that this consumes the body.)
function (mutable rt: &TestRoundTrip).want_body(want: [byte]) {
    let mutable t = rt.t
    t.common.helper()
    let (got, err) = rt.read_body()
    if err != nil {
        t.common.fatalf("unexpected error reading response body: %v", err)
    }
    if not bytes::equal(got, want) {
        t.common.fatalf("unexpected response body:\ngot:  %q\nwant: %q", got, want)
    }
}

// TestRoundTrip.want_headers indicates the expected response headers.
function (mutable rt: &TestRoundTrip).want_headers(want: http::Header) {
    let mutable t = rt.t
    t.common.helper()
    let res = rt.response()
    {
        let diff = diff_headers(res.header, want)
        if diff != "" {
            t.common.fatalf("unexpected response headers:\n%v", diff)
        }
    }
}

// TestRoundTrip.want_trailers indicates the expected response trailers.
function (mutable rt: &TestRoundTrip).want_trailers(want: http::Header) {
    let mutable t = rt.t
    t.common.helper()
    let res = rt.response()
    {
        let diff = diff_headers(res.trailer, want)
        if diff != "" {
            t.common.fatalf("unexpected response trailers:\n%v", diff)
        }
    }
}

function diff_headers(got: http::Header, want: http::Header) -> string {
    if got.length() == 0 and want.length() == 0 {
        return ""
    }
    if reflect::deep_equal(got, want) {
        return ""
    }
    return fmt::sprintf("got:  %v\nwant: %v", got, want)
}

// A testTransport allows testing Transport.RoundTrip against fake servers.
// Tests that aren't specifically exercising RoundTrip's retry loop or connection pooling
// should use testClientConn instead.
struct TestTransport {
    t: &testing::T,
    tr1: &http::Transport,
    ccs: [&TestClientConn],
}

function new_test_transport(mutable t: &testing::T, opts: [any]...) -> &TestTransport {
    t.common.helper()
    let mutable tt = &TestTransport { t: t }
    let mutable tr1 = &http::Transport { dial_context: function(ctx: context::Context, network: string, address: string) -> (net::Conn, Error) {
        let (cli, srv) = synctest_net_pipe()
        concurrently { function() {
            let mutable tls_srv = tls::server(srv, test_server_tls_config)
            {
                let err = tls_srv.handshake()
                if err != nil {
                    t.common.errorf("unexpected TLS server handshake error: %v", err)
                }
            }
        }() }
        return (cli, nil)
    }, protocols: protocols("h2"), tls_client_config: test_client_tls_config }
    for o in opts {
        when o is {
            nil => {
            }
            (&http::Transport) -> unit as o => {
                o(tr1)
            }
            (&http::HTTP2Config) -> unit as o => {
                if tr1.http2 == nil {
                    tr1.http2 = &http::HTTP2Config {}
                }
                o(tr1.http2)
            }
            _ => {
                t.common.fatalf("unknown newTestTransport option type %T", o)
            }
        }
    }
    tt.tr1 = tr1
    let tr2 = assert_as<&Transport>(transport_from_h1_transport(tr1))
    tr2.test_set_new_client_conn_hook(function(cc: &ClientConn) {
        let tc = new_test_client_conn_from_client_conn(t, tr2, cc)
        tt.ccs = tt.ccs.appending(tc)
    })
    t.common.cleanup(function() {
        synctest::wait()
        if tt.ccs.length() > 0 {
            t.common.fatalf("%v test ClientConns created, but not examined by test", tt.ccs.length())
        }
    })
    return tt
}

function (tt: &TestTransport).has_conn() -> boolean {
    return tt.ccs.length() > 0
}

function (mutable tt: &TestTransport).get_conn() -> &TestClientConn {
    tt.t.common.helper()
    synctest::wait()
    if tt.ccs.length() == 0 {
        tt.t.common.fatalf("no new ClientConns created; wanted one")
    }
    let mutable tc = tt.ccs[0]
    tt.ccs = tt.ccs[1..]
    tc.read_client_preface()
    synctest::wait()
    return tc
}

function (mutable tt: &TestTransport).round_trip(mutable req: &http::Request) -> &TestRoundTrip {
    let (ctx, cancel) = context::with_cancel(req.context())
    req = req.with_context(ctx)
    let mutable rt = &TestRoundTrip { t: tt.t, donec: Channel<struct {}>::new(), cancel: cancel }
    concurrently { function() {
        defer rt.donec.close()
        (rt.resp, rt.resp_err) = tt.tr1.round_trip(req)
    }() }
    synctest::wait()
    tt.t.common.cleanup(function() {
        if not rt.done() {
            return
        }
        let (res, _) = rt.result()
        if res != nil {
            res.body.close()
        }
    })
    return rt
}
