// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/internal/http2/netconn_test.go
module http2_test

import bytes
import context
import errors
import io
import math
import net
import net.netip
import os
import sync
import time

// synctest_net_pipe creates an in-memory, full duplex network connection.
// Read and write timeouts are managed by the synctest group.
// Unlike net.Pipe, the connection is not synchronous.
// Writes are made to a buffer, and return immediately.
// By default, the buffer size is unlimited.
function synctest_net_pipe() -> (&SynctestNetConn, &SynctestNetConn) {
    let mutable r: &SynctestNetConn = nil
    let mutable w: &SynctestNetConn = nil
    let s1addr = net::tcp_addr_from_addr_port(netip::must_parse_addr_port("127.0.0.1:8000"))
    let s2addr = net::tcp_addr_from_addr_port(netip::must_parse_addr_port("127.0.0.1:8001"))
    let s1 = new_synctest_net_conn_half(s1addr)
    let s2 = new_synctest_net_conn_half(s2addr)
    r = &SynctestNetConn { loc: s1, rem: s2 }
    w = &SynctestNetConn { loc: s2, rem: s1 }
    r.peer = w
    w.peer = r
    return (r, w)
}

// A synctestNetConn is one endpoint of the connection created by synctestNetPipe.
struct SynctestNetConn {
    loc: &SynctestNetConnHalf,
    rem: &SynctestNetConnHalf,
    peer: &SynctestNetConn,
}

// SynctestNetConn.read reads data from the connection.
export function (mutable c: &SynctestNetConn).read(b: [byte]) -> (integer, Error) {
    return c.loc.read(b)
}

// SynctestNetConn.peek returns the available unread read buffer,
// without consuming its contents.
export function (mutable c: &SynctestNetConn).peek() -> [byte] {
    return c.loc.peek()
}

// SynctestNetConn.write writes data to the connection.
export function (mutable c: &SynctestNetConn).write(b: [byte]) -> (integer, Error) {
    return c.rem.write(b)
}

// SynctestNetConn.is_closed_by_peer reports whether the peer has closed its end of the connection.
export function (mutable c: &SynctestNetConn).is_closed_by_peer() -> boolean {
    return c.loc.is_closed_by_peer()
}

// SynctestNetConn.close closes the connection.
export function (mutable c: &SynctestNetConn).close() -> Error {
    c.loc.set_write_error(errors::new("connection closed by peer"))
    c.rem.set_read_error(io::eof)
    return nil
}

// SynctestNetConn.local_addr returns the (fake) local network address.
export function (c: &SynctestNetConn).local_addr() -> net::Addr {
    return c.loc.addr
}

// SynctestNetConn.remote_addr returns the (fake) remote network address.
export function (c: &SynctestNetConn).remote_addr() -> net::Addr {
    return c.rem.addr
}

// SynctestNetConn.set_deadline sets the read and write deadlines for the connection.
export function (mutable c: &SynctestNetConn).set_deadline(t: time::Time) -> Error {
    c.set_read_deadline(t)
    c.set_write_deadline(t)
    return nil
}

// SynctestNetConn.set_read_deadline sets the read deadline for the connection.
export function (mutable c: &SynctestNetConn).set_read_deadline(t: time::Time) -> Error {
    c.loc.rctx.set_deadline(t)
    return nil
}

// SynctestNetConn.set_write_deadline sets the write deadline for the connection.
export function (mutable c: &SynctestNetConn).set_write_deadline(t: time::Time) -> Error {
    c.rem.wctx.set_deadline(t)
    return nil
}

// SynctestNetConn.set_read_buffer_size sets the read buffer limit for the connection.
// Writes by the peer will block so long as the buffer is full.
export function (mutable c: &SynctestNetConn).set_read_buffer_size(size: integer) {
    c.loc.set_read_buffer_size(size)
}

// SynctestNetConnHalf is one data flow in the connection created by synctestNetPipe.
// Each half contains a buffer. Writes to the half push to the buffer, and reads pull from it.
struct SynctestNetConnHalf {
    addr: net::Addr,
    rctx: DeadlineContext,
    wctx: DeadlineContext,
    lockr: Channel<struct {}>,
    lockw: Channel<struct {}>,
    lockrw: Channel<struct {}>,
    lockc: Channel<struct {}>,
    buf_max: integer,
    buf: bytes::Buffer,
    read_err: Error,
    write_err: Error,
}

function new_synctest_net_conn_half(addr: net::Addr) -> &SynctestNetConnHalf {
    let mutable h = &SynctestNetConnHalf {
        addr: addr,
        lockw: Channel<struct {}>::new(1),
        lockr: Channel<struct {}>::new(1),
        lockrw: Channel<struct {}>::new(1),
        lockc: Channel<struct {}>::new(1),
        buf_max: math::MAX_INT,
    }
    h.unlock()
    return h
}

function (h: &SynctestNetConnHalf).lock() {
    wait race {
        h.lockw.receive() => {
        }
        h.lockr.receive() => {
        }
        h.lockrw.receive() => {
        }
        h.lockc.receive() => {
        }
    }
}

function (mutable h: &SynctestNetConnHalf).unlock() {
    let can_read = h.read_err != nil or h.buf.len() > 0
    let can_write = h.write_err != nil or h.buf_max > h.buf.len()
    when {
        can_read and can_write => {
            h.lockrw.send(struct {})
        }
        can_read => {
            h.lockr.send(struct {})
        }
        can_write => {
            h.lockw.send(struct {})
        }
        _ => {
            h.lockc.send(struct {})
        }
    }
}

