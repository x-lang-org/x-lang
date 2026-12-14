// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/net_test.go
module net

import errors
import fmt
import io
import net.internal.socktest
import os
import runtime
import sync
import testing
import time
import net.netip

export function test_close_read(mutable t: &testing::T) {
    when runtime::GOOS is {
        "plan9" => {
            t.common.skipf("not supported on %s", runtime::GOOS)
        }
    }
    t.parallel()
    for network in ["tcp", "unix", "unixpacket"] {
        t.run(network, function(mutable t: &testing::T) {
            if not testable_network(network) {
                t.common.skipf("network %s is not testable on the current platform", network)
            }
            t.parallel()
            let ln = new_local_listener(t, network)
            when network is {
                "unix" | "unixpacket" => {
                    defer os::remove(ln.addr().string())
                }
            }
            defer ln.close()
            let (c, mutable err) = dial(ln.addr().network(), ln.addr().string())
            if err != nil {
                t.common.fatal(err)
            }
            when network is {
                "unix" | "unixpacket" => {
                    defer os::remove(c.local_addr().string())
                }
            }
            defer c.close()
            when c is {
                &TCPConn as c => {
                    err = c.close_read()
                }
                &UnixConn as c => {
                    err = c.close_read()
                }
            }
            if err != nil {
                {
                    let perr = parse_close_error(err, true)
                    if perr != nil {
                        t.common.error(perr)
                    }
                }
                t.common.fatal(err)
            }
            let b: [byte; 1] = ([byte; 1])::zero()
            let mutable n: integer = 0
            (n, err) = c.read(b[..])
            if n != 0 or err == nil {
                t.common.fatalf("got (%d, %v); want (0, error)", n, err)
            }
        })
    }
}

export function test_close_write(mutable t: &testing::T) {
    when runtime::GOOS is {
        "plan9" => {
            t.common.skipf("not supported on %s", runtime::GOOS)
        }
    }
    t.parallel()
    let (mutable deadline, _) = t.deadline()
    if not deadline.is_zero() {
        deadline = deadline.add(-time::until(deadline) / 10)
    }
    for network in ["tcp", "unix", "unixpacket"] {
        t.run(network, function(mutable t: &testing::T) {
            if not testable_network(network) {
                t.common.skipf("network %s is not testable on the current platform", network)
            }
            t.parallel()
            let handler = function(ls: &LocalServer, ln: Listener) {
                let (c, mutable err) = ln.accept()
                if err != nil {
                    t.common.error(err)
                    return
                }
                if runtime::GOOS == "windows" or (runtime::GOOS == "darwin" and runtime::GOARCH == "arm64") {
                    time::sleep(10 * time::MILLISECOND)
                }
                if not deadline.is_zero() {
                    c.set_deadline(deadline)
                }
                defer c.close()
                let b: [byte; 1] = ([byte; 1])::zero()
                let mutable n: integer = 0
                (n, err) = c.read(b[..])
                if n != 0 or err != io::eof {
                    t.common.errorf("got (%d, %v); want (0, io.EOF)", n, err)
                    return
                }
                when c is {
                    &TCPConn as c => {
                        err = c.close_write()
                    }
                    &UnixConn as c => {
                        err = c.close_write()
                    }
                }
                if err != nil {
                    {
                        let perr = parse_close_error(err, true)
                        if perr != nil {
                            t.common.error(perr)
                        }
                    }
                    t.common.error(err)
                    return
                }
                (n, err) = c.write(b[..])
                if err == nil {
                    t.common.errorf("got (%d, %v); want (any, error)", n, err)
                    return
                }
            }
            let mutable ls = new_local_server(t, network)
            defer ls.teardown()
            {
                let err = ls.buildup(handler)
                if err != nil {
                    t.common.fatal(err)
                }
            }
            let (c, mutable err) = dial(ls.listener.addr().network(), ls.listener.addr().string())
            if err != nil {
                t.common.fatal(err)
            }
            if not deadline.is_zero() {
                c.set_deadline(deadline)
            }
            when network is {
                "unix" | "unixpacket" => {
                    defer os::remove(c.local_addr().string())
                }
            }
            defer c.close()
            when c is {
                &TCPConn as c => {
                    err = c.close_write()
                }
                &UnixConn as c => {
                    err = c.close_write()
                }
            }
            if err != nil {
                {
                    let perr = parse_close_error(err, true)
                    if perr != nil {
                        t.common.error(perr)
                    }
                }
                t.common.fatal(err)
            }
            let b: [byte; 1] = ([byte; 1])::zero()
            let mutable n: integer = 0
            (n, err) = c.read(b[..])
            if n != 0 or err != io::eof {
                t.common.fatalf("got (%d, %v); want (0, io.EOF)", n, err)
            }
            (n, err) = c.write(b[..])
            if err == nil {
                t.common.fatalf("got (%d, %v); want (any, error)", n, err)
            }
        })
    }
}

