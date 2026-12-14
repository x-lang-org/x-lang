// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !js && !plan9 && !wasip1

// Translated from go1.27.5 src/os/timeout_test.go
module os_test

import fmt
import io
import math.rand
import os
import runtime
import sync
import testing
import time
import unsafe as _

//go:linkname test_nonpollable_deadline os.TestNonpollableDeadline
export function test_nonpollable_deadline(mutable t: &testing::T) {
    if runtime::GOOS != "linux" and runtime::GOOS != "windows" {
        t.skipf("skipping on %s", runtime::GOOS)
    }
    t.parallel()
    let (mutable f, err) = os::create_temp("", "ostest")
    if err != nil {
        t.fatal(err)
    }
    defer os::remove(f.name())
    defer f.close()
    let deadline = time::now().add(10 * time::SECOND)
    {
        let err = f.set_deadline(deadline)
        if err != os::err_no_deadline {
            t.errorf("SetDeadline on file returned %v, wanted %v", err, os::err_no_deadline)
        }
    }
    {
        let err = f.set_read_deadline(deadline)
        if err != os::err_no_deadline {
            t.errorf("SetReadDeadline on file returned %v, wanted %v", err, os::err_no_deadline)
        }
    }
    {
        let err = f.set_write_deadline(deadline)
        if err != os::err_no_deadline {
            t.errorf("SetWriteDeadline on file returned %v, wanted %v", err, os::err_no_deadline)
        }
    }
}

struct PipeDeadlineTest {
    name: string,
    create: (&testing::T) -> (&os::File, &os::File),
}

//go:linkname pipe_deadlines_test_cases os.pipeDeadlinesTestCases
let mutable pipe_deadlines_test_cases: [PipeDeadlineTest]

//go:linkname no_deadline os.noDeadline
// no_deadline is a zero time.Time value, which cancels a deadline.
let mutable no_deadline: time::Time

//go:linkname read_timeout_tests os.readTimeoutTests
let read_timeout_tests: [struct { timeout: time::Duration, xerrs: [Error; 2] }] = [struct { timeout: time::Duration, xerrs: [Error; 2] } { timeout: -5 * time::SECOND, xerrs: ([Error; 2]) { os::err_deadline_exceeded, os::err_deadline_exceeded } }, struct { timeout: time::Duration, xerrs: [Error; 2] } { timeout: 50 * time::MILLISECOND, xerrs: ([Error; 2]) { nil, os::err_deadline_exceeded } }]

//go:linkname test_read_timeout os.TestReadTimeout
// There is a very similar copy of this in net/timeout_test.go.
export function test_read_timeout(mutable t: &testing::T) {
    t.parallel()
    for tc in pipe_deadlines_test_cases {
        t.run(tc.name, function(mutable t: &testing::T) {
            t.parallel()
            let (mutable r, mutable w) = tc.create(t)
            defer r.close()
            defer w.close()
            {
                let (_, err) = w.write("READ TIMEOUT TEST" as [byte])
                if err != nil {
                    t.fatal(err)
                }
            }
            for (i, tt) in read_timeout_tests {
                {
                    let err = r.set_read_deadline(time::now().add(tt.timeout))
                    if err != nil {
                        t.fatalf("#%d: %v", i, err)
                    }
                }
                let b: [byte; 1] = ([byte; 1])::zero()
                for (j, xerr) in tt.xerrs {
                    loop {
                        let (n, err) = r.read(b[..])
                        if xerr != nil {
                            if not is_deadline_exceeded(err) {
                                t.fatalf("#%d/%d: %v", i, j, err)
                            }
                        }
                        if err == nil {
                            time::sleep(tt.timeout / 3)
                            continue
                        }
                        if n != 0 {
                            t.fatalf("#%d/%d: read %d; want 0", i, j, n)
                        }
                        break
                    }
                }
            }
        })
    }
}

