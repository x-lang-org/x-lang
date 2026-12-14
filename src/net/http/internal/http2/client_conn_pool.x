// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Transport code's client connection pooling.

// Translated from go1.27.5 src/net/http/internal/http2/client_conn_pool.go
module http2

import context
import errors
import net
import slices
import sync

// TODO: use singleflight for dialing and addConnCalls?
struct ClientConnPool {
    t: &Transport,
    mu: sync::Mutex,
    conns: {string: [&ClientConn]},
    dialing: {string: &DialCall},
    keys: {&ClientConn: [string]},
    add_conn_calls: {string: &AddConnCall},
}

export function (mutable p: &ClientConnPool).get_client_conn(req: &ClientRequest, addr: string) -> (&ClientConn, Error) {
    return p.get_client_conn_inner(req, addr, DIAL_ON_MISS)
}

const DIAL_ON_MISS = true

const NO_DIAL_ON_MISS = false

function (mutable p: &ClientConnPool).get_client_conn_inner(req: &ClientRequest, addr: string, dial_on_miss: boolean) -> (&ClientConn, Error) {
    if is_connection_close_request(req) and dial_on_miss {
        trace_get_conn(req, addr)
        const SINGLE_USE = true
        let (cc, err) = p.t.dial_client_conn(req.context, addr, SINGLE_USE)
        if err != nil {
            return (nil, err)
        }
        return (cc, nil)
    }
    loop {
        p.mu.lock()
        for cc in p.conns[addr] {
            if cc.reserve_new_request() {
                if not cc.get_conn_called {
                    trace_get_conn(req, addr)
                }
                cc.get_conn_called = false
                p.mu.unlock()
                return (cc, nil)
            }
        }
        if not dial_on_miss {
            p.mu.unlock()
            return (nil, err_no_cached_conn)
        }
        trace_get_conn(req, addr)
        let call = p.get_start_dial_locked(req.context, addr)
        p.mu.unlock()
        call.done.receive()
        if should_retry_dial(call, req) {
            continue
        }
        let mutable cc = call.res
        let err = call.err
        if err != nil {
            return (nil, err)
        }
        if cc.reserve_new_request() {
            return (cc, nil)
        }
    }
}

// DialCall is an in-flight Transport dial call to a host.
struct DialCall {
    _incomparable: Incomparable,
    p: &ClientConnPool,
    ctx: context::Context,
    done: Channel<struct {}>,
    res: &ClientConn,
    err: Error,
}

// requires p.mu is held.
function (mutable p: &ClientConnPool).get_start_dial_locked(ctx: context::Context, addr: string) -> &DialCall {
    {
        let (call, ok) = p.dialing[addr]
        if ok {
            return call
        }
    }
    let mutable call = &DialCall { p: p, done: Channel<struct {}>::new(), ctx: ctx }
    if p.dialing == nil {
        p.dialing = ({string: &DialCall})::new()
    }
    p.dialing[addr] = call
    concurrently { call.dial(call.ctx, addr) }
    return call
}

// run in its own task.
function (mutable c: &DialCall).dial(ctx: context::Context, addr: string) {
    const SINGLE_USE = false
    (c.res, c.err) = c.p.t.dial_client_conn(ctx, addr, SINGLE_USE)
    c.p.mu.lock()
    c.p.dialing.remove(addr)
    if c.err == nil {
        c.p.add_conn_locked(addr, c.res)
    }
    c.p.mu.unlock()
    c.done.close()
}

// ClientConnPool.add_conn_if_needed makes a NewClientConn out of c if a connection for key doesn't
// already exist. It coalesces concurrent calls with the same key.
// This is used by the http1 Transport code when it creates a new connection. Because
// the http1 Transport doesn't de-dup TCP dials to outbound hosts (because it doesn't know
// the protocol), it can get into a situation where it has multiple TLS connections.
// This code decides which ones live or die.
// The return value used is whether c was used.
// c is never closed.
function (mutable p: &ClientConnPool).add_conn_if_needed(key: string, t: &Transport, c: net::Conn) -> (boolean, Error) {
    p.mu.lock()
    for cc in p.conns[key] {
        if cc.can_take_new_request() {
            p.mu.unlock()
            return (false, nil)
        }
    }
    let (mutable call, dup) = p.add_conn_calls[key]
    if not dup {
        if p.add_conn_calls == nil {
            p.add_conn_calls = ({string: &AddConnCall})::new()
        }
        call = &AddConnCall { p: p, done: Channel<struct {}>::new() }
        p.add_conn_calls[key] = call
        concurrently { call.run(t, key, c) }
    }
    p.mu.unlock()
    call.done.receive()
    if call.err != nil {
        return (false, call.err)
    }
    return (not dup, nil)
}