function (mutable h: &SynctestNetConnHalf).read_wait_and_lock() -> Error {
    wait race {
        h.lockr.receive() => {
            return nil
        }
        h.lockrw.receive() => {
            return nil
        }
        _ => {
        }
    }
    let ctx = h.rctx.context()
    wait race {
        h.lockr.receive() => {
            return nil
        }
        h.lockrw.receive() => {
            return nil
        }
        ctx.done().receive() => {
            return context::cause(ctx)
        }
    }
}

function (mutable h: &SynctestNetConnHalf).write_wait_and_lock() -> Error {
    wait race {
        h.lockw.receive() => {
            return nil
        }
        h.lockrw.receive() => {
            return nil
        }
        _ => {
        }
    }
    let ctx = h.wctx.context()
    wait race {
        h.lockw.receive() => {
            return nil
        }
        h.lockrw.receive() => {
            return nil
        }
        ctx.done().receive() => {
            return context::cause(ctx)
        }
    }
}

function (mutable h: &SynctestNetConnHalf).peek() -> [byte] {
    h.lock()
    defer h.unlock()
    return h.buf.bytes()
}

function (mutable h: &SynctestNetConnHalf).is_closed_by_peer() -> boolean {
    h.lock()
    defer h.unlock()
    return h.read_err != nil
}

function (mutable h: &SynctestNetConnHalf).read(b: [byte]) -> (integer, Error) {
    {
        let err = h.read_wait_and_lock()
        if err != nil {
            return (0, err)
        }
    }
    defer h.unlock()
    if h.buf.len() == 0 and h.read_err != nil {
        return (0, h.read_err)
    }
    return h.buf.read(b)
}

function (mutable h: &SynctestNetConnHalf).set_read_buffer_size(size: integer) {
    h.lock()
    defer h.unlock()
    h.buf_max = size
}

function (mutable h: &SynctestNetConnHalf).write(b: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    while n < b.length() {
        let (nn, err) = h.write_partial(b[n..])
        n += nn
        if err != nil {
            return (n, err)
        }
    }
    return (n, nil)
}

function (mutable h: &SynctestNetConnHalf).write_partial(mutable b: [byte]) -> (integer, Error) {
    {
        let err = h.write_wait_and_lock()
        if err != nil {
            return (0, err)
        }
    }
    defer h.unlock()
    if h.write_err != nil {
        return (0, h.write_err)
    }
    let write_max = h.buf_max - h.buf.len()
    if write_max < b.length() {
        b = b[..<write_max]
    }
    return h.buf.write(b)
}

function (mutable h: &SynctestNetConnHalf).set_read_error(err: Error) {
    h.lock()
    defer h.unlock()
    if h.read_err == nil {
        h.read_err = err
    }
}

function (mutable h: &SynctestNetConnHalf).set_write_error(err: Error) {
    h.lock()
    defer h.unlock()
    if h.write_err == nil {
        h.write_err = err
    }
}

// DeadlineContext converts a changeable deadline (as in net.Conn.SetDeadline) into a Context.
struct DeadlineContext {
    mu: sync::Mutex,
    ctx: context::Context,
    cancel: context::CancelCauseFunc,
    timer: &time::Timer,
}

// DeadlineContext.context returns a Context which expires when the deadline does.
function (mutable t: &DeadlineContext).context() -> context::Context {
    t.mu.lock()
    defer t.mu.unlock()
    if t.ctx == nil {
        (t.ctx, t.cancel) = context::with_cancel_cause(context::background())
    }
    return t.ctx
}

// DeadlineContext.set_deadline sets the current deadline.
function (mutable t: &DeadlineContext).set_deadline(deadline: time::Time) {
    t.mu.lock()
    defer t.mu.unlock()
    if t.ctx == nil or t.cancel == nil {
        (t.ctx, t.cancel) = context::with_cancel_cause(context::background())
    }
    if t.timer != nil {
        t.timer.stop()
    }
    if deadline.is_zero() {
        return
    }
    if not deadline.after(time::now()) {
        t.cancel(os::err_deadline_exceeded)
        t.cancel = nil
        return
    }
    if t.timer != nil {
        t.timer.reset(deadline.sub(time::now()))
        return
    }
    t.timer = time::after_func(deadline.sub(time::now()), function() {
        t.mu.lock()
        defer t.mu.unlock()
        t.cancel(os::err_deadline_exceeded)
        t.cancel = nil
    })
}

struct OneConnListener {
    ch: Channel<net::Conn>,
    err: Error,
    once: sync::Once,
    addr_field: net::Addr,
}

function new_one_conn_listener(conn: net::Conn) -> net::Listener {
    let ch = Channel<net::Conn>::new(1)
    ch.send(conn)
    return &OneConnListener { ch: ch }
}

export function (li: &OneConnListener).accept() -> (net::Conn, Error) {
    let c = li.ch.receive()
    if c == nil {
        return (nil, li.err)
    }
    return (c, nil)
}

export function (mutable li: &OneConnListener).close() -> Error {
    li.once.do(function() {
        li.err = errors::new("closed")
        li.ch.close()
    })
    return nil
}

export function (li: &OneConnListener).addr() -> net::Addr {
    return li.addr_field
}
