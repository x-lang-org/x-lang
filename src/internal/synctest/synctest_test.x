// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/synctest/synctest_test.go
module synctest_test

import context
import fmt
import internal.synctest
import internal.testenv
import iter
import os
import reflect
import runtime
import slices
import strconv
import strings
import sync
import sync.atomic
import testing
import time
import weak
import unsafe as _

//go:linkname test_now internal/synctest.TestNow
export function test_now(mutable t: &testing::T) {
    let start = time::date(2000, 1, 1, 0, 0, 0, 0, time::utc).in(time::local)
    synctest::run(function() {
        {
            let got = time::now()
            let want = start
            if not got.equal(want) {
                t.errorf("at start: time.Now = %v, want %v", got, want)
            }
        }
        concurrently { function() {
            {
                let got = time::now()
                let want = start
                if not got.equal(want) {
                    t.errorf("time.Now = %v, want %v", got, want)
                }
            }
        }() }
        time::sleep(1 * time::SECOND)
        {
            let got = time::now()
            let want = start.add(1 * time::SECOND)
            if not got.equal(want) {
                t.errorf("after sleep: time.Now = %v, want %v", got, want)
            }
        }
    })
}

//go:linkname test_monotonic_clock internal/synctest.TestMonotonicClock
// test_monotonic_clock exercises comparing times from within a bubble
// with ones from outside the bubble.
export function test_monotonic_clock(mutable t: &testing::T) {
    let start = time::now()
    synctest::run(function() {
        time::sleep(time::until(start.round(0)))
        {
            let got = time::now().in(time::utc)
            let want = start.in(time::utc)
            if not got.equal(want) {
                t.fatalf("time.Now() = %v, want %v", got, want)
            }
        }
        let wait = 1 * time::SECOND
        time::sleep(wait)
        {
            let got = time::since(start)
            if got != wait {
                t.fatalf("time.Since(start) = %v, want %v", got, wait)
            }
        }
        {
            let got = time::now().sub(start)
            if got != wait {
                t.fatalf("time.Now().Sub(start) = %v, want %v", got, wait)
            }
        }
    })
}

//go:linkname test_run_empty internal/synctest.TestRunEmpty
export function test_run_empty(t: &testing::T) {
    synctest::run(function() {
    })
}

//go:linkname test_simple_wait internal/synctest.TestSimpleWait
export function test_simple_wait(t: &testing::T) {
    synctest::run(function() {
        synctest::wait()
    })
}

//go:linkname test_goroutine_wait internal/synctest.TestGoroutineWait
export function test_goroutine_wait(t: &testing::T) {
    synctest::run(function() {
        concurrently { function() {
        }() }
        synctest::wait()
    })
}

//go:linkname test_wait internal/synctest.TestWait
// test_wait starts a collection of tasks.
// It checks that synctest.Wait waits for all tasks to exit before returning.
export function test_wait(mutable t: &testing::T) {
    synctest::run(function() {
        let mutable done = false
        let ch = Channel<integer>::new()
        let mutable f: () -> unit = nil
        f = function() {
            let count = ch.receive()
            if count == 0 {
                done = true
            } else {
                concurrently { f() }
                ch.send(count - 1)
            }
        }
        concurrently { f() }
        ch.send(100)
        synctest::wait()
        if not done {
            t.fatalf("done = false, want true")
        }
    })
}

//go:linkname test_mallocs internal/synctest.TestMallocs
export function test_mallocs(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < 100 {
            synctest::run(function() {
                let mutable done = false
                let ch = Channel<[byte]>::new()
                let mutable f: () -> unit = nil
                f = function() {
                    let b = ch.receive()
                    if b.length() == 0 {
                        done = true
                    } else {
                        concurrently { f() }
                        ch.send(([byte])::with_length(b.length() - 1))
                    }
                }
                concurrently { f() }
                ch.send(([byte])::with_length(100))
                synctest::wait()
                if not done {
                    t.fatalf("done = false, want true")
                }
            })
            i += 1
        }
    }
}

