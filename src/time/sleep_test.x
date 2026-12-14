// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/time/sleep_test.go
module time_test

import errors
import fmt
import internal.testenv
import math.rand
import runtime
import strings
import sync
import sync.atomic
import testing
import time as .
import unsafe as _

//go:linkname new_timer_func time.newTimerFunc
// new_timer_func simulates NewTimer using AfterFunc,
// but this version will not hit the special cases for channels
// that are used when calling NewTimer.
// This makes it easy to test both paths.
function new_timer_func(d: Duration) -> &Timer {
    let c = Channel<Time>::new(1)
    let mutable t = after_func(d, function() {
        c.send(now())
    })
    t.c = c
    return t
}

// have_high_res_sleep is true if the system supports at least ~1ms sleeps.
//go:linkname have_high_res_sleep runtime.haveHighResSleep
let mutable have_high_res_sleep: boolean

//go:linkname adjust_delay time.adjustDelay
// adjust_delay returns an adjusted delay based on the system sleep resolution.
// Go runtime uses different Windows timers for time.Now and sleeping.
// These can tick at different frequencies and can arrive out of sync.
// The effect can be seen, for example, as time.Sleep(100ms) is actually
// shorter then 100ms when measured as difference between time.Now before and
// after time.Sleep call. This was observed on Windows XP SP3 (windows/386).
function adjust_delay(mutable t: &testing::T, delay: Duration) -> Duration {
    if have_high_res_sleep {
        return delay
    }
    t.log("adjusting delay for low resolution sleep")
    when runtime::GOOS is {
        "windows" => {
            return delay - 17 * MILLISECOND
        }
        _ => {
            t.fatal("adjustDelay unimplemented on " + runtime::GOOS)
            return 0
        }
    }
}

//go:linkname test_sleep time.TestSleep
export function test_sleep(mutable t: &testing::T) {
    const DELAY = 100 * MILLISECOND
    concurrently { function() {
        sleep(DELAY / 2)
        interrupt()
    }() }
    let start = now()
    sleep(DELAY)
    let delayadj = adjust_delay(t, DELAY)
    let duration = since(start)
    if duration < delayadj {
        t.fatalf("Sleep(%s) slept for only %s", DELAY, duration)
    }
}

//go:linkname test_after_func time.TestAfterFunc
// Test the basic function calling behavior. Correct queuing
// behavior is tested elsewhere, since After and AfterFunc share
// the same code.
export function test_after_func(t: &testing::T) {
    let mutable i = 10
    let c = Channel<boolean>::new()
    let mutable f: () -> unit = nil
    f = function() {
        i -= 1
        if i >= 0 {
            after_func(0, f)
            sleep(1 * SECOND)
        } else {
            c.send(true)
        }
    }
    after_func(0, f)
    c.receive()
}

//go:linkname test_ticker_stress time.TestTickerStress
export function test_ticker_stress(t: &testing::T) {
    let mutable stop = atomic::Bool {}
    concurrently { function() {
        while not stop.load() {
            runtime::gc()
            sleep(NANOSECOND)
        }
    }() }
    let mutable ticker = new_ticker(1)
    {
        let mutable i = 0
        while i < 100 {
            ticker.c.receive()
            i += 1
        }
    }
    ticker.stop()
    stop.store(true)
}

//go:linkname test_ticker_concurrent_stress time.TestTickerConcurrentStress
export function test_ticker_concurrent_stress(t: &testing::T) {
    let mutable stop = atomic::Bool {}
    concurrently { function() {
        while not stop.load() {
            runtime::gc()
            sleep(NANOSECOND)
        }
    }() }
    let mutable ticker = new_ticker(1)
    let mutable wg = sync::WaitGroup {}
    {
        let mutable i = 0
        while i < 10 {
            wg.add(1)
            concurrently { function() {
                defer wg.done()
                {
                    let mutable i = 0
                    while i < 100 {
                        ticker.c.receive()
                        i += 1
                    }
                }
            }() }
            i += 1
        }
    }
    wg.wait()
    ticker.stop()
    stop.store(true)
}

