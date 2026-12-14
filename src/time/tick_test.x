// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/time/tick_test.go
module time_test

import fmt
import runtime
import sync
import testing
import time as .
import unsafe as _

//go:linkname test_ticker time.TestTicker
export function test_ticker(mutable t: &testing::T) {
    t.parallel()
    let mutable base_count = 10
    let mutable base_delta = 20 * MILLISECOND
    if (runtime::GOOS == "darwin" or runtime::GOOS == "ios") and runtime::GOARCH == "arm64" {
        base_count = 6
        base_delta = 100 * MILLISECOND
    }
    let mutable errs: [string] = nil
    let log_errs = function() {
        for e in errs {
            t.log(e)
        }
    }
    for test in [struct { count: integer, delta: time::Duration } { count: base_count, delta: base_delta }, struct { count: integer, delta: time::Duration } { count: 8, delta: 1 * SECOND }] {
        let count = test.count
        let delta = test.delta
        let mutable ticker = new_ticker(delta)
        let t0 = now()
        for _ in 0..<count / 2 {
            ticker.c.receive()
        }
        ticker.reset(delta * 2)
        for _ in 0..<count - count / 2 {
            ticker.c.receive()
        }
        ticker.stop()
        let t1 = now()
        let dt = t1.sub(t0)
        let target = 3 * delta * ((count / 2) as Duration)
        let slop = target * 3 / 10
        if dt < target - slop or dt > target + slop {
            errs = errs.appending(fmt::sprintf("%d %s ticks then %d %s ticks took %s, expected [%s,%s]", count / 2, delta, count / 2, delta * 2, dt, target - slop, target + slop))
            if dt > target + slop {
                sleep(SECOND / 2)
            }
            continue
        }
        sleep(2 * delta)
        wait race {
            ticker.c.receive() => {
                errs = errs.appending("Ticker did not shut down")
                continue
            }
            _ => {
            }
        }
        if errs.length() > 0 {
            t.logf("saw %d errors, ignoring to avoid flakiness", errs.length())
            log_errs()
        }
        return
    }
    t.errorf("saw %d errors", errs.length())
    log_errs()
}

//go:linkname test_ticker_stop_with_direct_initialization time.TestTickerStopWithDirectInitialization
// Issue 21874
export function test_ticker_stop_with_direct_initialization(t: &testing::T) {
    let c = Channel<Time>::new()
    let mutable tk = &Ticker { c: c }
    tk.stop()
}

//go:linkname test_teardown time.TestTeardown
// Test that a bug tearing down a ticker has been fixed. This routine should not deadlock.
export function test_teardown(mutable t: &testing::T) {
    t.parallel()
    let mutable delta = 100 * MILLISECOND
    if testing::short() {
        delta = 20 * MILLISECOND
    }
    for _ in 0..<3 {
        let mutable ticker = new_ticker(delta)
        ticker.c.receive()
        ticker.stop()
    }
}

//go:linkname test_tick time.TestTick
// Test the Tick convenience wrapper.
export function test_tick(mutable t: &testing::T) {
    {
        let got = tick(-1)
        if got != nil {
            t.errorf("Tick(-1) = %v; want nil", got)
        }
    }
}

//go:linkname test_new_ticker_lt_zero_duration time.TestNewTickerLtZeroDuration
// Test that NewTicker panics when given a duration less than zero.
export function test_new_ticker_lt_zero_duration(mutable t: &testing::T) {
    defer function() {
        {
            let err = recover()
            if err == nil {
                t.errorf("NewTicker(-1) should have panicked")
            }
        }
    }()
    new_ticker(-1)
}

//go:linkname test_ticker_reset_lt_zero_duration time.TestTickerResetLtZeroDuration
// Test that Ticker.Reset panics when given a duration less than zero.
export function test_ticker_reset_lt_zero_duration(mutable t: &testing::T) {
    defer function() {
        {
            let err = recover()
            if err == nil {
                t.errorf("Ticker.Reset(0) should have panicked")
            }
        }
    }()
    let mutable tk = new_ticker(SECOND)
    tk.reset(0)
}

