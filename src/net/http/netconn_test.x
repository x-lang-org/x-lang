// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/netconn_test.go
module http_test

import bytes
import context
import internal.synctest
import io
import math
import net
import net.netip
import os
import sync
import time

function fake_net_listen() -> &FakeNetListener {
    let li = &FakeNetListener {
        setc: Channel<struct {}>::new(1),
        unsetc: Channel<struct {}>::new(1),
        addr_field: netip::must_parse_addr_port("127.0.0.1:8000"),
        loc_port: 10000,
    }
    li.unsetc.send(struct {})
    return li
}

struct FakeNetListener {
    setc: Channel<struct {}>,
    unsetc: Channel<struct {}>,
    queue: [net::Conn],
    closed: boolean,
    addr_field: netip::AddrPort,
    loc_port: uint16,
    on_dial: () -> unit,
    on_close: (&FakeNetConn) -> unit,
    track_conns: boolean,
    conns: [&FakeNetConn],
}

function (li: &FakeNetListener).lock() {
    wait race {
        li.setc.receive() => {
        }
        li.unsetc.receive() => {
        }
    }
}

function (li: &FakeNetListener).unlock() {
    if li.closed or li.queue.length() > 0 {
        li.setc.send(struct {})
    } else {
        li.unsetc.send(struct {})
    }
}

function (mutable li: &FakeNetListener).connect() -> &FakeNetConn {
    if li.on_dial != nil {
        li.on_dial()
    }
    li.lock()
    defer li.unlock()
    let loc_addr = netip::addr_port_from(netip::addr_from4(([byte; 4]) { 127, 0, 0, 1 }), li.loc_port)
    li.loc_port += 1
    let (mutable c0, mutable c1) = fake_net_pipe(li.addr_field, loc_addr)
    c0.on_close = li.on_close
    c1.on_close = li.on_close
    li.queue = li.queue.appending(c0)
    if li.track_conns {
        li.conns = li.conns.appending(c0)
    }
    return c1
}

export function (mutable li: &FakeNetListener).accept() -> (net::Conn, Error) {
    li.setc.receive()
    defer li.unlock()
    if li.closed {
        return (nil, net::err_closed)
    }
    let c = li.queue[0]
    li.queue = li.queue[1..]
    return (c, nil)
}

export function (mutable li: &FakeNetListener).close() -> Error {
    li.lock()
    defer li.unlock()
    li.closed = true
    return nil
}

export function (li: &FakeNetListener).addr() -> net::Addr {
    return net::tcp_addr_from_addr_port(li.addr_field)
}

// fake_net_pipe creates an in-memory, full duplex network connection.
// Unlike net.Pipe, the connection is not synchronous.
// Writes are made to a buffer, and return immediately.
// By default, the buffer size is unlimited.
function fake_net_pipe(s1ap: netip::AddrPort, s2ap: netip::AddrPort) -> (&FakeNetConn, &FakeNetConn) {
    let s1addr = net::tcp_addr_from_addr_port(s1ap)
    let s2addr = net::tcp_addr_from_addr_port(s2ap)
    let s1 = new_synctest_net_conn_half(s1addr)
    let s2 = new_synctest_net_conn_half(s2addr)
    let mutable c1 = &FakeNetConn { loc: s1, rem: s2 }
    let mutable c2 = &FakeNetConn { loc: s2, rem: s1 }
    c1.peer = c2
    c2.peer = c1
    return (c1, c2)
}

// A fakeNetConn is one endpoint of the connection created by fakeNetPipe.
struct FakeNetConn {
    loc: &FakeNetConnHalf,
    rem: &FakeNetConnHalf,
    auto_wait: boolean,
    peer: &FakeNetConn,
    on_close: (&FakeNetConn) -> unit,
}

// FakeNetConn.read reads data from the connection.
export function (mutable c: &FakeNetConn).read(b: [byte]) -> (integer, Error) {
    if c.auto_wait {
        synctest::wait()
    }
    return c.loc.read(b)
}

// FakeNetConn.peek returns the available unread read buffer,
// without consuming its contents.
export function (mutable c: &FakeNetConn).peek() -> [byte] {
    if c.auto_wait {
        synctest::wait()
    }
    return c.loc.peek()
}

// FakeNetConn.write writes data to the connection.
export function (mutable c: &FakeNetConn).write(b: [byte]) -> (integer, Error) {
    if c.auto_wait {
        defer synctest::wait()
    }
    return c.rem.write(b)
}

