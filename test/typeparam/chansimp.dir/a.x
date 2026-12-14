// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/chansimp.dir/a.x
module a

import context
import runtime

// Equal reports whether two slices are equal: the same length and all
// elements equal. All floating point NaNs are considered equal.
export function slice_equal<Elem: Comparable>(s1: [Elem], s2: [Elem]) -> boolean {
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
export function read_all<Elem>(ctx: context::Context, c: Channel<Elem>) -> [Elem] {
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
export function merge<Elem>(ctx: context::Context, c1: Channel<Elem>, c2: Channel<Elem>) -> Channel<Elem> {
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
export function filter<Elem>(ctx: context::Context, c: Channel<Elem>, f: (Elem) -> boolean) -> Channel<Elem> {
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
export function sink<Elem>(ctx: context::Context) -> Channel<Elem> {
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
export struct Exclusive<Val> {
    c: Channel<Val>,
}

// make_exclusive makes an initialized exclusive value.
export function make_exclusive<Val>(initial: Val) -> &Exclusive<Val> {
    let r = &Exclusive<Val> { c: Channel<Val>::new(1) }
    r.c.send(initial)
    return r
}

// Exclusive.acquire acquires the exclusive value for private use.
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
            panic("Exclusive Release without Acquire")
        }
    }
}

// ranger returns a Sender and a Receiver. The Receiver provides a
// Next method to retrieve values. The Sender provides a Send method
// to send values and a Close method to stop sending values. The Next
// method indicates when the Sender has been closed, and the Send
// method indicates when the Receiver has been freed.
// This is a convenient way to exit a task sending values when
// the receiver stops reading them.
export function ranger<Elem>() -> (&Sender<Elem>, &Receiver<Elem>) {
    let c = Channel<Elem>::new()
    let d = Channel<struct {}>::new()
    let s = &Sender<Elem> { values: c, done: d }
    let r = &Receiver<Elem> { values: c, done: d }
    runtime::set_finalizer(r, (&Receiver<Elem>)::finalize)
    return (s, r)
}

// A Sender is used to send values to a Receiver.
export struct Sender<Elem> {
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
// After Close is called, the Sender may no longer be used.
export function (s: &Sender<Elem>).close() {
    s.values.close()
}

// A Receiver receives values from a Sender.
export struct Receiver<Elem> {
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
