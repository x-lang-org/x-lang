// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/nettest/conn.go
module nettest

import bytes
import errors
import io
import math
import net
import net.netip
import os
import time

// Conn is an in-memory test implementation of net.Conn.
export struct Conn {
    r: &ConnHalf,
    w: &ConnHalf,
    peer_field: &Conn,
}

// new_conn_pair returns a pair of connected Conns.
export function new_conn_pair() -> (&Conn, &Conn) {
    return new_conn_pair_inner(net::tcp_addr_from_addr_port(netip::must_parse_addr_port("192.0.2.1:10000")), net::tcp_addr_from_addr_port(netip::must_parse_addr_port("192.0.2.1:10001")))
}

function new_conn_pair_inner(addr1: net::Addr, addr2: net::Addr) -> (&Conn, &Conn) {
    let h1 = new_conn_half(addr1)
    let h2 = new_conn_half(addr2)
    let mutable c1 = &Conn { r: h1, w: h2 }
    let mutable c2 = &Conn { r: h2, w: h1 }
    c1.peer_field = c2
    c2.peer_field = c1
    c1.set_read_buffer_size(-1)
    c2.set_read_buffer_size(-1)
    return (c1, c2)
}

// Conn.peer returns the other end of the connection.
export function (c: &Conn).peer() -> &Conn {
    return c.peer_field
}

// Conn.read reads data from the connection.
export function (mutable c: &Conn).read(b: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    (n, err) = c.r.read(b)
    if err != nil and err != io::eof {
        err = &net::OpError { op: "read", net: "tcp", source: c.remote_addr(), addr: c.local_addr(), err: err }
    }
    return (n, err)
}

// Conn.can_read reports whether Read can proceed without blocking.
export function (mutable c: &Conn).can_read() -> boolean {
    return c.r.can_read()
}

// Conn.write writes data to the connection.
export function (mutable c: &Conn).write(b: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    (n, err) = c.w.write(b)
    if err != nil {
        err = &net::OpError { op: "write", net: "tcp", source: c.local_addr(), addr: c.remote_addr(), err: err }
    }
    return (n, err)
}

// Conn.is_closed reports whether the connection has been closed.
// A connection is closed if [CloseRead] and [CloseWrite] are both called,
// or if [Close] is called.
// To identify when the other side of the Conn has been closed,
// use Conn.Peer().IsClosed().
export function (mutable c: &Conn).is_closed() -> boolean {
    c.r.lock()
    let read_closed = c.r.read_closed
    c.r.unlock()
    c.w.lock()
    let write_closed = c.w.write_closed
    c.w.unlock()
    return read_closed and write_closed
}

let err_closed_by_peer = errors::new("connection closed by peer")

// Conn.close_read shuts down the reading side of the connection.
export function (mutable c: &Conn).close_read() -> Error {
    c.r.lock()
    defer c.r.unlock()
    c.r.buf.reset()
    c.r.read_closed = true
    return nil
}

// Conn.close_write shuts down the writing side of the connection.
export function (mutable c: &Conn).close_write() -> Error {
    c.w.lock()
    defer c.w.unlock()
    c.w.write_closed = true
    return nil
}

// Conn.close closes the connection.
export function (mutable c: &Conn).close() -> Error {
    c.r.lock()
    let read_closed = c.r.read_closed
    c.r.buf.reset()
    c.r.read_closed = true
    let mutable err = c.r.close_err
    c.r.unlock()
    c.w.lock()
    let write_closed = c.w.write_closed
    c.w.write_closed = true
    c.w.unlock()
    if read_closed and write_closed {
        err = net::err_closed
    }
    if err != nil {
        err = &net::OpError { op: "close", net: "tcp", addr: c.local_addr(), err: err }
    }
    return err
}

// Conn.set_close_error sets the error returned by Close.
// Close still closes the connection.
// A nil error restores the usual behavior.
export function (mutable c: &Conn).set_close_error(err: Error) {
    c.r.lock()
    c.r.close_err = err
    c.r.unlock()
}

// Conn.local_addr returns the (fake) local network address.
export function (mutable c: &Conn).local_addr() -> net::Addr {
    c.r.lock()
    defer c.r.unlock()
    return c.r.addr
}

// Conn.set_local_addr sets the local address.
// To set the remote address, set the local address of Conn's peer.
export function (mutable c: &Conn).set_local_addr(addr: net::Addr) {
    c.r.lock()
    defer c.r.unlock()
    c.r.addr = addr
}

// LocalAddr returns the (fake) remote network address.
export function (mutable c: &Conn).remote_addr() -> net::Addr {
    c.r.lock()
    defer c.r.unlock()
    return c.w.addr
}

// Conn.set_deadline sets the read and write deadlines for the connection.
export function (mutable c: &Conn).set_deadline(t: time::Time) -> Error {
    c.set_read_deadline(t)
    c.set_write_deadline(t)
    return nil
}

// Conn.set_read_deadline sets the read deadline for the connection.
export function (mutable c: &Conn).set_read_deadline(t: time::Time) -> Error {
    c.r.read_deadline.set_deadline(c.r, t)
    return nil
}

// Conn.set_write_deadline sets the write deadline for the connection.
export function (mutable c: &Conn).set_write_deadline(t: time::Time) -> Error {
    c.w.write_deadline.set_deadline(c.w, t)
    return nil
}

