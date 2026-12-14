// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/timeout_test.go
module net

import context
import errors
import fmt
import io
import os
import runtime
import sync
import testing
import time

function init() {
    test_hook_step_time = function() {
        let now = time::now()
        while time::since(now) == 0 {
            time::sleep(1 * time::NANOSECOND)
        }
    }
}

let dial_timeout_tests: [struct { initial_timeout: time::Duration, initial_delta: time::Duration }] = [
    struct { initial_timeout: time::Duration, initial_delta: time::Duration } { initial_timeout: -5 * time::SECOND, initial_delta: 0 },
    struct { initial_timeout: time::Duration, initial_delta: time::Duration } { initial_timeout: 0, initial_delta: -5 * time::SECOND },
    struct { initial_timeout: time::Duration, initial_delta: time::Duration } { initial_timeout: -5 * time::SECOND, initial_delta: 5 * time::SECOND },
    struct { initial_timeout: time::Duration, initial_delta: time::Duration } { initial_timeout: -1 << 63, initial_delta: 0 },
    struct { initial_timeout: time::Duration, initial_delta: time::Duration } { initial_timeout: 0, initial_delta: -1 << 63 },
    struct { initial_timeout: time::Duration, initial_delta: time::Duration } { initial_timeout: 1 * time::MILLISECOND, initial_delta: 0 },
    struct { initial_timeout: time::Duration, initial_delta: time::Duration } { initial_timeout: 0, initial_delta: 1 * time::MILLISECOND },
    struct { initial_timeout: time::Duration, initial_delta: time::Duration } { initial_timeout: 1 * time::MILLISECOND, initial_delta: 5 * time::SECOND }
]

export function test_dial_timeout(mutable t: &testing::T) {
    when runtime::GOOS is {
        "plan9" => {
            t.common.skipf("not supported on %s", runtime::GOOS)
        }
    }
    t.parallel()
    let ln = new_local_listener(t, "tcp")
    defer function() {
        {
            let err = ln.close()
            if err != nil {
                t.common.error(err)
            }
        }
    }()
    for tt in dial_timeout_tests {
        t.run(fmt::sprintf("%v/%v", tt.initial_timeout, tt.initial_delta), function(mutable t: &testing::T) {
            let mutable d = Dialer { timeout: tt.initial_timeout }
            let mutable delta = tt.initial_delta
            let mutable before_dial = time::Time {}
            let mutable after_dial = time::Time {}
            let mutable err: Error = nil
            loop {
                if delta != 0 {
                    d.deadline = time::now().add(delta)
                }
                before_dial = time::now()
                let mutable c: Conn = nil
                (c, err) = d.dial(ln.addr().network(), ln.addr().string())
                after_dial = time::now()
                if err != nil {
                    break
                }
                t.common.logf("closing spurious connection from Dial")
                c.close()
                if delta <= 1 and d.timeout <= 1 {
                    t.common.fatalf("can't reduce Timeout or Deadline")
                }
                if delta > 1 {
                    delta /= 2
                    t.common.logf("reducing Deadline delta to %v", delta)
                }
                if d.timeout > 1 {
                    d.timeout /= 2
                    t.common.logf("reducing Timeout to %v", d.timeout)
                }
            }
            if d.deadline.is_zero() or after_dial.before(d.deadline) {
                let delay = after_dial.sub(before_dial)
                if delay < d.timeout {
                    t.common.errorf("Dial returned after %v; want ≥%v", delay, d.timeout)
                }
            }
            {
                let perr = parse_dial_error(err)
                if perr != nil {
                    t.common.errorf("unexpected error from Dial: %v", perr)
                }
            }
            {
                let (nerr, ok) = try_as<ErrorValue>(err)
                if not ok or not nerr.timeout() {
                    t.common.errorf("Dial: %v, want timeout", err)
                }
            }
        })
    }
}

export function test_dial_timeout_max_duration(mutable t: &testing::T) {
    let ln = new_local_listener(t, "tcp")
    defer function() {
        {
            let err = ln.close()
            if err != nil {
                t.common.error(err)
            }
        }
    }()
    for tt in [struct { timeout: time::Duration, delta: time::Duration } { timeout: (1 << 63) - 1, delta: 0 }, struct { timeout: time::Duration, delta: time::Duration } { timeout: 0, delta: (1 << 63) - 1 }] {
        t.run(fmt::sprintf("timeout=%s/delta=%s", tt.timeout, tt.delta), function(mutable t: &testing::T) {
            let mutable d = Dialer { timeout: tt.timeout }
            if tt.delta != 0 {
                d.deadline = time::now().add(tt.delta)
            }
            let (c, err) = d.dial(ln.addr().network(), ln.addr().string())
            if err != nil {
                t.common.fatal(err)
            }
            {
                let err = c.close()
                if err != nil {
                    t.common.error(err)
                }
            }
        })
    }
}

