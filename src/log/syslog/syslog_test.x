// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !windows && !plan9 && !js && !wasip1

// Translated from go1.27.5 src/log/syslog/syslog_test.go
module syslog

import bufio
import fmt
import io
import net
import os
import path.filepath
import runtime
import sync
import testing
import time

function run_pkt_syslog(c: net::PacketConn, done: Channel<string>) {
    let buf: [byte; 4096] = ([byte; 4096])::zero()
    let mutable rcvd: string = ""
    let mutable ct = 0
    loop {
        let mutable n: integer = 0
        let mutable err: Error = nil
        c.set_read_deadline(time::now().add(100 * time::MILLISECOND))
        (n, _, err) = c.read_from(buf[..])
        rcvd += buf[..<n] as string
        if err != nil {
            {
                let (mutable oe, ok) = try_as<&net::OpError>(err)
                if ok {
                    if ct < 3 and oe.temporary() {
                        ct += 1
                        continue
                    }
                }
            }
            break
        }
    }
    c.close()
    done.send(rcvd)
}

let mutable crashy = false

function testable_network(network: string) -> boolean {
    when network is {
        "unix" | "unixgram" => {
            when runtime::GOOS is {
                "ios" | "android" => {
                    return false
                }
            }
        }
    }
    return true
}

function run_stream_syslog(l: net::Listener, done: Channel<string>, mutable wg: &sync::WaitGroup) {
    loop {
        let mutable c: net::Conn = nil
        let mutable err: Error = nil
        {
            (c, err) = l.accept()
            if err != nil {
                return
            }
        }
        wg.add(1)
        concurrently { function(c: net::Conn) {
            defer wg.done()
            c.set_read_deadline(time::now().add(5 * time::SECOND))
            let mutable b = bufio::new_reader(c)
            {
                let mutable ct = 1
                while not crashy or ct & 7 != 0 {
                    let (s, err) = b.read_string('\n')
                    if err != nil {
                        break
                    }
                    done.send(s)
                    ct += 1
                }
            }
            c.close()
        }(c) }
    }
}

function start_server(mutable t: &testing::T, n: string, mutable la: string, done: Channel<string>) -> (string, io::Closer, &sync::WaitGroup) {
    let mutable addr: string = ""
    let mutable sock: io::Closer = nil
    let mutable wg: &sync::WaitGroup = nil
    if n == "udp" or n == "tcp" {
        la = "127.0.0.1:0"
    } else {
        if la == "" {
            let (dir, err) = os::mkdir_temp("", "")
            if err != nil {
                t.common.fatal(err)
            }
            t.common.cleanup(function() {
                {
                    let err = os::remove_all(dir)
                    if err != nil {
                        t.common.errorf("failed to remove socket temp directory: %v", err)
                    }
                }
            })
            la = filepath::join(dir, "sock")
        }
    }
    wg = &sync::WaitGroup {}
    if n == "udp" or n == "unixgram" {
        let (l, e) = net::listen_packet(n, la)
        if e != nil {
            t.common.helper()
            t.common.fatalf("startServer failed: %v", e)
        }
        addr = l.local_addr().string()
        sock = l
        wg.add(1)
        concurrently { function() {
            defer wg.done()
            run_pkt_syslog(l, done)
        }() }
    } else {
        let (l, e) = net::listen(n, la)
        if e != nil {
            t.common.helper()
            t.common.fatalf("startServer failed: %v", e)
        }
        addr = l.addr().string()
        sock = l
        wg.add(1)
        concurrently { function() {
            defer wg.done()
            run_stream_syslog(l, done, wg)
        }() }
    }
    return (addr, sock, wg)
}

export function test_with_simulated(mutable t: &testing::T) {
    t.parallel()
    let msg = "Test 123"
    for tr in ["unix", "unixgram", "udp", "tcp"] {
        if not testable_network(tr) {
            continue
        }
        t.run(tr, function(mutable t: &testing::T) {
            t.parallel()
            let done = Channel<string>::new()
            let (addr, sock, mutable srv_wg) = start_server(t, tr, "", done)
            defer srv_wg.wait()
            defer sock.close()
            if tr == "unix" or tr == "unixgram" {
                defer os::remove(addr)
            }
            let (mutable s, mutable err) = dial(tr, addr, LOG_INFO | LOG_USER, "syslog_test")
            if err != nil {
                t.common.fatalf("Dial() failed: %v", err)
            }
            err = s.info(msg)
            if err != nil {
                t.common.fatalf("log failed: %v", err)
            }
            check(t, msg, done.receive(), tr)
            s.close()
        })
    }
}