//go:linkname test_after_func_starvation time.TestAfterFuncStarvation
export function test_after_func_starvation(t: &testing::T) {
    defer runtime::gomaxprocs(runtime::gomaxprocs(1))
    let mutable wg = sync::WaitGroup {}
    let mutable stop = atomic::Bool {}
    let c = Channel<boolean>::new(1)
    wg.add(2)
    concurrently { function() {
        while not stop.load() {
            c.send(true)
        }
        c.close()
        wg.done()
    }() }
    concurrently { function() {
        for _ in c {
        }
        wg.done()
    }() }
    after_func(1 * MICROSECOND, function() {
        stop.store(true)
    })
    wg.wait()
}

function benchmark(mutable b: &testing::B, bench: (&testing::PB) -> unit) {
    let mutable wg = sync::WaitGroup {}
    let mutable garbage_all = ([[&Timer]])::with_length(runtime::gomaxprocs(0))
    for i in 0..<garbage_all.length() {
        wg.add(1)
        concurrently { function(i: integer) {
            defer wg.done()
            let mutable garbage = ([&Timer])::with_length(1 << 15)
            for j in 0..<garbage.length() {
                garbage[j] = after_func(HOUR, nil)
            }
            garbage_all[i] = garbage
        }(i) }
    }
    wg.wait()
    b.reset_timer()
    b.run_parallel(bench)
    b.stop_timer()
    for garbage in garbage_all {
        for t in garbage {
            t.stop()
        }
    }
}

//go:linkname benchmark_after_func1000 time.BenchmarkAfterFunc1000
export function benchmark_after_func1000(b: &testing::B) {
    benchmark(b, function(mutable pb: &testing::PB) {
        while pb.next() {
            let mutable n = 1000
            let c = Channel<boolean>::new()
            let mutable f: () -> unit = nil
            f = function() {
                n -= 1
                if n >= 0 {
                    after_func(0, f)
                } else {
                    c.send(true)
                }
            }
            after_func(0, f)
            c.receive()
        }
    })
}

//go:linkname benchmark_after time.BenchmarkAfter
export function benchmark_after(b: &testing::B) {
    benchmark(b, function(mutable pb: &testing::PB) {
        while pb.next() {
            after(1).receive()
        }
    })
}

//go:linkname benchmark_stop time.BenchmarkStop
export function benchmark_stop(mutable b: &testing::B) {
    b.run("impl=chan", function(b: &testing::B) {
        benchmark(b, function(mutable pb: &testing::PB) {
            while pb.next() {
                new_timer(1 * SECOND).stop()
            }
        })
    })
    b.run("impl=func", function(b: &testing::B) {
        benchmark(b, function(mutable pb: &testing::PB) {
            while pb.next() {
                new_timer_func(1 * SECOND).stop()
            }
        })
    })
}

//go:linkname benchmark_simultaneous_after_func1000 time.BenchmarkSimultaneousAfterFunc1000
export function benchmark_simultaneous_after_func1000(b: &testing::B) {
    benchmark(b, function(mutable pb: &testing::PB) {
        while pb.next() {
            let n = 1000
            let mutable wg = sync::WaitGroup {}
            wg.add(n)
            for _ in 0..<n {
                after_func(0, wg.done)
            }
            wg.wait()
        }
    })
}

//go:linkname benchmark_start_stop1000 time.BenchmarkStartStop1000
export function benchmark_start_stop1000(b: &testing::B) {
    benchmark(b, function(mutable pb: &testing::PB) {
        while pb.next() {
            const N = 1000
            let mutable timers = ([&Timer])::with_length(N)
            for i in 0..<timers.length() {
                timers[i] = after_func(HOUR, nil)
            }
            for i in 0..<timers.length() {
                timers[i].stop()
            }
        }
    })
}

//go:linkname benchmark_reset time.BenchmarkReset
export function benchmark_reset(mutable b: &testing::B) {
    b.run("impl=chan", function(b: &testing::B) {
        benchmark(b, function(mutable pb: &testing::PB) {
            let mutable t = new_timer(HOUR)
            while pb.next() {
                t.reset(HOUR)
            }
            t.stop()
        })
    })
    b.run("impl=func", function(b: &testing::B) {
        benchmark(b, function(mutable pb: &testing::PB) {
            let mutable t = new_timer_func(HOUR)
            while pb.next() {
                t.reset(HOUR)
            }
            t.stop()
        })
    })
}