struct AddConnCall {
    _incomparable: Incomparable,
    p: &ClientConnPool,
    done: Channel<struct {}>,
    err: Error,
}

function (mutable c: &AddConnCall).run(mutable t: &Transport, key: string, nc: net::Conn) {
    let (mutable cc, err) = t.new_client_conn_inner(nc, t.disable_keep_alives(), nil)
    let mutable p = c.p
    p.mu.lock()
    if err != nil {
        c.err = err
    } else {
        cc.get_conn_called = true
        p.add_conn_locked(key, cc)
    }
    p.add_conn_calls.remove(key)
    p.mu.unlock()
    c.done.close()
}

// p.mu must be held
function (mutable p: &ClientConnPool).add_conn_locked(key: string, cc: &ClientConn) {
    if slices::contains(p.conns[key], cc) {
        return
    }
    if p.conns == nil {
        p.conns = ({string: [&ClientConn]})::new()
    }
    if p.keys == nil {
        p.keys = ({&ClientConn: [string]})::new()
    }
    p.conns[key] = p.conns[key].appending(cc)
    p.keys[cc] = p.keys[cc].appending(key)
}

export function (mutable p: &ClientConnPool).mark_dead(cc: &ClientConn) {
    p.mu.lock()
    defer p.mu.unlock()
    for key in p.keys[cc] {
        let (vv, ok) = p.conns[key]
        if not ok {
            continue
        }
        let new_list = filter_out_client_conn(vv, cc)
        if new_list.length() > 0 {
            p.conns[key] = new_list
        } else {
            p.conns.remove(key)
        }
    }
    p.keys.remove(cc)
}

function (mutable p: &ClientConnPool).close_idle_connections() {
    p.mu.lock()
    defer p.mu.unlock()
    for vv in p.conns.values() {
        for cc in vv {
            cc.close_if_idle()
        }
    }
}

function filter_out_client_conn(mutable in: [&ClientConn], exclude: &ClientConn) -> [&ClientConn] {
    let mutable out = in[..<0]
    for v in in {
        if v != exclude {
            out = out.appending(v)
        }
    }
    if in.length() != out.length() {
        in[in.length() - 1] = nil
    }
    return out
}

// NoDialClientConnPool is an implementation of http2.ClientConnPool
// which never dials. We let the HTTP/1.1 client dial and use its TLS
// connection instead.
struct NoDialClientConnPool {
    client_conn_pool: &ClientConnPool,
}

export function (self_recv: NoDialClientConnPool).mark_dead(cc: &ClientConn) {
    self_recv.client_conn_pool.mark_dead(cc)
}

function (self_recv: NoDialClientConnPool).add_conn_if_needed(key: string, t: &Transport, c: net::Conn) -> (boolean, Error) {
    return self_recv.client_conn_pool.add_conn_if_needed(key, t, c)
}

function (self_recv: NoDialClientConnPool).add_conn_locked(key: string, cc: &ClientConn) {
    self_recv.client_conn_pool.add_conn_locked(key, cc)
}

function (self_recv: NoDialClientConnPool).close_idle_connections() {
    self_recv.client_conn_pool.close_idle_connections()
}

function (self_recv: NoDialClientConnPool).get_client_conn_inner(req: &ClientRequest, addr: string, dial_on_miss: boolean) -> (&ClientConn, Error) {
    return self_recv.client_conn_pool.get_client_conn_inner(req, addr, dial_on_miss)
}

function (self_recv: NoDialClientConnPool).get_start_dial_locked(ctx: context::Context, addr: string) -> &DialCall {
    return self_recv.client_conn_pool.get_start_dial_locked(ctx, addr)
}

export function (mutable p: NoDialClientConnPool).get_client_conn(req: &ClientRequest, addr: string) -> (&ClientConn, Error) {
    return p.client_conn_pool.get_client_conn_inner(req, addr, NO_DIAL_ON_MISS)
}

// should_retry_dial reports whether the current request should
// retry dialing after the call finished unsuccessfully, for example
// if the dial was canceled because of a context cancellation or
// deadline expiry.
function should_retry_dial(call: &DialCall, req: &ClientRequest) -> boolean {
    if call.err == nil {
        return false
    }
    if call.ctx == req.context {
        return false
    }
    if not errors::is(call.err, context::canceled) and not errors::is(call.err, context::deadline_exceeded) {
        return false
    }
    return call.ctx.err() != nil
}
