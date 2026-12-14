// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !nethttpomithttp2

// Translated from go1.27.5 src/net/http/http2.go
module http

import context
import crypto.tls
import errors
import log
import net
import net.http.internal.http2
import time
import unsafe as _

function init() {
    http2::local_addr_context_key = local_addr_context_key
    http2::no_body = no_body
}

alias Http2Server = http2::Server

alias Http2Transport = http2::Transport

function (mutable s: &Server).configure_http2() {
    let mutable h2srv = &http2::Server {}
    if s.idle_timeout != 0 {
        s.h2_idle_timeout = s.idle_timeout
    } else {
        s.h2_idle_timeout = s.read_timeout
    }
    if s.tls_config == nil {
        s.tls_config = &tls::Config {}
    }
    s.next_proto_err = h2srv.configure(Http2ServerConfig { s: s }, s.tls_config)
    if s.next_proto_err != nil {
        return
    }
    s.register_on_shutdown(h2srv.graceful_shutdown)
    if s.tls_next_proto == nil {
        s.tls_next_proto = ({string: (&Server, &tls::Conn, Handler) -> unit})::new()
    }
    s.tls_next_proto["h2"] = function(hs: &Server, mutable c: &tls::Conn, h: Handler) {
        c.close()
    }
    s.h2 = h2srv
}

function (mutable s: &Server).set_http2_config(conf: Http2ExternalServerConfig) {
    if s.h2_config != nil {
        panic("http: HTTP/2 Server already registered")
    }
    s.h2_config = conf
    s.h2_config.serve_conn_func(s.serve_http2_conn)
    s.configure_http2()
}

function (mutable s: &Server).serve_http2_conn(ctx: context::Context, nc: net::Conn, h: Handler, saw_client_preface: boolean, upgrade_req: &Request, settings: [byte]) {
    s.setup_http2_serve_tls()
    let mutable server_upgrade_req: &http2::ServerRequest = nil
    if upgrade_req != nil {
        server_upgrade_req = http2_server_request_from_request(upgrade_req)
    }
    nc.set_read_deadline(time::Time {})
    nc.set_write_deadline(time::Time {})
    s.h2.serve_conn(nc, &http2::ServeConnOpts {
        context: ctx,
        handler: Http2Handler { h: h },
        base_config: Http2ServerConfig { s: s },
        saw_client_preface: saw_client_preface,
        upgrade_request: server_upgrade_req,
        settings: settings,
    })
}

//go:linkname http2_server_request_from_request net/http.http2ServerRequestFromRequest
function http2_server_request_from_request(mutable req: &Request) -> &http2::ServerRequest {
    return &http2::ServerRequest {
        context: req.context(),
        proto: req.proto,
        proto_major: req.proto_major,
        proto_minor: req.proto_minor,
        method: req.method,
        url: req.url,
        header: req.header as http2::Header,
        trailer: req.trailer as http2::Header,
        body: req.body,
        host: req.host,
        content_length: req.content_length,
        remote_addr: req.remote_addr,
        request_uri: req.request_uri,
        tls: req.tls,
        multipart_form: req.multipart_form,
    }
}

struct Http2Handler {
    h: Handler,
}

export function (h: Http2Handler).serve_http(w: &http2::ResponseWriter, req: &http2::ServerRequest) {
    h.h.serve_http(Http2ResponseWriter { response_writer: w }, &Request {
        ctx: req.context,
        proto: "HTTP/2.0",
        proto_major: 2,
        proto_minor: 0,
        method: req.method,
        url: req.url,
        header: req.header as Header,
        request_uri: req.request_uri,
        trailer: req.trailer as Header,
        body: req.body,
        host: req.host,
        content_length: req.content_length,
        remote_addr: req.remote_addr,
        tls: req.tls,
        multipart_form: req.multipart_form,
    })
}

struct Http2ResponseWriter {
    export response_writer: &http2::ResponseWriter,
}

export function (self_recv: Http2ResponseWriter).close_notify() -> Channel<boolean> {
    return self_recv.response_writer.close_notify()
}

export function (self_recv: Http2ResponseWriter).enable_full_duplex() -> Error {
    return self_recv.response_writer.enable_full_duplex()
}