//go:linkname benchmark_sleep1000 time.BenchmarkSleep1000
export function benchmark_sleep1000(b: &testing::B) {
    benchmark(b, function(mutable pb: &testing::PB) {
        while pb.next() {
            const N = 1000
            let mutable wg = sync::WaitGroup {}
            wg.add(N)
            for _ in 0..<N {
                concurrently { function() {
                    sleep(NANOSECOND)
                    wg.done()
                }() }
            }
            wg.wait()
        }
    })
}

//go:linkname test_after time.TestAfter
export function test_after(mutable t: &testing::T) {
    const DELAY = 100 * MILLISECOND
    let start = now()
    let end = after(DELAY).receive()
    let delayadj = adjust_delay(t, DELAY)
    {
        let duration = since(start)
        if duration < delayadj {
            t.fatalf("After(%s) slept for only %d ns", DELAY, duration)
        }
    }
    {
        let min = start.add(delayadj)
        if end.before(min) {
            t.fatalf("After(%s) expect >= %s, got %s", DELAY, min, end)
        }
    }
}

//go:linkname test_after_tick time.TestAfterTick
export function test_after_tick(mutable t: &testing::T) {
    t.parallel()
    const COUNT = 10
    let mutable delta = 100 * MILLISECOND
    if testing::short() {
        delta = 10 * MILLISECOND
    }
    let t0 = now()
    {
        let mutable i = 0
        while i < COUNT {
            after(delta).receive()
            i += 1
        }
    }
    let t1 = now()
    let d = t1.sub(t0)
    let target = delta * COUNT
    if d < target * 9 / 10 {
        t.fatalf("%d ticks of %s too fast: took %s, expected %s", COUNT, delta, d, target)
    }
    if not testing::short() and d > target * 30 / 10 {
        t.fatalf("%d ticks of %s too slow: took %s, expected %s", COUNT, delta, d, target)
    }
}

//go:linkname test_after_stop time.TestAfterStop
export function test_after_stop(mutable t: &testing::T) {
    t.run("impl=chan", function(t: &testing::T) {
        test_after_stop_inner(t, new_timer)
    })
    t.run("impl=func", function(t: &testing::T) {
        test_after_stop_inner(t, new_timer_func)
    })
}

//go:linkname test_after_stop_inner time.testAfterStop
function test_after_stop_inner(mutable t: &testing::T, new_timer: (Duration) -> &Timer) {
    let mutable errs: [string] = nil
    let log_errs = function() {
        for e in errs {
            t.log(e)
        }
    }
    {
        let mutable i = 0
        while i < 5 {
            after_func(100 * MILLISECOND, function() {
            })
            let mutable t0 = new_timer(50 * MILLISECOND)
            let c1 = Channel<boolean>::new(1)
            let mutable t1 = after_func(150 * MILLISECOND, function() {
                c1.send(true)
            })
            let c2 = after(200 * MILLISECOND)
            if not t0.stop() {
                errs = errs.appending("failed to stop event 0")
                i += 1
                continue
            }
            if not t1.stop() {
                errs = errs.appending("failed to stop event 1")
                i += 1
                continue
            }
            c2.receive()
            wait race {
                t0.c.receive() => {
                    errs = errs.appending("event 0 was not stopped")
                    i += 1
                    continue
                }
                c1.receive() => {
                    errs = errs.appending("event 1 was not stopped")
                    i += 1
                    continue
                }
                _ => {
                }
            }
            if t1.stop() {
                errs = errs.appending("Stop returned true twice")
                i += 1
                continue
            }
            if errs.length() > 0 {
                t.logf("saw %d errors, ignoring to avoid flakiness", errs.length())
                log_errs()
            }
            return
            i += 1
        }
    }
    t.errorf("saw %d errors", errs.length())
    log_errs()
}

//go:linkname test_after_queuing time.TestAfterQueuing
export function test_after_queuing(mutable t: &testing::T) {
    t.run("impl=chan", function(t: &testing::T) {
        test_after_queuing_inner(t, after)
    })
    t.run("impl=func", function(t: &testing::T) {
        test_after_queuing_inner(t, function(d: Duration) -> Channel<Time> {
            return new_timer_func(d).c
        })
    })
}

