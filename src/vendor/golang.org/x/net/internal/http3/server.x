// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/internal/http3/server.go
module http3

import context
import crypto.tls
import fmt
import io
import maps
import net.http
import slices
import strconv
import strings
import sync
import time
import "golang.org/x/net/http/httpguts"
import "golang.org/x/net/internal/httpcommon"
import "golang.org/x/net/quic"

// A server is an HTTP/3 server.
// The zero value for server is a valid server.
struct Server {
    handler: http::Handler,
    config: &quic::Config,
    listen_quic: (string, &quic::Config) -> (&quic::Endpoint, Error),
    init_once: sync::Once,
    serve_ctx: context::Context,
    serve_ctx_cancel: context::CancelFunc,
    conn_closed: Channel<any>,
    mu: sync::Mutex,
    active_conns: {&ServerConn: struct {}},
}

// NetHTTPHandler is an interface that is implemented by
// net/http.http3ServerHandler in std.
// It provides a way for information to be passed between x/net and net/http
// that would otherwise be inaccessible, such as the TLS configs that users
// have supplied to net/http servers.
// This allows us to integrate our HTTP/3 server implementation with the
// net/http server when RegisterServer is called.
interface NetHTTPHandler extends http::Handler {
    function tls_config() -> &tls::Config
    function base_context() -> context::Context
    function addr() -> string
    function listen_err_hook(err: Error)
    function shutdown_context() -> context::Context
}

export struct ServerOpts {
    export listen_quic: (string, &quic::Config) -> (&quic::Endpoint, Error),
    export quic_config: &quic::Config,
}

// register_server adds HTTP/3 support to a net/http Server.
// RegisterServer must be called before s begins serving, and only affects
// s.ListenAndServeTLS.
export function register_server(mutable s: &http::Server, mutable opts: ServerOpts) {
    if s.tls_next_proto == nil {
        s.tls_next_proto = ({string: (&http::Server, &tls::Conn, http::Handler) -> unit})::new()
    }
    s.tls_next_proto["http/3"] = function(mutable s: &http::Server, c: &tls::Conn, h: http::Handler) {
        let (std_handler, ok) = try_as<NetHTTPHandler>(h)
        if not ok {
            panic("RegisterServer was given a server that does not implement netHTTPHandler")
        }
        if opts.quic_config == nil {
            opts.quic_config = &quic::Config {}
        }
        if opts.quic_config.tls_config == nil {
            opts.quic_config.tls_config = std_handler.tls_config()
        }
        let mutable s3 = &Server {
            config: opts.quic_config,
            listen_quic: opts.listen_quic,
            handler: std_handler,
            serve_ctx: std_handler.base_context(),
        }
        s3.init()
        s.register_on_shutdown(function() {
            s3.shutdown(std_handler.shutdown_context())
        })
        std_handler.listen_err_hook(s3.listen_and_serve(std_handler.addr()))
    }
}

function (mutable s: &Server).init() {
    s.init_once.do(function() {
        s.config = init_config(s.config)
        if s.handler == nil {
            s.handler = http::default_serve_mux
        }
        if s.serve_ctx == nil {
            s.serve_ctx = context::background()
        }
        if s.listen_quic == nil {
            s.listen_quic = function(addr: string, config: &quic::Config) -> (&quic::Endpoint, Error) {
                return quic::listen("udp", addr, config)
            }
        }
        (s.serve_ctx, s.serve_ctx_cancel) = context::with_cancel(s.serve_ctx)
        s.active_conns = ({&ServerConn: struct {}})::new()
        s.conn_closed = Channel<any>::new(1)
    })
}

// Server.listen_and_serve listens on the UDP network address addr
// and then calls Serve to handle requests on incoming connections.
function (mutable s: &Server).listen_and_serve(addr: string) -> Error {
    s.init()
    let (e, err) = s.listen_quic(addr, s.config)
    if err != nil {
        return err
    }
    concurrently { s.serve(e) }
    return nil
}

// Server.serve accepts incoming connections on the QUIC endpoint e,
// and handles requests from those connections.
function (mutable s: &Server).serve(mutable e: &quic::Endpoint) -> Error {
    s.init()
    defer e.close(canceled_ctx)
    loop {
        let (qconn, err) = e.accept(s.serve_ctx)
        if err != nil {
            return err
        }
        concurrently { s.new_server_conn(qconn, s.handler) }
    }
}