//go:linkname test_timer_read_before_deadline internal/synctest.TestTimerReadBeforeDeadline
export function test_timer_read_before_deadline(mutable t: &testing::T) {
    synctest::run(function() {
        let start = time::now()
        let tm = time::new_timer(5 * time::SECOND)
        tm.c.receive()
        {
            let got = time::since(start)
            let want = 5 * time::SECOND
            if got != want {
                t.errorf("after sleep: time.Since(start) = %v, want %v", got, want)
            }
        }
    })
}

//go:linkname test_timer_read_after_deadline internal/synctest.TestTimerReadAfterDeadline
export function test_timer_read_after_deadline(mutable t: &testing::T) {
    synctest::run(function() {
        let delay = 1 * time::SECOND
        let want = time::now().add(delay)
        let tm = time::new_timer(delay)
        time::sleep(2 * delay)
        let got = tm.c.receive()
        if got != want {
            t.errorf("<-tm.C = %v, want %v", got, want)
        }
    })
}

//go:linkname test_timer_reset internal/synctest.TestTimerReset
export function test_timer_reset(mutable t: &testing::T) {
    synctest::run(function() {
        let start = time::now()
        let mutable tm = time::new_timer(1 * time::SECOND)
        {
            let got = tm.c.receive()
            let want = start.add(1 * time::SECOND)
            if got != want {
                t.errorf("first sleep: <-tm.C = %v, want %v", got, want)
            }
        }
        tm.reset(2 * time::SECOND)
        {
            let got = tm.c.receive()
            let want = start.add((1 + 2) * time::SECOND)
            if got != want {
                t.errorf("second sleep: <-tm.C = %v, want %v", got, want)
            }
        }
        tm.reset(3 * time::SECOND)
        time::sleep(1 * time::SECOND)
        tm.reset(3 * time::SECOND)
        {
            let got = tm.c.receive()
            let want = start.add((1 + 2 + 4) * time::SECOND)
            if got != want {
                t.errorf("third sleep: <-tm.C = %v, want %v", got, want)
            }
        }
    })
}

//go:linkname test_time_after internal/synctest.TestTimeAfter
export function test_time_after(mutable t: &testing::T) {
    synctest::run(function() {
        let mutable i = 0
        time::after_func(1 * time::SECOND, function() {
            i += 1
            concurrently { function() {
                time::sleep(1 * time::SECOND)
                i += 1
            }() }
        })
        time::sleep(3 * time::SECOND)
        synctest::wait()
        {
            let got = i
            let want = 2
            if got != want {
                t.errorf("after sleep and wait: i = %v, want %v", got, want)
            }
        }
    })
}

//go:linkname test_timer_after_bubble_exit internal/synctest.TestTimerAfterBubbleExit
export function test_timer_after_bubble_exit(mutable t: &testing::T) {
    let mutable run = false
    synctest::run(function() {
        time::after_func(1 * time::SECOND, function() {
            run = true
        })
    })
    if run {
        t.errorf("timer ran before bubble exit")
    }
}

//go:linkname test_timer_from_outside_bubble internal/synctest.TestTimerFromOutsideBubble
export function test_timer_from_outside_bubble(mutable t: &testing::T) {
    let mutable tm = time::new_timer(10 * time::MILLISECOND)
    synctest::run(function() {
        tm.c.receive()
    })
    if tm.stop() {
        t.errorf("synctest.Run unexpectedly returned before timer fired")
    }
}