export function test_accept_timeout(mutable t: &testing::T) {
    t.parallel()
    when runtime::GOOS is {
        "plan9" => {
            t.common.skipf("not supported on %s", runtime::GOOS)
        }
    }
    let timeouts: [time::Duration] = [-5 * time::SECOND, 10 * time::MILLISECOND]
    for timeout in timeouts {
        t.run(fmt::sprintf("%v", timeout), function(mutable t: &testing::T) {
            t.parallel()
            let ln = new_local_listener(t, "tcp")
            defer ln.close()
            if timeout >= 0 {
            } else {
                let (ctx, cancel) = context::with_cancel(context::background())
                let dial_done = Channel<struct {}>::new()
                defer function() {
                    cancel()
                    dial_done.receive()
                }()
                concurrently { function() {
                    defer dial_done.close()
                    let mutable d = Dialer {}
                    let (c, err) = d.dial_context(ctx, ln.addr().network(), ln.addr().string())
                    if err != nil {
                        t.common.logf("DialContext: %v", err)
                        return
                    }
                    t.common.logf("Dialed %v -> %v", c.local_addr(), c.remote_addr())
                    c.close()
                }() }
                time::sleep(10 * time::MILLISECOND)
            }
            {
                let err = (assert_as<&TCPListener>(ln)).set_deadline(time::now().add(timeout))
                if err != nil {
                    t.common.fatal(err)
                }
            }
            t.common.logf("ln.SetDeadline(time.Now().Add(%v))", timeout)
            let (c, err) = ln.accept()
            if err == nil {
                c.close()
            }
            t.common.logf("ln.Accept: %v", err)
            {
                let perr = parse_accept_error(err)
                if perr != nil {
                    t.common.error(perr)
                }
            }
            if not is_deadline_exceeded(err) {
                t.common.error("wanted deadline exceeded")
            }
        })
    }
}

export function test_accept_timeout_must_return(mutable t: &testing::T) {
    t.parallel()
    when runtime::GOOS is {
        "plan9" => {
            t.common.skipf("not supported on %s", runtime::GOOS)
        }
    }
    let ln = new_local_listener(t, "tcp")
    defer ln.close()
    {
        let err = (assert_as<&TCPListener>(ln)).set_deadline(no_deadline)
        if err != nil {
            t.common.error(err)
        }
    }
    {
        let err = (assert_as<&TCPListener>(ln)).set_deadline(time::now().add(10 * time::MILLISECOND))
        if err != nil {
            t.common.error(err)
        }
    }
    let (c, err) = ln.accept()
    if err == nil {
        c.close()
    }
    {
        let perr = parse_accept_error(err)
        if perr != nil {
            t.common.error(perr)
        }
    }
    if not is_deadline_exceeded(err) {
        t.common.fatal(err)
    }
}

export function test_accept_timeout_must_not_return(mutable t: &testing::T) {
    t.parallel()
    when runtime::GOOS is {
        "plan9" => {
            t.common.skipf("not supported on %s", runtime::GOOS)
        }
    }
    let ln = new_local_listener(t, "tcp")
    defer ln.close()
    let maxch = Channel<&time::Timer>::new()
    let ch = Channel<Error>::new()
    concurrently { function() {
        {
            let err = (assert_as<&TCPListener>(ln)).set_deadline(time::now().add(-5 * time::SECOND))
            if err != nil {
                t.common.error(err)
            }
        }
        {
            let err = (assert_as<&TCPListener>(ln)).set_deadline(no_deadline)
            if err != nil {
                t.common.error(err)
            }
        }
        maxch.send(time::new_timer(100 * time::MILLISECOND))
        let (_, err) = ln.accept()
        ch.send(err)
    }() }
    let mutable max = maxch.receive()
    defer max.stop()
    wait race {
        let err = ch.receive() => {
            {
                let perr = parse_accept_error(err)
                if perr != nil {
                    t.common.error(perr)
                }
            }
            t.common.fatalf("expected Accept to not return, but it returned with %v", err)
        }
        max.c.receive() => {
            ln.close()
            ch.receive()
        }
    }
}

let read_timeout_tests: [struct { timeout: time::Duration, xerrs: [Error; 2] }] = [struct { timeout: time::Duration, xerrs: [Error; 2] } { timeout: -5 * time::SECOND, xerrs: [os::err_deadline_exceeded, os::err_deadline_exceeded] }, struct { timeout: time::Duration, xerrs: [Error; 2] } { timeout: 50 * time::MILLISECOND, xerrs: [nil, os::err_deadline_exceeded] }]