// Server.shutdown attempts a graceful shutdown for the server.
function (mutable s: &Server).shutdown(mutable ctx: context::Context) {
    if ctx == nil {
        let mutable cancel: context::CancelFunc = nil
        (ctx, cancel) = context::with_timeout(context::background(), time::SECOND)
        defer cancel()
    }
    s.mu.lock()
    for sc in s.active_conns.keys() {
        concurrently { sc.send_goaway() }
    }
    s.mu.unlock()
    defer function() {
        s.mu.lock()
        defer s.mu.unlock()
        s.serve_ctx_cancel()
        for sc in s.active_conns.keys() {
            sc.abort(&ConnectionError { code: ERR_H3_NO_ERROR, message: "server is shutting down" })
        }
    }()
    let no_more_conns = function() -> boolean {
        s.mu.lock()
        defer s.mu.unlock()
        return s.active_conns.length() == 0
    }
    loop {
        if no_more_conns() {
            return
        }
        wait race {
            ctx.done().receive() => {
                return
            }
            s.conn_closed.receive() => {
            }
        }
    }
}

function (mutable s: &Server).register_conn(sc: &ServerConn) {
    s.mu.lock()
    defer s.mu.unlock()
    s.active_conns[sc] = struct {}
}

function (mutable s: &Server).unregister_conn(sc: &ServerConn) {
    s.mu.lock()
    s.active_conns.remove(sc)
    s.mu.unlock()
    wait race {
        s.conn_closed.send(struct {}) => {
        }
        _ => {
        }
    }
}

struct ServerConn {
    qconn: &quic::Conn,
    generic_conn: GenericConn,
    enc: QpackEncoder,
    dec: QpackDecoder,
    handler: http::Handler,
    control_stream: &Stream,
    mu: sync::Mutex,
    max_request_stream_id: int64,
    goaway_sent: boolean,
}

function (self_recv: &ServerConn).accept_streams(qconn: &quic::Conn, h: StreamHandler) {
    self_recv.generic_conn.accept_streams(qconn, h)
}

function (self_recv: &ServerConn).check_stream_creation(stype: StreamType) -> Error {
    return self_recv.generic_conn.check_stream_creation(stype)
}

function (self_recv: &ServerConn).handle_stream_error(st: &Stream, h: StreamHandler, err: Error) {
    self_recv.generic_conn.handle_stream_error(st, h, err)
}

function (self_recv: &ServerConn).handle_unidirectional_stream(st: &Stream, h: StreamHandler) {
    self_recv.generic_conn.handle_unidirectional_stream(st, h)
}

function (mutable s: &Server).new_server_conn(qconn: &quic::Conn, handler: http::Handler) {
    let mutable sc = &ServerConn { qconn: qconn, handler: handler }
    s.register_conn(sc)
    defer s.unregister_conn(sc)
    sc.enc.init()
    let mutable err: Error = nil
    (sc.control_stream, err) = new_conn_stream(context::background(), sc.qconn, STREAM_TYPE_CONTROL)
    if err != nil {
        return
    }
    sc.control_stream.write_settings()
    sc.control_stream.flush()
    sc.generic_conn.accept_streams(sc.qconn, sc)
}

function (sc: &ServerConn).handle_control_stream(mutable st: &Stream) -> Error {
    {
        let err = st.read_settings(function(settings_type: int64, settings_value: int64) -> Error {
            when settings_type is {
                SETTINGS_MAX_FIELD_SECTION_SIZE => {
                    _ = settings_value
                }
                SETTINGS_QPACK_MAX_TABLE_CAPACITY => {
                    _ = settings_value
                }
                SETTINGS_QPACK_BLOCKED_STREAMS => {
                    _ = settings_value
                }
                _ => {
                }
            }
            return nil
        })
        if err != nil {
            return err
        }
    }
    loop {
        let (ftype, err) = st.read_frame_header()
        if err != nil {
            return err
        }
        when ftype is {
            FRAME_TYPE_CANCEL_PUSH => {
                return &ConnectionError { code: ERR_H3_ID_ERROR, message: "CANCEL_PUSH for unsent push ID" }
            }
            FRAME_TYPE_GOAWAY => {
                return ERR_H3_NO_ERROR
            }
            _ => {
                {
                    let err = st.discard_unknown_frame(ftype)
                    if err != nil {
                        return err
                    }
                }
            }
        }
    }
}

