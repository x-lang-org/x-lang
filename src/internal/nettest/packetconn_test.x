// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/nettest/packetconn_test.go
module nettest_test

import bytes
import errors
import internal.nettest
import io
import net
import net.netip
import os
import testing
import testing.synctest
import time

export function test_packet_conn_listen_conflict(t: &testing::T) {
    synctest::test(t, function(mutable t: &testing::T) {
        let addr = net::udp_addr_from_addr_port(netip::must_parse_addr_port("10.0.0.1:1000"))
        let mutable pnet = nettest::new_packet_net()
        let (mutable conn, mutable err) = pnet.new_conn(addr)
        if err != nil {
            t.common.fatalf("with no existing listener, pnet.NewConn(%v) = %v; want success", addr, err)
        }
        (_, err) = pnet.new_conn(addr)
        if err == nil {
            t.common.fatalf("with existing listener, pnet.NewConn(%v) = nil; want error", addr)
        }
        conn.close()
        (_, err) = pnet.new_conn(addr)
        if err != nil {
            t.common.fatalf("after closing existing listener, pnet.NewConn(%v) = %v; want success", addr, err)
        }
    })
}

export function test_packet_conn_read_write(t: &testing::T) {
    synctest::test(t, function(t: &testing::T) {
        let pnet = nettest::new_packet_net()
        let mutable c1 = must_new_packet_conn(t, pnet, "10.0.0.1:1000")
        let mutable c2 = must_new_packet_conn(t, pnet, "10.0.0.2:2000")
        let mutable c3 = must_new_packet_conn(t, pnet, "10.0.0.3:3000")
        want_packet_conn_write_to(t, c1, "1->3" as [byte], c3.local_addr())
        want_packet_conn_write_to(t, c2, "2->3" as [byte], c3.local_addr())
        want_packet_conn_write_to(t, c3, "3->1" as [byte], c1.local_addr())
        want_packet_conn_read_bytes(t, c1, "3->1" as [byte], c3.local_addr())
        want_packet_conn_read_bytes(t, c3, "1->3" as [byte], c1.local_addr())
        want_packet_conn_read_bytes(t, c3, "2->3" as [byte], c2.local_addr())
        want_packet_conn_read_blocked(t, c1)
        want_packet_conn_read_blocked(t, c2)
        want_packet_conn_read_blocked(t, c3)
        want_packet_conn_write_to(t, c1, "1->lost" as [byte], net::udp_addr_from_addr_port(netip::must_parse_addr_port("10.0.0.100:1000")))
    })
}

export function test_packet_conn_write_address_errors(mutable t: &testing::T) {
    t.common.skip("TODO: figure out if these should be errors")
    synctest::test(t, function(t: &testing::T) {
        let pnet = nettest::new_packet_net()
        let mutable c4 = must_new_packet_conn(t, pnet, "10.0.0.1:1000")
        let mutable c6 = must_new_packet_conn(t, pnet, "[::1]:1000")
        want_packet_conn_write_err(t, c4, c6.local_addr(), any_error)
        want_packet_conn_write_err(t, c6, c4.local_addr(), any_error)
        want_packet_conn_write_err(t, c4, net::udp_addr_from_addr_port(netip::must_parse_addr_port("10.0.0.1:1000")), any_error)
    })
}

export function test_packet_conn_close(t: &testing::T) {
    synctest::test(t, function(mutable t: &testing::T) {
        let pnet = nettest::new_packet_net()
        let mutable pconn = must_new_packet_conn(t, pnet, "10.0.0.1:1000")
        want_packet_conn_write_to(t, pconn, "hello" as [byte], pconn.local_addr())
        {
            let err = pconn.close()
            if err != nil {
                t.common.errorf("pconn.Close() = %v, want success", err)
            }
        }
        {
            let err = pconn.close()
            if not is_op_error(err, net::err_closed) {
                t.common.errorf("pconn.Close() = %v, want ErrClosed", err)
            }
        }
        want_packet_conn_read_err(t, pconn, net::err_closed)
        want_packet_conn_write_err(t, pconn, pconn.local_addr(), net::err_closed)
    })
}

export function test_packet_conn_read_deadline(mutable t: &testing::T) {
    for set_deadline in [struct { name: string, f: (&nettest::PacketConn, time::Time) -> Error } { name: "SetDeadline", f: &nettest::PacketConn::set_deadline }, struct { name: string, f: (&nettest::PacketConn, time::Time) -> Error } { name: "SetReadDeadline", f: &nettest::PacketConn::set_read_deadline }] {
        t.run(set_deadline.name, function(t: &testing::T) {
            test_deadline(t, function() -> DeadlineTest {
                let pnet = nettest::new_packet_net()
                let mutable rconn = must_new_packet_conn(t, pnet, "10.0.0.1:1000")
                let mutable wconn = must_new_packet_conn(t, pnet, "10.0.0.2:2000")
                return DeadlineTest {
                    what: "ReadFrom()",
                    block: function() -> Error {
                        let (_, _, err) = rconn.read_from(([byte])::with_length(1))
                        return err
                    },
                    unblock: function() {
                        wconn.write_to("x" as [byte], rconn.local_addr())
                    },
                    set_deadline: function(d: time::Duration) {
                        set_deadline.f(rconn, time::now().add(d))
                    },
                }
            })
        })
    }
}