//go:linkname test_timer_nondeterminism internal/synctest.TestTimerNondeterminism
// test_timer_nondeterminism verifies that timers firing at the same instant
// don't always fire in exactly the same order.
export function test_timer_nondeterminism(mutable t: &testing::T) {
    synctest::run(function() {
        const ITERATIONS = 1000
        let mutable seen1: boolean = false
        let mutable seen2: boolean = false
        for _ in 0..<ITERATIONS {
            let tm1 = time::new_timer(1)
            let tm2 = time::new_timer(1)
            wait race {
                tm1.c.receive() => {
                    seen1 = true
                }
                tm2.c.receive() => {
                    seen2 = true
                }
            }
            if seen1 and seen2 {
                return
            }
            synctest::wait()
        }
        t.errorf("after %v iterations, seen timer1:%v, timer2:%v; want both", ITERATIONS, seen1, seen2)
    })
}

//go:linkname test_sleep_nondeterminism internal/synctest.TestSleepNondeterminism
// test_sleep_nondeterminism verifies that tasks sleeping to the same instant
// don't always schedule in exactly the same order.
export function test_sleep_nondeterminism(mutable t: &testing::T) {
    synctest::run(function() {
        const ITERATIONS = 1000
        let mutable seen1: boolean = false
        let mutable seen2: boolean = false
        for _ in 0..<ITERATIONS {
            let mutable first = atomic::Int32 {}
            concurrently { function() {
                time::sleep(1)
                first.compare_and_swap(0, 1)
            }() }
            concurrently { function() {
                time::sleep(1)
                first.compare_and_swap(0, 2)
            }() }
            time::sleep(1)
            synctest::wait()
            {
                let v = first.load()
                when v is {
                    1 => {
                        seen1 = true
                    }
                    2 => {
                        seen2 = true
                    }
                    _ => {
                        t.fatalf("first = %v, want 1 or 2", v)
                    }
                }
            }
            if seen1 and seen2 {
                return
            }
            synctest::wait()
        }
        t.errorf("after %v iterations, seen goroutine 1:%v, 2:%v; want both", ITERATIONS, seen1, seen2)
    })
}

//go:linkname test_timer_runs_immediately internal/synctest.TestTimerRunsImmediately
// test_timer_runs_immediately verifies that a 0-duration timer sends on its channel
// without waiting for the bubble to block.
export function test_timer_runs_immediately(mutable t: &testing::T) {
    synctest::run(function() {
        let start = time::now()
        let tm = time::new_timer(0)
        wait race {
            let got = tm.c.receive() => {
                if not got.equal(start) {
                    t.errorf("<-tm.C = %v, want %v", got, start)
                }
            }
            _ => {
                t.errorf("0-duration timer channel is not readable; want it to be")
            }
        }
    })
}

//go:linkname test_timer_ran_in_past internal/synctest.TestTimerRanInPast
// TestTimerRunsLater verifies that reading from a timer's channel receives the
// timer fired, even when that time is in reading from a timer's channel receives the
// time the timer fired, even when that time is in the past.
export function test_timer_ran_in_past(mutable t: &testing::T) {
    synctest::run(function() {
        let delay = 1 * time::SECOND
        let want = time::now().add(delay)
        let tm = time::new_timer(delay)
        time::sleep(2 * delay)
        wait race {
            let got = tm.c.receive() => {
                if not got.equal(want) {
                    t.errorf("<-tm.C = %v, want %v", got, want)
                }
            }
            _ => {
                t.errorf("0-duration timer channel is not readable; want it to be")
            }
        }
    })
}

//go:linkname test_after_func_runs_immediately internal/synctest.TestAfterFuncRunsImmediately
// test_after_func_runs_immediately verifies that a 0-duration AfterFunc is scheduled
// without waiting for the bubble to block.
export function test_after_func_runs_immediately(t: &testing::T) {
    synctest::run(function() {
        let mutable b = atomic::Bool {}
        time::after_func(0, function() {
            b.store(true)
        })
        while not b.load() {
            runtime::gosched()
        }
    })
}