export function (self_recv: Http2ResponseWriter).set_read_deadline(deadline: time::Time) -> Error {
    return self_recv.response_writer.set_read_deadline(deadline)
}

export function (self_recv: Http2ResponseWriter).set_write_deadline(deadline: time::Time) -> Error {
    return self_recv.response_writer.set_write_deadline(deadline)
}

export function (self_recv: Http2ResponseWriter).write(p: [byte]) -> (integer, Error) {
    return self_recv.response_writer.write(p)
}

export function (self_recv: Http2ResponseWriter).write_header(code: integer) {
    self_recv.response_writer.write_header(code)
}

export function (self_recv: Http2ResponseWriter).write_string(s: string) -> (integer, Error) {
    return self_recv.response_writer.write_string(s)
}

export function (mutable w: Http2ResponseWriter).flush() {
    w.response_writer.flush_error()
}

export function (mutable w: Http2ResponseWriter).flush_error() -> Error {
    return w.response_writer.flush_error()
}

export function (mutable w: Http2ResponseWriter).header() -> Header {
    return w.response_writer.header() as Header
}

export function (mutable w: Http2ResponseWriter).push(target: string, opts: &PushOptions) -> Error {
    let mutable method: string = ""
    let mutable header: http2::Header = nil
    if opts != nil {
        method = opts.method
        header = opts.header as http2::Header
    }
    let mutable err = w.response_writer.push(target, method, header)
    if err == http2::err_not_supported {
        err = err_not_supported
    }
    return err
}

struct Http2ServerConfig {
    s: &Server,
}

export function (s: Http2ServerConfig).max_header_bytes() -> integer {
    return s.s.max_header_bytes
}

export function (mutable s: Http2ServerConfig).max_header_value_count() -> integer {
    return s.s.max_header_value_count_inner()
}

export function (s: Http2ServerConfig).conn_state(c: net::Conn, st: http2::ConnState) {
    if s.s.conn_state != nil {
        s.s.conn_state(c, st as ConnState)
    }
}

export function (mutable s: Http2ServerConfig).do_keep_alives() -> boolean {
    return s.s.do_keep_alives()
}

export function (s: Http2ServerConfig).write_timeout() -> time::Duration {
    return s.s.write_timeout
}

export function (s: Http2ServerConfig).send_ping_timeout() -> time::Duration {
    return s.s.read_timeout
}

export function (s: Http2ServerConfig).error_log() -> &log::Logger {
    return s.s.error_log
}

export function (s: Http2ServerConfig).read_timeout() -> time::Duration {
    return s.s.read_timeout
}

export function (s: Http2ServerConfig).disable_client_priority() -> boolean {
    return s.s.disable_client_priority
}

export function (s: Http2ServerConfig).idle_timeout() -> time::Duration {
    if s.s.h2_config != nil {
        return s.s.h2_config.idle_timeout()
    }
    return s.s.h2_idle_timeout
}

export function (s: Http2ServerConfig).http2_config() -> http2::Config {
    return merge_http2_config(s.s.http2, s.s.h2_config)
}

// Http2ExternalServerConfig is an HTTP/2 configuration provided by x/net/http2.
// When a x/net/http2.Server wraps a net/http.Server, we need to support the user
// setting configuration settings on the x/net Server:
// s1 := &http.Server{}
// s2 := &http2.Server{}
// http2.ConfigureServer(s1, s2)
// // This setting needs to affect s1:
// s2.MaxReadFrameSize = 10000
// We handle this by having http2.ConfigureServer pass us an http2ExternalServerConfig
// (see http.Server.Serve) which we can use to query the current state of the http2.Server.
interface Http2ExternalServerConfig {
    function http2_config() -> HTTP2Config
    function idle_timeout() -> time::Duration
    function serve_conn_func(_: (context::Context, net::Conn, Handler, boolean, &Request, [byte]) -> unit)
}

