// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/nettest/listener_test.go
module nettest_test

import errors
import internal.nettest
import io
import net
import net.netip
import slices
import testing
import testing.synctest

export function test_listener_new_conn(t: &testing::T) {
    synctest::test(t, function(mutable t: &testing::T) {
        let mutable li = nettest::new_listener()
        defer li.close()
        let want = ["a", "b", "c"]
        for i in 0..<want.length() {
            concurrently { function() {
                let mutable conn = li.new_conn()
                defer conn.close()
                let (n, err) = conn.write(want[i] as [byte])
                if n != want[i].length() or err != nil {
                    t.common.errorf("conn%v.Write() = %v, %v; want %v, nil", i, n, err, want[i].length())
                }
            }() }
        }
        let mutable got = ([string])::with_length(want.length())
        for i in 0..<want.length() {
            concurrently { function() {
                let (conn, mutable err) = li.accept()
                if err != nil {
                    t.common.errorf("li.Accept() = %v", err)
                }
                let mutable b: [byte] = nil
                (b, err) = io::read_all(conn)
                if err != nil {
                    t.common.errorf("io.ReadAll(conn%v) = %v", i, err)
                }
                got[i] = b as string
            }() }
        }
        synctest::wait()
        slices::sort(got)
        slices::sort(want)
        if not slices::equal(got, want) {
            t.common.errorf("connections read %v; want %q", got, want)
        }
    })
}

export function test_listener_interrupt_accept(t: &testing::T) {
    synctest::test(t, function(mutable t: &testing::T) {
        let mutable li = nettest::new_listener()
        let mutable accept_err: Error = nil
        concurrently { function() {
            (_, accept_err) = li.accept()
        }() }
        synctest::wait()
        if accept_err != nil {
            t.common.fatalf("li.Accept() = %v, want still running before close", accept_err)
        }
        li.close()
        synctest::wait()
        if not errors::is(accept_err, net::err_closed) {
            t.common.fatalf("li.Accept() = %v, want ErrClosed", accept_err)
        }
    })
}

export function test_listener_addresses(t: &testing::T) {
    synctest::test(t, function(mutable t: &testing::T) {
        let srvaddr = netip::must_parse_addr_port("10.0.0.1:80")
        let cliaddr = netip::must_parse_addr_port("10.0.0.2:1234")
        let mutable li = nettest::new_listener()
        defer li.close()
        li.set_addr(net::tcp_addr_from_addr_port(srvaddr))
        {
            let got = (assert_as<&net::TCPAddr>(li.addr())).addr_port()
            let want = srvaddr
            if got != want {
                t.common.errorf("li.Addr() = %v, want %v", got, want)
            }
        }
        let mutable cli = li.new_conn_config(function(mutable conn: &nettest::Conn) {
            conn.set_local_addr(net::tcp_addr_from_addr_port(cliaddr))
        })
        let (srvc, err) = li.accept()
        if err != nil {
            t.common.fatalf("li.Accept() = %v", err)
        }
        let mutable srv = assert_as<&nettest::Conn>(srvc)
        if cli.peer() != srv {
            t.common.errorf("cli.Peer() != srv; should be the same")
        }
        if srv.peer() != cli {
            t.common.errorf("cli.Peer() != srv; should be the same")
        }
        {
            let got = (assert_as<&net::TCPAddr>(cli.local_addr())).addr_port()
            let want = cliaddr
            if got != want {
                t.common.errorf("cli.LocalAddr() = %v, want %v", got, want)
            }
        }
        {
            let got = (assert_as<&net::TCPAddr>(cli.remote_addr())).addr_port()
            let want = srvaddr
            if got != want {
                t.common.errorf("cli.LocalAddr() = %v, want %v", got, want)
            }
        }
        {
            let got = (assert_as<&net::TCPAddr>(srv.local_addr())).addr_port()
            let want = srvaddr
            if got != want {
                t.common.errorf("srv.LocalAddr() = %v, want %v", got, want)
            }
        }
        {
            let got = (assert_as<&net::TCPAddr>(srv.remote_addr())).addr_port()
            let want = cliaddr
            if got != want {
                t.common.errorf("cli.LocalAddr() = %v, want %v", got, want)
            }
        }
    })
}

function want_listener_accept(mutable t: &testing::T, mutable li: &nettest::Listener, want: &nettest::Conn) {
    t.common.helper()
    let (got, err) = li.accept()
    if err != nil {
        t.common.fatalf("li.Accept() = %v, want conn", err)
    }
    if got != want {
        t.common.fatalf("li.Accept() returned unexpected conn")
    }
}

function want_listener_accept_err(mutable t: &testing::T, mutable li: &nettest::Listener, want: Error) {
    t.common.helper()
    let (got, err) = li.accept()
    if got != nil or not is_op_error(err, want) {
        t.common.fatalf("li.Accept() = %p, %v; want nil, OpError{Err: %q}", got, err, want)
    }
}

function want_listener_accept_blocked(mutable t: &testing::T, mutable li: &nettest::Listener) {
    let cancel_err = errors::new("cancel")
    let mutable done = false
    concurrently { function() {
        let (got, err) = li.accept()
        if got != nil or not errors::is(err, cancel_err) {
            t.common.errorf("li.Accept = %p, %v; want nil, cancelErr", got, err)
        }
        done = true
    }() }
    synctest::wait()
    if done {
        t.common.fatalf("Accept unexpectedly returned before canceling")
    }
    li.set_accept_error(cancel_err)
    synctest::wait()
    li.set_accept_error(nil)
    if not done {
        t.common.fatalf("Accept unexpectedly did not return after canceling")
    }
}

export function test_listener_set_accept_error(t: &testing::T) {
    synctest::test(t, function(t: &testing::T) {
        let accept_err = errors::new("accept error")
        let mutable li = nettest::new_listener()
        defer li.close()
        li.set_accept_error(accept_err)
        let mutable c1 = li.new_conn()
        want_listener_accept(t, li, c1.peer())
        want_listener_accept_err(t, li, accept_err)
        let mutable c2 = li.new_conn()
        want_listener_accept(t, li, c2.peer())
        want_listener_accept_err(t, li, accept_err)
        li.set_accept_error(nil)
        want_listener_accept_blocked(t, li)
        li.set_accept_error(accept_err)
        li.close()
        want_listener_accept_err(t, li, net::err_closed)
    })
}

export function test_listener_set_close_error(t: &testing::T) {
    synctest::test(t, function(mutable t: &testing::T) {
        let mutable li = nettest::new_listener()
        let close_err = errors::new("close error")
        li.set_close_error(close_err)
        {
            let err = li.close()
            if not is_op_error(err, close_err) {
                t.common.fatalf("li.Close() = %v; want OpError wrapping accept error", err)
            }
        }
        {
            let err = li.close()
            if not is_op_error(err, net::err_closed) {
                t.common.fatalf("li.Close() = %v; want OpError wrapping net.ErrClosed", err)
            }
        }
    })
}