// There is a very similar copy of this in os/timeout_test.go.
export function test_read_timeout(mutable t: &testing::T) {
    let handler = function(ls: &LocalServer, ln: Listener) {
        let (c, err) = ln.accept()
        if err != nil {
            t.common.error(err)
            return
        }
        c.write("READ TIMEOUT TEST" as [byte])
        defer c.close()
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
    defer c.close()
    for (i, tt) in read_timeout_tests {
        {
            let err = c.set_read_deadline(time::now().add(tt.timeout))
            if err != nil {
                t.common.fatalf("#%d: %v", i, err)
            }
        }
        let b: [byte; 1] = ([byte; 1])::zero()
        for (j, xerr) in tt.xerrs {
            loop {
                let (n, err) = c.read(b[..])
                if xerr != nil {
                    {
                        let perr = parse_read_error(err)
                        if perr != nil {
                            t.common.errorf("#%d/%d: %v", i, j, perr)
                        }
                    }
                    if not is_deadline_exceeded(err) {
                        t.common.fatalf("#%d/%d: %v", i, j, err)
                    }
                }
                if err == nil {
                    time::sleep(tt.timeout / 3)
                    continue
                }
                if n != 0 {
                    t.common.fatalf("#%d/%d: read %d; want 0", i, j, n)
                }
                break
            }
        }
    }
}

// There is a very similar copy of this in os/timeout_test.go.
export function test_read_timeout_must_not_return(mutable t: &testing::T) {
    t.parallel()
    when runtime::GOOS is {
        "plan9" => {
            t.common.skipf("not supported on %s", runtime::GOOS)
        }
    }
    let ln = new_local_listener(t, "tcp")
    defer ln.close()
    let (c, err) = dial(ln.addr().network(), ln.addr().string())
    if err != nil {
        t.common.fatal(err)
    }
    defer c.close()
    let maxch = Channel<&time::Timer>::new()
    let ch = Channel<Error>::new()
    concurrently { function() {
        {
            let err = c.set_deadline(time::now().add(-5 * time::SECOND))
            if err != nil {
                t.common.error(err)
            }
        }
        {
            let err = c.set_write_deadline(time::now().add(-5 * time::SECOND))
            if err != nil {
                t.common.error(err)
            }
        }
        {
            let err = c.set_read_deadline(no_deadline)
            if err != nil {
                t.common.error(err)
            }
        }
        maxch.send(time::new_timer(100 * time::MILLISECOND))
        let b: [byte; 1] = ([byte; 1])::zero()
        let (_, err) = c.read(b[..])
        ch.send(err)
    }() }
    let mutable max = maxch.receive()
    defer max.stop()
    wait race {
        let err = ch.receive() => {
            {
                let perr = parse_read_error(err)
                if perr != nil {
                    t.common.error(perr)
                }
            }
            t.common.fatalf("expected Read to not return, but it returned with %v", err)
        }
        max.c.receive() => {
            c.close()
            let err = ch.receive()
            {
                let perr = parse_read_error(err)
                if perr != nil {
                    t.common.error(perr)
                }
            }
            {
                let (nerr, ok) = try_as<ErrorValue>(err)
                if not ok or nerr.timeout() or nerr.temporary() {
                    t.common.fatal(err)
                }
            }
        }
    }
}

let read_from_timeout_tests: [struct { timeout: time::Duration, xerrs: [Error; 2] }] = [struct { timeout: time::Duration, xerrs: [Error; 2] } { timeout: -5 * time::SECOND, xerrs: [os::err_deadline_exceeded, os::err_deadline_exceeded] }, struct { timeout: time::Duration, xerrs: [Error; 2] } { timeout: 50 * time::MILLISECOND, xerrs: [nil, os::err_deadline_exceeded] }]

export function test_read_from_timeout(mutable t: &testing::T) {
    let ch = Channel<Addr>::new()
    defer ch.close()
    let handler = function(ls: &LocalPacketServer, c: PacketConn) {
        {
            let (dst, ok) = ch.receive()
            if ok {
                c.write_to("READFROM TIMEOUT TEST" as [byte], dst)
            }
        }
    }
    let mutable ls = new_local_packet_server(t, "udp")
    defer ls.teardown()
    {
        let err = ls.buildup(handler)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let (host, _, mutable err) = split_host_port(ls.packet_conn.local_addr().string())
    if err != nil {
        t.common.fatal(err)
    }
    let mutable c: PacketConn = nil
    (c, err) = listen_packet(ls.packet_conn.local_addr().network(), join_host_port(host, "0"))
    if err != nil {
        t.common.fatal(err)
    }
    defer c.close()
    ch.send(c.local_addr())
    for (i, tt) in read_from_timeout_tests {
        {
            let err = c.set_read_deadline(time::now().add(tt.timeout))
            if err != nil {
                t.common.fatalf("#%d: %v", i, err)
            }
        }
        let b: [byte; 1] = ([byte; 1])::zero()
        for (j, xerr) in tt.xerrs {
            loop {
                let (n, _, err) = c.read_from(b[..])
                if xerr != nil {
                    {
                        let perr = parse_read_error(err)
                        if perr != nil {
                            t.common.errorf("#%d/%d: %v", i, j, perr)
                        }
                    }
                    if not is_deadline_exceeded(err) {
                        t.common.fatalf("#%d/%d: %v", i, j, err)
                    }
                }
                if err == nil {
                    time::sleep(tt.timeout / 3)
                    continue
                }
                {
                    let (nerr, ok) = try_as<ErrorValue>(err)
                    if ok and nerr.timeout() and n != 0 {
                        t.common.fatalf("#%d/%d: read %d; want 0", i, j, n)
                    }
                }
                break
            }
        }
    }
}

let write_timeout_tests: [struct { timeout: time::Duration, xerrs: [Error; 2] }] = [struct { timeout: time::Duration, xerrs: [Error; 2] } { timeout: -5 * time::SECOND, xerrs: [os::err_deadline_exceeded, os::err_deadline_exceeded] }, struct { timeout: time::Duration, xerrs: [Error; 2] } { timeout: 10 * time::MILLISECOND, xerrs: [nil, os::err_deadline_exceeded] }]

// There is a very similar copy of this in os/timeout_test.go.
export function test_write_timeout(mutable t: &testing::T) {
    t.parallel()
    let ln = new_local_listener(t, "tcp")
    defer ln.close()
    for (i, tt) in write_timeout_tests {
        let (c, err) = dial(ln.addr().network(), ln.addr().string())
        if err != nil {
            t.common.fatal(err)
        }
        defer c.close()
        {
            let err = c.set_write_deadline(time::now().add(tt.timeout))
            if err != nil {
                t.common.fatalf("#%d: %v", i, err)
            }
        }
        for (j, xerr) in tt.xerrs {
            loop {
                let (n, err) = c.write("WRITE TIMEOUT TEST" as [byte])
                if xerr != nil {
                    {
                        let perr = parse_write_error(err)
                        if perr != nil {
                            t.common.errorf("#%d/%d: %v", i, j, perr)
                        }
                    }
                    if not is_deadline_exceeded(err) {
                        t.common.fatalf("#%d/%d: %v", i, j, err)
                    }
                }
                if err == nil {
                    time::sleep(tt.timeout / 3)
                    continue
                }
                if n != 0 {
                    t.common.fatalf("#%d/%d: wrote %d; want 0", i, j, n)
                }
                break
            }
        }
    }
}

// There is a very similar copy of this in os/timeout_test.go.
export function test_write_timeout_must_not_return(mutable t: &testing::T) {
    t.parallel()
    when runtime::GOOS is {
        "plan9" => {
            t.common.skipf("not supported on %s", runtime::GOOS)
        }
    }
    let ln = new_local_listener(t, "tcp")
    defer ln.close()
    let (c, err) = dial(ln.addr().network(), ln.addr().string())
    if err != nil {
        t.common.fatal(err)
    }
    defer c.close()
    let maxch = Channel<&time::Timer>::new()
    let ch = Channel<Error>::new()
    concurrently { function() {
        {
            let err = c.set_deadline(time::now().add(-5 * time::SECOND))
            if err != nil {
                t.common.error(err)
            }
        }
        {
            let err = c.set_read_deadline(time::now().add(-5 * time::SECOND))
            if err != nil {
                t.common.error(err)
            }
        }
        {
            let err = c.set_write_deadline(no_deadline)
            if err != nil {
                t.common.error(err)
            }
        }
        maxch.send(time::new_timer(100 * time::MILLISECOND))
        let b: [byte; 1024] = ([byte; 1024])::zero()
        loop {
            {
                let (_, err) = c.write(b[..])
                if err != nil {
                    ch.send(err)
                    break
                }
            }
        }
    }() }
    let mutable max = maxch.receive()
    defer max.stop()
    wait race {
        let err = ch.receive() => {
            {
                let perr = parse_write_error(err)
                if perr != nil {
                    t.common.error(perr)
                }
            }
            t.common.fatalf("expected Write to not return, but it returned with %v", err)
        }
        max.c.receive() => {
            c.close()
            let err = ch.receive()
            {
                let perr = parse_write_error(err)
                if perr != nil {
                    t.common.error(perr)
                }
            }
            {
                let (nerr, ok) = try_as<ErrorValue>(err)
                if not ok or nerr.timeout() or nerr.temporary() {
                    t.common.fatal(err)
                }
            }
        }
    }
}

export function test_write_to_timeout(mutable t: &testing::T) {
    t.parallel()
    let c1 = new_local_packet_listener(t, "udp")
    defer c1.close()
    let (host, _, err) = split_host_port(c1.local_addr().string())
    if err != nil {
        t.common.fatal(err)
    }
    let timeouts: [time::Duration] = [-5 * time::SECOND, 10 * time::MILLISECOND]
    for timeout in timeouts {
        t.run(fmt::sprint(timeout), function(mutable t: &testing::T) {
            let (c2, err) = listen_packet(c1.local_addr().network(), join_host_port(host, "0"))
            if err != nil {
                t.common.fatal(err)
            }
            defer c2.close()
            {
                let err = c2.set_write_deadline(time::now().add(timeout))
                if err != nil {
                    t.common.fatalf("SetWriteDeadline: %v", err)
                }
            }
            let mutable backoff = 1 * time::MILLISECOND
            let mutable n_deadline_exceeded = 0
            {
                let mutable j = 0
                while n_deadline_exceeded < 2 {
                    let (n, err) = c2.write_to("WRITETO TIMEOUT TEST" as [byte], c1.local_addr())
                    t.common.logf("#%d: WriteTo: %d, %v", j, n, err)
                    if err == nil and timeout >= 0 and n_deadline_exceeded == 0 {
                        t.common.logf("WriteTo succeeded; sleeping %v", timeout / 3)
                        time::sleep(timeout / 3)
                        j += 1
                        continue
                    }
                    if is_enobufs(err) {
                        t.common.logf("WriteTo: %v", err)
                        time::sleep(backoff)
                        backoff *= 2
                        j += 1
                        continue
                    }
                    {
                        let perr = parse_write_error(err)
                        if perr != nil {
                            t.common.errorf("failed to parse error: %v", perr)
                        }
                    }
                    if not is_deadline_exceeded(err) {
                        t.common.errorf("error is not 'deadline exceeded'")
                    }
                    if n != 0 {
                        t.common.errorf("unexpectedly wrote %d bytes", n)
                    }
                    if not t.common.failed() {
                        t.common.logf("WriteTo timed out as expected")
                    }
                    n_deadline_exceeded += 1
                    j += 1
                }
            }
        })
    }
}

// MIN_DYNAMIC_TIMEOUT is the minimum timeout to attempt for
// tests that automatically increase timeouts until success.
// Lower values may allow tests to succeed more quickly if the value is close
// to the true minimum, but may require more iterations (and waste more time
// and CPU power on failed attempts) if the timeout is too low.
const MIN_DYNAMIC_TIMEOUT = 1 * time::MILLISECOND

// MAX_DYNAMIC_TIMEOUT is the maximum timeout to attempt for
// tests that automatically increase timeouts until success.
// This should be a strict upper bound on the latency required to hit a
// timeout accurately, even on a slow or heavily-loaded machine. If a test
// would increase the timeout beyond this value, the test fails.
const MAX_DYNAMIC_TIMEOUT = 4 * time::SECOND

// timeout_upper_bound returns the maximum time that we expect a timeout of
// duration d to take to return the caller.
function timeout_upper_bound(d: time::Duration) -> time::Duration {
    when runtime::GOOS is {
        "openbsd" | "netbsd" => {
            return d * 3 / 2
        }
    }
    return d * 11 / 10
}

// next_timeout returns the next timeout to try after an operation took the given
// actual duration with a timeout shorter than that duration.
function next_timeout(actual: time::Duration) -> (time::Duration, boolean) {
    let mutable next: time::Duration = 0
    if actual >= MAX_DYNAMIC_TIMEOUT {
        return (MAX_DYNAMIC_TIMEOUT, false)
    }
    next = actual * 5 / 4
    return (min(next, MAX_DYNAMIC_TIMEOUT), true)
}

// There is a very similar copy of this in os/timeout_test.go.
export function test_read_timeout_fluctuation(mutable t: &testing::T) {
    let ln = new_local_listener(t, "tcp")
    defer ln.close()
    let (c, mutable err) = dial(ln.addr().network(), ln.addr().string())
    if err != nil {
        t.common.fatal(err)
    }
    defer c.close()
    let mutable d = MIN_DYNAMIC_TIMEOUT
    let b = ([byte])::with_length(256)
    loop {
        t.common.logf("SetReadDeadline(+%v)", d)
        let t0 = time::now()
        let deadline = t0.add(d)
        {
            err = c.set_read_deadline(deadline)
            if err != nil {
                t.common.fatalf("SetReadDeadline(%v): %v", deadline, err)
            }
        }
        let mutable n: integer = 0
        (n, err) = c.read(b)
        let t1 = time::now()
        if n != 0 or err == nil or not (assert_as<ErrorValue>(err)).timeout() {
            t.common.errorf("Read did not return (0, timeout): (%d, %v)", n, err)
        }
        {
            let perr = parse_read_error(err)
            if perr != nil {
                t.common.error(perr)
            }
        }
        if not is_deadline_exceeded(err) {
            t.common.errorf("Read error is not DeadlineExceeded: %v", err)
        }
        let actual = t1.sub(t0)
        if t1.before(deadline) {
            t.common.errorf("Read took %s; expected at least %s", actual, d)
        }
        if t.common.failed() {
            return
        }
        {
            let want = timeout_upper_bound(d)
            if actual > want {
                let (next, ok) = next_timeout(actual)
                if not ok {
                    t.common.fatalf("Read took %s; expected at most %v", actual, want)
                }
                t.common.logf("Read took %s (expected %s); trying with longer timeout", actual, d)
                d = next
                continue
            }
        }
        break
    }
}

// There is a very similar copy of this in os/timeout_test.go.
export function test_read_from_timeout_fluctuation(mutable t: &testing::T) {
    let c1 = new_local_packet_listener(t, "udp")
    defer c1.close()
    let (c2, mutable err) = dial(c1.local_addr().network(), c1.local_addr().string())
    if err != nil {
        t.common.fatal(err)
    }
    defer c2.close()
    let mutable d = MIN_DYNAMIC_TIMEOUT
    let b = ([byte])::with_length(256)
    loop {
        t.common.logf("SetReadDeadline(+%v)", d)
        let t0 = time::now()
        let deadline = t0.add(d)
        {
            err = c2.set_read_deadline(deadline)
            if err != nil {
                t.common.fatalf("SetReadDeadline(%v): %v", deadline, err)
            }
        }
        let mutable n: integer = 0
        (n, _, err) = (assert_as<PacketConn>(c2)).read_from(b)
        let t1 = time::now()
        if n != 0 or err == nil or not (assert_as<ErrorValue>(err)).timeout() {
            t.common.errorf("ReadFrom did not return (0, timeout): (%d, %v)", n, err)
        }
        {
            let perr = parse_read_error(err)
            if perr != nil {
                t.common.error(perr)
            }
        }
        if not is_deadline_exceeded(err) {
            t.common.errorf("ReadFrom error is not DeadlineExceeded: %v", err)
        }
        let actual = t1.sub(t0)
        if t1.before(deadline) {
            t.common.errorf("ReadFrom took %s; expected at least %s", actual, d)
        }
        if t.common.failed() {
            return
        }
        {
            let want = timeout_upper_bound(d)
            if actual > want {
                let (next, ok) = next_timeout(actual)
                if not ok {
                    t.common.fatalf("ReadFrom took %s; expected at most %s", actual, want)
                }
                t.common.logf("ReadFrom took %s (expected %s); trying with longer timeout", actual, d)
                d = next
                continue
            }
        }
        break
    }
}

export function test_write_timeout_fluctuation(mutable t: &testing::T) {
    when runtime::GOOS is {
        "plan9" => {
            t.common.skipf("not supported on %s", runtime::GOOS)
        }
    }
    let ln = new_local_listener(t, "tcp")
    defer ln.close()
    let (c, err) = dial(ln.addr().network(), ln.addr().string())
    if err != nil {
        t.common.fatal(err)
    }
    defer c.close()
    let mutable d = MIN_DYNAMIC_TIMEOUT
    loop {
        t.common.logf("SetWriteDeadline(+%v)", d)
        let t0 = time::now()
        let deadline = t0.add(d)
        {
            let err = c.set_write_deadline(deadline)
            if err != nil {
                t.common.fatalf("SetWriteDeadline(%v): %v", deadline, err)
            }
        }
        let mutable n: int64 = 0
        let mutable err: Error = nil
        loop {
            let mutable dn: integer = 0
            (dn, err) = c.write("TIMEOUT TRANSMITTER" as [byte])
            n += dn as int64
            if err != nil {
                break
            }
        }
        let t1 = time::now()
        if not (assert_as<ErrorValue>(err)).timeout() {
            t.common.fatalf("Write did not return (any, timeout): (%d, %v)", n, err)
        }
        {
            let perr = parse_write_error(err)
            if perr != nil {
                t.common.error(perr)
            }
        }
        if not is_deadline_exceeded(err) {
            t.common.errorf("Write error is not DeadlineExceeded: %v", err)
        }
        let actual = t1.sub(t0)
        if t1.before(deadline) {
            t.common.errorf("Write took %s; expected at least %s", actual, d)
        }
        if t.common.failed() {
            return
        }
        {
            let want = timeout_upper_bound(d)
            if actual > want {
                if n > 0 {
                    t.common.logf("Wrote %d bytes into send buffer; retrying until buffer is full", n)
                    if d <= MAX_DYNAMIC_TIMEOUT / 2 {
                        d *= 2
                    }
                } else {
                    {
                        let (next, ok) = next_timeout(actual)
                        if not ok {
                            t.common.fatalf("Write took %s; expected at most %s", actual, want)
                        } else {
                            t.common.logf("Write took %s (expected %s); trying with longer timeout", actual, d)
                            d = next
                        }
                    }
                }
                continue
            }
        }
        break
    }
}

// There is a very similar copy of this in os/timeout_test.go.
export function test_various_deadlines(mutable t: &testing::T) {
    t.parallel()
    test_various_deadlines_inner(t)
}

// There is a very similar copy of this in os/timeout_test.go.
export function test_various_deadlines1_proc(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("skipping in short mode")
    }
    defer runtime::gomaxprocs(runtime::gomaxprocs(1))
    test_various_deadlines_inner(t)
}

// There is a very similar copy of this in os/timeout_test.go.
export function test_various_deadlines4_proc(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("skipping in short mode")
    }
    defer runtime::gomaxprocs(runtime::gomaxprocs(4))
    test_various_deadlines_inner(t)
}