// Http2ExternalTransportConfig is an HTTP/2 configuration provided by x/net/http2.
// When a x/net/http2.Transport wraps a net/http.Transport, we need to support the user
// setting configuration settings on the x/net Transport:
// tr1 := &http.Transport{}
// tr2 := http2.ConfigureTransports(t1)
// // This setting needs to affect tr1:
// tr2.MaxHeaderListSize = 10000
// We handle this by having http2.ConfigureTransports pass us an http2ExternalTransportConfig,
// which we can use to query the current state of the http2.Transport.
interface Http2ExternalTransportConfig {
    function http2_config() -> HTTP2Config
    function disable_compression() -> boolean
    function max_header_list_size() -> int64
    function idle_conn_timeout() -> time::Duration
    function conn_from_context(_: context::Context) -> net::Conn
    function dial_from_context(ctx: context::Context, network: string, addr: string) -> (net::Conn, Error)
    function external_round_trip() -> boolean
    function round_trip(_: &Request) -> (&Response, Error)
    function registered(_: &Transport)
}

function (mutable t: &Transport).configure_http2(protocols: Protocols) {
    if t.tls_client_config == nil {
        t.tls_client_config = &tls::Config {}
    }
    if t.http2 == nil {
        t.http2 = &HTTP2Config {}
    }
    let t2 = http2::new_transport(TransportConfig { t: t })
    t.h2_transport = t2
    t.register_protocol_inner("https", Http2RoundTripper { t: t2, map_cached_conn_err: true })
    if t.tls_next_proto == nil {
        t.tls_next_proto = ({string: (string, &tls::Conn) -> RoundTripper})::new()
    }
    t.tls_next_proto["h2"] = function(authority: string, c: &tls::Conn) -> RoundTripper {
        return Http2ErringRoundTripper { err: errors::new("unexpected use of stub RoundTripper") }
    }
    t.tls_client_config.next_protos = adjust_next_protos(t.tls_client_config.next_protos, protocols)
}

struct Http2ErringRoundTripper {
    err: Error,
}

export function (rt: Http2ErringRoundTripper).round_trip_err() -> Error {
    return rt.err
}

export function (rt: Http2ErringRoundTripper).round_trip(_: &Request) -> (&Response, Error) {
    return (nil, rt.err)
}

//go:linkname http2_round_trip net/http.http2RoundTrip
function http2_round_trip(mutable req: &Request, rt: (&http2::ClientRequest) -> (&http2::ClientResponse, Error)) -> (&Response, Error) {
    let mutable resp = &Response {}
    let (cresp, err) = rt(&http2::ClientRequest {
        context: req.context(),
        method: req.method,
        url: req.url,
        header: req.header as http2::Header,
        trailer: req.trailer as http2::Header,
        body: req.body,
        host: req.host,
        get_body: req.get_body,
        content_length: req.content_length,
        cancel: req.cancel,
        close: req.close,
        res_trailer: (&resp.trailer) as &http2::Header,
    })
    if err != nil {
        return (nil, err)
    }
    resp.status = cresp.status + " " + status_text(cresp.status_code)
    resp.status_code = cresp.status_code
    resp.proto = "HTTP/2.0"
    resp.proto_major = 2
    resp.proto_minor = 0
    resp.content_length = cresp.content_length
    resp.uncompressed = cresp.uncompressed
    resp.header = cresp.header as Header
    resp.trailer = cresp.trailer as Header
    resp.body = cresp.body
    resp.tls = cresp.tls
    resp.request = req
    return (resp, nil)
}

// Transport.http2_add_conn adds nc to the HTTP/2 connection pool.
function (mutable t: &Transport).http2_add_conn(scheme: string, authority: string, nc: net::Conn) -> (RoundTripper, Error) {
    if t.h2_transport == nil {
        return (nil, errors::err_unsupported)
    }
    let err = t.h2_transport.add_conn(scheme, authority, nc)
    if err != nil {
        return (nil, err)
    }
    return (Http2RoundTripper { t: t.h2_transport, map_cached_conn_err: false }, nil)
}

// Transport.http2_new_client_conn creates an HTTP/2 genericClientConn (used to implement ClientConn) from nc.
// The connection is not added to the HTTP/2 connection pool.
function (mutable t: &Transport).http2_new_client_conn(nc: net::Conn, internal_state_hook: () -> unit) -> (GenericClientConn, Error) {
    if t.h2_transport == nil {
        return (nil, errors::err_unsupported)
    }
    let (cc, err) = t.h2_transport.new_client_conn(nc, internal_state_hook)
    if err != nil {
        return (nil, err)
    }
    return (Http2ClientConn { net_http_client_conn: cc }, nil)
}

