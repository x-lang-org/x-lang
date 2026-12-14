// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/clientconn.go
module http

import context
import errors
import fmt
import net
import net.http.httptrace
import net.url
import sync

// A ClientConn is a client connection to an HTTP server.
// Unlike a `Transport`, a ClientConn represents a single connection.
// Most users should use a Transport rather than creating client connections directly.
export struct ClientConn {
    cc: GenericClientConn,
    state_hook_mu: sync::Mutex,
    user_state_hook: (&ClientConn) -> unit,
    state_hook_running: boolean,
    last_available: integer,
    last_in_flight: integer,
    last_closed: boolean,
}

// NewClientConner is the interface implemented by HTTP/2 transports to create new client conns.
// The http package (this package) needs a way to ask the http2 package to
// create a client connection.
// Transport.TLSNextProto["h2"] contains a function which appears to do this,
// but for historical reasons it does not: The TLSNextProto function adds a
// *tls.Conn to the http2.Transport's connection pool and returns a RoundTripper
// which is backed by that connection pool. NewClientConn needs a way to get a
// single client connection out of the http2 package.
// The http2 package registers a RoundTripper with Transport.RegisterProtocol.
// If this RoundTripper implements newClientConner, then Transport.NewClientConn will use
// it to create new HTTP/2 client connections.
interface NewClientConner {
    function new_client_conn(nc: net::Conn, internal_state_hook: () -> unit) -> (RoundTripper, Error)
}

// GenericClientConn is an interface implemented by HTTP/2 client conns
// returned from newClientConner.NewClientConn.
// See the newClientConner doc comment for more information.
interface GenericClientConn {
    function close() -> Error
    function err() -> Error
    function round_trip(req: &Request) -> (&Response, Error)
    function reserve() -> Error
    function release()
    function available() -> integer
    function in_flight() -> integer
}

// Transport.new_client_conn creates a new client connection to the given address.
// If scheme is "http", the connection is unencrypted.
// If scheme is "https", the connection uses TLS.
// The protocol used for the new connection is determined by the scheme,
// Transport.Protocols configuration field, and protocols supported by the
// server. See Transport.Protocols for more details.
// If Transport.Proxy is set and indicates that a request sent to the given
// address should use a proxy, the new connection uses that proxy.
// NewClientConn always creates a new connection,
// even if the Transport has an existing cached connection to the given host.
// The new connection is not added to the Transport's connection cache,
// and will not be used by `Transport.round_trip`.
// It does not count against the MaxIdleConns and MaxConnsPerHost limits.
// The caller is responsible for closing the new connection.
export function (mutable t: &Transport).new_client_conn(ctx: context::Context, scheme: string, address: string) -> (&ClientConn, Error) {
    t.next_proto_once.do(t.once_set_next_proto_defaults)
    if t.h2_config != nil {
        {
            let (cc, err) = t.http2_new_client_conn_from_context(ctx)
            if err != errors::err_unsupported {
                return (cc, err)
            }
        }
    }
    when scheme is {
        "http" | "https" => {
        }
        _ => {
            return (nil, fmt::errorf("net/http: invalid scheme %q", scheme))
        }
    }
    let (host, mutable port, mutable err) = net::split_host_port(address)
    if err != nil {
        return (nil, err)
    }
    if port == "" {
        port = scheme_port(scheme)
    }
    let mutable proxy_url: &url::URL = nil
    if t.proxy != nil {
        let req = &Request {
            ctx: ctx,
            method: "GET",
            url: &url::URL { scheme: scheme, host: host, path: "/" },
            proto: "HTTP/1.1",
            proto_major: 1,
            proto_minor: 1,
            header: Header::new(),
            body: no_body,
            host: host,
        }
        let mutable err: Error = nil
        (proxy_url, err) = t.proxy(req)
        if err != nil {
            return (nil, err)
        }
    }
    let cm = ConnectMethod { target_scheme: scheme, target_addr: net::join_host_port(host, port), proxy_url: proxy_url }
    let mutable cc = &ClientConn {}
    const IS_CLIENT_CONN = true
    let mutable pconn: &PersistConn = nil
    (pconn, err) = t.dial_conn(ctx, cm, IS_CLIENT_CONN, cc.maybe_run_state_hook)
    if err != nil {
        return (nil, err)
    }
    cc.state_hook_mu.lock()
    defer cc.state_hook_mu.unlock()
    if pconn.alt != nil {
        let (gc, ok) = try_as<GenericClientConn>(pconn.alt)
        if not ok {
            return (nil, errors::new("http: NewClientConn returned something that is not a ClientConn"))
        }
        cc.cc = gc
        cc.last_available = gc.available()
    } else {
        pconn.availch = Channel<struct {}>::new(1)
        pconn.availch.send(struct {})
        cc.cc = Http1ClientConn { pconn: pconn }
        cc.last_available = 1
    }
    return (cc, nil)
}