export function test_conn_close(mutable t: &testing::T) {
    t.parallel()
    for network in ["tcp", "unix", "unixpacket"] {
        t.run(network, function(mutable t: &testing::T) {
            if not testable_network(network) {
                t.common.skipf("network %s is not testable on the current platform", network)
            }
            t.parallel()
            let ln = new_local_listener(t, network)
            when network is {
                "unix" | "unixpacket" => {
                    defer os::remove(ln.addr().string())
                }
            }
            defer ln.close()
            let (c, mutable err) = dial(ln.addr().network(), ln.addr().string())
            if err != nil {
                t.common.fatal(err)
            }
            when network is {
                "unix" | "unixpacket" => {
                    defer os::remove(c.local_addr().string())
                }
            }
            defer c.close()
            {
                let err = c.close()
                if err != nil {
                    {
                        let perr = parse_close_error(err, false)
                        if perr != nil {
                            t.common.error(perr)
                        }
                    }
                    t.common.fatal(err)
                }
            }
            let b: [byte; 1] = ([byte; 1])::zero()
            let mutable n: integer = 0
            (n, err) = c.read(b[..])
            if n != 0 or err == nil {
                t.common.fatalf("got (%d, %v); want (0, error)", n, err)
            }
        })
    }
}

export function test_listener_close(mutable t: &testing::T) {
    t.parallel()
    for network in ["tcp", "unix", "unixpacket"] {
        t.run(network, function(mutable t: &testing::T) {
            if not testable_network(network) {
                t.common.skipf("network %s is not testable on the current platform", network)
            }
            t.parallel()
            let ln = new_local_listener(t, network)
            when network is {
                "unix" | "unixpacket" => {
                    defer os::remove(ln.addr().string())
                }
            }
            {
                let err = ln.close()
                if err != nil {
                    {
                        let perr = parse_close_error(err, false)
                        if perr != nil {
                            t.common.error(perr)
                        }
                    }
                    t.common.fatal(err)
                }
            }
            let (c, err) = ln.accept()
            if err == nil {
                c.close()
                t.common.fatal("should fail")
            }
        })
    }
}

export function test_packet_conn_close(mutable t: &testing::T) {
    t.parallel()
    for network in ["udp", "unixgram"] {
        t.run(network, function(mutable t: &testing::T) {
            if not testable_network(network) {
                t.common.skipf("network %s is not testable on the current platform", network)
            }
            t.parallel()
            let c = new_local_packet_listener(t, network)
            when network is {
                "unixgram" => {
                    defer os::remove(c.local_addr().string())
                }
            }
            defer c.close()
            {
                let err = c.close()
                if err != nil {
                    {
                        let perr = parse_close_error(err, false)
                        if perr != nil {
                            t.common.error(perr)
                        }
                    }
                    t.common.fatal(err)
                }
            }
            let b: [byte; 1] = ([byte; 1])::zero()
            let (n, _, err) = c.read_from(b[..])
            if n != 0 or err == nil {
                t.common.fatalf("got (%d, %v); want (0, error)", n, err)
            }
        })
    }
}