//go:linkname test_after_queuing_inner time.testAfterQueuing
function test_after_queuing_inner(mutable t: &testing::T, after: (Duration) -> Channel<Time>) {
    // This test flakes out on some systems,
    // so we'll try it a few times before declaring it a failure.
    const ATTEMPTS = 5
    let mutable err = errors::new("!=nil")
    {
        let mutable i = 0
        while i < ATTEMPTS and err != nil {
            let delta = ((20 + i * 50) as Duration) * MILLISECOND
            {
                err = test_after_queuing1(delta, after)
                if err != nil {
                    t.logf("attempt %v failed: %v", i, err)
                }
            }
            i += 1
        }
    }
    if err != nil {
        t.fatal(err)
    }
}

let slots = [5, 3, 6, 6, 6, 1, 1, 2, 7, 9, 4, 8, 0]

struct AfterResult {
    slot: integer,
    t: Time,
}

//go:linkname await_val time.await
function await_val(slot: integer, result: Channel<AfterResult>, ac: Channel<Time>) {
    result.send(AfterResult { slot: slot, t: ac.receive() })
}

//go:linkname test_after_queuing1 time.testAfterQueuing1
function test_after_queuing1(delta: Duration, after: (Duration) -> Channel<Time>) -> Error {
    let result = Channel<AfterResult>::new(slots.length())
    let t0 = now()
    for slot in slots {
        concurrently { await_val(slot, result, after((slot as Duration) * delta)) }
    }
    let mutable order: [integer] = nil
    let mutable times: [Time] = nil
    for _ in 0..<slots.length() {
        let r = result.receive()
        order = order.appending(r.slot)
        times = times.appending(r.t)
    }
    for i in 0..<order.length() {
        if i > 0 and order[i] < order[i - 1] {
            return fmt::errorf("After calls returned out of order: %v", order)
        }
    }
    for (i, t) in times {
        let dt = t.sub(t0)
        let target = (order[i] as Duration) * delta
        if dt < target - delta / 2 or dt > target + delta * 10 {
            return fmt::errorf("After(%s) arrived at %s, expected [%s,%s]", target, dt, target - delta / 2, target + delta * 10)
        }
    }
    return nil
}

//go:linkname test_timer_stop_stress time.TestTimerStopStress
export function test_timer_stop_stress(mutable t: &testing::T) {
    if testing::short() {
        return
    }
    t.parallel()
    {
        let mutable i = 0
        while i < 100 {
            concurrently { function(i: integer) {
                let mutable timer = after_func(2 * SECOND, function() {
                    t.errorf("timer %d was not stopped", i)
                })
                sleep(1 * SECOND)
                timer.stop()
            }(i) }
            i += 1
        }
    }
    sleep(3 * SECOND)
}

//go:linkname test_sleep_zero_deadlock time.TestSleepZeroDeadlock
export function test_sleep_zero_deadlock(t: &testing::T) {
    defer runtime::gomaxprocs(runtime::gomaxprocs(4))
    let c = Channel<boolean>::new()
    concurrently { function() {
        {
            let mutable i = 0
            while i < 100 {
                runtime::gc()
                i += 1
            }
        }
        c.send(true)
    }() }
    {
        let mutable i = 0
        while i < 100 {
            sleep(0)
            let tmp = Channel<boolean>::new(1)
            tmp.send(true)
            tmp.receive()
            i += 1
        }
    }
    c.receive()
}

//go:linkname test_reset_inner time.testReset
function test_reset_inner(d: Duration) -> Error {
    let mutable t0 = new_timer(2 * d)
    sleep(d)
    if not t0.reset(3 * d) {
        return errors::new("resetting unfired timer returned false")
    }
    sleep(2 * d)
    wait race {
        t0.c.receive() => {
            return errors::new("timer fired early")
        }
        _ => {
        }
    }
    sleep(2 * d)
    wait race {
        t0.c.receive() => {
        }
        _ => {
            return errors::new("reset timer did not fire")
        }
    }
    if t0.reset(50 * MILLISECOND) {
        return errors::new("resetting expired timer returned true")
    }
    return nil
}

