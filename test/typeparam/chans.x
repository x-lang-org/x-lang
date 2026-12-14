// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package chans provides utility functions for working with channels.

// X 0.0.1 — test/typeparam/chans.x
module main

import context
import fmt
import runtime
import sort
import sync
import time

// _Equal reports whether two slices are equal: the same length and all
// elements equal. All floating point NaNs are considered equal.
function slice_equal<Elem: Comparable>(s1: [Elem], s2: [Elem]) -> boolean {
    if s1.length() != s2.length() {
        return false
    }
    for (i, v1) in s1 {
        let v2 = s2[i]
        if v1 != v2 {
            let is_nan = function(f: Elem) -> boolean {
                return f != f
            }
            if not is_nan(v1) or not is_nan(v2) {
                return false
            }
        }
    }
    return true
}

// read_all reads from c until the channel is closed or the context is
// canceled, returning all the values read.
function read_all<Elem>(ctx: context::Context, c: Channel<Elem>) -> [Elem] {
    let mutable r: [Elem] = nil
    loop {
        wait race {
            ctx.done().receive() => {
                return r
            }
            let (v, ok) = c.receive() => {
                if not ok {
                    return r
                }
                r = r.appending(v)
            }
        }
    }
}

// merge merges two channels into a single channel.
// This will leave a task running until either both channels are closed
// or the context is canceled, at which point the returned channel is closed.
function merge<Elem>(ctx: context::Context, c1: Channel<Elem>, c2: Channel<Elem>) -> Channel<Elem> {
    let r = Channel<Elem>::new()
    concurrently { function(ctx: context::Context, mutable c1: Channel<Elem>, mutable c2: Channel<Elem>, r: Channel<Elem>) {
        defer r.close()
        while c1 != nil or c2 != nil {
            wait race {
                ctx.done().receive() => {
                    return
                }
                let (v1, ok) = c1.receive() => {
                    if ok {
                        r.send(v1)
                    } else {
                        c1 = nil
                    }
                }
                let (v2, ok) = c2.receive() => {
                    if ok {
                        r.send(v2)
                    } else {
                        c2 = nil
                    }
                }
            }
        }
    }(ctx, c1, c2, r) }
    return r
}

// filter calls f on each value read from c. If f returns true the value
// is sent on the returned channel. This will leave a task running
// until c is closed or the context is canceled, at which point the
// returned channel is closed.
function filter<Elem>(ctx: context::Context, c: Channel<Elem>, f: (Elem) -> boolean) -> Channel<Elem> {
    let r = Channel<Elem>::new()
    concurrently { function(ctx: context::Context, c: Channel<Elem>, f: (Elem) -> boolean, r: Channel<Elem>) {
        defer r.close()
        loop {
            wait race {
                ctx.done().receive() => {
                    return
                }
                let (v, ok) = c.receive() => {
                    if not ok {
                        return
                    }
                    if f(v) {
                        r.send(v)
                    }
                }
            }
        }
    }(ctx, c, f, r) }
    return r
}

// sink returns a channel that discards all values sent to it.
// This will leave a task running until the context is canceled
// or the returned channel is closed.
function sink<Elem>(ctx: context::Context) -> Channel<Elem> {
    let r = Channel<Elem>::new()
    concurrently { function(ctx: context::Context, r: Channel<Elem>) {
        loop {
            wait race {
                ctx.done().receive() => {
                    return
                }
                let (_, ok) = r.receive() => {
                    if not ok {
                        return
                    }
                }
            }
        }
    }(ctx, r) }
    return r
}

// An Exclusive is a value that may only be used by a single task
// at a time. This is implemented using channels rather than a mutex.
struct Exclusive<Val> {
    c: Channel<Val>,
}

// make_exclusive makes an initialized exclusive value.
function make_exclusive<Val>(initial: Val) -> &Exclusive<Val> {
    let r = &Exclusive<Val> { c: Channel<Val>::new(1) }
    r.c.send(initial)
    return r
}

// _Acquire acquires the exclusive value for private use.
// It must be released using the Release method.
export function (e: &Exclusive<Val>).acquire() -> Val {
    return e.c.receive()
}

// Exclusive.try_acquire attempts to acquire the value. The ok result reports whether
// the value was acquired. If the value is acquired, it must be released
// using the Release method.
export function (e: &Exclusive<Val>).try_acquire() -> (Val, boolean) {
    let v: Val = Val::zero()
    wait race {
        let r = e.c.receive() => {
            return (r, true)
        }
        _ => {
            return (v, false)
        }
    }
}

// Exclusive.release updates and releases the value.
// This method panics if the value has not been acquired.
export function (e: &Exclusive<Val>).release(v: Val) {
    wait race {
        e.c.send(v) => {
        }
        _ => {
            panic("_Exclusive Release without Acquire")
        }
    }
}

// Ranger returns a Sender and a Receiver. The Receiver provides a
// Next method to retrieve values. The Sender provides a Send method
// to send values and a Close method to stop sending values. The Next
// method indicates when the Sender has been closed, and the Send
// method indicates when the Receiver has been freed.
// This is a convenient way to exit a task sending values when
// the receiver stops reading them.
function ranger<Elem>() -> (&Sender<Elem>, &Receiver<Elem>) {
    let c = Channel<Elem>::new()
    let d = Channel<struct {}>::new()
    let s = &Sender<Elem> { values: c, done: d }
    let r = &Receiver<Elem> { values: c, done: d }
    runtime::set_finalizer(r, (&Receiver<Elem>)::finalize)
    return (s, r)
}

// A _Sender is used to send values to a Receiver.
struct Sender<Elem> {
    values: Channel<Elem>,
    done: Channel<struct {}>,
}