function test_various_deadlines_inner(mutable t: &testing::T) {
    let handler = function(ls: &LocalServer, ln: Listener) {
        loop {
            let (c, err) = ln.accept()
            if err != nil {
                break
            }
            c.read(([byte])::with_length(1))
            c.close()
        }
    }
    let mutable ls = new_local_server(t, "tcp")
    defer ls.teardown()
    {
        let err = ls.buildup(handler)
        if err != nil {
            t.common.fatal(err)
        }
    }
    for timeout in [
        1 * time::NANOSECOND, 2 * time::NANOSECOND, 5 * time::NANOSECOND, 50 * time::NANOSECOND,
        100 * time::NANOSECOND, 200 * time::NANOSECOND, 500 * time::NANOSECOND,
        750 * time::NANOSECOND, 1 * time::MICROSECOND, 5 * time::MICROSECOND,
        25 * time::MICROSECOND, 250 * time::MICROSECOND, 500 * time::MICROSECOND,
        1 * time::MILLISECOND, 5 * time::MILLISECOND, 100 * time::MILLISECOND,
        250 * time::MILLISECOND, 500 * time::MILLISECOND, 1 * time::SECOND
    ] {
        let mutable num_runs = 3
        if testing::short() {
            num_runs = 1
            if timeout > 500 * time::MICROSECOND {
                continue
            }
        }
        {
            let mutable run = 0
            while run < num_runs {
                let name = fmt::sprintf("%v %d/%d", timeout, run, num_runs)
                t.common.log(name)
                let (c, mutable err) = dial(ls.listener.addr().network(), ls.listener.addr().string())
                if err != nil {
                    t.common.fatal(err)
                }
                let t0 = time::now()
                {
                    let err = c.set_deadline(t0.add(timeout))
                    if err != nil {
                        t.common.error(err)
                    }
                }
                let mutable n: int64 = 0
                (n, err) = io::copy(io::discard, c)
                let dt = time::since(t0)
                c.close()
                {
                    let (nerr, ok) = try_as<ErrorValue>(err)
                    if ok and nerr.timeout() {
                        t.common.logf("%v: good timeout after %v; %d bytes", name, dt, n)
                    } else {
                        t.common.fatalf("%v: Copy = %d, %v; want timeout", name, n, err)
                    }
                }
                run += 1
            }
        }
    }
}