function (sc: &ServerConn).handle_encoder_stream(_: &Stream) -> Error {
    return nil
}

function (sc: &ServerConn).handle_decoder_stream(_: &Stream) -> Error {
    return nil
}

function (sc: &ServerConn).handle_push_stream(_: &Stream) -> Error {
    return &ConnectionError { code: ERR_H3_STREAM_CREATION_ERROR, message: "client created push stream" }
}

// has_disallowed_connection_header reports whether h contains connnection headers
// that are not allowed in HTTP/3:
// "An endpoint MUST NOT generate an HTTP/3 field section containing
// connection-specific fields; any message containing connection-specific
// fields MUST be treated as malformed."
// "The only exception to this is the TE header field, which MAY be present in
// an HTTP/3 request header; when it is, it MUST NOT contain any value other
// than "trailers"."
function has_disallowed_connection_header(h: http::Header) -> boolean {
    let never_allowed = ["Connection", "Keep-Alive", "Proxy-Connection", "Transfer-Encoding", "Upgrade"]
    for k in never_allowed {
        {
            let (_, ok) = h[k]
            if ok {
                return true
            }
        }
    }
    {
        let (te, ok) = h["Te"]
        if ok and (te.length() != 1 or te[0] != "trailers") {
            return true
        }
    }
    return false
}

struct PseudoHeader {
    method: string,
    scheme: string,
    path: string,
    authority: string,
}

function (sc: &ServerConn).parse_header(mutable st: &Stream) -> (http::Header, PseudoHeader, Error) {
    let (ftype, err) = st.read_frame_header()
    if err != nil {
        return (nil, PseudoHeader {}, err)
    }
    if ftype != FRAME_TYPE_HEADERS {
        return (nil, PseudoHeader {}, &StreamError { code: ERR_H3_MESSAGE_ERROR, message: "received other frames when expecting HEADERS" })
    }
    let header = http::Header::new()
    let mutable p_header = PseudoHeader {}
    let mutable dec = QpackDecoder {}
    let mutable has_method: boolean = false
    let mutable has_scheme: boolean = false
    let mutable has_path: boolean = false
    let mutable has_authority: boolean = false
    {
        let err = dec.decode(st, function(_: IndexType, name: string, value: string) -> Error {
            if not httpguts::valid_header_field_value(value) {
                return &StreamError { code: ERR_H3_MESSAGE_ERROR, message: "invalid field value" }
            }
            when name is {
                ":method" => {
                    if has_method {
                        return &StreamError { code: ERR_H3_MESSAGE_ERROR, message: "duplicate :method" }
                    }
                    has_method = true
                    p_header.method = value
                }
                ":scheme" => {
                    if has_scheme {
                        return &StreamError { code: ERR_H3_MESSAGE_ERROR, message: "duplicate :scheme" }
                    }
                    has_scheme = true
                    p_header.scheme = value
                }
                ":path" => {
                    if has_path {
                        return &StreamError { code: ERR_H3_MESSAGE_ERROR, message: "duplicate :path" }
                    }
                    has_path = true
                    p_header.path = value
                }
                ":authority" => {
                    if has_authority {
                        return &StreamError { code: ERR_H3_MESSAGE_ERROR, message: "duplicate :authority" }
                    }
                    has_authority = true
                    p_header.authority = value
                }
                _ => {
                    if not valid_wire_header_field_name(name) {
                        return &StreamError { code: ERR_H3_MESSAGE_ERROR, message: "invalid field name" }
                    }
                    header.add(name, value)
                }
            }
            return nil
        })
        if err != nil {
            return (nil, PseudoHeader {}, err)
        }
    }
    {
        let err = st.end_frame()
        if err != nil {
            return (nil, PseudoHeader {}, err)
        }
    }
    if has_disallowed_connection_header(header) {
        return (nil, PseudoHeader {}, &StreamError { code: ERR_H3_MESSAGE_ERROR, message: "invalid connection-related header" })
    }
    if not has_method {
        return (nil, PseudoHeader {}, &StreamError { code: ERR_H3_MESSAGE_ERROR, message: "missing :method" })
    }
    if p_header.method != "CONNECT" and (not has_scheme or not has_path) {
        return (nil, PseudoHeader {}, &StreamError { code: ERR_H3_MESSAGE_ERROR, message: "missing :scheme or :path for non-CONNECT requests" })
    }
    if p_header.method == "CONNECT" and (has_scheme or has_path or not has_authority) {
        return (nil, PseudoHeader {}, &StreamError { code: ERR_H3_MESSAGE_ERROR, message: "CONNECT request must only have :method and :authority pseudo-headers" })
    }
    return (header, p_header, nil)
}

