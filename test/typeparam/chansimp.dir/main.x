// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/chansimp.dir/main.x
module main

import "./a"
import context
import fmt
import runtime
import sort
import sync
import time

export function test_read_all() {
    let c = Channel<integer>::new()
    concurrently { function() {
        c.send(4)
        c.send(2)
        c.send(5)
        c.close()
    }() }
    let got = a::read_all(context::background(), c)
    let want = [4, 2, 5]
    if not a::slice_equal(got, want) {
        panic(fmt::sprintf("ReadAll returned %v, want %v", got, want))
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
    let got = a::read_all(ctx, a::merge(ctx, c1, c2))
    sort::ints(got)
    let want = [1, 2, 3, 4, 5, 6]
    if not a::slice_equal(got, want) {
        panic(fmt::sprintf("Merge returned %v, want %v", got, want))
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
    let got = a::read_all(ctx, a::filter(ctx, c, even))
    let want = [2]
    if not a::slice_equal(got, want) {
        panic(fmt::sprintf("Filter returned %v, want %v", got, want))
    }
}

export function test_sink() {
    let c = a::sink<integer>(context::background())
    let mutable after = time::new_timer(time::MINUTE)
    defer after.stop()
    let send = function(v: integer) {
        wait race {
            c.send(v) => {
            }
            after.c.receive() => {
                panic("timed out sending to Sink")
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
    let ex = a::make_exclusive(&val)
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
    let ex = a::make_exclusive(&s)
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
    let (s, r) = a::ranger<integer>()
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
            panic("Ranger Send should have failed, but timed out")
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