//go:linkname test_long_adjust_timers time.TestLongAdjustTimers
export function test_long_adjust_timers(mutable t: &testing::T) {
    if runtime::GOOS == "android" or runtime::GOOS == "ios" or runtime::GOOS == "plan9" {
        t.skipf("skipping on %s - too slow", runtime::GOOS)
    }
    if testing::short() and runtime::num_cpu() < 2 {
        t.skipf("skipping in short mode, insufficient CPUs")
    }
    t.parallel()
    let mutable wg = sync::WaitGroup {}
    defer wg.wait()
    // Build up the timer heap.
    const COUNT = 5000
    wg.add(COUNT)
    for _ in 0..<COUNT {
        concurrently { function() {
            defer wg.done()
            sleep(10 * MICROSECOND)
        }() }
    }
    for _ in 0..<COUNT {
        sleep(1 * MICROSECOND)
    }
    let done = Channel<boolean>::new()
    after_func(60 * SECOND, function() {
        done.close()
    })
    let in_q = Channel<() -> unit>::new()
    let out_q = Channel<() -> unit>::new()
    defer in_q.close()
    wg.add(1)
    concurrently { function() {
        defer wg.done()
        defer out_q.close()
        let mutable q: [() -> unit] = nil
        loop {
            let mutable send_to: Channel<() -> unit> = nil
            let mutable send: () -> unit = nil
            if q.length() > 0 {
                send_to = out_q
                send = q[0]
            }
            wait race {
                send_to.send(send) => {
                    q = q[1..]
                }
                let (f, ok) = in_q.receive() => {
                    if not ok {
                        return
                    }
                    q = q.appending(f)
                }
                done.receive() => {
                    return
                }
            }
        }
    }() }
    for i in 0..<50000 {
        const TRY = 20
        for _ in 0..<TRY {
            in_q.send(function() {
            })
        }
        for _ in 0..<TRY {
            wait race {
                let (_, ok) = out_q.receive() => {
                    if not ok {
                        t.fatal("output channel is closed")
                    }
                }
                after(5 * SECOND).receive() => {
                    t.fatalf("failed to read work, iteration %d", i)
                }
                done.receive() => {
                    t.fatal("timer expired")
                }
            }
        }
    }
}

//go:linkname benchmark_ticker time.BenchmarkTicker
export function benchmark_ticker(b: &testing::B) {
    benchmark(b, function(mutable pb: &testing::PB) {
        let mutable ticker = new_ticker(NANOSECOND)
        while pb.next() {
            ticker.c.receive()
        }
        ticker.stop()
    })
}

//go:linkname benchmark_ticker_reset time.BenchmarkTickerReset
export function benchmark_ticker_reset(b: &testing::B) {
    benchmark(b, function(mutable pb: &testing::PB) {
        let mutable ticker = new_ticker(NANOSECOND)
        while pb.next() {
            ticker.reset(NANOSECOND * 2)
        }
        ticker.stop()
    })
}

//go:linkname benchmark_ticker_reset_naive time.BenchmarkTickerResetNaive
export function benchmark_ticker_reset_naive(b: &testing::B) {
    benchmark(b, function(mutable pb: &testing::PB) {
        let mutable ticker = new_ticker(NANOSECOND)
        while pb.next() {
            ticker.stop()
            ticker = new_ticker(NANOSECOND * 2)
        }
        ticker.stop()
    })
}