export function test_flap(mutable t: &testing::T) {
    let net = "unix"
    if not testable_network(net) {
        t.common.skipf("skipping on %s/%s; 'unix' is not supported", runtime::GOOS, runtime::GOARCH)
    }
    let done = Channel<string>::new()
    let (addr, sock, mutable srv_wg) = start_server(t, net, "", done)
    defer srv_wg.wait()
    defer os::remove(addr)
    defer sock.close()
    let (mutable s, mutable err) = dial(net, addr, LOG_INFO | LOG_USER, "syslog_test")
    if err != nil {
        t.common.fatalf("Dial() failed: %v", err)
    }
    let mutable msg = "Moo 2"
    err = s.info(msg)
    if err != nil {
        t.common.fatalf("log failed: %v", err)
    }
    check(t, msg, done.receive(), net)
    {
        let err = os::remove(addr)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let (_, sock2, mutable srv_wg2) = start_server(t, net, addr, done)
    defer srv_wg2.wait()
    defer sock2.close()
    msg = "Moo 3"
    err = s.info(msg)
    if err != nil {
        t.common.fatalf("log failed: %v", err)
    }
    check(t, msg, done.receive(), net)
    s.close()
}

export function test_new(mutable t: &testing::T) {
    if LOG_LOCAL7 != 23 << 3 {
        t.common.fatalf("LOG_LOCAL7 has wrong value")
    }
    if testing::short() {
        t.common.skip("skipping syslog test during -short")
    }
    let (mutable s, err) = new(LOG_INFO | LOG_USER, "the_tag")
    if err != nil {
        if err.error() == "Unix syslog delivery error" {
            t.common.skip("skipping: syslogd not running")
        }
        t.common.fatalf("New() failed: %s", err)
    }
    s.close()
}

export function test_new_logger(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("skipping syslog test during -short")
    }
    let (f, err) = new_logger(LOG_USER | LOG_INFO, 0)
    if f == nil {
        if err.error() == "Unix syslog delivery error" {
            t.common.skip("skipping: syslogd not running")
        }
        t.common.error(err)
    }
}

export function test_dial(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("skipping syslog test during -short")
    }
    let (mutable f, mutable err) = dial("", "", (LOG_LOCAL7 | LOG_DEBUG) + 1, "syslog_test")
    if f != nil {
        t.common.fatalf("Should have trapped bad priority")
    }
    (f, err) = dial("", "", -1, "syslog_test")
    if f != nil {
        t.common.fatalf("Should have trapped bad priority")
    }
    let mutable l: &Writer = nil
    (l, err) = dial("", "", LOG_USER | LOG_ERR, "syslog_test")
    if err != nil {
        if err.error() == "Unix syslog delivery error" {
            t.common.skip("skipping: syslogd not running")
        }
        t.common.fatalf("Dial() failed: %s", err)
    }
    l.close()
}

function check(mutable t: &testing::T, in: string, out: string, transport: string) {
    let (hostname, mutable err) = os::hostname()
    if err != nil {
        t.common.errorf("Error retrieving hostname: %v", err)
        return
    }
    if transport == "unixgram" or transport == "unix" {
        let mutable month: string = ""
        let mutable date: string = ""
        let mutable ts: string = ""
        let mutable pid: integer = 0
        let tmpl = fmt::sprintf("<%d>%%s %%s %%s syslog_test[%%d]: %s\n", LOG_USER + LOG_INFO, in)
        let (n, err) = fmt::sscanf(out, tmpl, &month, &date, &ts, &pid)
        if n != 4 or err != nil {
            t.common.errorf("Got %q, does not match template %q (%d %s)", out, tmpl, n, err)
        }
        return
    }
    let mutable parsed_hostname: string = ""
    let mutable timestamp: string = ""
    let mutable pid: integer = 0
    let tmpl = fmt::sprintf("<%d>%%s %%s syslog_test[%%d]: %s\n", LOG_USER + LOG_INFO, in)
    let mutable n: integer = 0
    (n, err) = fmt::sscanf(out, tmpl, &timestamp, &parsed_hostname, &pid)
    if n != 3 or err != nil {
        t.common.errorf("Got %q, does not match template %q (%d %s)", out, tmpl, n, err)
    }
    if hostname != parsed_hostname {
        t.common.errorf("Hostname got %q want %q in %q", parsed_hostname, hostname, out)
    }
}