export function test_packet_conn_write_deadline(t: &testing::T) {
    synctest::test(t, function(t: &testing::T) {
        let pnet = nettest::new_packet_net()
        let mutable rconn = must_new_packet_conn(t, pnet, "10.0.0.1:1000")
        let mutable wconn = must_new_packet_conn(t, pnet, "10.0.0.2:2000")
        wconn.set_write_deadline(time::now().add(-1 * time::SECOND))
        want_packet_conn_write_to(t, wconn, "data" as [byte], rconn.local_addr())
        want_packet_conn_read_bytes(t, rconn, "data" as [byte], wconn.local_addr())
    })
}

export function test_packet_conn_set_read_error(t: &testing::T) {
    synctest::test(t, function(t: &testing::T) {
        let want_err = errors::new("error")
        let pnet = nettest::new_packet_net()
        let mutable rconn = must_new_packet_conn(t, pnet, "10.0.0.1:1000")
        let mutable wconn = must_new_packet_conn(t, pnet, "10.0.0.2:2000")
        rconn.set_read_error(want_err)
        want_packet_conn_write_to(t, wconn, "one" as [byte], rconn.local_addr())
        want_packet_conn_read_bytes(t, rconn, "one" as [byte], wconn.local_addr())
        want_packet_conn_read_err(t, rconn, want_err)
        want_packet_conn_write_to(t, wconn, "two" as [byte], rconn.local_addr())
        want_packet_conn_read_bytes(t, rconn, "two" as [byte], wconn.local_addr())
        want_packet_conn_read_err(t, rconn, want_err)
        rconn.set_read_error(nil)
        want_packet_conn_read_blocked(t, rconn)
        rconn.set_read_error(want_err)
        rconn.close()
        want_packet_conn_read_err(t, rconn, net::err_closed)
    })
}

export function test_packet_conn_set_write_error(t: &testing::T) {
    synctest::test(t, function(t: &testing::T) {
        let want_err = errors::new("error")
        let pnet = nettest::new_packet_net()
        let mutable rconn = must_new_packet_conn(t, pnet, "10.0.0.1:1000")
        let mutable wconn = must_new_packet_conn(t, pnet, "10.0.0.2:2000")
        wconn.set_write_error(want_err)
        want_packet_conn_write_err(t, wconn, rconn.local_addr(), want_err)
        want_packet_conn_read_blocked(t, rconn)
        wconn.set_write_error(nil)
        want_packet_conn_write_to(t, wconn, "one" as [byte], rconn.local_addr())
        wconn.set_write_error(want_err)
        want_packet_conn_write_err(t, wconn, rconn.local_addr(), want_err)
        want_packet_conn_read_bytes(t, rconn, "one" as [byte], wconn.local_addr())
        wconn.close()
        want_packet_conn_write_err(t, wconn, rconn.local_addr(), net::err_closed)
    })
}

export function test_packet_conn_set_close_error(t: &testing::T) {
    synctest::test(t, function(mutable t: &testing::T) {
        let want_err = errors::new("error")
        let pnet = nettest::new_packet_net()
        let mutable rconn = must_new_packet_conn(t, pnet, "10.0.0.1:1000")
        let mutable wconn = must_new_packet_conn(t, pnet, "10.0.0.2:2000")
        wconn.set_close_error(want_err)
        want_packet_conn_write_to(t, wconn, "one" as [byte], rconn.local_addr())
        {
            let err = wconn.close()
            if not is_op_error(err, want_err) {
                t.common.fatalf("wconn.Close = %v, want OpError{Err: %v}", err, want_err)
            }
        }
        {
            let err = wconn.close()
            if not is_op_error(err, net::err_closed) {
                t.common.fatalf("wconn.Close = %v, want OpError{Err: net.ErrClosed}", err)
            }
        }
        want_packet_conn_read_bytes(t, rconn, "one" as [byte], wconn.local_addr())
    })
}

export function test_packet_conn_can_read(t: &testing::T) {
    synctest::test(t, function(mutable t: &testing::T) {
        let pnet = nettest::new_packet_net()
        let mutable rconn = must_new_packet_conn(t, pnet, "10.0.0.1:1000")
        let mutable wconn = must_new_packet_conn(t, pnet, "10.0.0.2:2000")
        {
            let got = rconn.can_read()
            let want = false
            if got != want {
                t.common.fatalf("before writing data: rconn.CanRead() = %v, want %v", got, want)
            }
        }
        wconn.write_to("a" as [byte], rconn.local_addr())
        {
            let got = rconn.can_read()
            let want = true
            if got != want {
                t.common.fatalf("after writing data: rconn.CanRead() = %v, want %v", got, want)
            }
        }
        rconn.read_from(([byte])::with_length(1))
        {
            let got = rconn.can_read()
            let want = false
            if got != want {
                t.common.fatalf("after reading data: rconn.CanRead() = %v, want %v", got, want)
            }
        }
    })
}