// test_read_write_prolonged_timeout tests concurrent deadline
// modification. Known to cause data races in the past.
export function test_read_write_prolonged_timeout(mutable t: &testing::T) {
    t.parallel()
    when runtime::GOOS is {
        "plan9" => {
            t.common.skipf("not supported on %s", runtime::GOOS)
        }
    }
    let handler = function(ls: &LocalServer, ln: Listener) {
        let (c, err) = ln.accept()
        if err != nil {
            t.common.error(err)
            return
        }
        defer c.close()
        let mutable wg = sync::WaitGroup {}
        wg.add(2)
        concurrently { function() {
            defer wg.done()
            let b: [byte; 1] = ([byte; 1])::zero()
            loop {
                {
                    let err = c.set_read_deadline(time::now().add(time::HOUR))
                    if err != nil {
                        {
                            let perr = parse_common_error(err)
                            if perr != nil {
                                t.common.error(perr)
                            }
                        }
                        t.common.error(err)
                        return
                    }
                }
                {
                    let (_, err) = c.read(b[..])
                    if err != nil {
                        {
                            let perr = parse_read_error(err)
                            if perr != nil {
                                t.common.error(perr)
                            }
                        }
                        return
                    }
                }
            }
        }() }
        concurrently { function() {
            defer wg.done()
            let b: [byte; 1] = ([byte; 1])::zero()
            loop {
                {
                    let err = c.set_write_deadline(time::now().add(time::HOUR))
                    if err != nil {
                        {
                            let perr = parse_common_error(err)
                            if perr != nil {
                                t.common.error(perr)
                            }
                        }
                        t.common.error(err)
                        return
                    }
                }
                {
                    let (_, err) = c.write(b[..])
                    if err != nil {
                        {
                            let perr = parse_write_error(err)
                            if perr != nil {
                                t.common.error(perr)
                            }
                        }
                        return
                    }
                }
            }
        }() }
        wg.wait()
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
    defer c.close()
    let b: [byte; 1] = ([byte; 1])::zero()
    {
        let mutable i = 0
        while i < 1000 {
            c.write(b[..])
            c.read(b[..])
            i += 1
        }
    }
}

// There is a very similar copy of this in os/timeout_test.go.
export function test_read_write_deadline_race(mutable t: &testing::T) {
    t.parallel()
    let mutable n = 1000
    if testing::short() {
        n = 50
    }
    let ln = new_local_listener(t, "tcp")
    defer ln.close()
    let (c, err) = dial(ln.addr().network(), ln.addr().string())
    if err != nil {
        t.common.fatal(err)
    }
    defer c.close()
    let mutable wg = sync::WaitGroup {}
    wg.add(3)
    concurrently { function() {
        defer wg.done()
        let mutable tic = time::new_ticker(2 * time::MICROSECOND)
        defer tic.stop()
        {
            let mutable i = 0
            while i < n {
                {
                    let err = c.set_read_deadline(time::now().add(2 * time::MICROSECOND))
                    if err != nil {
                        {
                            let perr = parse_common_error(err)
                            if perr != nil {
                                t.common.error(perr)
                            }
                        }
                        break
                    }
                }
                {
                    let err = c.set_write_deadline(time::now().add(2 * time::MICROSECOND))
                    if err != nil {
                        {
                            let perr = parse_common_error(err)
                            if perr != nil {
                                t.common.error(perr)
                            }
                        }
                        break
                    }
                }
                tic.c.receive()
                i += 1
            }
        }
    }() }
    concurrently { function() {
        defer wg.done()
        let b: [byte; 1] = ([byte; 1])::zero()
        {
            let mutable i = 0
            while i < n {
                c.read(b[..])
                i += 1
            }
        }
    }() }
    concurrently { function() {
        defer wg.done()
        let b: [byte; 1] = ([byte; 1])::zero()
        {
            let mutable i = 0
            while i < n {
                c.write(b[..])
                i += 1
            }
        }
    }() }
    wg.wait()
}

// Issue 35367.
export function test_concurrent_set_deadline(mutable t: &testing::T) {
    let ln = new_local_listener(t, "tcp")
    defer ln.close()
    const GOROUTINES = 8
    const CONNS = 10
    const TRIES = 100
    let mutable c: [Conn; 10] = ([Conn; 10])::zero()
    {
        let mutable i = 0
        while i < CONNS {
            let mutable err: Error = nil
            (c[i], err) = dial(ln.addr().network(), ln.addr().string())
            if err != nil {
                t.common.fatal(err)
            }
            defer c[i].close()
            i += 1
        }
    }
    let mutable wg = sync::WaitGroup {}
    wg.add(GOROUTINES)
    let now = time::now()
    {
        let mutable i = 0
        while i < GOROUTINES {
            concurrently { function(i: integer) {
                defer wg.done()
                {
                    let mutable j = TRIES
                    while j > 0 {
                        {
                            let mutable k = 0
                            while k < CONNS {
                                c[k].set_read_deadline(now.add(2 * time::HOUR + ((i * j * k) as time::Duration) * time::SECOND))
                                c[k].set_write_deadline(now.add(1 * time::HOUR + ((i * j * k) as time::Duration) * time::SECOND))
                                k += 1
                            }
                        }
                        j -= 1
                    }
                }
            }(i) }
            i += 1
        }
    }
    wg.wait()
}

// is_deadline_exceeded reports whether err is or wraps os.ErrDeadlineExceeded.
// We also check that the error implements net.Error, and that the
// Timeout method returns true.
function is_deadline_exceeded(err: Error) -> boolean {
    let (nerr, ok) = try_as<ErrorValue>(err)
    if not ok {
        return false
    }
    if not nerr.timeout() {
        return false
    }
    if not errors::is(err, os::err_deadline_exceeded) {
        return false
    }
    return true
}