// Conn.set_read_buffer_size sets the connection's read buffer.
// Writes to the other end of the connection will block so long as the buffer is full.
// Setting the size to 0 blocks all writes until the size is increased.
export function (mutable c: &Conn).set_read_buffer_size(mutable size: integer) {
    if size < 0 {
        size = math::MAX_INT
    }
    c.r.set_buffer_size(size)
}

// Conn.set_read_error causes any currently blocked and future Read calls to return
// a net.OpError wrapping err. It does not affect the other half of the connection.
// Reads will return any buffered data before returning the error,
// including data written after the error is set and io.EOF after the other end is closed.
// A nil error restores the usual behavior.
export function (mutable c: &Conn).set_read_error(err: Error) {
    c.r.lock()
    defer c.r.unlock()
    c.r.read_err = err
}

// Conn.set_write_error causes any currently blocked and future Write calls to return
// a net.OpError wrapping err. It does not affect the other half of the connection.
// Writes will not write data to the connection buffer while an error is set.
// A nil error restores the usual behavior.
export function (mutable c: &Conn).set_write_error(err: Error) {
    c.w.lock()
    defer c.w.unlock()
    c.w.write_err = err
}

// ConnHalf is one direction data flow in a Conn.
// The connHalf contains a buffer.
// Writes to the connHalf push to the buffer and reads pull from it.
struct ConnHalf {
    addr: net::Addr,
    lockr: Channel<struct {}>,
    lockw: Channel<struct {}>,
    lockrw: Channel<struct {}>,
    lockc: Channel<struct {}>,
    read_deadline: ConnDeadline,
    write_deadline: ConnDeadline,
    buf_max: integer,
    buf: bytes::Buffer,
    read_closed: boolean,
    write_closed: boolean,
    read_err: Error,
    write_err: Error,
    close_err: Error,
}

function new_conn_half(addr: net::Addr) -> &ConnHalf {
    let mutable h = &ConnHalf {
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

// ConnHalf.lock locks h.
function (h: &ConnHalf).lock() {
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

// ConnHalf.unlock unlocks h.
function (mutable h: &ConnHalf).unlock() {
    let can_read = h.can_read_locked()
    let can_write = h.can_write_locked()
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

function (mutable h: &ConnHalf).can_read() -> boolean {
    h.lock()
    defer h.unlock()
    return h.can_read_locked()
}

function (mutable h: &ConnHalf).can_read_locked() -> boolean {
    return h.read_err != nil or h.read_deadline.expired or h.buf.len() > 0 or h.read_closed or h.write_closed
}

function (mutable h: &ConnHalf).can_write_locked() -> boolean {
    return h.write_err != nil or h.write_deadline.expired or h.buf_max > h.buf.len() or h.read_closed or h.write_closed
}

// ConnHalf.wait_and_lock_for_read waits until h is readable and locks it.
function (h: &ConnHalf).wait_and_lock_for_read() {
    wait race {
        h.lockr.receive() => {
        }
        h.lockrw.receive() => {
        }
    }
}

// ConnHalf.wait_and_lock_for_write waits until h is writable and locks it.
function (h: &ConnHalf).wait_and_lock_for_write() {
    wait race {
        h.lockw.receive() => {
        }
        h.lockrw.receive() => {
        }
    }
}

function (mutable h: &ConnHalf).read(b: [byte]) -> (integer, Error) {
    h.wait_and_lock_for_read()
    defer h.unlock()
    if h.read_closed {
        return (0, net::err_closed)
    }
    if h.read_deadline.expired {
        return (0, os::err_deadline_exceeded)
    }
    if h.buf.len() > 0 {
        return h.buf.read(b)
    }
    if h.write_closed {
        return (0, io::eof)
    }
    return (0, h.read_err)
}

function (mutable h: &ConnHalf).set_buffer_size(size: integer) {
    h.lock()
    defer h.unlock()
    h.buf_max = size
}

function (mutable h: &ConnHalf).write(b: [byte]) -> (integer, Error) {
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

function (mutable h: &ConnHalf).write_partial(mutable b: [byte]) -> (integer, Error) {
    h.wait_and_lock_for_write()
    defer h.unlock()
    if h.write_closed {
        return (0, net::err_closed)
    }
    if h.write_deadline.expired {
        return (0, os::err_deadline_exceeded)
    }
    if h.read_closed {
        return (0, err_closed_by_peer)
    }
    if h.write_err != nil {
        return (0, h.write_err)
    }
    let write_max = h.buf_max - h.buf.len()
    if write_max < b.length() {
        b = b[..<write_max]
    }
    return h.buf.write(b)
}

struct ConnDeadline {
    timer: &time::Timer,
    expired: boolean,
}

interface Locker {
    private function lock()
    private function unlock()
}

function (mutable d: &ConnDeadline).set_deadline(mu: Locker, t: time::Time) {
    mu.lock()
    defer mu.unlock()
    if d.timer != nil {
        d.timer.stop()
        d.timer = nil
    }
    if t.is_zero() {
        d.expired = false
        return
    }
    let expiry = time::until(t)
    if expiry <= 0 {
        d.expired = true
        return
    }
    d.expired = false
    let mutable timer: &time::Timer = nil
    timer = time::after_func(expiry, function() {
        mu.lock()
        defer mu.unlock()
        if d.timer == timer {
            d.timer = nil
            d.expired = true
        }
    })
    d.timer = timer
}