// IsClosed reports whether the peer has closed its end of the connection.
export function (mutable c: &FakeNetConn).is_closed_by_peer() -> boolean {
    if c.auto_wait {
        synctest::wait()
    }
    c.rem.lock()
    defer c.rem.unlock()
    return c.rem.read_err == net::err_closed
}

// FakeNetConn.close closes the connection.
export function (mutable c: &FakeNetConn).close() -> Error {
    if c.on_close != nil {
        c.on_close(c)
    }
    c.loc.lock()
    c.loc.write_err = net::err_closed
    c.loc.read_err = net::err_closed
    c.loc.buf.reset()
    c.loc.unlock()
    c.rem.lock()
    if c.rem.read_err == nil {
        c.rem.read_err = io::eof
    }
    c.rem.write_err = net::err_closed
    c.rem.unlock()
    if c.auto_wait {
        synctest::wait()
    }
    return nil
}

// FakeNetConn.local_addr returns the (fake) local network address.
export function (c: &FakeNetConn).local_addr() -> net::Addr {
    return c.loc.addr
}

// LocalAddr returns the (fake) remote network address.
export function (c: &FakeNetConn).remote_addr() -> net::Addr {
    return c.rem.addr
}

// FakeNetConn.set_deadline sets the read and write deadlines for the connection.
export function (mutable c: &FakeNetConn).set_deadline(t: time::Time) -> Error {
    c.set_read_deadline(t)
    c.set_write_deadline(t)
    return nil
}

// FakeNetConn.set_read_deadline sets the read deadline for the connection.
export function (mutable c: &FakeNetConn).set_read_deadline(t: time::Time) -> Error {
    c.loc.rctx.set_deadline(t)
    return nil
}

// FakeNetConn.set_write_deadline sets the write deadline for the connection.
export function (mutable c: &FakeNetConn).set_write_deadline(t: time::Time) -> Error {
    c.rem.wctx.set_deadline(t)
    return nil
}

// FakeNetConn.set_read_buffer_size sets the read buffer limit for the connection.
// Writes by the peer will block so long as the buffer is full.
export function (mutable c: &FakeNetConn).set_read_buffer_size(size: integer) {
    c.loc.set_read_buffer_size(size)
}

// FakeNetConnHalf is one data flow in the connection created by fakeNetPipe.
// Each half contains a buffer. Writes to the half push to the buffer, and reads pull from it.
struct FakeNetConnHalf {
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

function new_synctest_net_conn_half(addr: net::Addr) -> &FakeNetConnHalf {
    let mutable h = &FakeNetConnHalf {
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

// FakeNetConnHalf.lock locks h.
function (h: &FakeNetConnHalf).lock() {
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

// h unlocks h.
function (mutable h: &FakeNetConnHalf).unlock() {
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

// FakeNetConnHalf.wait_and_lock_for_read waits until h is readable and locks it.
function (mutable h: &FakeNetConnHalf).wait_and_lock_for_read() -> Error {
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

// FakeNetConnHalf.wait_and_lock_for_write waits until h is writable and locks it.
function (mutable h: &FakeNetConnHalf).wait_and_lock_for_write() -> Error {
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

function (mutable h: &FakeNetConnHalf).peek() -> [byte] {
    h.lock()
    defer h.unlock()
    return h.buf.bytes()
}

function (mutable h: &FakeNetConnHalf).read(b: [byte]) -> (integer, Error) {
    {
        let err = h.wait_and_lock_for_read()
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

function (mutable h: &FakeNetConnHalf).set_read_buffer_size(size: integer) {
    h.lock()
    defer h.unlock()
    h.buf_max = size
}

function (mutable h: &FakeNetConnHalf).write(b: [byte]) -> (integer, Error) {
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

function (mutable h: &FakeNetConnHalf).write_partial(mutable b: [byte]) -> (integer, Error) {
    {
        let err = h.wait_and_lock_for_write()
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
    let now = time::now()
    if not deadline.after(now) {
        t.cancel(os::err_deadline_exceeded)
        t.cancel = nil
        return
    }
    if t.timer != nil {
        t.timer.reset(deadline.sub(now))
        return
    }
    t.timer = time::after_func(deadline.sub(now), function() {
        t.mu.lock()
        defer t.mu.unlock()
        t.cancel(os::err_deadline_exceeded)
        t.cancel = nil
    })
}