//go:linkname test_reset time.TestReset
export function test_reset(mutable t: &testing::T) {
    let mutable d = 1 * MILLISECOND
    const MAX_DURATION = 10 * SECOND
    loop {
        let err = test_reset_inner(d)
        if err == nil {
            break
        }
        d *= 2
        if d > MAX_DURATION {
            t.error(err)
        }
        t.logf("%v; trying duration %v", err, d)
    }
}

//go:linkname test_overflow_sleep time.TestOverflowSleep
// Test that sleeping (via Sleep or Timer) for an interval so large it
// overflows does not result in a short sleep duration. Nor does it interfere
// with execution of other timers. If it does, timers in this or subsequent
// tests may not fire.
export function test_overflow_sleep(mutable t: &testing::T) {
    const BIG = ((1 << 63) - 1) as int64 as Duration
    concurrently { function() {
        sleep(BIG)
        panic("big sleep returned")
    }() }
    wait race {
        after(BIG).receive() => {
            t.fatalf("big timeout fired")
        }
        after(25 * MILLISECOND).receive() => {
        }
    }
    const NEG = (-1 << 63) as Duration
    sleep(NEG)
    wait race {
        after(NEG).receive() => {
        }
        after(1 * SECOND).receive() => {
            t.fatalf("negative timeout didn't fire")
        }
    }
}

//go:linkname test_issue5745 time.TestIssue5745
// Test that a panic while deleting a timer does not leave
// the timers mutex held, deadlocking a ticker.Stop in a defer.
export function test_issue5745(mutable t: &testing::T) {
    let mutable ticker = new_ticker(HOUR)
    defer function() {
        ticker.stop()
        {
            let r = recover()
            if r == nil {
                t.error("Expected panic, but none happened.")
            }
        }
    }()
    let mutable timer: &Timer = nil
    timer.stop()
    t.error("Should be unreachable.")
}

//go:linkname test_overflow_period_runtime_timer time.TestOverflowPeriodRuntimeTimer
export function test_overflow_period_runtime_timer(t: &testing::T) {
    check_runtime_timer_period_overflow()
}

//go:linkname check_zero_panic_string time.checkZeroPanicString
function check_zero_panic_string(mutable t: &testing::T) {
    let e = recover()
    let (s, _) = try_as<string>(e)
    {
        let want = "called on uninitialized Timer"
        if not strings::contains(s, want) {
            t.errorf("panic = %v; want substring %q", e, want)
        }
    }
}

//go:linkname test_zero_timer_reset_panics time.TestZeroTimerResetPanics
export function test_zero_timer_reset_panics(t: &testing::T) {
    defer check_zero_panic_string(t)
    let mutable tr: Timer = time::Timer {}
    tr.reset(1)
}

//go:linkname test_zero_timer_stop_panics time.TestZeroTimerStopPanics
export function test_zero_timer_stop_panics(t: &testing::T) {
    defer check_zero_panic_string(t)
    let mutable tr: Timer = time::Timer {}
    tr.stop()
}

//go:linkname test_zero_timer time.TestZeroTimer
// Test that zero duration timers aren't missed by the scheduler. Regression test for issue 44868.
export function test_zero_timer(mutable t: &testing::T) {
    t.run("impl=chan", function(t: &testing::T) {
        test_zero_timer_inner(t, new_timer)
    })
    t.run("impl=func", function(t: &testing::T) {
        test_zero_timer_inner(t, new_timer_func)
    })
    t.run("impl=cache", function(t: &testing::T) {
        let mutable timer = new_timer_func(HOUR)
        test_zero_timer_inner(t, function(d: Duration) -> &Timer {
            timer.reset(d)
            return timer
        })
    })
}

//go:linkname test_zero_timer_inner time.testZeroTimer
function test_zero_timer_inner(mutable t: &testing::T, new_timer: (Duration) -> &Timer) {
    if testing::short() {
        t.skip("-short")
    }
    {
        let mutable i = 0
        while i < 1000000 {
            let s = now()
            let ti = new_timer(0)
            ti.c.receive()
            {
                let diff = since(s)
                if diff > 2 * SECOND {
                    t.errorf("Expected time to get value from Timer channel in less than 2 sec, took %v", diff)
                }
            }
            i += 1
        }
    }
}