//go:linkname test_timer_reset_zero_do_not_hang internal/synctest.TestTimerResetZeroDoNotHang
// test_timer_reset_zero_do_not_hang verifies that using timer.Reset(0) does not
// cause the test to hang indefinitely. See https://go.dev/issue/76052.
export function test_timer_reset_zero_do_not_hang(t: &testing::T) {
    synctest::run(function() {
        let mutable timer = time::new_timer(0)
        let (ctx, cancel) = context::with_cancel(context::background())
        concurrently { function() {
            loop {
                wait race {
                    ctx.done().receive() => {
                        return
                    }
                    timer.c.receive() => {
                    }
                }
            }
        }() }
        synctest::wait()
        timer.reset(0)
        synctest::wait()
        cancel()
        synctest::wait()
    })
}

//go:linkname test_channel_from_outside_bubble internal/synctest.TestChannelFromOutsideBubble
export function test_channel_from_outside_bubble(mutable t: &testing::T) {
    let choutside = Channel<struct {}>::new()
    for test in [struct { desc: string, outside: (Channel<integer>) -> unit, inside: (Channel<integer>) -> unit } { desc: "read closed", outside: function(ch: Channel<integer>) {
        ch.close()
    }, inside: function(ch: Channel<integer>) {
        ch.receive()
    } }, struct { desc: string, outside: (Channel<integer>) -> unit, inside: (Channel<integer>) -> unit } { desc: "read value", outside: function(ch: Channel<integer>) {
        ch.send(0)
    }, inside: function(ch: Channel<integer>) {
        ch.receive()
    } }, struct { desc: string, outside: (Channel<integer>) -> unit, inside: (Channel<integer>) -> unit } { desc: "write value", outside: function(ch: Channel<integer>) {
        ch.receive()
    }, inside: function(ch: Channel<integer>) {
        ch.send(0)
    } }, struct { desc: string, outside: (Channel<integer>) -> unit, inside: (Channel<integer>) -> unit } { desc: "select outside only", outside: function(ch: Channel<integer>) {
        ch.close()
    }, inside: function(ch: Channel<integer>) {
        wait race {
            ch.receive() => {
            }
            choutside.receive() => {
            }
        }
    } }, struct { desc: string, outside: (Channel<integer>) -> unit, inside: (Channel<integer>) -> unit } { desc: "select mixed", outside: function(ch: Channel<integer>) {
        ch.close()
    }, inside: function(ch: Channel<integer>) {
        let ch2 = Channel<struct {}>::new()
        wait race {
            ch.receive() => {
            }
            ch2.receive() => {
            }
        }
    } }] {
        t.run(test.desc, function(t: &testing::T) {
            let ch = Channel<integer>::new()
            time::after_func(1 * time::MILLISECOND, function() {
                test.outside(ch)
            })
            synctest::run(function() {
                test.inside(ch)
            })
        })
    }
}

//go:linkname test_channel_moved_out_of_bubble internal/synctest.TestChannelMovedOutOfBubble
export function test_channel_moved_out_of_bubble(mutable t: &testing::T) {
    for test in [struct { desc: string, f: (Channel<struct {}>) -> unit, want_fatal: string } { desc: "receive", f: function(ch: Channel<struct {}>) {
        ch.receive()
    }, want_fatal: "receive on synctest channel from outside bubble" }, struct { desc: string, f: (Channel<struct {}>) -> unit, want_fatal: string } { desc: "send", f: function(ch: Channel<struct {}>) {
        ch.send(struct {})
    }, want_fatal: "send on synctest channel from outside bubble" }, struct { desc: string, f: (Channel<struct {}>) -> unit, want_fatal: string } { desc: "close", f: function(ch: Channel<struct {}>) {
        ch.close()
    }, want_fatal: "close of synctest channel from outside bubble" }] {
        t.run(test.desc, function(mutable t: &testing::T) {
            t.run("outside_bubble", function(t: &testing::T) {
                want_fatal(t, test.want_fatal, function() {
                    let donec = Channel<struct {}>::new()
                    let ch = Channel<Channel<struct {}>>::new()
                    concurrently { function() {
                        defer donec.close()
                        test.f(ch.receive())
                    }() }
                    synctest::run(function() {
                        ch.send(Channel<struct {}>::new())
                    })
                    donec.receive()
                })
            })
            t.run("different_bubble", function(t: &testing::T) {
                want_fatal(t, test.want_fatal, function() {
                    let donec = Channel<struct {}>::new()
                    let ch = Channel<Channel<struct {}>>::new()
                    concurrently { function() {
                        defer donec.close()
                        let c = ch.receive()
                        synctest::run(function() {
                            test.f(c)
                        })
                    }() }
                    synctest::run(function() {
                        ch.send(Channel<struct {}>::new())
                    })
                    donec.receive()
                })
            })
        })
    }
}