// Transport.http2_new_client_conn_from_context creates a *ClientConn from a net.Conn.
// Transport.NewClientConn takes an address and dials a new net.Conn.
// We don't currently provide a simple way for the user to provide a net.Conn and get a
// *ClientConn out of it (although we do let the user provide their own Transport.DialContext,
// which can be used to effectively do this).
// x/net/http2.Transport.NewClientConn, in contrast, requires the user to provide a net.Conn.
// To support implementing the x/net/http2 NewClientConn in terms of a net/http.Transport,
// we permit x/net/http2 to pass us a net.Conn via a context key.
// http2NewClientConnFromContext handles extracting the net.Conn from the Context
// (when present) and creating a *ClientConn from it.
function (mutable t: &Transport).http2_new_client_conn_from_context(ctx: context::Context) -> (&ClientConn, Error) {
    if t.h2_config == nil {
        return (nil, errors::err_unsupported)
    }
    let nc = t.h2_config.conn_from_context(ctx)
    if nc == nil {
        return (nil, errors::err_unsupported)
    }
    if t.h2_transport == nil {
        return (nil, errors::new("http: Transport does not support HTTP/2"))
    }
    let mutable cc = &ClientConn {}
    let (gc, err) = t.http2_new_client_conn(nc, cc.maybe_run_state_hook)
    if err != nil {
        return (nil, err)
    }
    cc.state_hook_mu.lock()
    defer cc.state_hook_mu.unlock()
    cc.cc = gc
    cc.last_available = gc.available()
    return (cc, nil)
}

// Transport.http2_external_dial creates a new HTTP/2 connection,
// using the x/net/http2.Transport's dial functions.
// This is used when the user has called x/net/http2.Transport.RoundTrip.
// If the RoundTrip needs to create a new connection,
// the historical behavior is for it to use the http2.Transport's DialTLS or DialTLSContext
// functions, and not any dial functions on the http.Transport.
function (mutable t: &Transport).http2_external_dial(ctx: context::Context, cm: ConnectMethod) -> (RoundTripper, Error) {
    if t.h2_config == nil {
        return (nil, errors::err_unsupported)
    }
    let (nc, err) = t.h2_config.dial_from_context(ctx, "tcp", cm.target_addr)
    if err != nil {
        return (nil, err)
    }
    return t.http2_add_conn(cm.target_scheme, cm.target_addr, nc)
}

struct Http2RoundTripper {
    t: &http2::Transport,
    map_cached_conn_err: boolean,
}

export function (rt: Http2RoundTripper).round_trip(req: &Request) -> (&Response, Error) {
    let (resp, mutable err) = http2_round_trip(req, rt.t.round_trip)
    if err != nil {
        if rt.map_cached_conn_err and http2is_no_cached_conn_error(err) {
            err = err_skip_alt_protocol
        }
        return (nil, err)
    }
    return (resp, nil)
}

struct Http2ClientConn {
    export net_http_client_conn: http2::NetHTTPClientConn,
}

export function (self_recv: Http2ClientConn).available() -> integer {
    return self_recv.net_http_client_conn.available()
}

export function (self_recv: Http2ClientConn).close() -> Error {
    return self_recv.net_http_client_conn.close()
}

export function (self_recv: Http2ClientConn).err() -> Error {
    return self_recv.net_http_client_conn.err()
}

export function (self_recv: Http2ClientConn).in_flight() -> integer {
    return self_recv.net_http_client_conn.in_flight()
}

export function (self_recv: Http2ClientConn).ping(ctx: context::Context) -> Error {
    return self_recv.net_http_client_conn.ping(ctx)
}

export function (self_recv: Http2ClientConn).release() {
    self_recv.net_http_client_conn.release()
}

export function (self_recv: Http2ClientConn).reserve() -> Error {
    return self_recv.net_http_client_conn.reserve()
}