function (mutable sc: &ServerConn).send_goaway() {
    sc.mu.lock()
    if sc.goaway_sent or sc.control_stream == nil {
        sc.mu.unlock()
        return
    }
    sc.goaway_sent = true
    sc.mu.unlock()
    sc.control_stream.write_varint(FRAME_TYPE_GOAWAY as int64)
    sc.control_stream.write_varint(size_varint(sc.max_request_stream_id as uint64) as int64)
    sc.control_stream.write_varint(sc.max_request_stream_id)
    sc.control_stream.flush()
}

// requestShouldGoAway returns true if st has a stream ID that is equal or
// greater than the ID we have sent in a GOAWAY frame, if any.
function (mutable sc: &ServerConn).request_should_goaway(mutable st: &Stream) -> boolean {
    sc.mu.lock()
    defer sc.mu.unlock()
    if sc.goaway_sent {
        return st.stream.id() >= sc.max_request_stream_id
    } else {
        sc.max_request_stream_id = max(sc.max_request_stream_id, st.stream.id())
        return false
    }
}

function (mutable sc: &ServerConn).handle_request_stream(st: &Stream) -> Error {
    if sc.request_should_goaway(st) {
        return &StreamError { code: ERR_H3_REQUEST_REJECTED, message: "GOAWAY request with equal or lower ID than the stream has been sent" }
    }
    let (header, p_header, err) = sc.parse_header(st)
    if err != nil {
        return err
    }
    let req_info = httpcommon::new_server_request(httpcommon::ServerRequestParam {
        method: p_header.method,
        scheme: p_header.scheme,
        authority: p_header.authority,
        path: p_header.path,
        header: header,
    })
    if req_info.invalid_reason != "" {
        return &StreamError { code: ERR_H3_MESSAGE_ERROR, message: req_info.invalid_reason }
    }
    let mutable body: io::ReadCloser = nil
    let mutable content_length = (-1) as int64
    {
        let (n, err) = strconv::atoi(header.get("Content-Length"))
        if err == nil {
            content_length = n as int64
        }
    }
    if content_length != 0 or req_info.trailer.length() != 0 {
        body = &BodyReader { st: st, remain: content_length, trailer: req_info.trailer }
    } else {
        body = http::no_body
    }
    let req = &http::Request {
        proto: "HTTP/3.0",
        method: p_header.method,
        host: p_header.authority,
        url: req_info.url,
        request_uri: req_info.request_uri,
        trailer: req_info.trailer,
        proto_major: 3,
        remote_addr: sc.qconn.remote_addr().string(),
        body: body,
        header: header,
        content_length: content_length,
    }
    defer req.body.close()
    let mutable rw = &ResponseWriter {
        st: st,
        headers: http::Header::new(),
        trailer: http::Header::new(),
        bb: BodyBuffer::with_capacity(DEFAULT_BODY_BUFFER_CAP),
        cannot_have_body: req.method == "HEAD",
        bw: &BodyWriter { st: st, remain: -1, flush: false, name: "response", enc: &sc.enc },
    }
    defer rw.close()
    if req_info.needs_continue {
        (assert_as<&BodyReader>(req.body)).send100_continue = function() {
            rw.write_header(100)
        }
    }
    sc.handler.serve_http(rw, req)
    return nil
}

// ServerConn.abort closes the connection with an error.
function (mutable sc: &ServerConn).abort(err: Error) {
    {
        let (e, ok) = try_as<&ConnectionError>(err)
        if ok {
            sc.qconn.abort(&quic::ApplicationError { code: e.code as uint64, reason: e.message })
        } else {
            sc.qconn.abort(err)
        }
    }
}

// response_can_have_body reports whether a given response status code permits a
// body. See RFC 7230, section 3.3.
function response_can_have_body(status: integer) -> boolean {
    when {
        status >= 100 and status <= 199 => {
            return false
        }
        status == 204 => {
            return false
        }
        status == 304 => {
            return false
        }
    }
    return true
}

