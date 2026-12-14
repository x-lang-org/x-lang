// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/internal/http3/transport.go
module http3

import context
import fmt
import net.http
import net.url
import sync
import "golang.org/x/net/quic"

// A transport is an HTTP/3 transport.
// It does not manage a pool of connections,
// and therefore does not implement net/http.RoundTripper.
// TODO: Provide a way to register an HTTP/3 transport with a net/http.transport's
// connection pool.
struct Transport {
    config: &quic::Config,
    listen_quic: (string, &quic::Config) -> (&quic::Endpoint, Error),
    mu: sync::Mutex,
    endpoint: &quic::Endpoint,
    active_conns: {&ClientConn: struct {}},
    in_flight_dials: integer,
}

// NetHTTPTransport implements the net/http.dialClientConner interface,
// allowing our HTTP/3 transport to integrate with net/http.
struct NetHTTPTransport {
    transport: &Transport,
}

export function (self_recv: NetHTTPTransport).close_idle_connections() {
    self_recv.transport.close_idle_connections()
}

function (self_recv: NetHTTPTransport).dec_in_flight_dials() {
    self_recv.transport.dec_in_flight_dials()
}

function (self_recv: NetHTTPTransport).dial(ctx: context::Context, target: string) -> (&ClientConn, Error) {
    return self_recv.transport.dial(ctx, target)
}

function (self_recv: NetHTTPTransport).inc_in_flight_dials() {
    self_recv.transport.inc_in_flight_dials()
}

function (self_recv: NetHTTPTransport).init_endpoint() -> Error {
    return self_recv.transport.init_endpoint()
}

function (self_recv: NetHTTPTransport).new_client_conn(ctx: context::Context, qconn: &quic::Conn) -> (&ClientConn, Error) {
    return self_recv.transport.new_client_conn(ctx, qconn)
}

function (self_recv: NetHTTPTransport).register_conn(cc: &ClientConn) {
    self_recv.transport.register_conn(cc)
}

function (self_recv: NetHTTPTransport).unregister_conn(cc: &ClientConn) {
    self_recv.transport.unregister_conn(cc)
}

// NetHTTPTransport.round_trip is defined since Transport.RegisterProtocol takes in a
// RoundTripper. However, this method will never be used as net/http's
// dialClientConner interface does not have a RoundTrip method and will only
// use DialClientConn to create a new RoundTripper.
export function (t: NetHTTPTransport).round_trip(_: &http::Request) -> (&http::Response, Error) {
    panic("netHTTPTransport.RoundTrip should never be called")
}

export function (mutable t: NetHTTPTransport).dial_client_conn(ctx: context::Context, addr: string, _: &url::URL, _: () -> unit) -> (http::RoundTripper, Error) {
    return t.transport.dial(ctx, addr)
}

export struct TransportOpts {
    export listen_quic: (string, &quic::Config) -> (&quic::Endpoint, Error),
    export quic_config: &quic::Config,
}

// register_transport configures a net/http HTTP/1 Transport to use HTTP/3.
export function register_transport(mutable tr: &http::Transport, mutable opts: TransportOpts) {
    if opts.quic_config == nil {
        opts.quic_config = &quic::Config {}
    }
    if opts.quic_config.tls_config == nil {
        opts.quic_config.tls_config = tr.tls_client_config
    }
    if opts.listen_quic == nil {
        opts.listen_quic = function(addr: string, config: &quic::Config) -> (&quic::Endpoint, Error) {
            return quic::listen("udp", addr, config)
        }
    }
    let tr3 = &Transport { config: init_config(opts.quic_config), listen_quic: opts.listen_quic, active_conns: ({&ClientConn: struct {}})::new() }
    tr.register_protocol("http/3", NetHTTPTransport { transport: tr3 })
}

function (mutable tr: &Transport).inc_in_flight_dials() {
    tr.mu.lock()
    defer tr.mu.unlock()
    tr.in_flight_dials += 1
}

function (mutable tr: &Transport).dec_in_flight_dials() {
    tr.mu.lock()
    defer tr.mu.unlock()
    tr.in_flight_dials -= 1
}

function (mutable tr: &Transport).init_endpoint() -> Error {
    let mutable err: Error = nil
    tr.mu.lock()
    defer tr.mu.unlock()
    if tr.endpoint == nil {
        (tr.endpoint, err) = tr.listen_quic(":0", tr.config)
    }
    return err
}

// Transport.dial creates a new HTTP/3 client connection.
function (mutable tr: &Transport).dial(ctx: context::Context, target: string) -> (&ClientConn, Error) {
    tr.inc_in_flight_dials()
    defer tr.dec_in_flight_dials()
    {
        let err = tr.init_endpoint()
        if err != nil {
            return (nil, err)
        }
    }
    let (qconn, err) = tr.endpoint.dial(ctx, "udp", target, tr.config)
    if err != nil {
        return (nil, err)
    }
    return tr.new_client_conn(ctx, qconn)
}