// ClientConn.close closes the connection.
// Outstanding RoundTrip calls are interrupted.
export function (mutable cc: &ClientConn).close() -> Error {
    defer cc.maybe_run_state_hook()
    return cc.cc.close()
}

// ClientConn.err reports any fatal connection errors.
// It returns nil if the connection is usable.
// If it returns non-nil, the connection can no longer be used.
export function (cc: &ClientConn).err() -> Error {
    return cc.cc.err()
}

function validate_client_conn_request(req: &Request) -> Error {
    if req.url == nil {
        return errors::new("http: nil Request.URL")
    }
    if req.header == nil {
        return errors::new("http: nil Request.Header")
    }
    {
        let err = validate_headers(req.header)
        if err != "" {
            return fmt::errorf("http: invalid header %s", err)
        }
    }
    {
        let err = validate_headers(req.trailer)
        if err != "" {
            return fmt::errorf("http: invalid trailer %s", err)
        }
    }
    if req.method != "" and not valid_method(req.method) {
        return fmt::errorf("http: invalid method %q", req.method)
    }
    if req.url.host == "" {
        return errors::new("http: no Host in request URL")
    }
    return nil
}

// ClientConn.round_trip implements the `RoundTripper` interface.
// The request is sent on the client connection,
// regardless of the URL being requested or any proxy settings.
// If the connection is at its concurrency limit,
// RoundTrip waits for the connection to become available
// before sending the request.
export function (mutable cc: &ClientConn).round_trip(mutable req: &Request) -> (&Response, Error) {
    defer cc.maybe_run_state_hook()
    if req.url == nil and req.method == ":ping" {
        let (pinger, ok) = try_as<interface { function ping(_: context::Context) -> Error }>(cc.cc)
        if not ok {
            return (nil, errors::new("http: ClientConn does not support PING"))
        }
        return (nil, pinger.ping(req.context()))
    }
    {
        let err = validate_client_conn_request(req)
        if err != nil {
            cc.release()
            return (nil, err)
        }
    }
    return cc.cc.round_trip(req)
}

// ClientConn.available reports the number of requests that may be sent
// to the connection without blocking.
// It returns 0 if the connection is closed.
export function (cc: &ClientConn).available() -> integer {
    return cc.cc.available()
}

// ClientConn.in_flight reports the number of requests in flight,
// including reserved requests.
// It returns 0 if the connection is closed.
export function (cc: &ClientConn).in_flight() -> integer {
    return cc.cc.in_flight()
}

// ClientConn.reserve reserves a concurrency slot on the connection.
// If Reserve returns nil, one additional RoundTrip call may be made
// without waiting for an existing request to complete.
// The reserved concurrency slot is accounted as an in-flight request.
// A successful call to RoundTrip will decrement the Available count
// and increment the InFlight count.
// Each successful call to Reserve should be followed by exactly one call
// to RoundTrip or Release, which will consume or release the reservation.
// If the connection is closed or at its concurrency limit,
// Reserve returns an error.
export function (mutable cc: &ClientConn).reserve() -> Error {
    defer cc.maybe_run_state_hook()
    return cc.cc.reserve()
}

// ClientConn.release releases an unused concurrency slot reserved by Reserve.
// If there are no reserved concurrency slots, it has no effect.
export function (mutable cc: &ClientConn).release() {
    defer cc.maybe_run_state_hook()
    cc.cc.release()
}