//go:linkname test_timer_gc time.TestTimerGC
export function test_timer_gc(t: &testing::T) {
    let run = function(mutable t: &testing::T, what: string, f: () -> unit) {
        t.helper()
        t.run(what, function(mutable t: &testing::T) {
            t.helper()
            const N = 1e4
            let mutable stats = runtime::MemStats {}
            runtime::gc()
            runtime::gc()
            runtime::gc()
            runtime::read_mem_stats(&stats)
            let before = (stats.mallocs - stats.frees) as int64
            {
                let mutable j = 0
                while j < N {
                    f()
                    j += 1
                }
            }
            runtime::gc()
            runtime::gc()
            runtime::gc()
            runtime::read_mem_stats(&stats)
            let after = (stats.mallocs - stats.frees) as int64
            let mutable inuse = after - before
            if inuse >= N {
                t.errorf("%s did not get GC'ed: %d allocations", what, inuse)
                sleep(1 * SECOND)
                runtime::read_mem_stats(&stats)
                let after = (stats.mallocs - stats.frees) as int64
                inuse = after - before
                t.errorf("after a sleep: %d allocations", inuse)
            }
        })
    }
    run(t, "After", function() {
        after(HOUR)
    })
    run(t, "Tick", function() {
        tick(HOUR)
    })
    run(t, "NewTimer", function() {
        new_timer(HOUR)
    })
    run(t, "NewTicker", function() {
        new_ticker(HOUR)
    })
    run(t, "NewTimerStop", function() {
        new_timer(HOUR).stop()
    })
    run(t, "NewTickerStop", function() {
        new_ticker(HOUR).stop()
    })
}

//go:linkname test_chan time.TestChan
export function test_chan(mutable t: &testing::T) {
    t.run("Timer", function(t: &testing::T) {
        let tim = new_timer(10000 * SECOND)
        test_timer_chan(t, tim, tim.c)
    })
    t.run("Ticker", function(t: &testing::T) {
        let tim = &TickerTimer { ticker: new_ticker(10000 * SECOND) }
        test_timer_chan(t, tim, tim.ticker.c)
    })
}

interface Timer_local {
    function stop() -> boolean
    function reset(_: Duration) -> boolean
}

// TickerTimer is a Timer with Reset and Stop methods that return bools,
// to have the same signatures as Timer.
struct TickerTimer {
    export ticker: &Ticker,
    stopped: boolean,
}

export function (mutable t: &TickerTimer).stop() -> boolean {
    let pending = not t.stopped
    t.stopped = true
    t.ticker.stop()
    return pending
}

export function (mutable t: &TickerTimer).reset(d: Duration) -> boolean {
    let pending = not t.stopped
    t.stopped = false
    t.ticker.reset(d)
    return pending
}