//go:linkname test_read_timeout_must_not_return os.TestReadTimeoutMustNotReturn
// There is a very similar copy of this in net/timeout_test.go.
export function test_read_timeout_must_not_return(mutable t: &testing::T) {
    t.parallel()
    for tc in pipe_deadlines_test_cases {
        t.run(tc.name, function(mutable t: &testing::T) {
            t.parallel()
            let (mutable r, mutable w) = tc.create(t)
            defer r.close()
            defer w.close()
            let mutable max = time::new_timer(100 * time::MILLISECOND)
            defer max.stop()
            let ch = Channel<Error>::new()
            concurrently { function() {
                {
                    let err = r.set_deadline(time::now().add(-5 * time::SECOND))
                    if err != nil {
                        t.error(err)
                    }
                }
                {
                    let err = r.set_write_deadline(time::now().add(-5 * time::SECOND))
                    if err != nil {
                        t.error(err)
                    }
                }
                {
                    let err = r.set_read_deadline(no_deadline)
                    if err != nil {
                        t.error(err)
                    }
                }
                let b: [byte; 1] = ([byte; 1])::zero()
                let (_, err) = r.read(b[..])
                ch.send(err)
            }() }
            wait race {
                let err = ch.receive() => {
                    t.fatalf("expected Read to not return, but it returned with %v", err)
                }
                max.c.receive() => {
                    w.close()
                    let err = ch.receive()
                    if os::is_timeout(err) {
                        t.fatal(err)
                    }
                }
            }
        })
    }
}

//go:linkname write_timeout_tests os.writeTimeoutTests
let write_timeout_tests: [struct { timeout: time::Duration, xerrs: [Error; 2] }] = [struct { timeout: time::Duration, xerrs: [Error; 2] } { timeout: -5 * time::SECOND, xerrs: ([Error; 2]) { os::err_deadline_exceeded, os::err_deadline_exceeded } }, struct { timeout: time::Duration, xerrs: [Error; 2] } { timeout: 10 * time::MILLISECOND, xerrs: ([Error; 2]) { nil, os::err_deadline_exceeded } }]

//go:linkname test_write_timeout os.TestWriteTimeout
// There is a very similar copy of this in net/timeout_test.go.
export function test_write_timeout(mutable t: &testing::T) {
    t.parallel()
    for tc in pipe_deadlines_test_cases {
        t.run(tc.name, function(mutable t: &testing::T) {
            t.parallel()
            for (i, tt) in write_timeout_tests {
                t.run(fmt::sprintf("#%d", i), function(mutable t: &testing::T) {
                    let (mutable r, mutable w) = tc.create(t)
                    defer r.close()
                    defer w.close()
                    {
                        let err = w.set_write_deadline(time::now().add(tt.timeout))
                        if err != nil {
                            t.fatalf("%v", err)
                        }
                    }
                    for (j, xerr) in tt.xerrs {
                        loop {
                            let (n, err) = w.write("WRITE TIMEOUT TEST" as [byte])
                            if xerr != nil {
                                if not is_deadline_exceeded(err) {
                                    t.fatalf("%d: %v", j, err)
                                }
                            }
                            if err == nil {
                                time::sleep(tt.timeout / 3)
                                continue
                            }
                            if n != 0 {
                                t.fatalf("%d: wrote %d; want 0", j, n)
                            }
                            break
                        }
                    }
                })
            }
        })
    }
}