export function test_packet_conn_is_closed(t: &testing::T) {
    synctest::test(t, function(mutable t: &testing::T) {
        let pnet = nettest::new_packet_net()
        let mutable conn = must_new_packet_conn(t, pnet, "10.0.0.1:1000")
        {
            let got = conn.is_closed()
            let want = false
            if got != want {
                t.common.fatalf("before closing: conn.IsClosed() = %v, want %v", got, want)
            }
        }
        conn.close()
        {
            let got = conn.is_closed()
            let want = true
            if got != want {
                t.common.fatalf("after closing: conn.IsClosed() = %v, want %v", got, want)
            }
        }
    })
}

function must_new_packet_conn(mutable t: &testing::T, mutable pnet: &nettest::PacketNet, addr: string) -> &nettest::PacketConn {
    t.common.helper()
    let (c, err) = pnet.new_conn(net::udp_addr_from_addr_port(netip::must_parse_addr_port(addr)))
    if err != nil {
        t.common.fatal(err)
    }
    return c
}

function want_packet_conn_write_to(mutable t: &testing::T, mutable c: &nettest::PacketConn, b: [byte], dst: net::Addr) {
    t.common.helper()
    {
        let (n, err) = c.write_to(b, dst)
        if n != b.length() or err != nil {
            t.common.fatalf("conn.WriteTo(%q, %v) = %v, %v; want %v, nil", b, dst, n, err, b.length())
        }
    }
}

function want_packet_conn_write_err(mutable t: &testing::T, mutable c: &nettest::PacketConn, dst: net::Addr, want: Error) {
    t.common.helper()
    let (n, err) = c.write_to(([byte])::with_length(1), dst)
    if n != 0 or not is_op_error(err, want) {
        t.common.fatalf("c.WriteTo() = %v, %v; want 0, OpError{Err: %q}", n, err, want)
    }
}

function want_packet_conn_read_bytes(mutable t: &testing::T, mutable c: &nettest::PacketConn, want: [byte], want_addr: net::Addr) {
    t.common.helper()
    let (mutable udp_want_addr, ok) = try_as<&net::UDPAddr>(want_addr)
    if not ok {
        t.common.fatalf("wantAddr is %T, should be *net.UDPAddr", want_addr)
    }
    let mutable got = ([byte])::with_length(want.length() + 1)
    let (n, addr, err) = c.read_from(got)
    got = got[..<n]
    let (mutable udp_addr, addr_ok) = try_as<&net::UDPAddr>(addr)
    if n != want.length() or not addr_ok or udp_addr.addr_port() != udp_want_addr.addr_port() {
        t.common.fatalf("conn.ReadFrom() = %v, %v, %v; want %v, %v, nil", n, addr, err, want.length(), want_addr)
    }
    if not bytes::equal(got, want) {
        t.common.fatalf("conn.ReadFrom() read %q, want %q", got, want)
    }
}

function want_packet_conn_read_err(mutable t: &testing::T, mutable c: &nettest::PacketConn, want: Error) {
    t.common.helper()
    let (n, addr, err) = c.read_from(([byte])::with_length(1))
    if want == io::eof {
        if n != 0 or err != io::eof {
            t.common.fatalf("c.ReadFrom() = %v, %v, %v; want 0, nil, io.EOF", n, addr, err)
        }
    } else {
        if n != 0 or not is_op_error(err, want) {
            t.common.fatalf("c.ReadFrom() = %v, %v, %v; want 0, nil, OpError{Err: %q}", n, addr, err, want)
        }
    }
}

function want_packet_conn_read_blocked(mutable t: &testing::T, mutable c: &nettest::PacketConn) {
    let mutable done = false
    concurrently { function() {
        let (n, addr, err) = c.read_from(([byte])::with_length(1))
        if n != 0 or not errors::is(err, os::err_deadline_exceeded) {
            t.common.errorf("c.Read() = %v, %v, %v; want 0, nil, ErrDeadlineExceeded", n, addr, err)
        }
        done = true
    }() }
    synctest::wait()
    if done {
        t.common.fatalf("ReadFrom unexpectedly returned before setting deadline")
    }
    c.set_read_deadline(time::now().add(-1 * time::SECOND))
    synctest::wait()
    c.set_read_deadline(time::Time {})
    if not done {
        t.common.fatalf("ReadFrom unexpectedly did not return after setting deadline")
    }
}