//go:linkname test_timer_modified_earlier time.TestTimerModifiedEarlier
// Test that rapidly moving a timer earlier doesn't cause it to get dropped.
// Issue 47329.
export function test_timer_modified_earlier(mutable t: &testing::T) {
    if runtime::GOOS == "plan9" and runtime::GOARCH == "arm" {
        testenv::skip_flaky(t, 50470)
    }
    let past = until(unix(0, 0))
    let count = 1000
    let mutable fail = 0
    {
        let mutable i = 0
        while i < count {
            let mutable timer = new_timer_func(HOUR)
            {
                let mutable j = 0
                while j < 10 {
                    if not timer.stop() {
                        timer.c.receive()
                    }
                    timer.reset(past)
                    j += 1
                }
            }
            let mutable deadline = new_timer(10 * SECOND)
            defer deadline.stop()
            let now = now()
            wait race {
                timer.c.receive() => {
                    {
                        let since = since(now)
                        if since > 8 * SECOND {
                            t.errorf("timer took too long (%v)", since)
                            fail += 1
                        }
                    }
                }
                deadline.c.receive() => {
                    t.error("deadline expired")
                }
            }
            i += 1
        }
    }
    if fail > 0 {
        t.errorf("%d failures", fail)
    }
}

//go:linkname test_adjust_timers time.TestAdjustTimers
// Test that rapidly moving timers earlier and later doesn't cause
// some of the sleep times to be lost.
// Issue 47762
export function test_adjust_timers(mutable t: &testing::T) {
    let mutable rnd = rand::new(rand::new_source(now().unix_nano()))
    let mutable timers = ([&Timer])::with_length(100)
    let mutable states = ([integer])::with_length(timers.length())
    let mutable indices = rnd.perm(timers.length())
    while indices.length() != 0 {
        let ii = rnd.intn(indices.length())
        let i = indices[ii]
        let mutable timer = timers[i]
        let state = states[i]
        states[i] += 1
        when state is {
            0 => {
                timers[i] = new_timer_func(0)
            }
            1 => {
                timer.c.receive()
            }
            2 => {
                if timer.reset(1 * MINUTE) {
                    panic("shouldn't be active (1)")
                }
            }
            4 => {
                if timer.reset(3 * MINUTE) {
                    panic("shouldn't be active (3)")
                }
            }
            6 => {
                if timer.reset(2 * MINUTE) {
                    panic("shouldn't be active (2)")
                }
            }
            3 | 5 | 7 => {
                if not timer.stop() {
                    t.logf("timer %d state %d Stop returned false", i, state)
                    timer.c.receive()
                }
            }
            8 => {
                if timer.reset(0) {
                    t.fatal("timer.Reset returned true")
                }
            }
            9 => {
                let now = now()
                timer.c.receive()
                let dur = since(now)
                if dur > 750 * MILLISECOND {
                    t.errorf("timer %d took %v to complete", i, dur)
                }
            }
            10 => {
                indices[ii] = indices[indices.length() - 1]
                indices = indices[..<indices.length() - 1]
            }
        }
    }
}

//go:linkname test_stop_result time.TestStopResult
export function test_stop_result(t: &testing::T) {
    test_stop_reset_result(t, true)
}

//go:linkname test_reset_result time.TestResetResult
export function test_reset_result(t: &testing::T) {
    test_stop_reset_result(t, false)
}

//go:linkname test_stop_reset_result time.testStopResetResult
// Test that when racing between running a timer and stopping a timer Stop
// consistently indicates whether a value can be read from the channel.
// Issue #69312.
function test_stop_reset_result(t: &testing::T, test_stop: boolean) {
    let stop_or_reset = function(mutable timer: &Timer) -> boolean {
        if test_stop {
            return timer.stop()
        } else {
            return timer.reset(1 * HOUR)
        }
    }
    let start = Channel<struct {}>::new()
    let mutable wg = sync::WaitGroup {}
    const N = 1000
    wg.add(N)
    for _ in 0..<N {
        concurrently { function() {
            defer wg.done()
            start.receive()
            {
                let mutable j = 0
                while j < 100 {
                    let timer1 = new_timer(1 * MILLISECOND)
                    let timer2 = new_timer(1 * MILLISECOND)
                    wait race {
                        timer1.c.receive() => {
                            if not stop_or_reset(timer2) {
                                timer2.c.receive()
                            }
                        }
                        timer2.c.receive() => {
                            if not stop_or_reset(timer1) {
                                timer1.c.receive()
                            }
                        }
                    }
                    j += 1
                }
            }
        }() }
    }
    start.close()
    wg.wait()
}

