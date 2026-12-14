// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package httptrace provides mechanisms to trace the events within
// HTTP client requests.

// Translated from go1.27.5 src/net/http/httptrace/trace.go
module httptrace

import context
import crypto.tls
import internal.nettrace
import net
import net.textproto
import time

// unique type to prevent assignment.
struct ClientEventContextKey {}

// context_client_trace returns the `ClientTrace` associated with the
// provided context. If none, it returns nil.
export function context_client_trace(ctx: context::Context) -> &ClientTrace {
    let (trace, _) = try_as<&ClientTrace>(ctx.value(ClientEventContextKey {}))
    return trace
}

// with_client_trace returns a new context based on the provided parent
// ctx. HTTP client requests made with the returned context will use
// the provided trace hooks, in addition to any previous hooks
// registered with ctx. Any hooks defined in the provided trace will
// be called first.
export function with_client_trace(mutable ctx: context::Context, mutable trace: &ClientTrace) -> context::Context {
    if trace == nil {
        panic("nil trace")
    }
    let old = context_client_trace(ctx)
    trace.compose(old)
    ctx = context::with_value(ctx, ClientEventContextKey {}, trace)
    if trace.has_net_hooks() {
        let mutable nt = &nettrace::Trace { connect_start: trace.connect_start, connect_done: trace.connect_done }
        if trace.dns_start != nil {
            nt.dns_start = function(name: string) {
                trace.dns_start(DNSStartInfo { host: name })
            }
        }
        if trace.dns_done != nil {
            nt.dns_done = function(net_i_ps: [any], coalesced: boolean, err: Error) {
                let mutable addrs = ([net::IPAddr])::with_length(net_i_ps.length())
                for (i, ip) in net_i_ps {
                    addrs[i] = assert_as<net::IPAddr>(ip)
                }
                trace.dns_done(DNSDoneInfo { addrs: addrs, coalesced: coalesced, err: err })
            }
        }
        ctx = context::with_value(ctx, nettrace::TraceKey {}, nt)
    }
    return ctx
}

// ClientTrace is a set of hooks to run at various stages of an outgoing
// HTTP request. Any particular hook may be nil. Functions may be
// called concurrently from different tasks and some may be called
// after the request has completed or failed.
// ClientTrace currently traces a single HTTP request & response
// during a single round trip and has no hooks that span a series
// of redirected requests.
// See https://go.dev/blog/http-tracing for more.
export struct ClientTrace {
    export get_conn: (string) -> unit,
    export got_conn: (GotConnInfo) -> unit,
    export put_idle_conn: (Error) -> unit,
    export got_first_response_byte: () -> unit,
    export got100_continue: () -> unit,
    export got1xx_response: (integer, textproto::MIMEHeader) -> Error,
    export dns_start: (DNSStartInfo) -> unit,
    export dns_done: (DNSDoneInfo) -> unit,
    export connect_start: (string, string) -> unit,
    export connect_done: (string, string, Error) -> unit,
    export tls_handshake_start: () -> unit,
    export tls_handshake_done: (tls::ConnectionState, Error) -> unit,
    export wrote_header_field: (string, [string]) -> unit,
    export wrote_headers: () -> unit,
    export wait100_continue: () -> unit,
    export wrote_request: (WroteRequestInfo) -> unit,
}

// WroteRequestInfo contains information provided to the WroteRequest
// hook.
export struct WroteRequestInfo {
    export err: Error,
}

// ClientTrace.compose modifies t such that it respects the previously-registered hooks in old,
// subject to the composition policy requested in t.Compose.
function (mutable t: &ClientTrace).compose(old: &ClientTrace) {
    if old == nil {
        return
    }
    t.get_conn = compose1to0(t.get_conn, old.get_conn)
    t.got_conn = compose1to0(t.got_conn, old.got_conn)
    t.put_idle_conn = compose1to0(t.put_idle_conn, old.put_idle_conn)
    t.got_first_response_byte = compose0to0(t.got_first_response_byte, old.got_first_response_byte)
    t.got100_continue = compose0to0(t.got100_continue, old.got100_continue)
    t.got1xx_response = compose2to1(t.got1xx_response, old.got1xx_response)
    t.dns_start = compose1to0(t.dns_start, old.dns_start)
    t.dns_done = compose1to0(t.dns_done, old.dns_done)
    t.connect_start = compose2to0(t.connect_start, old.connect_start)
    t.connect_done = compose3to0(t.connect_done, old.connect_done)
    t.tls_handshake_start = compose0to0(t.tls_handshake_start, old.tls_handshake_start)
    t.tls_handshake_done = compose2to0(t.tls_handshake_done, old.tls_handshake_done)
    t.wrote_header_field = compose2to0(t.wrote_header_field, old.wrote_header_field)
    t.wrote_headers = compose0to0(t.wrote_headers, old.wrote_headers)
    t.wait100_continue = compose0to0(t.wait100_continue, old.wait100_continue)
    t.wrote_request = compose1to0(t.wrote_request, old.wrote_request)
}

function compose0to0<F: () -> unit>(f1: F, f2: F) -> F {
    if f1 == nil {
        return f2
    }
    if f2 == nil {
        return f1
    }
    return function() {
        f1()
        f2()
    }
}

function compose1to0<F: (A) -> unit, A>(f1: F, f2: F) -> F {
    if f1 == nil {
        return f2
    }
    if f2 == nil {
        return f1
    }
    return function(a: A) {
        f1(a)
        f2(a)
    }
}

function compose2to0<F: (A, B) -> unit, A, B>(f1: F, f2: F) -> F {
    if f1 == nil {
        return f2
    }
    if f2 == nil {
        return f1
    }
    return function(a: A, b: B) {
        f1(a, b)
        f2(a, b)
    }
}

function compose2to1<F: (A, B) -> R, A, B, R>(f1: F, f2: F) -> F {
    if f1 == nil {
        return f2
    }
    if f2 == nil {
        return f1
    }
    return function(a: A, b: B) -> R {
        f1(a, b)
        return f2(a, b)
    }
}

function compose3to0<F: (A, B, C) -> unit, A, B, C>(f1: F, f2: F) -> F {
    if f1 == nil {
        return f2
    }
    if f2 == nil {
        return f1
    }
    return function(a: A, b: B, c: C) {
        f1(a, b, c)
        f2(a, b, c)
    }
}

// DNSStartInfo contains information about a DNS request.
export struct DNSStartInfo {
    export host: string,
}

// DNSDoneInfo contains information about the results of a DNS lookup.
export struct DNSDoneInfo {
    export addrs: [net::IPAddr],
    export err: Error,
    export coalesced: boolean,
}

function (t: &ClientTrace).has_net_hooks() -> boolean {
    if t == nil {
        return false
    }
    return t.dns_start != nil or t.dns_done != nil or t.connect_start != nil or t.connect_done != nil
}

// GotConnInfo is the argument to the `ClientTrace.got_conn` function and
// contains information about the obtained connection.
export struct GotConnInfo {
    export conn: net::Conn,
    export reused: boolean,
    export was_idle: boolean,
    export idle_time: time::Duration,
}