struct ResponseWriter {
    st: &Stream,
    bw: &BodyWriter,
    mu: sync::Mutex,
    headers: http::Header,
    trailer: http::Header,
    bb: BodyBuffer,
    wrote_header: boolean,
    status_code: integer,
    status_code_set: boolean,
    cannot_have_body: boolean,
    body_len_left: integer,
}

export function (rw: &ResponseWriter).header() -> http::Header {
    return rw.headers
}

// ResponseWriter.prepare_trailer_for_write_locked populates any pre-declared trailer header with
// its value, and passes it to bodyWriter so it can be written after body EOF.
// Caller must hold rw.mu.
function (mutable rw: &ResponseWriter).prepare_trailer_for_write_locked() {
    for name in rw.trailer.keys() {
        {
            let (val, ok) = rw.headers[name]
            if ok {
                rw.trailer[name] = val
            } else {
                rw.trailer.remove(name)
            }
        }
    }
    if rw.trailer.length() > 0 {
        rw.bw.trailer = rw.trailer
    }
}

// ResponseWriter.write_header_locked_once writes the final response header. If rw.wroteHeader is
// true, calling this method is a no-op. Sending informational status headers
// should be done using writeInfoHeaderLocked, rather than this method.
// Caller must hold rw.mu.
function (mutable rw: &ResponseWriter).write_header_locked_once() {
    if rw.wrote_header {
        return
    }
    if not response_can_have_body(rw.status_code) {
        rw.cannot_have_body = true
    }
    {
        let (_, ok) = rw.headers["Trailer"]
        if ok {
            extract_trailer_from_header(rw.headers, rw.trailer)
            rw.headers.set("Trailer", strings::join(slices::sorted(maps::keys(rw.trailer)), ", "))
        }
    }
    rw.bb.infer_header(rw.headers, rw.status_code)
    let enc_headers = rw.bw.enc.encode(function(f: (IndexType, string, string) -> unit) {
        f(MAY_INDEX, ":status", strconv::itoa(rw.status_code))
        for (name, values) in rw.headers {
            if not httpguts::valid_header_field_name(name) {
                continue
            }
            for val in values {
                if not httpguts::valid_header_field_value(val) {
                    continue
                }
                f(MAY_INDEX, name, val)
            }
        }
    })
    rw.st.write_varint(FRAME_TYPE_HEADERS as int64)
    rw.st.write_varint(enc_headers.length() as int64)
    rw.st.write(enc_headers)
    rw.wrote_header = true
}

// ResponseWriter.write_header_locked writes informational status headers (i.e. status 1XX).
// If a non-informational status header has been written via
// writeHeaderLockedOnce, this method is a no-op.
// Caller must hold rw.mu.
function (mutable rw: &ResponseWriter).write_header_locked(status_code: integer) {
    if rw.wrote_header {
        return
    }
    let enc_headers = rw.bw.enc.encode(function(f: (IndexType, string, string) -> unit) {
        f(MAY_INDEX, ":status", strconv::itoa(status_code))
        for (name, values) in rw.headers {
            if name == "Content-Length" or name == "Transfer-Encoding" {
                continue
            }
            if not httpguts::valid_header_field_name(name) {
                continue
            }
            for val in values {
                if not httpguts::valid_header_field_value(val) {
                    continue
                }
                f(MAY_INDEX, name, val)
            }
        }
    })
    rw.st.write_varint(FRAME_TYPE_HEADERS as int64)
    rw.st.write_varint(enc_headers.length() as int64)
    rw.st.write(enc_headers)
}

function is_info_status(status: integer) -> boolean {
    return status >= 100 and status < 200
}

// check_write_header_code is a copy of net/http's checkWriteHeaderCode.
function check_write_header_code(code: integer) {
    if code < 100 or code > 999 {
        panic(fmt::sprintf("invalid WriteHeader code %v", code))
    }
}

export function (mutable rw: &ResponseWriter).write_header(status_code: integer) {
    rw.mu.lock()
    defer rw.mu.unlock()
    if rw.status_code_set {
        return
    }
    check_write_header_code(status_code)
    if is_info_status(status_code) {
        rw.write_header_locked(status_code)
        rw.st.flush()
        return
    }
    rw.status_code_set = true
    rw.status_code = status_code
    {
        let (n, err) = strconv::atoi(rw.header().get("Content-Length"))
        if err == nil {
            rw.body_len_left = n
        } else {
            rw.body_len_left = -1
        }
    }
}