//go:linkname test_multi_wakeup_ticker time.TestMultiWakeupTicker
// Test having a large number of tasks wake up a ticker simultaneously.
// This used to trigger a crash when run under x/tools/cmd/stress.
export function test_multi_wakeup_ticker(mutable t: &testing::T) {
    if testing::short() {
        t.skip("-short")
    }
    let goroutines = runtime::gomaxprocs(0)
    let timer = new_ticker(MICROSECOND)
    let mutable wg = sync::WaitGroup {}
    wg.add(goroutines)
    for _ in 0..<goroutines {
        concurrently { function() {
            defer wg.done()
            for _ in 0..<100000 {
                wait race {
                    timer.c.receive() => {
                    }
                    after(MILLISECOND).receive() => {
                    }
                }
            }
        }() }
    }
    wg.wait()
}

//go:linkname test_multi_wakeup_timer time.TestMultiWakeupTimer
// Test having a large number of tasks wake up a timer simultaneously.
// This used to trigger a crash when run under x/tools/cmd/stress.
export function test_multi_wakeup_timer(mutable t: &testing::T) {
    if testing::short() {
        t.skip("-short")
    }
    let goroutines = runtime::gomaxprocs(0)
    let mutable timer = new_timer(NANOSECOND)
    let mutable wg = sync::WaitGroup {}
    wg.add(goroutines)
    for _ in 0..<goroutines {
        concurrently { function() {
            defer wg.done()
            for _ in 0..<10000 {
                wait race {
                    timer.c.receive() => {
                    }
                    _ => {
                    }
                }
                timer.reset(NANOSECOND)
            }
        }() }
    }
    wg.wait()
}

//go:linkname benchmark_parallel_timer_latency time.BenchmarkParallelTimerLatency
// Benchmark timer latency when the thread that creates the timer is busy with
// other work and the timers must be serviced by other threads.
// https://golang.org/issue/38860
export function benchmark_parallel_timer_latency(mutable b: &testing::B) {
    let gmp = runtime::gomaxprocs(0)
    if gmp < 2 or runtime::num_cpu() < gmp {
        b.skip("skipping with GOMAXPROCS < 2 or NumCPU < GOMAXPROCS")
    }
    let timer_count = gmp - 1
    let mutable stats = ([struct { sum: float, max: Duration, count: int64, _pad0: [int64; 5] }])::with_length(timer_count)
    warmup_scheduler(gmp)
    do_work(30 * MILLISECOND)
    b.reset_timer()
    const DELAY = MILLISECOND
    let mutable wg = sync::WaitGroup {}
    let mutable count: int32 = 0
    {
        let mutable i = 0
        while i < b.n {
            wg.add(timer_count)
            atomic::store_int32(&count, 0)
            {
                let mutable j = 0
                while j < timer_count {
                    let expected_wakeup = now().add(DELAY)
                    after_func(DELAY, function() {
                        let mutable late = since(expected_wakeup)
                        if late < 0 {
                            late = 0
                        }
                        stats[j].count += 1
                        stats[j].sum += late.nanoseconds() as float
                        if late > stats[j].max {
                            stats[j].max = late
                        }
                        atomic::add_int32(&count, 1)
                        while atomic::load_int32(&count) < timer_count as int32 {
                        }
                        wg.done()
                    })
                    j += 1
                }
            }
            while atomic::load_int32(&count) < timer_count as int32 {
            }
            wg.wait()
            do_work(MILLISECOND)
            i += 1
        }
    }
    let mutable total: float = 0.0
    let mutable samples: float = 0.0
    let mutable maximum = 0 as Duration
    for s in stats {
        maximum = max(maximum, s.max)
        total += s.sum
        samples += s.count as float
    }
    b.report_metric(0, "ns/op")
    b.report_metric(total / samples, "avg-late-ns")
    b.report_metric(maximum.nanoseconds() as float, "max-late-ns")
}