//go:linkname test_timer_from_inside_bubble internal/synctest.TestTimerFromInsideBubble
export function test_timer_from_inside_bubble(mutable t: &testing::T) {
    for test in [struct { desc: string, f: (&time::Timer) -> unit, want_fatal: string } { desc: "read channel", f: function(tm: &time::Timer) {
        tm.c.receive()
    }, want_fatal: "receive on synctest channel from outside bubble" }, struct { desc: string, f: (&time::Timer) -> unit, want_fatal: string } { desc: "Reset", f: function(mutable tm: &time::Timer) {
        tm.reset(1 * time::SECOND)
    }, want_fatal: "reset of synctest timer from outside bubble" }, struct { desc: string, f: (&time::Timer) -> unit, want_fatal: string } { desc: "Stop", f: function(mutable tm: &time::Timer) {
        tm.stop()
    }, want_fatal: "stop of synctest timer from outside bubble" }] {
        t.run(test.desc, function(t: &testing::T) {
            want_fatal(t, test.want_fatal, function() {
                let donec = Channel<struct {}>::new()
                let ch = Channel<&time::Timer>::new()
                concurrently { function() {
                    defer donec.close()
                    test.f(ch.receive())
                }() }
                synctest::run(function() {
                    let tm = time::new_timer(1 * time::SECOND)
                    ch.send(tm)
                })
                donec.receive()
            })
        })
    }
}

//go:linkname test_deadlock_root internal/synctest.TestDeadlockRoot
export function test_deadlock_root(t: &testing::T) {
    defer want_panic(t, "deadlock: all goroutines in bubble are blocked")
    synctest::run(function() {
        wait race {
        }
    })
}

//go:linkname test_deadlock_child internal/synctest.TestDeadlockChild
export function test_deadlock_child(t: &testing::T) {
    defer want_panic(t, "deadlock: main bubble goroutine has exited but blocked goroutines remain")
    synctest::run(function() {
        concurrently { function() {
            wait race {
            }
        }() }
    })
}

//go:linkname test_deadlock_ticker internal/synctest.TestDeadlockTicker
export function test_deadlock_ticker(mutable t: &testing::T) {
    defer want_panic(t, "deadlock: main bubble goroutine has exited but blocked goroutines remain")
    synctest::run(function() {
        concurrently { function() {
            for _ in time::tick(1 * time::SECOND) {
                t.errorf("ticker unexpectedly ran")
                return
            }
        }() }
    })
}

//go:linkname test_cond internal/synctest.TestCond
export function test_cond(mutable t: &testing::T) {
    synctest::run(function() {
        let mutable mu = sync::Mutex {}
        let mutable cond = sync::new_cond(&mu)
        let start = time::now()
        const WAIT_TIME = 1 * time::MILLISECOND
        concurrently { function() {
            time::sleep(WAIT_TIME)
            mu.lock()
            cond.signal()
            mu.unlock()
            time::sleep(WAIT_TIME)
            mu.lock()
            cond.broadcast()
            mu.unlock()
        }() }
        mu.lock()
        cond.wait()
        mu.unlock()
        {
            let got = time::since(start)
            let want = WAIT_TIME
            if got != want {
                t.errorf("after cond.Signal: time elapsed = %v, want %v", got, want)
            }
        }
        let mutable waiter_done = false
        concurrently { function() {
            mu.lock()
            cond.wait()
            mu.unlock()
            waiter_done = true
        }() }
        mu.lock()
        cond.wait()
        mu.unlock()
        synctest::wait()
        if not waiter_done {
            t.errorf("after cond.Broadcast: waiter not done")
        }
        {
            let got = time::since(start)
            let want = 2 * WAIT_TIME
            if got != want {
                t.errorf("after cond.Broadcast: time elapsed = %v, want %v", got, want)
            }
        }
    })
}