// See golang.org/issue/6163, golang.org/issue/6987.
export function test_accept_ignore_aborted_conn_request(mutable t: &testing::T) {
    when runtime::GOOS is {
        "plan9" => {
            t.common.skipf("%s does not have full support of socktest", runtime::GOOS)
        }
    }
    let syserr = Channel<Error>::new()
    concurrently { function() {
        defer syserr.close()
        for err in aborted_conn_request_errors {
            syserr.send(err)
        }
    }() }
    sw.set(socktest::FILTER_ACCEPT, function(so: &socktest::Status) -> (socktest::AfterFilter, Error) {
        {
            let (err, ok) = syserr.receive()
            if ok {
                return (nil, err)
            }
        }
        return (nil, nil)
    })
    defer sw.set(socktest::FILTER_ACCEPT, nil)
    let operr = Channel<Error>::new(1)
    let handler = function(ls: &LocalServer, ln: Listener) {
        defer operr.close()
        let (c, err) = ln.accept()
        if err != nil {
            {
                let perr = parse_accept_error(err)
                if perr != nil {
                    operr.send(perr)
                }
            }
            operr.send(err)
            return
        }
        c.close()
    }
    let mutable ls = new_local_server(t, "tcp")
    defer ls.teardown()
    {
        let err = ls.buildup(handler)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let (c, err) = dial(ls.listener.addr().network(), ls.listener.addr().string())
    if err != nil {
        t.common.fatal(err)
    }
    c.close()
    for err in operr {
        t.common.error(err)
    }
}

export function test_zero_byte_read(mutable t: &testing::T) {
    t.parallel()
    for network in ["tcp", "unix", "unixpacket"] {
        t.run(network, function(mutable t: &testing::T) {
            if not testable_network(network) {
                t.common.skipf("network %s is not testable on the current platform", network)
            }
            t.parallel()
            let ln = new_local_listener(t, network)
            let connc = Channel<Conn>::new(1)
            defer function() {
                ln.close()
                for c in connc {
                    if c != nil {
                        c.close()
                    }
                }
            }()
            concurrently { function() {
                defer connc.close()
                let (c, err) = ln.accept()
                if err != nil {
                    t.common.error(err)
                }
                connc.send(c)
            }() }
            let (c, mutable err) = dial(network, ln.addr().string())
            if err != nil {
                t.common.fatal(err)
            }
            defer c.close()
            let sc = connc.receive()
            if sc == nil {
                return
            }
            defer sc.close()
            if runtime::GOOS == "windows" {
                concurrently { io::write_string(sc, "a") }
            }
            let mutable n: integer = 0
            (n, err) = c.read(nil)
            if n != 0 or err != nil {
                t.common.errorf("%s: zero byte client read = %v, %v; want 0, nil", network, n, err)
            }
            if runtime::GOOS == "windows" {
                concurrently { io::write_string(c, "a") }
            }
            (n, err) = sc.read(nil)
            if n != 0 or err != nil {
                t.common.errorf("%s: zero byte server read = %v, %v; want 0, nil", network, n, err)
            }
        })
    }
}

// with_tcp_conn_pair sets up a TCP connection between two peers, then
// runs peer1 and peer2 concurrently. withTCPConnPair returns when
// both have completed.
function with_tcp_conn_pair(mutable t: &testing::T, peer1: (&TCPConn) -> Error, peer2: (&TCPConn) -> Error) {
    t.common.helper()
    let ln = new_local_listener(t, "tcp")
    defer ln.close()
    let errc = Channel<Error>::new(2)
    concurrently { function() {
        let (c1, mutable err) = ln.accept()
        if err != nil {
            errc.send(err)
            return
        }
        err = peer1(assert_as<&TCPConn>(c1))
        c1.close()
        errc.send(err)
    }() }
    concurrently { function() {
        let (c2, mutable err) = dial("tcp", ln.addr().string())
        if err != nil {
            errc.send(err)
            return
        }
        err = peer2(assert_as<&TCPConn>(c2))
        c2.close()
        errc.send(err)
    }() }
    {
        let mutable i = 0
        while i < 2 {
            {
                let err = errc.receive()
                if err != nil {
                    t.common.error(err)
                }
            }
            i += 1
        }
    }
}

// Tests that a blocked Read is interrupted by a concurrent SetReadDeadline
// modifying that Conn's read deadline to the past.
// See golang.org/cl/30164 which documented this. The net/http package
// depends on this.
export function test_read_timeout_unblocks_read(t: &testing::T) {
    let server_done = Channel<struct {}>::new()
    let server = function(mutable cs: &TCPConn) -> Error {
        defer server_done.close()
        let errc = Channel<Error>::new(1)
        concurrently { function() {
            defer errc.close()
            concurrently { function() {
                time::sleep(100 * time::MILLISECOND)
                cs.conn.set_read_deadline(time::unix(123, 0))
            }() }
            let buf: [byte; 1] = ([byte; 1])::zero()
            let (n, err) = cs.conn.read(buf[..<1])
            if n != 0 or err == nil {
                errc.send(fmt::errorf("Read = %v, %v; want 0, non-nil", n, err))
            }
        }() }
        wait race {
            let err = errc.receive() => {
                return err
            }
            time::after(5 * time::SECOND).receive() => {
                let mutable buf = ([byte])::with_length(2 << 20)
                buf = buf[..<runtime::stack(buf, true)]
                println("Stacks at timeout:\n", buf as string)
                return errors::new("timeout waiting for Read to finish")
            }
        }
    }
    let client = function(_: &TCPConn) -> Error {
        server_done.receive()
        return nil
    }
    with_tcp_conn_pair(t, client, server)
}

// Issue 17695: verify that a blocked Read is woken up by a Close.
export function test_close_unblocks_read(mutable t: &testing::T) {
    t.parallel()
    let server = function(mutable cs: &TCPConn) -> Error {
        time::sleep(20 * time::MILLISECOND)
        cs.conn.close()
        return nil
    }
    let client = function(mutable ss: &TCPConn) -> Error {
        let (n, err) = ss.conn.read([0])
        if n != 0 or err != io::eof {
            return fmt::errorf("Read = %v, %v; want 0, EOF", n, err)
        }
        return nil
    }
    with_tcp_conn_pair(t, client, server)
}

// Issue 72770: verify that a blocked UDP read is woken up by a Close.
export function test_close_unblocks_read_udp(mutable t: &testing::T) {
    t.parallel()
    let mutable mu = sync::Mutex {}
    let mutable done: boolean = false
    defer function() {
        mu.lock()
        defer mu.unlock()
        done = true
    }()
    let (pc, mutable err) = listen_packet("udp", "127.0.0.1:0")
    if err != nil {
        t.common.fatal(err)
    }
    time::after_func(250 * time::MILLISECOND, function() {
        mu.lock()
        defer mu.unlock()
        if done {
            return
        }
        t.common.logf("closing conn...")
        pc.close()
    })
    let mutable timer = time::after_func(time::SECOND * 10, function() {
        panic("timeout waiting for Close")
    })
    defer timer.stop()
    let mutable n: integer = 0
    let mutable src = netip::AddrPort {}
    (n, src, err) = (assert_as<&UDPConn>(pc)).read_from_udp_addr_port([])
    if n > 0 {
        t.common.fatalf("unexpected Read success from ReadFromUDPAddrPort; read %d bytes from %v, err=%v", n, src, err)
    }
    t.common.logf("got expected UDP read error")
}

// Issue 24808: verify that ECONNRESET is not temporary for read.
export function test_not_temporary_read(mutable t: &testing::T) {
    t.parallel()
    let ln = new_local_listener(t, "tcp")
    let server_done = Channel<struct {}>::new()
    let dialed = Channel<struct {}>::new()
    concurrently { function() {
        defer server_done.close()
        let (cs, err) = ln.accept()
        if err != nil {
            return
        }
        dialed.receive()
        (assert_as<&TCPConn>(cs)).set_linger(0)
        cs.close()
    }() }
    defer function() {
        ln.close()
        server_done.receive()
    }()
    let (ss, mutable err) = dial("tcp", ln.addr().string())
    dialed.close()
    if err != nil {
        t.common.fatal(err)
    }
    defer ss.close()
    (_, err) = ss.read([0])
    if err == nil {
        t.common.fatal("Read succeeded unexpectedly")
    } else if err == io::eof {
        if runtime::GOOS == "plan9" {
            return
        }
        t.common.fatal("Read unexpectedly returned io.EOF after socket was abruptly closed")
    }
    {
        let (ne, ok) = try_as<ErrorValue>(err)
        if not ok {
            t.common.errorf("Read error does not implement net.Error: %v", err)
        } else if ne.temporary() {
            t.common.errorf("Read error is unexpectedly temporary: %v", err)
        }
    }
}

// The various errors should implement the Error interface.
export function test_errors(mutable t: &testing::T) {
    &OpError {}
    &ParseError {}
    &AddrError {}
    "" as UnknownNetworkError
    "" as InvalidAddrError
    &TimeoutError {}
    &DNSConfigError {}
    &DNSError {}
    {
        let (_, ok) = try_as<ErrorValue>(err_closed)
        if not ok {
            t.common.fatal("ErrClosed does not implement Error")
        }
    }
}