// ResponseWriter.trim_write_locked trims a byte slice, b, such that the length of b will not
// exceed rw.bodyLenLeft. This method will update rw.bodyLenLeft when trimming
// b, and will also return whether b was trimmed or not.
// Caller must hold rw.mu.
function (mutable rw: &ResponseWriter).trim_write_locked(b: [byte]) -> ([byte], boolean) {
    if rw.body_len_left < 0 {
        return (b, false)
    }
    let n = min(b.length(), rw.body_len_left)
    rw.body_len_left -= n
    return (b[..<n], n != b.length())
}

export function (mutable rw: &ResponseWriter).write(mutable b: [byte]) -> (integer, Error) {
    let mutable err: Error = nil
    _ = err
    rw.write_header(http::STATUS_OK)
    rw.mu.lock()
    defer rw.mu.unlock()
    if rw.status_code == http::STATUS_NOT_MODIFIED {
        return (0, http::err_body_not_allowed)
    }
    let mutable trimmed: boolean = false
    (b, trimmed) = rw.trim_write_locked(b)
    if trimmed {
        defer function() {
            err = http::err_content_length
        }()
    }
    let initial_b_len = b.length()
    let initial_buf_len = rw.bb.length()
    if not rw.wrote_header or b.length() <= rw.bb.capacity() - rw.bb.length() {
        b = rw.bb.write(b)
        if b.length() == 0 {
            return (initial_b_len, nil)
        }
    }
    rw.write_header_locked_once()
    if rw.cannot_have_body {
        return (initial_b_len, nil)
    }
    {
        let (n, err) = rw.bw.write_inner(rw.bb, b)
        if err != nil {
            return (max(0, n - initial_buf_len), err)
        }
    }
    rw.bb.discard()
    return (initial_b_len, nil)
}

export function (mutable rw: &ResponseWriter).flush() {
    rw.write_header(http::STATUS_OK)
    rw.mu.lock()
    defer rw.mu.unlock()
    rw.write_header_locked_once()
    if not rw.cannot_have_body {
        rw.bw.write(rw.bb)
        rw.bb.discard()
    }
    rw.st.flush()
}

function (mutable rw: &ResponseWriter).close() -> Error {
    rw.flush()
    rw.mu.lock()
    defer rw.mu.unlock()
    rw.prepare_trailer_for_write_locked()
    {
        let err = rw.bw.close()
        if err != nil {
            return err
        }
    }
    return rw.st.stream.close()
}

// DEFAULT_BODY_BUFFER_CAP is the default number of bytes of body that we are
// willing to save in a buffer for the sake of inferring headers and coalescing
// small writes. 512 was chosen to be consistent with how much
// http.DetectContentType is willing to read.
const DEFAULT_BODY_BUFFER_CAP = 512

// BodyBuffer is a buffer used to store body content of a response.
type BodyBuffer = [byte]

// BodyBuffer.write writes b to the buffer. It returns a new slice of b, which contains
// any remaining data that could not be written to the buffer, if any.
function (mutable bb: &BodyBuffer).write(b: [byte]) -> [byte] {
    let n = min(b.length(), (*bb).capacity() - (*bb).length())
    *bb = (*bb).extend(b[..<n])
    return b[n..]
}

// BodyBuffer.discard resets the buffer so it can be used again.
function (mutable bb: &BodyBuffer).discard() {
    *bb = (*bb)[..<0]
}

// BodyBuffer.infer_header populates h with the header values that we can infer from our
// current buffer content, if not already explicitly set. This method should be
// called only once with as much body content as possible in the buffer, before
// a HEADERS frame is sent, and before discard has been called. Doing so
// properly is the responsibility of the caller.
function (bb: &BodyBuffer).infer_header(h: http::Header, status: integer) {
    {
        let (_, ok) = h["Date"]
        if not ok {
            h.set("Date", time::now().utc().format(http::TIME_FORMAT))
        }
    }
    let (_, has_ce) = h["Content-Encoding"]
    let (_, has_ct) = h["Content-Type"]
    if not has_ce and not has_ct and response_can_have_body(status) and (*bb).length() > 0 {
        h.set("Content-Type", http::detect_content_type(*bb))
    }
}