// Sender.send sends a value to the receiver. It reports whether the value was sent.
// The value will not be sent if the context is closed or the receiver
// is freed.
export function (s: &Sender<Elem>).send(ctx: context::Context, v: Elem) -> boolean {
    wait race {
        ctx.done().receive() => {
            return false
        }
        s.values.send(v) => {
            return true
        }
        s.done.receive() => {
            return false
        }
    }
}

// Sender.close tells the receiver that no more values will arrive.
// After Close is called, the _Sender may no longer be used.
export function (s: &Sender<Elem>).close() {
    s.values.close()
}

// A _Receiver receives values from a _Sender.
struct Receiver<Elem> {
    values: Channel<Elem>,
    done: Channel<struct {}>,
}

// Receiver.next returns the next value from the channel. The bool result indicates
// whether the value is valid.
export function (r: &Receiver<Elem>).next(ctx: context::Context) -> (Elem, boolean) {
    let mutable v: Elem = Elem::zero()
    let mutable ok: boolean = false
    wait race {
        ctx.done().receive() => {
        }
        (v, ok) = r.values.receive() => {
        }
    }
    return (v, ok)
}

// Receiver.finalize is a finalizer for the receiver.
function (r: &Receiver<Elem>).finalize() {
    r.done.close()
}

export function test_read_all() {
    let c = Channel<integer>::new()
    concurrently { function() {
        c.send(4)
        c.send(2)
        c.send(5)
        c.close()
    }() }
    let got = read_all(context::background(), c)
    let want = [4, 2, 5]
    if not slice_equal(got, want) {
        panic(fmt::sprintf("_ReadAll returned %v, want %v", got, want))
    }
}

export function test_merge() {
    let c1 = Channel<integer>::new()
    let c2 = Channel<integer>::new()
    concurrently { function() {
        c1.send(1)
        c1.send(3)
        c1.send(5)
        c1.close()
    }() }
    concurrently { function() {
        c2.send(2)
        c2.send(4)
        c2.send(6)
        c2.close()
    }() }
    let ctx = context::background()
    let got = read_all(ctx, merge(ctx, c1, c2))
    sort::ints(got)
    let want = [1, 2, 3, 4, 5, 6]
    if not slice_equal(got, want) {
        panic(fmt::sprintf("_Merge returned %v, want %v", got, want))
    }
}

export function test_filter() {
    let c = Channel<integer>::new()
    concurrently { function() {
        c.send(1)
        c.send(2)
        c.send(3)
        c.close()
    }() }
    let even = function(i: integer) -> boolean {
        return i % 2 == 0
    }
    let ctx = context::background()
    let got = read_all(ctx, filter(ctx, c, even))
    let want = [2]
    if not slice_equal(got, want) {
        panic(fmt::sprintf("_Filter returned %v, want %v", got, want))
    }
}

export function test_sink() {
    let c = sink<integer>(context::background())
    let mutable after = time::new_timer(time::MINUTE)
    defer after.stop()
    let send = function(v: integer) {
        wait race {
            c.send(v) => {
            }
            after.c.receive() => {
                panic("timed out sending to _Sink")
            }
        }
    }
    send(1)
    send(2)
    send(3)
    c.close()
}

export function test_exclusive() {
    let mutable val = 0
    let mutable ex = make_exclusive(&val)
    let mutable wg = sync::WaitGroup {}
    let f = function() {
        defer wg.done()
        {
            let mutable i = 0
            while i < 10 {
                let mutable p = ex.acquire()
                *p += 1
                ex.release(p)
                i += 1
            }
        }
    }
    wg.add(2)
    concurrently { f() }
    concurrently { f() }
    wg.wait()
    if val != 20 {
        panic(fmt::sprintf("after Acquire/Release loop got %d, want 20", val))
    }
}

export function test_exclusive_try() {
    let mutable s = ""
    let mutable ex = make_exclusive(&s)
    let (mutable p, mutable ok) = ex.try_acquire()
    if not ok {
        panic("TryAcquire failed")
    }
    *p = "a"
    let mutable wg = sync::WaitGroup {}
    wg.add(1)
    concurrently { function() {
        defer wg.done()
        let (_, ok) = ex.try_acquire()
        if ok {
            panic(fmt::sprintf("TryAcquire succeeded unexpectedly"))
        }
    }() }
    wg.wait()
    ex.release(p)
    (p, ok) = ex.try_acquire()
    if not ok {
        panic(fmt::sprintf("TryAcquire failed"))
    }
}

export function test_ranger() {
    let (mutable s, mutable r) = ranger<integer>()
    let ctx = context::background()
    concurrently { function() {
        let (v, ok) = r.next(ctx)
        if not ok {
            panic(fmt::sprintf("did not receive any values"))
        } else if v != 1 {
            panic(fmt::sprintf("received %d, want 1", v))
        }
    }() }
    let c1 = Channel<boolean>::new()
    let c2 = Channel<boolean>::new()
    concurrently { function() {
        defer c2.close()
        if not s.send(ctx, 1) {
            panic(fmt::sprintf("Send failed unexpectedly"))
        }
        c1.close()
        if s.send(ctx, 2) {
            panic(fmt::sprintf("Send succeeded unexpectedly"))
        }
    }() }
    c1.receive()
    runtime::gc()
    wait race {
        c2.receive() => {
        }
        time::after(time::MINUTE).receive() => {
            panic("_Ranger Send should have failed, but timed out")
        }
    }
}

function main() {
    test_read_all()
    test_merge()
    test_filter()
    test_sink()
    test_exclusive()
    test_exclusive_try()
    test_ranger()
}