// Transport.close_idle_connections is called by net/http.Transport.CloseIdleConnections
// after all existing idle connections are closed using http3.clientConn.Close.
// When the transport has no active connections anymore, calling this method
// will make the transport clean up any shared resources that are no longer
// required, such as its QUIC endpoint.
export function (mutable tr: &Transport).close_idle_connections() {
    tr.mu.lock()
    defer tr.mu.unlock()
    if tr.endpoint == nil or tr.active_conns.length() > 0 or tr.in_flight_dials > 0 {
        return
    }
    tr.endpoint.close(canceled_ctx)
    tr.endpoint = nil
}

// A clientConn is a client HTTP/3 connection.
// Multiple tasks may invoke methods on a clientConn simultaneously.
struct ClientConn {
    qconn: &quic::Conn,
    generic_conn: GenericConn,
    enc: QpackEncoder,
    dec: QpackDecoder,
}

function (self_recv: &ClientConn).accept_streams(qconn: &quic::Conn, h: StreamHandler) {
    self_recv.generic_conn.accept_streams(qconn, h)
}

function (self_recv: &ClientConn).check_stream_creation(stype: StreamType) -> Error {
    return self_recv.generic_conn.check_stream_creation(stype)
}

function (self_recv: &ClientConn).handle_stream_error(st: &Stream, h: StreamHandler, err: Error) {
    self_recv.generic_conn.handle_stream_error(st, h, err)
}

function (self_recv: &ClientConn).handle_unidirectional_stream(st: &Stream, h: StreamHandler) {
    self_recv.generic_conn.handle_unidirectional_stream(st, h)
}

function (mutable tr: &Transport).register_conn(cc: &ClientConn) {
    tr.mu.lock()
    defer tr.mu.unlock()
    tr.active_conns[cc] = struct {}
}

function (mutable tr: &Transport).unregister_conn(cc: &ClientConn) {
    tr.mu.lock()
    defer tr.mu.unlock()
    tr.active_conns.remove(cc)
}

function (mutable tr: &Transport).new_client_conn(ctx: context::Context, qconn: &quic::Conn) -> (&ClientConn, Error) {
    let mutable cc = &ClientConn { qconn: qconn }
    tr.register_conn(cc)
    cc.enc.init()
    let (mutable control_stream, err) = new_conn_stream(ctx, cc.qconn, STREAM_TYPE_CONTROL)
    if err != nil {
        tr.unregister_conn(cc)
        return (nil, fmt::errorf("http3: cannot create control stream: %v", err))
    }
    control_stream.write_settings()
    control_stream.flush()
    concurrently { function() {
        cc.generic_conn.accept_streams(qconn, cc)
        tr.unregister_conn(cc)
    }() }
    return (cc, nil)
}

// TODO: implement the rest of net/http.ClientConn methods beyond Close.
export function (mutable cc: &ClientConn).close() -> Error {
    return cc.qconn.close()
}

export function (cc: &ClientConn).err() -> Error {
    return nil
}

export function (cc: &ClientConn).reserve() -> Error {
    return nil
}

export function (cc: &ClientConn).release() {
}

export function (cc: &ClientConn).available() -> integer {
    return 0
}

export function (cc: &ClientConn).in_flight() -> integer {
    return 0
}

function (cc: &ClientConn).handle_control_stream(mutable st: &Stream) -> Error {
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
                return &ConnectionError { code: ERR_H3_ID_ERROR, message: "CANCEL_PUSH received when no MAX_PUSH_ID has been sent" }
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

function (cc: &ClientConn).handle_encoder_stream(_: &Stream) -> Error {
    return nil
}

function (cc: &ClientConn).handle_decoder_stream(_: &Stream) -> Error {
    return nil
}

function (cc: &ClientConn).handle_push_stream(_: &Stream) -> Error {
    return &ConnectionError { code: ERR_H3_ID_ERROR, message: "push stream created when no MAX_PUSH_ID has been sent" }
}

function (cc: &ClientConn).handle_request_stream(st: &Stream) -> Error {
    return &ConnectionError { code: ERR_H3_STREAM_CREATION_ERROR, message: "server created bidirectional stream" }
}

// ClientConn.abort closes the connection with an error.
function (mutable cc: &ClientConn).abort(err: Error) {
    {
        let (e, ok) = try_as<&ConnectionError>(err)
        if ok {
            cc.qconn.abort(&quic::ApplicationError { code: e.code as uint64, reason: e.message })
        } else {
            cc.qconn.abort(err)
        }
    }
}