//go:linkname test_iterator_push internal/synctest.TestIteratorPush
export function test_iterator_push(mutable t: &testing::T) {
    synctest::run(function() {
        let seq = function(yield: (time::Time) -> boolean) {
            while yield(time::now()) {
                time::sleep(1 * time::SECOND)
            }
        }
        let mutable got: [time::Time] = nil
        concurrently { function() {
            for now in seq {
                got = got.appending(now)
                if got.length() >= 3 {
                    break
                }
            }
        }() }
        let want: [time::Time] = [time::now(), time::now().add(1 * time::SECOND), time::now().add(2 * time::SECOND)]
        time::sleep(5 * time::SECOND)
        synctest::wait()
        if not slices::equal(got, want) {
            t.errorf("got: %v; want: %v", got, want)
        }
    })
}

//go:linkname test_iterator_pull internal/synctest.TestIteratorPull
export function test_iterator_pull(mutable t: &testing::T) {
    synctest::run(function() {
        let seq = function(yield: (time::Time) -> boolean) {
            while yield(time::now()) {
                time::sleep(1 * time::SECOND)
            }
        }
        let mutable got: [time::Time] = nil
        concurrently { function() {
            let (next, stop) = iter::pull(seq)
            defer stop()
            while got.length() < 3 {
                let (now, _) = next()
                got = got.appending(now)
            }
        }() }
        let want: [time::Time] = [time::now(), time::now().add(1 * time::SECOND), time::now().add(2 * time::SECOND)]
        time::sleep(5 * time::SECOND)
        synctest::wait()
        if not slices::equal(got, want) {
            t.errorf("got: %v; want: %v", got, want)
        }
    })
}

//go:linkname test_reflect_func_of internal/synctest.TestReflectFuncOf
export function test_reflect_func_of(t: &testing::T) {
    let mkfunc = function(name: string, i: integer) {
        reflect::func_of([reflect::struct_of([reflect::StructField { name: name + strconv::itoa(i), type: reflect::type_of(0) }])], nil, false)
    }
    concurrently { function() {
        {
            let mutable i = 0
            while i < 100000 {
                mkfunc("A", i)
                i += 1
            }
        }
    }() }
    synctest::run(function() {
        {
            let mutable i = 0
            while i < 100000 {
                mkfunc("A", i)
                i += 1
            }
        }
    })
}

//go:linkname test_wait_group_in_bubble internal/synctest.TestWaitGroupInBubble
export function test_wait_group_in_bubble(mutable t: &testing::T) {
    synctest::run(function() {
        let mutable wg = sync::WaitGroup {}
        wg.add(1)
        const DELAY = 1 * time::SECOND
        concurrently { function() {
            time::sleep(DELAY)
            wg.done()
        }() }
        let start = time::now()
        wg.wait()
        {
            let got = time::since(start)
            if got != DELAY {
                t.fatalf("WaitGroup.Wait() took %v, want %v", got, DELAY)
            }
        }
    })
}

//go:linkname test_wait_group_racing_adds internal/synctest.TestWaitGroupRacingAdds
// https://go.dev/issue/74386
export function test_wait_group_racing_adds(t: &testing::T) {
    synctest::run(function() {
        let mutable wg = sync::WaitGroup {}
        for _ in 0..<100 {
            wg.go(function() {
            })
        }
        wg.wait()
    })
}

