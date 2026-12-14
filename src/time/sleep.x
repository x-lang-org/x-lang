// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/time/sleep.go
module time

import unsafe

//go:linkname sleep time.Sleep
// sleep pauses the current task for at least the duration d.
// A negative or zero duration causes Sleep to return immediately.
export extern function sleep(d: Duration)

//go:linkname sync_timer time.syncTimer
// sync_timer returns c as an unsafe.Pointer, for passing to newTimer.
function sync_timer(mutable c: Channel<Time>) -> unsafe::Pointer {
    return *((&c) as unsafe::Pointer as &unsafe::Pointer)
}

//go:linkname when_val time.when
// when_val is a helper function for setting the 'when' field of a runtimeTimer.
// It returns what the time will be, in nanoseconds, Duration d in the future.
// If d is negative, it is ignored. If the returned value would be less than
// zero because of an overflow, MaxInt64 is returned.
function when_val(d: Duration) -> int64 {
    if d <= 0 {
        return runtime_nano()
    }
    let mutable t = runtime_nano() + (d as int64)
    if t < 0 {
        t = (1 << 63) - 1
    }
    return t
}

// The arg cp is a chan Time, but the declaration in runtime uses a pointer,
// so we use a pointer here too. This keeps some tools that aggressively
// compare linknamed symbol definitions happier.
//go:linkname new_timer_inner time.newTimer
extern function new_timer_inner(when_val: int64, period: int64, f: (any, uintptr, int64) -> unit, arg: any, cp: unsafe::Pointer) -> &Timer

//go:linkname stop_timer time.stopTimer
extern function stop_timer(_: &Timer) -> boolean

//go:linkname reset_timer time.resetTimer
extern function reset_timer(t: &Timer, when_val: int64, period: int64) -> boolean

// The Timer type represents a single event.
// When the Timer expires, the current time will be sent on C,
// unless the Timer was created by `after_func`.
// A Timer must be created with `new_timer` or AfterFunc.
export struct Timer {
    export c: Channel<Time>,
    init_timer: boolean,
}

// Timer.stop prevents the `Timer` from firing.
// It returns true if the call stops the timer, false if the timer has already
// expired or been stopped.
// For a func-based timer created with [AfterFunc](d, f),
// if t.Stop returns false, then the timer has already expired
// and the function f has been started in its own task;
// Stop does not wait for f to complete before returning.
// If the caller needs to know whether f is completed,
// it must coordinate with f explicitly.
// For a chan-based timer created with NewTimer(d), as of Go 1.23,
// any receive from t.C after Stop has returned is guaranteed to block
// rather than receive a stale time value from before the Stop;
// if the program has not received from t.C already and the timer is
// running, Stop is guaranteed to return true.
// Before Go 1.23, the only safe way to use Stop was insert an extra
// <-t.C if Stop returned false to drain a potential stale value.
// See the `new_timer` documentation for more details.
export function (t: &Timer).stop() -> boolean {
    if not t.init_timer {
        panic("time: Stop called on uninitialized Timer")
    }
    return stop_timer(t)
}

//go:linkname new_timer time.NewTimer
// new_timer creates a new Timer that will send
// the current time on its channel after at least duration d.
// Before Go 1.23, the garbage collector did not recover
// timers that had not yet expired or been stopped, so code often
// immediately deferred t.Stop after calling NewTimer, to make
// the timer recoverable when it was no longer needed.
// As of Go 1.23, the garbage collector can recover unreferenced
// timers, even if they haven't expired or been stopped.
// The Stop method is no longer necessary to help the garbage collector.
// (Code may of course still want to call Stop to stop the timer for other reasons.)
// Before Go 1.23, the channel associated with a Timer was
// asynchronous (buffered, capacity 1), which meant that
// stale time values could be received even after `Timer.stop`
// or `Timer.reset` returned.
// As of Go 1.23, the channel is synchronous (unbuffered, capacity 0),
// eliminating the possibility of those stale values.
export function new_timer(d: Duration) -> &Timer {
    let c = Channel<Time>::new(1)
    let mutable t = new_timer_inner(when_val(d), 0, send_time, c, sync_timer(c))
    t.c = c
    return t
}

// Timer.reset changes the timer to expire after duration d.
// It returns true if the timer had been active, false if the timer had
// expired or been stopped.
// For a func-based timer created with [AfterFunc](d, f), Reset either reschedules
// when f will run, in which case Reset returns true, or schedules f
// to run again, in which case it returns false.
// When Reset returns false, Reset neither waits for the prior f to
// complete before returning nor does it guarantee that the subsequent
// task running f does not run concurrently with the prior
// one. If the caller needs to know whether the prior execution of
// f is completed, it must coordinate with f explicitly.
// For a chan-based timer created with NewTimer, as of Go 1.23,
// any receive from t.C after Reset has returned is guaranteed not
// to receive a time value corresponding to the previous timer settings;
// if the program has not received from t.C already and the timer is
// running, Reset is guaranteed to return true.
// Before Go 1.23, the only safe way to use Reset was to call `Timer.stop`
// and explicitly drain the timer first.
// See the `new_timer` documentation for more details.
export function (t: &Timer).reset(d: Duration) -> boolean {
    if not t.init_timer {
        panic("time: Reset called on uninitialized Timer")
    }
    let w = when_val(d)
    return reset_timer(t, w, 0)
}

//go:linkname send_time time.sendTime
// send_time does a non-blocking send of the current time on c.
function send_time(c: any, seq: uintptr, delta: int64) {
    wait race {
        assert_as<Channel<Time>>(c).send(now().add((-delta) as Duration)) => {
        }
        _ => {
        }
    }
}

//go:linkname after time.After
// after waits for the duration to elapse and then sends the current time
// on the returned channel.
// It is equivalent to [NewTimer](d).C.
// Before Go 1.23, this documentation warned that the underlying
// `Timer` would not be recovered by the garbage collector until the
// timer fired, and that if efficiency was a concern, code should use
// NewTimer instead and call `Timer.stop` if the timer is no longer needed.
// As of Go 1.23, the garbage collector can recover unreferenced,
// unstopped timers. There is no reason to prefer NewTimer when After will do.
export function after(d: Duration) -> Channel<Time> {
    return new_timer(d).c
}

//go:linkname after_func time.AfterFunc
// after_func waits for the duration to elapse and then calls f
// in its own task. It returns a `Timer` that can
// be used to cancel the call using its Stop method.
// The returned Timer's C field is not used and will be nil.
export function after_func(d: Duration, f: () -> unit) -> &Timer {
    return new_timer_inner(when_val(d), 0, go_func, f, nil)
}

//go:linkname go_func time.goFunc
function go_func(arg: any, seq: uintptr, delta: int64) {
    concurrently { (assert_as<() -> unit>(arg))() }
}