export function test_write(mutable t: &testing::T) {
    t.parallel()
    let tests: [struct { pri: Priority, pre: string, msg: string, exp: string }] = [struct { pri: Priority, pre: string, msg: string, exp: string } {
        pri: LOG_USER | LOG_ERR,
        pre: "syslog_test",
        msg: "",
        exp: "%s %s syslog_test[%d]: \n",
    }, struct { pri: Priority, pre: string, msg: string, exp: string } {
        pri: LOG_USER | LOG_ERR,
        pre: "syslog_test",
        msg: "write test",
        exp: "%s %s syslog_test[%d]: write test\n",
    }, struct { pri: Priority, pre: string, msg: string, exp: string } {
        pri: LOG_USER | LOG_ERR,
        pre: "syslog_test",
        msg: "write test 2\n",
        exp: "%s %s syslog_test[%d]: write test 2\n",
    }]
    {
        let (hostname, err) = os::hostname()
        if err != nil {
            t.common.fatalf("Error retrieving hostname")
        } else {
            for test in tests {
                let done = Channel<string>::new()
                let (addr, sock, mutable srv_wg) = start_server(t, "udp", "", done)
                defer srv_wg.wait()
                defer sock.close()
                let (mutable l, mutable err) = dial("udp", addr, test.pri, test.pre)
                if err != nil {
                    t.common.fatalf("syslog.Dial() failed: %v", err)
                }
                defer l.close()
                (_, err) = io::write_string(l, test.msg)
                if err != nil {
                    t.common.fatalf("WriteString() failed: %v", err)
                }
                let rcvd = done.receive()
                test.exp = fmt::sprintf("<%d>", test.pri) + test.exp
                let mutable parsed_hostname: string = ""
                let mutable timestamp: string = ""
                let mutable pid: integer = 0
                {
                    let (n, err) = fmt::sscanf(rcvd, test.exp, &timestamp, &parsed_hostname, &pid)
                    if n != 3 or err != nil or hostname != parsed_hostname {
                        t.common.errorf("s.Info() = '%q', didn't match '%q' (%d %s)", rcvd, test.exp, n, err)
                    }
                }
            }
        }
    }
}

export function test_concurrent_write(mutable t: &testing::T) {
    let (addr, sock, mutable srv_wg) = start_server(t, "udp", "", Channel<string>::new(1))
    defer srv_wg.wait()
    defer sock.close()
    let (mutable w, err) = dial("udp", addr, LOG_USER | LOG_ERR, "how's it going?")
    if err != nil {
        t.common.fatalf("syslog.Dial() failed: %v", err)
    }
    let mutable wg = sync::WaitGroup {}
    {
        let mutable i = 0
        while i < 10 {
            wg.add(1)
            concurrently { function() {
                defer wg.done()
                let err = w.info("test")
                if err != nil {
                    t.common.errorf("Info() failed: %v", err)
                    return
                }
            }() }
            i += 1
        }
    }
    wg.wait()
}

export function test_concurrent_reconnect(mutable t: &testing::T) {
    crashy = true
    defer function() {
        crashy = false
    }()
    const N = 10
    const M = 100
    let mutable net = "unix"
    if not testable_network(net) {
        net = "tcp"
        if not testable_network(net) {
            t.common.skipf("skipping on %s/%s; neither 'unix' or 'tcp' is supported", runtime::GOOS, runtime::GOARCH)
        }
    }
    let done = Channel<string>::new(N * M)
    let (addr, sock, mutable srv_wg) = start_server(t, net, "", done)
    if net == "unix" {
        defer os::remove(addr)
    }
    let count = Channel<integer>::new(1)
    concurrently { function() {
        let mutable ct = 0
        for _ in done {
            ct += 1
            if ct > N * M / 2 {
                break
            }
        }
        count.send(ct)
    }() }
    let mutable wg = sync::WaitGroup {}
    wg.add(N)
    {
        let mutable i = 0
        while i < N {
            concurrently { function() {
                defer wg.done()
                let (mutable w, err) = dial(net, addr, LOG_USER | LOG_ERR, "tag")
                if err != nil {
                    t.common.errorf("syslog.Dial() failed: %v", err)
                    return
                }
                defer w.close()
                {
                    let mutable i = 0
                    while i < M {
                        let err = w.info("test")
                        if err != nil {
                            t.common.errorf("Info() failed: %v", err)
                            return
                        }
                        i += 1
                    }
                }
            }() }
            i += 1
        }
    }
    wg.wait()
    sock.close()
    srv_wg.wait()
    done.close()
    wait race {
        count.receive() => {
        }
        time::after(100 * time::MILLISECOND).receive() => {
            t.common.error("timeout in concurrent reconnect")
        }
    }
}