//go:linkname test_wait_group_out_of_bubble internal/synctest.TestWaitGroupOutOfBubble
export function test_wait_group_out_of_bubble(mutable t: &testing::T) {
    let mutable wg = sync::WaitGroup {}
    wg.add(1)
    let donec = Channel<struct {}>::new()
    concurrently { synctest::run(function() {
        wg.wait()
        donec.close()
    }) }
    wait race {
        donec.receive() => {
            t.fatalf("synctest.Run finished before WaitGroup.Done called")
        }
        time::after(1 * time::MILLISECOND).receive() => {
        }
    }
    wg.done()
    donec.receive()
}

//go:linkname test_wait_group_moved_into_bubble internal/synctest.TestWaitGroupMovedIntoBubble
export function test_wait_group_moved_into_bubble(t: &testing::T) {
    want_fatal(t, "fatal error: sync: WaitGroup.Add called from inside and outside synctest bubble", function() {
        let mutable wg = sync::WaitGroup {}
        wg.add(1)
        synctest::run(function() {
            wg.add(1)
        })
    })
}

//go:linkname test_wait_group_moved_out_of_bubble internal/synctest.TestWaitGroupMovedOutOfBubble
export function test_wait_group_moved_out_of_bubble(t: &testing::T) {
    want_fatal(t, "fatal error: sync: WaitGroup.Add called from inside and outside synctest bubble", function() {
        let mutable wg = sync::WaitGroup {}
        synctest::run(function() {
            wg.add(1)
        })
        wg.add(1)
    })
}

//go:linkname test_wait_group_moved_between_bubbles_with_non_zero_count internal/synctest.TestWaitGroupMovedBetweenBubblesWithNonZeroCount
export function test_wait_group_moved_between_bubbles_with_non_zero_count(t: &testing::T) {
    want_fatal(t, "fatal error: sync: WaitGroup.Add called from multiple synctest bubbles", function() {
        let mutable wg = sync::WaitGroup {}
        synctest::run(function() {
            wg.add(1)
        })
        synctest::run(function() {
            wg.add(1)
        })
    })
}

//go:linkname test_wait_group_disassociate_in_wait internal/synctest.TestWaitGroupDisassociateInWait
export function test_wait_group_disassociate_in_wait(t: &testing::T) {
    let mutable wg = sync::WaitGroup {}
    synctest::run(function() {
        wg.add(1)
        wg.done()
        wg.wait()
    })
    synctest::run(function() {
        wg.add(1)
        wg.done()
    })
}

//go:linkname test_wait_group_disassociate_in_add internal/synctest.TestWaitGroupDisassociateInAdd
export function test_wait_group_disassociate_in_add(t: &testing::T) {
    let mutable wg = sync::WaitGroup {}
    synctest::run(function() {
        wg.add(1)
        concurrently { wg.wait() }
        synctest::wait()
        wg.done()
    })
    synctest::run(function() {
        wg.add(1)
        wg.done()
    })
}

//go:linkname test_wait_group_linker_allocated_wg internal/synctest.testWaitGroupLinkerAllocatedWG
let mutable test_wait_group_linker_allocated_wg: sync::WaitGroup

//go:linkname test_wait_group_linker_allocated internal/synctest.TestWaitGroupLinkerAllocated
export function test_wait_group_linker_allocated(t: &testing::T) {
    synctest::run(function() {
        test_wait_group_linker_allocated_wg.go(function() {
        })
        test_wait_group_linker_allocated_wg.wait()
    })
}

//go:linkname test_wait_group_heap_allocated_wg internal/synctest.testWaitGroupHeapAllocatedWG
let mutable test_wait_group_heap_allocated_wg = &sync::WaitGroup {}

//go:linkname test_wait_group_heap_allocated internal/synctest.TestWaitGroupHeapAllocated
export function test_wait_group_heap_allocated(t: &testing::T) {
    synctest::run(function() {
        test_wait_group_heap_allocated_wg.add(1)
        concurrently { test_wait_group_heap_allocated_wg.wait() }
        synctest::wait()
        test_wait_group_heap_allocated_wg.done()
    })
}