//go:linkname test_timer_chan time.testTimerChan
function test_timer_chan(mutable t: &testing::T, tim: Timer_local, c_1: Channel<Time>) {
    let (_, is_timer) = try_as<&Timer>(tim)
    let is_ticker = not is_timer
    const SCHED = 10 * MILLISECOND
    const TRIES = 100
    const DRAIN_TRIES = 5
    let no_tick = function() {
        t.helper()
        wait race {
            _ => {
            }
            c_1.receive() => {
                t.errorf("extra tick")
            }
        }
    }
    let assert_tick = function() {
        t.helper()
        wait race {
            _ => {
            }
            c_1.receive() => {
                return
            }
        }
        for _ in 0..<TRIES {
            sleep(SCHED)
            wait race {
                _ => {
                }
                c_1.receive() => {
                    return
                }
            }
        }
        t.errorf("missing tick")
    }
    tim.stop()
    no_tick()
    tim.reset(10000 * SECOND)
    no_tick()
    tim.reset(1)
    sleep(SCHED)
    {
        let l = c_1.length()
        let c = c_1.capacity()
        if l != 0 or c != 0 {
            t.fatalf("len(C), cap(C) = %d, %d, want 0, 0", l, c)
        }
    }
    assert_tick()
    sleep(SCHED)
    tim.reset(10000 * SECOND)
    no_tick()
    let not_done = function(done: Channel<boolean>) {
        t.helper()
        wait race {
            _ => {
            }
            done.receive() => {
                t.fatalf("early done")
            }
        }
    }
    let wait_done = function(done: Channel<boolean>) {
        t.helper()
        for _ in 0..<TRIES {
            sleep(SCHED)
            wait race {
                done.receive() => {
                    return
                }
                _ => {
                }
            }
        }
        t.fatalf("never got done")
    }
    tim.reset(10000 * SECOND)
    let mutable done = Channel<boolean>::new()
    not_done(done)
    concurrently { function() {
        c_1.receive()
        done.close()
    }() }
    sleep(SCHED)
    not_done(done)
    tim.reset(20000 * SECOND)
    sleep(SCHED)
    not_done(done)
    tim.reset(1)
    wait_done(done)
    if is_ticker {
        assert_tick()
    } else {
        no_tick()
    }
    tim.stop()
    no_tick()
    tim.reset(10000 * SECOND)
    done = Channel<boolean>::new(2)
    let done1 = Channel<boolean>::new()
    let done2 = Channel<boolean>::new()
    let mutable stop = Channel<boolean>::new()
    concurrently { function() {
        wait race {
            c_1.receive() => {
                done.send(true)
            }
            stop.receive() => {
            }
        }
        done1.close()
    }() }
    concurrently { function() {
        wait race {
            c_1.receive() => {
                done.send(true)
            }
            stop.receive() => {
            }
        }
        done2.close()
    }() }
    sleep(SCHED)
    not_done(done)
    tim.reset(SCHED / 2)
    sleep(SCHED)
    wait_done(done)
    tim.stop()
    stop.close()
    wait_done(done1)
    wait_done(done2)
    if is_ticker {
        wait race {
            _ => {
            }
            done.receive() => {
            }
        }
        wait race {
            _ => {
            }
            c_1.receive() => {
            }
        }
    }
    not_done(done)
    stop = Channel<boolean>::new()
    done = Channel<boolean>::new(2)
    for _ in 0..<2 {
        concurrently { function() {
            wait race {
                c_1.receive() => {
                    panic("unexpected data")
                }
                stop.receive() => {
                }
            }
            done.send(true)
        }() }
    }
    sleep(SCHED)
    stop.close()
    wait_done(done)
    wait_done(done)
    tim.reset(1)
    sleep(10 * MILLISECOND)
    {
        let pending = tim.stop()
        if pending != true {
            t.errorf("tim.Stop() = %v, want true", pending)
        }
    }
    no_tick()
    tim.reset(HOUR)
    no_tick()
    {
        let pending = tim.reset(1)
        if pending != true {
            t.errorf("tim.Stop() = %v, want true", pending)
        }
    }
    assert_tick()
    sleep(10 * MILLISECOND)
    if is_ticker {
        assert_tick()
        sleep(10 * MILLISECOND)
    } else {
        no_tick()
    }
    {
        let pending = tim.reset(HOUR)
        let want = is_ticker
        if pending != want {
            t.errorf("tim.Stop() = %v, want %v", pending, want)
        }
    }
    no_tick()
}

//go:linkname test_manual_ticker time.TestManualTicker
export function test_manual_ticker(t: &testing::T) {
    let c = Channel<Time>::new()
    let mutable tick = &Ticker { c: c }
    tick.stop()
}

//go:linkname test_after_times time.TestAfterTimes
export function test_after_times(mutable t: &testing::T) {
    t.parallel()
    for _ in 0..<10 {
        let start = now()
        let c = after(10 * MILLISECOND)
        sleep(500 * MILLISECOND)
        let dt = (c.receive()).sub(start)
        if dt < 400 * MILLISECOND {
            return
        }
        t.logf("After(10ms) time is +%v, want <400ms", dt)
    }
    t.errorf("not working")
}

//go:linkname test_tick_times time.TestTickTimes
export function test_tick_times(mutable t: &testing::T) {
    t.parallel()
    for _ in 0..<10 {
        let start = now()
        let c = tick(10 * MILLISECOND)
        sleep(500 * MILLISECOND)
        let dt = (c.receive()).sub(start)
        if dt < 400 * MILLISECOND {
            return
        }
        t.logf("Tick(10ms) time is +%v, want <400ms", dt)
    }
    t.errorf("not working")
}