//go:linkname test_write_timeout_must_not_return os.TestWriteTimeoutMustNotReturn
// There is a very similar copy of this in net/timeout_test.go.
export function test_write_timeout_must_not_return(mutable t: &testing::T) {
    t.parallel()
    for tc in pipe_deadlines_test_cases {
        t.run(tc.name, function(mutable t: &testing::T) {
            t.parallel()
            let (mutable r, mutable w) = tc.create(t)
            defer r.close()
            defer w.close()
            let mutable max = time::new_timer(100 * time::MILLISECOND)
            defer max.stop()
            let ch = Channel<Error>::new()
            concurrently { function() {
                {
                    let err = w.set_deadline(time::now().add(-5 * time::SECOND))
                    if err != nil {
                        t.error(err)
                    }
                }
                {
                    let err = w.set_read_deadline(time::now().add(-5 * time::SECOND))
                    if err != nil {
                        t.error(err)
                    }
                }
                {
                    let err = w.set_write_deadline(no_deadline)
                    if err != nil {
                        t.error(err)
                    }
                }
                let b: [byte; 1] = ([byte; 1])::zero()
                loop {
                    {
                        let (_, err) = w.write(b[..])
                        if err != nil {
                            ch.send(err)
                            break
                        }
                    }
                }
            }() }
            wait race {
                let err = ch.receive() => {
                    t.fatalf("expected Write to not return, but it returned with %v", err)
                }
                max.c.receive() => {
                    r.close()
                    let err = ch.receive()
                    if os::is_timeout(err) {
                        t.fatal(err)
                    }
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

//go:linkname timeout_upper_bound os.timeoutUpperBound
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

//go:linkname next_timeout os.nextTimeout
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

//go:linkname test_read_timeout_fluctuation os.TestReadTimeoutFluctuation
// There is a very similar copy of this in net/timeout_test.go.
export function test_read_timeout_fluctuation(mutable t: &testing::T) {
    t.parallel()
    for tc in pipe_deadlines_test_cases {
        t.run(tc.name, function(mutable t: &testing::T) {
            t.parallel()
            let (mutable r, mutable w) = tc.create(t)
            defer r.close()
            defer w.close()
            let mutable d = MIN_DYNAMIC_TIMEOUT
            let b = ([byte])::with_length(256)
            loop {
                t.logf("SetReadDeadline(+%v)", d)
                let t0 = time::now()
                let deadline = t0.add(d)
                {
                    let err = r.set_read_deadline(deadline)
                    if err != nil {
                        t.fatalf("SetReadDeadline(%v): %v", deadline, err)
                    }
                }
                let mutable n: integer = 0
                let mutable err: Error = nil
                (n, err) = r.read(b)
                let t1 = time::now()
                if n != 0 or err == nil or not is_deadline_exceeded(err) {
                    t.errorf("Read did not return (0, timeout): (%d, %v)", n, err)
                }
                let actual = t1.sub(t0)
                if t1.before(deadline) {
                    t.errorf("Read took %s; expected at least %s", actual, d)
                }
                if t.failed() {
                    return
                }
                {
                    let want = timeout_upper_bound(d)
                    if actual > want {
                        let (next, ok) = next_timeout(actual)
                        if not ok {
                            t.fatalf("Read took %s; expected at most %v", actual, want)
                        }
                        t.logf("Read took %s (expected %s); trying with longer timeout", actual, d)
                        d = next
                        continue
                    }
                }
                break
            }
        })
    }
}

//go:linkname test_write_timeout_fluctuation os.TestWriteTimeoutFluctuation
// There is a very similar copy of this in net/timeout_test.go.
export function test_write_timeout_fluctuation(mutable t: &testing::T) {
    t.parallel()
    for tc in pipe_deadlines_test_cases {
        t.run(tc.name, function(mutable t: &testing::T) {
            t.parallel()
            let (mutable r, mutable w) = tc.create(t)
            defer r.close()
            defer w.close()
            let mutable d = MIN_DYNAMIC_TIMEOUT
            loop {
                t.logf("SetWriteDeadline(+%v)", d)
                let t0 = time::now()
                let deadline = t0.add(d)
                {
                    let err = w.set_write_deadline(deadline)
                    if err != nil {
                        t.fatalf("SetWriteDeadline(%v): %v", deadline, err)
                    }
                }
                let mutable n: int64 = 0
                let mutable err: Error = nil
                loop {
                    let mutable dn: integer = 0
                    (dn, err) = w.write("TIMEOUT TRANSMITTER" as [byte])
                    n += dn as int64
                    if err != nil {
                        break
                    }
                }
                let t1 = time::now()
                if not is_deadline_exceeded(err) {
                    t.fatalf("Write did not return (any, timeout): (%d, %v)", n, err)
                }
                let actual = t1.sub(t0)
                if t1.before(deadline) {
                    t.errorf("Write took %s; expected at least %s", actual, d)
                }
                if t.failed() {
                    return
                }
                {
                    let want = timeout_upper_bound(d)
                    if actual > want {
                        if n > 0 {
                            t.logf("Wrote %d bytes into send buffer; retrying until buffer is full", n)
                            if d <= MAX_DYNAMIC_TIMEOUT / 2 {
                                d *= 2
                            }
                        } else {
                            {
                                let (next, ok) = next_timeout(actual)
                                if not ok {
                                    t.fatalf("Write took %s; expected at most %s", actual, want)
                                } else {
                                    t.logf("Write took %s (expected %s); trying with longer timeout", actual, d)
                                    d = next
                                }
                            }
                        }
                        continue
                    }
                }
                break
            }
        })
    }
}

//go:linkname test_various_deadlines os.TestVariousDeadlines
// There is a very similar copy of this in net/timeout_test.go.
export function test_various_deadlines(mutable t: &testing::T) {
    t.parallel()
    for tc in pipe_deadlines_test_cases {
        t.run(tc.name, function(mutable t: &testing::T) {
            t.parallel()
            test_various_deadlines_inner(t, tc.create)
        })
    }
}

//go:linkname test_various_deadlines1_proc os.TestVariousDeadlines1Proc
// There is a very similar copy of this in net/timeout_test.go.
export function test_various_deadlines1_proc(mutable t: &testing::T) {
    if testing::short() {
        t.skip("skipping in short mode")
    }
    defer runtime::gomaxprocs(runtime::gomaxprocs(1))
    for tc in pipe_deadlines_test_cases {
        t.run(tc.name, function(mutable t: &testing::T) {
            t.parallel()
            test_various_deadlines_inner(t, tc.create)
        })
    }
}

//go:linkname test_various_deadlines4_proc os.TestVariousDeadlines4Proc
// There is a very similar copy of this in net/timeout_test.go.
export function test_various_deadlines4_proc(mutable t: &testing::T) {
    if testing::short() {
        t.skip("skipping in short mode")
    }
    defer runtime::gomaxprocs(runtime::gomaxprocs(4))
    for tc in pipe_deadlines_test_cases {
        t.run(tc.name, function(mutable t: &testing::T) {
            t.parallel()
            test_various_deadlines_inner(t, tc.create)
        })
    }
}

type NeverEnding = byte

export function (b: NeverEnding).read(mutable p: [byte]) -> (integer, Error) {
    for i in 0..<p.length() {
        p[i] = b as byte
    }
    return (p.length(), nil)
}

//go:linkname test_various_deadlines_inner os.testVariousDeadlines
function test_various_deadlines_inner(mutable t: &testing::T, create: (&testing::T) -> (&os::File, &os::File)) {
    struct Result {
        n: int64,
        err: Error,
        d: time::Duration,
    }
    let handler = function(w: &os::File, pasvch: Channel<Result>) {
        let t0 = time::now()
        let (n, err) = io::copy(w, 'a' as NeverEnding)
        let dt = time::since(t0)
        pasvch.send(Result { n: n, err: err, d: dt })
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
                t.run(fmt::sprintf("%v-%d", timeout, run + 1), function(mutable t: &testing::T) {
                    let (mutable r, mutable w) = create(t)
                    defer r.close()
                    defer w.close()
                    let pasvch = Channel<Result>::new()
                    concurrently { handler(w, pasvch) }
                    let too_long = 5 * time::SECOND
                    let mutable max = time::new_timer(too_long)
                    defer max.stop()
                    let actvch = Channel<Result>::new()
                    concurrently { function() {
                        let t0 = time::now()
                        {
                            let err = r.set_deadline(t0.add(timeout))
                            if err != nil {
                                t.error(err)
                            }
                        }
                        let (n, err) = io::copy(io::discard, r)
                        let dt = time::since(t0)
                        r.close()
                        actvch.send(Result { n: n, err: err, d: dt })
                    }() }
                    wait race {
                        let res = actvch.receive() => {
                            if is_deadline_exceeded(res.err) {
                                t.logf("good client timeout after %v, reading %d bytes", res.d, res.n)
                            } else {
                                t.fatalf("client Copy = %d, %v; want timeout", res.n, res.err)
                            }
                        }
                        max.c.receive() => {
                            t.fatalf("timeout (%v) waiting for client to timeout (%v) reading", too_long, timeout)
                        }
                    }
                    wait race {
                        let res = pasvch.receive() => {
                            t.logf("writer in %v wrote %d: %v", res.d, res.n, res.err)
                        }
                        max.c.receive() => {
                            t.fatalf("timeout waiting for writer to finish writing")
                        }
                    }
                })
                run += 1
            }
        }
    }
}

//go:linkname test_read_write_deadline_race os.TestReadWriteDeadlineRace
// There is a very similar copy of this in net/timeout_test.go.
export function test_read_write_deadline_race(mutable t: &testing::T) {
    t.parallel()
    let mutable n = 1000
    if testing::short() {
        n = 50
    }
    for tc in pipe_deadlines_test_cases {
        t.run(tc.name, function(mutable t: &testing::T) {
            t.parallel()
            let (mutable r, mutable w) = tc.create(t)
            defer r.close()
            defer w.close()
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
                            let err = r.set_read_deadline(time::now().add(2 * time::MICROSECOND))
                            if err != nil {
                                break
                            }
                        }
                        {
                            let err = w.set_write_deadline(time::now().add(2 * time::MICROSECOND))
                            if err != nil {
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
                        let (_, err) = r.read(b[..])
                        if err != nil and not is_deadline_exceeded(err) {
                            t.error("Read returned non-timeout error", err)
                        }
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
                        let (_, err) = w.write(b[..])
                        if err != nil and not is_deadline_exceeded(err) {
                            t.error("Write returned non-timeout error", err)
                        }
                        i += 1
                    }
                }
            }() }
            wg.wait()
        })
    }
}

//go:linkname test_racy_read os.TestRacyRead
// test_racy_read tests that it is safe to mutate the input Read buffer
// immediately after cancellation has occurred.
export function test_racy_read(mutable t: &testing::T) {
    t.parallel()
    for tc in pipe_deadlines_test_cases {
        t.run(tc.name, function(mutable t: &testing::T) {
            t.parallel()
            let (mutable r, mutable w) = tc.create(t)
            defer r.close()
            defer w.close()
            let mutable wg = sync::WaitGroup {}
            defer wg.wait()
            concurrently { io::copy(w, rand::new(rand::new_source(0))) }
            r.set_read_deadline(time::now().add(time::MILLISECOND))
            {
                let mutable i = 0
                while i < 10 {
                    wg.add(1)
                    concurrently { function() {
                        defer wg.done()
                        let b1 = ([byte])::with_length(1024)
                        let b2 = ([byte])::with_length(1024)
                        {
                            let mutable j = 0
                            while j < 100 {
                                let (_, err) = r.read(b1)
                                b1.copy_from(b2)
                                if err != nil {
                                    if not is_deadline_exceeded(err) {
                                        t.error(err)
                                    }
                                    r.set_read_deadline(time::now().add(time::MILLISECOND))
                                }
                                j += 1
                            }
                        }
                    }() }
                    i += 1
                }
            }
        })
    }
}

//go:linkname test_racy_write os.TestRacyWrite
// test_racy_write tests that it is safe to mutate the input Write buffer
// immediately after cancellation has occurred.
export function test_racy_write(mutable t: &testing::T) {
    t.parallel()
    for tc in pipe_deadlines_test_cases {
        t.run(tc.name, function(mutable t: &testing::T) {
            t.parallel()
            let (mutable r, mutable w) = tc.create(t)
            defer r.close()
            defer w.close()
            let mutable wg = sync::WaitGroup {}
            defer wg.wait()
            concurrently { io::copy(io::discard, r) }
            w.set_write_deadline(time::now().add(time::MILLISECOND))
            {
                let mutable i = 0
                while i < 10 {
                    wg.add(1)
                    concurrently { function() {
                        defer wg.done()
                        let b1 = ([byte])::with_length(1024)
                        let b2 = ([byte])::with_length(1024)
                        {
                            let mutable j = 0
                            while j < 100 {
                                let (_, err) = w.write(b1)
                                b1.copy_from(b2)
                                if err != nil {
                                    if not is_deadline_exceeded(err) {
                                        t.error(err)
                                    }
                                    w.set_write_deadline(time::now().add(time::MILLISECOND))
                                }
                                j += 1
                            }
                        }
                    }() }
                    i += 1
                }
            }
        })
    }
}