export function (cc: Http2ClientConn).round_trip(req: &Request) -> (&Response, Error) {
    return http2_round_trip(req, cc.net_http_client_conn.round_trip)
}

// TransportConfig implements the http2.TransportConfig interface,
// providing the net/http Transport's configuration to the HTTP/2 implementation.
// When an x/net/http2 Transport has provided a configuration (see http2ExternalTransportConfig),
// the transportConfig merges the x/net/http2 and net/http Transport configurations.
struct TransportConfig {
    t: &Transport,
}

export function (t: TransportConfig).max_response_header_bytes() -> int64 {
    return t.t.max_response_header_bytes
}

export function (t: TransportConfig).disable_keep_alives() -> boolean {
    return t.t.disable_keep_alives
}

export function (t: TransportConfig).expect_continue_timeout() -> time::Duration {
    return t.t.expect_continue_timeout
}

export function (t: TransportConfig).response_header_timeout() -> time::Duration {
    return t.t.response_header_timeout
}

export function (t: TransportConfig).max_header_list_size() -> int64 {
    if t.t.h2_config != nil {
        return t.t.h2_config.max_header_list_size()
    }
    return 0
}

export function (t: TransportConfig).disable_compression() -> boolean {
    if t.t.h2_config != nil and t.t.h2_config.disable_compression() {
        return true
    }
    return t.t.disable_compression
}

export function (t: TransportConfig).idle_conn_timeout() -> time::Duration {
    if t.t.h2_config != nil {
        {
            let timeout = t.t.h2_config.idle_conn_timeout()
            if timeout != 0 {
                return timeout
            }
        }
    }
    return t.t.idle_conn_timeout
}

interface Http2Configer {
    function http2_config() -> HTTP2Config
}

//go:linkname merge_http2_config net/http.mergeHTTP2Config
function merge_http2_config(c1: &HTTP2Config, confer: Http2Configer) -> http2::Config {
    if c1 == nil and confer == nil {
        return http2::Config {}
    }
    let mutable c = http2::Config {}
    if c1 != nil {
        c = (*c1) as http2::Config
    }
    let mutable c2 = HTTP2Config {}
    if confer != nil {
        c2 = confer.http2_config()
    }
    if c.max_concurrent_streams == 0 {
        c.max_concurrent_streams = c2.max_concurrent_streams
    }
    if c2.strict_max_concurrent_requests {
        c.strict_max_concurrent_requests = true
    }
    if c.max_decoder_header_table_size == 0 {
        c.max_decoder_header_table_size = c2.max_decoder_header_table_size
    }
    if c.max_encoder_header_table_size == 0 {
        c.max_encoder_header_table_size = c2.max_encoder_header_table_size
    }
    if c.max_read_frame_size == 0 {
        c.max_read_frame_size = c2.max_read_frame_size
    }
    if c.max_receive_buffer_per_connection == 0 {
        c.max_receive_buffer_per_connection = c2.max_receive_buffer_per_connection
    }
    if c.max_receive_buffer_per_stream == 0 {
        c.max_receive_buffer_per_stream = c2.max_receive_buffer_per_stream
    }
    if c.send_ping_timeout == 0 {
        c.send_ping_timeout = c2.send_ping_timeout
    }
    if c.ping_timeout == 0 {
        c.ping_timeout = c2.ping_timeout
    }
    if c.write_byte_timeout == 0 {
        c.write_byte_timeout = c2.write_byte_timeout
    }
    if c2.permit_prohibited_cipher_suites {
        c.permit_prohibited_cipher_suites = true
    }
    if c.count_error == nil {
        c.count_error = c2.count_error
    }
    return c
}

export function (t: TransportConfig).http2_config() -> http2::Config {
    return merge_http2_config(t.t.http2, t.t.h2_config)
}

// transport_from_h1_transport provides a way for HTTP/2 tests to extract
// the http2.Transport from an http.Transport.
//go:linkname transport_from_h1_transport net/http/internal/http2_test.transportFromH1Transport
function transport_from_h1_transport(mutable t: &Transport) -> any {
    t.next_proto_once.do(t.once_set_next_proto_defaults)
    return t.h2_transport
}