// ClientConn.should_run_state_hook returns the user's state hook if we should call it,
// or nil if we don't need to call it at this time.
function (mutable cc: &ClientConn).should_run_state_hook(stop_running: boolean) -> (&ClientConn) -> unit {
    cc.state_hook_mu.lock()
    defer cc.state_hook_mu.unlock()
    if cc.cc == nil {
        return nil
    }
    if stop_running {
        cc.state_hook_running = false
    }
    if cc.user_state_hook == nil {
        return nil
    }
    if cc.state_hook_running {
        return nil
    }
    let available = cc.available()
    let in_flight = cc.in_flight()
    let closed = cc.err() != nil
    let mutable hook: (&ClientConn) -> unit = nil
    if available > cc.last_available or in_flight < cc.last_in_flight or closed != cc.last_closed {
        hook = cc.user_state_hook
        cc.state_hook_running = true
    }
    cc.last_available = available
    cc.last_in_flight = in_flight
    cc.last_closed = closed
    return hook
}

function (mutable cc: &ClientConn).maybe_run_state_hook() {
    let mutable hook = cc.should_run_state_hook(false)
    if hook == nil {
        return
    }
    hook(cc)
    hook = cc.should_run_state_hook(true)
    if hook != nil {
        concurrently { function() {
            while hook != nil {
                hook(cc)
                hook = cc.should_run_state_hook(true)
            }
        }() }
    }
}

// ClientConn.set_state_hook arranges for f to be called when the state of the connection changes.
// At most one call to f is made at a time.
// If the connection's state has changed since it was created,
// f is called immediately in a separate task.
// f may be called synchronously from RoundTrip or Response.Body.Close.
// If SetStateHook is called multiple times, the new hook replaces the old one.
// If f is nil, no further calls will be made to f after SetStateHook returns.
// f is called when Available increases (more requests may be sent on the connection),
// InFlight decreases (existing requests complete), or Err begins returning non-nil
// (the connection is no longer usable).
export function (mutable cc: &ClientConn).set_state_hook(f: (&ClientConn) -> unit) {
    cc.state_hook_mu.lock()
    cc.user_state_hook = f
    cc.state_hook_mu.unlock()
    cc.maybe_run_state_hook()
}

// Http1ClientConn is a genericClientConn implementation backed by
// an HTTP/1 *persistConn (pconn.alt is nil).
struct Http1ClientConn {
    pconn: &PersistConn,
}

export function (mutable cc: Http1ClientConn).round_trip(mutable req: &Request) -> (&Response, Error) {
    let mutable ctx = req.context()
    let trace = httptrace::context_client_trace(ctx)
    let mutable cancel: context::CancelCauseFunc = nil
    (ctx, cancel) = context::with_cancel_cause(req.context())
    if req.cancel != nil {
        concurrently { await_legacy_cancel(ctx, cancel, req) }
    }
    let treq = &TransportRequest { request: req, trace: trace, ctx: ctx, cancel: cancel }
    let (mutable resp, err) = cc.pconn.round_trip(treq)
    if err != nil {
        return (nil, err)
    }
    resp.request = req
    return (resp, nil)
}

export function (mutable cc: Http1ClientConn).close() -> Error {
    cc.pconn.close(errors::new("ClientConn closed"))
    return nil
}

export function (cc: Http1ClientConn).err() -> Error {
    wait race {
        cc.pconn.closech.receive() => {
            return cc.pconn.closed
        }
        _ => {
            return nil
        }
    }
}

export function (mutable cc: Http1ClientConn).available() -> integer {
    cc.pconn.mu.lock()
    defer cc.pconn.mu.unlock()
    if cc.pconn.closed != nil or cc.pconn.reserved or cc.pconn.in_flight {
        return 0
    }
    return 1
}

export function (mutable cc: Http1ClientConn).in_flight() -> integer {
    cc.pconn.mu.lock()
    defer cc.pconn.mu.unlock()
    if cc.pconn.closed == nil and (cc.pconn.reserved or cc.pconn.in_flight) {
        return 1
    }
    return 0
}

export function (mutable cc: Http1ClientConn).reserve() -> Error {
    cc.pconn.mu.lock()
    defer cc.pconn.mu.unlock()
    if cc.pconn.closed != nil {
        return cc.pconn.closed
    }
    wait race {
        cc.pconn.availch.receive() => {
        }
        _ => {
            return errors::new("connection is unavailable")
        }
    }
    cc.pconn.reserved = true
    return nil
}

export function (mutable cc: Http1ClientConn).release() {
    cc.pconn.mu.lock()
    defer cc.pconn.mu.unlock()
    if cc.pconn.reserved {
        wait race {
            cc.pconn.availch.send(struct {}) => {
            }
            _ => {
                panic("cannot release reservation")
            }
        }
        cc.pconn.reserved = false
    }
}
