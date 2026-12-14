// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/nettest/packetconn.go
module nettest

import context
import errors
import internal.gate
import net
import os
import slices
import sync
import time

// A PacketNet is a group of communicating `PacketConn`s.
export struct PacketNet {
    mu: sync::Mutex,
    conns: {NetAddr: &PacketConn},
}

struct NetAddr {
    network: string,
    addr: string,
}

// new_packet_net returns a new PacketNet.
export function new_packet_net() -> &PacketNet {
    return &PacketNet { conns: ({NetAddr: &PacketConn})::new() }
}

// PacketNet.new_conn returns a new `PacketConn` listening on the given address.
// It returns an error if there is an existing listener on this address.
export function (mutable n: &PacketNet).new_conn(a: net::Addr) -> (&PacketConn, Error) {
    n.mu.lock()
    defer n.mu.unlock()
    let addr_key = NetAddr { network: a.network(), addr: a.string() }
    {
        let (_, ok) = n.conns[addr_key]
        if ok {
            return (nil, &net::OpError { op: "listen", net: "udp", addr: a, err: errors::new("address is in use") })
        }
    }
    let p = &PacketConn { gate: gate::new(false), addr: a, net: n }
    n.conns[addr_key] = p
    return (p, nil)
}

export struct PacketConn {
    gate: gate::Gate,
    queue: Queue<&Packet>,
    closed: boolean,
    read_err: Error,
    write_err: Error,
    close_err: Error,
    read_deadline: ConnDeadline,
    net: &PacketNet,
    addr: net::Addr,
}

struct Packet {
    b: [byte],
    src: net::Addr,
}

// PacketConn.read_from reads a packet from the connection, copying the payload into b.
export function (mutable p: &PacketConn).read_from(b: [byte]) -> (integer, net::Addr, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    p.gate.wait_and_lock(context::background())
    defer p.unlock()
    when {
        p.closed => {
            err = net::err_closed
        }
        p.read_deadline.expired => {
            err = os::err_deadline_exceeded
        }
        p.queue.len() == 0 and p.read_err != nil => {
            err = p.read_err
        }
    }
    if err != nil {
        return (0, nil, &net::OpError { op: "read", net: "udp", addr: p.addr, err: err })
    }
    let pkt = p.queue.pop()
    n = b.copy_from(pkt.b)
    return (n, pkt.src, nil)
}

// PacketConn.write_to writes a packet with payload b to addr.
// addr must be a `&net::UDPAddr`.
// WriteTo appends the packet to the recipient's receive buffer.
// If no recipient is listening on addr or if the recipient's
// receive buffer is full, the packet is silently discarded.
export function (mutable p: &PacketConn).write_to(b: [byte], addr: net::Addr) -> (integer, Error) {
    let mutable err: Error = nil
    p.gate.lock()
    when {
        p.closed => {
            err = net::err_closed
        }
        p.write_err != nil => {
            err = p.write_err
        }
    }
    p.unlock()
    if err != nil {
        return (0, &net::OpError { op: "write", net: "udp", source: p.addr, addr: addr, err: err })
    }
    p.net.mu.lock()
    let mutable dst = p.net.conns[NetAddr { network: addr.network(), addr: addr.string() }]
    p.net.mu.unlock()
    if dst == nil {
        return (b.length(), nil)
    }
    dst.lock()
    if not dst.closed {
        dst.queue.push(&Packet { b: slices::clone(b), src: p.addr })
    }
    dst.unlock()
    return (b.length(), nil)
}

// PacketConn.close closes the connection.
export function (mutable p: &PacketConn).close() -> Error {
    p.net.mu.lock()
    p.net.conns.remove(NetAddr { network: p.addr.network(), addr: p.addr.string() })
    p.net.mu.unlock()
    p.lock()
    defer p.unlock()
    let err = p.close_err
    p.closed = true
    p.read_err = net::err_closed
    p.write_err = net::err_closed
    p.close_err = net::err_closed
    if err != nil {
        return &net::OpError { op: "close", net: "udp", addr: p.addr, err: err }
    }
    return err
}

// PacketConn.local_addr returns the (fake) local network address.
export function (mutable p: &PacketConn).local_addr() -> net::Addr {
    p.lock()
    defer p.unlock()
    return p.addr
}

// SetReadDeadline sets the read deadline for the connection.
// PacketConns have no write deadline.
export function (mutable p: &PacketConn).set_deadline(t: time::Time) -> Error {
    return p.set_read_deadline(t)
}

// PacketConn.set_read_deadline sets the read deadline for the connection.
export function (mutable p: &PacketConn).set_read_deadline(t: time::Time) -> Error {
    p.read_deadline.set_deadline(p, t)
    return nil
}

// PacketConn.set_write_deadline has no effect.
// Writes to PacketConns never block.
export function (p: &PacketConn).set_write_deadline(t: time::Time) -> Error {
    return nil
}

// PacketConn.set_read_error causes any currently blocked and future ReadFrom calls to return
// a net.OpError wrapping err. It does not affect the other half of the connection.
// Reads will return any buffered data before returning the error,
// including data written after the error is set.
// A nil error restores the usual behavior.
export function (mutable c: &PacketConn).set_read_error(err: Error) {
    c.lock()
    defer c.unlock()
    c.read_err = err
}

// PacketConn.set_write_error causes any currently blocked and future WriteTo calls to return
// a net.OpError wrapping err. It does not affect the other half of the connection.
// Writes will not write data while an error is set.
// A nil error restores the usual behavior.
export function (mutable c: &PacketConn).set_write_error(err: Error) {
    c.lock()
    defer c.unlock()
    c.write_err = err
}

// PacketConn.set_close_error sets the error returned by Close.
// Close still closes the connection.
// A nil error restores the usual behavior.
export function (mutable c: &PacketConn).set_close_error(err: Error) {
    c.lock()
    defer c.unlock()
    c.close_err = err
}

// PacketConn.can_read reports whether [ReadFrom] can return at least one byte or an error.
// If [ReadFrom] would block, CanRead returns false.
export function (mutable p: &PacketConn).can_read() -> boolean {
    p.lock()
    defer p.unlock()
    return p.can_read_locked()
}

function (mutable p: &PacketConn).can_read_locked() -> boolean {
    return p.queue.len() > 0 or p.read_deadline.expired or p.closed or p.read_err != nil
}

// PacketConn.is_closed reports whether the connection has been closed.
export function (mutable p: &PacketConn).is_closed() -> boolean {
    p.lock()
    defer p.unlock()
    return p.closed
}

function (mutable p: &PacketConn).lock() {
    p.gate.lock()
}

function (mutable p: &PacketConn).unlock() {
    p.gate.unlock(p.can_read_locked())
}