//go:linkname test_wait_group_many_bubbles internal/synctest.TestWaitGroupManyBubbles
// Issue #75134: Many racing bubble associations.
export function test_wait_group_many_bubbles(t: &testing::T) {
    let mutable wg = sync::WaitGroup {}
    for _ in 0..<100 {
        wg.go(function() {
            synctest::run(function() {
                let cancelc = Channel<struct {}>::new()
                let mutable wg2 = sync::WaitGroup {}
                for _ in 0..<100 {
                    wg2.go(function() {
                        cancelc.receive()
                    })
                }
                synctest::wait()
                cancelc.close()
                wg2.wait()
            })
        })
    }
    wg.wait()
}

//go:linkname test_happens_before internal/synctest.TestHappensBefore
export function test_happens_before(mutable t: &testing::T) {
    let mutable v1: integer = 0
    let mutable v2: integer = 0
    synctest::run(function() {
        v1 += 1
        v2 += 1
        concurrently { function() {
            v1 += 1
        }() }
        concurrently { function() {
            v2 += 1
        }() }
        synctest::wait()
        v1 += 1
        v2 += 1
        let ch1 = Channel<struct {}>::new()
        concurrently { function() {
            v1 += 1
            ch1.receive()
        }() }
        concurrently { function() {
            v2 += 1
            ch1.receive()
        }() }
        synctest::wait()
        v1 += 1
        v2 += 1
        ch1.close()
        time::after_func(0, function() {
            v1 += 1
        })
        time::after_func(0, function() {
            v2 += 1
        })
        synctest::wait()
        v1 += 1
        v2 += 1
        let ch2 = Channel<struct {}>::new()
        time::after_func(0, function() {
            v1 += 1
            ch2.receive()
        })
        time::after_func(0, function() {
            v2 += 1
            ch2.receive()
        })
        synctest::wait()
        v1 += 1
        v2 += 1
        ch2.close()
    })
    synctest::run(function() {
        concurrently { function() {
            concurrently { function() {
                v1 += 1
            }() }
        }() }
        concurrently { function() {
            concurrently { function() {
                v2 += 1
            }() }
        }() }
    })
    {
        let got = v1
        let want = 10
        if got != want {
            t.errorf("v1 = %v, want %v", got, want)
        }
    }
    {
        let got = v2
        let want = 10
        if got != want {
            t.errorf("v2 = %v, want %v", got, want)
        }
    }
}

//go:linkname test_weak internal/synctest.TestWeak
// https://go.dev/issue/73817
export function test_weak(t: &testing::T) {
    synctest::run(function() {
        for _ in 0..<5 {
            runtime::gc()
            let mutable b = ([byte])::with_length(1024)
            weak::make(&b)
        }
    })
}

//go:linkname want_panic internal/synctest.wantPanic
function want_panic(mutable t: &testing::T, want: string) {
    {
        let e = recover()
        if e != nil {
            {
                let got = fmt::sprint(e)
                if got != want {
                    t.errorf("got panic message %q, want %q", got, want)
                }
            }
        } else {
            t.errorf("got no panic, want one")
        }
    }
}

//go:linkname want_fatal internal/synctest.wantFatal
function want_fatal(mutable t: &testing::T, want: string, f: () -> unit) {
    t.helper()
    if os::getenv("GO_WANT_HELPER_PROCESS") == "1" {
        f()
        return
    }
    let mutable cmd = testenv::command(t, testenv::executable(t), "-test.run=^" + t.name() + "$")
    cmd = testenv::clean_cmd_env(cmd)
    cmd.env = cmd.env.appending("GO_WANT_HELPER_PROCESS=1")
    let (out, err) = cmd.combined_output()
    if err == nil {
        t.errorf("expected test function to panic, but test returned successfully")
    }
    if not strings::contains(out as string, want) {
        t.errorf("wanted test output contaiing %q; got %q", want, out as string)
    }
}
