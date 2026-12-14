// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/nettest/listener.go
module nettest

import context
import internal.gate
import net
import net.netip

// Listener is an in-memory test implementation of net.Listener.
export struct Listener {
    gate: gate::Gate,
    queue: Queue<&Conn>,
    closed: boolean,
    accept_err: Error,
    close_err: Error,
    addr_field: net::Addr,
    nextaddr: netip::AddrPort,
}

// new_listener returns a new Listener.
export function new_listener() -> &Listener {
    return &Listener { gate: gate::new(false), addr_field: net::tcp_addr_from_addr_port(netip::must_parse_addr_port("192.0.2.1:1000")), nextaddr: netip::must_parse_addr_port("192.0.2.1:10001") }
}

// Listener.close closes the listener.
// Any blocked Accept operations will be unblocked and return errors.
export function (mutable li: &Listener).close() -> Error {
    li.lock()
    defer li.unlock()
    let err = li.close_err
    li.closed = true
    li.accept_err = net::err_closed
    li.close_err = net::err_closed
    if err != nil {
        return &net::OpError { op: "close", net: "tcp", addr: li.addr_field, err: err }
    }
    return err
}

// Listener.addr returns the listener's network address.
// The address is always a *net.TCPAddr.
export function (mutable li: &Listener).addr() -> net::Addr {
    li.lock()
    defer li.unlock()
    return li.addr_field
}

// Listener.set_addr sets the listener's network address.
export function (mutable li: &Listener).set_addr(addr: net::Addr) {
    li.lock()
    defer li.unlock()
    li.addr_field = addr
}

// Listener.new_conn returns a new connection to the listener.
// Accept will return the other side of the conn.
export function (mutable li: &Listener).new_conn() -> &Conn {
    return li.new_conn_config(function(_: &Conn) {
    })
}

// Listener.new_conn_config returns a new connection to the listener.
// The function f is called with the new client connection.
// After f returns, Accept will return the other side of the connection.
// For example, to create a connection from a specific IP address:
// conn := li.NewConnConfig(func(conn *nettest.Conn) {
// conn.SetLocalAddr(net.TCPAddrFromAddrPort(netip.MustParseAddrPort("10.0.0.1:1234")))
// })
export function (mutable li: &Listener).new_conn_config(f: (&Conn) -> unit) -> &Conn {
    li.lock()
    defer li.unlock()
    let (cli, srv) = new_conn_pair_inner(net::tcp_addr_from_addr_port(li.nextaddr), li.addr_field)
    li.nextaddr = netip::addr_port_from(li.nextaddr.addr(), li.nextaddr.port() + 1)
    f(cli)
    li.queue.push(srv)
    return cli
}

// Listener.accept waits for and returns the next connection to the listener.
// The connections returned by Accept are always `&Conn`s.
export function (mutable li: &Listener).accept() -> (net::Conn, Error) {
    li.gate.wait_and_lock(context::background())
    defer li.unlock()
    if li.accept_err != nil and li.queue.len() == 0 {
        return (nil, &net::OpError { op: "accept", net: "tcp", addr: li.addr_field, err: li.accept_err })
    }
    return (li.queue.pop(), nil)
}

// Listener.set_accept_error causes any currently blocked and future Accept calls to return
// a net.OpError wrapping err.
// Accept will return any available connections before returning the error,
// including connections created after the error is set.
// A nil error restores the usual behavior.
export function (mutable li: &Listener).set_accept_error(err: Error) {
    li.gate.lock()
    defer li.unlock()
    if not li.closed {
        li.accept_err = err
    }
}

// Listener.set_close_error sets the error returned by Close.
// Close still closes the listener.
// A nil error restores the usual behavior.
export function (mutable li: &Listener).set_close_error(err: Error) {
    li.gate.lock()
    defer li.unlock()
    if not li.closed {
        li.close_err = err
    }
}

function (mutable li: &Listener).lock() {
    li.gate.lock()
}

function (mutable li: &Listener).unlock() {
    li.gate.unlock(li.accept_err != nil or li.queue.len() > 0)
}