//go:linkname benchmark_staggered_ticker_latency time.BenchmarkStaggeredTickerLatency
// Benchmark timer latency with staggered wakeup times and varying CPU bound
// workloads. https://golang.org/issue/38860
export function benchmark_staggered_ticker_latency(mutable b: &testing::B) {
    let gmp = runtime::gomaxprocs(0)
    if gmp < 2 or runtime::num_cpu() < gmp {
        b.skip("skipping with GOMAXPROCS < 2 or NumCPU < GOMAXPROCS")
    }
    const DELAY = 3 * MILLISECOND
    for dur in [300 * MICROSECOND, 2 * MILLISECOND] {
        b.run(fmt::sprintf("work-dur=%s", dur), function(mutable b: &testing::B) {
            {
                let mutable tickers_per_p = 1
                while tickers_per_p < ((DELAY / dur) as integer) + 1 {
                    let ticker_count = gmp * tickers_per_p
                    b.run(fmt::sprintf("tickers-per-P=%d", tickers_per_p), function(mutable b: &testing::B) {
                        let mutable stats = ([struct { sum: float, max: Duration, count: int64, _pad0: [int64; 5] }])::with_length(ticker_count)
                        warmup_scheduler(gmp)
                        b.reset_timer()
                        let mutable wg = sync::WaitGroup {}
                        wg.add(ticker_count)
                        {
                            let mutable j = 0
                            while j < ticker_count {
                                do_work(DELAY / (gmp as Duration))
                                let mutable expected_wakeup = now().add(DELAY)
                                let ticker = new_ticker(DELAY)
                                concurrently { function(mutable c: integer, mutable ticker: &Ticker, first_wake: Time) {
                                    defer ticker.stop()
                                    while c > 0 {
                                        ticker.c.receive()
                                        let mutable late = since(expected_wakeup)
                                        if late < 0 {
                                            late = 0
                                        }
                                        stats[j].count += 1
                                        stats[j].sum += late.nanoseconds() as float
                                        if late > stats[j].max {
                                            stats[j].max = late
                                        }
                                        expected_wakeup = expected_wakeup.add(DELAY)
                                        do_work(dur)
                                        c -= 1
                                    }
                                    wg.done()
                                }(b.n, ticker, expected_wakeup) }
                                j += 1
                            }
                        }
                        wg.wait()
                        let mutable total: float = 0.0
                        let mutable samples: float = 0.0
                        let mutable max = 0 as Duration
                        for s in stats {
                            if s.max > max {
                                max = s.max
                            }
                            total += s.sum
                            samples += s.count as float
                        }
                        b.report_metric(0, "ns/op")
                        b.report_metric(total / samples, "avg-late-ns")
                        b.report_metric(max.nanoseconds() as float, "max-late-ns")
                    })
                    tickers_per_p += 1
                }
            }
        })
    }
}

//go:linkname warmup_scheduler time.warmupScheduler
// warmup_scheduler ensures the scheduler has at least targetThreadCount threads
// in its thread pool.
function warmup_scheduler(target_thread_count: integer) {
    let mutable wg = sync::WaitGroup {}
    let mutable count: int32 = 0
    {
        let mutable i = 0
        while i < target_thread_count {
            wg.add(1)
            concurrently { function() {
                atomic::add_int32(&count, 1)
                while atomic::load_int32(&count) < target_thread_count as int32 {
                }
                do_work(MILLISECOND)
                wg.done()
            }() }
            i += 1
        }
    }
    wg.wait()
}

//go:linkname do_work time.doWork
function do_work(dur: Duration) {
    let start = now()
    while since(start) < dur {
    }
}

//go:linkname benchmark_adjust_timers10000 time.BenchmarkAdjustTimers10000
export function benchmark_adjust_timers10000(b: &testing::B) {
    benchmark(b, function(mutable pb: &testing::PB) {
        while pb.next() {
            const N = 10000
            let mutable timers = ([&Timer])::with_capacity(N)
            for _ in 0..<N {
                let t = after_func(HOUR, function() {
                })
                timers = timers.appending(t)
            }
            timers[N - 1].reset(NANOSECOND)
            sleep(MICROSECOND)
            for t in timers {
                t.stop()
            }
        }
    })
}
