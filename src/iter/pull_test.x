// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/iter/pull_test.go
module iter_test

import fmt
import iter as .
import runtime
import testing

function count(n: integer) -> Seq<integer> {
    return function(yield: (integer) -> boolean) {
        for i in 0..<n {
            if not yield(i) {
                break
            }
        }
    }
}

function squares(n: integer) -> Seq2<integer, int64> {
    return function(yield: (integer, int64) -> boolean) {
        for i in 0..<n {
            if not yield(i, (i as int64) * (i as int64)) {
                break
            }
        }
    }
}

export function test_pull(mutable t: &testing::T) {
    {
        let mutable end = 0
        while end <= 3 {
            t.run(fmt::sprint(end), function(mutable t: &testing::T) {
                let ng = stable_num_goroutine()
                let want_ng = function(want: integer) {
                    {
                        let xg = runtime::num_goroutine() - ng
                        if xg != want {
                            t.common.helper()
                            t.common.errorf("have %d extra goroutines, want %d", xg, want)
                        }
                    }
                }
                want_ng(0)
                let (next, stop) = pull(count(3))
                want_ng(1)
                for i in 0..<end {
                    let (v, ok) = next()
                    if v != i or ok != true {
                        t.common.fatalf("next() = %d, %v, want %d, %v", v, ok, i, true)
                    }
                    want_ng(1)
                }
                want_ng(1)
                if end < 3 {
                    stop()
                    want_ng(0)
                }
                for _ in 0..<2 {
                    let (v, ok) = next()
                    if v != 0 or ok != false {
                        t.common.fatalf("next() = %d, %v, want %d, %v", v, ok, 0, false)
                    }
                    want_ng(0)
                }
                want_ng(0)
                stop()
                stop()
                stop()
                want_ng(0)
            })
            end += 1
        }
    }
}

export function test_pull2(mutable t: &testing::T) {
    {
        let mutable end = 0
        while end <= 3 {
            t.run(fmt::sprint(end), function(mutable t: &testing::T) {
                let ng = stable_num_goroutine()
                let want_ng = function(want: integer) {
                    {
                        let xg = runtime::num_goroutine() - ng
                        if xg != want {
                            t.common.helper()
                            t.common.errorf("have %d extra goroutines, want %d", xg, want)
                        }
                    }
                }
                want_ng(0)
                let (next, stop) = pull2(squares(3))
                want_ng(1)
                for i in 0..<end {
                    let (k, v, ok) = next()
                    if k != i or v != (i * i) as int64 or ok != true {
                        t.common.fatalf("next() = %d, %d, %v, want %d, %d, %v", k, v, ok, i, i * i, true)
                    }
                    want_ng(1)
                }
                want_ng(1)
                if end < 3 {
                    stop()
                    want_ng(0)
                }
                for _ in 0..<2 {
                    let (k, v, ok) = next()
                    if v != 0 or ok != false {
                        t.common.fatalf("next() = %d, %d, %v, want %d, %d, %v", k, v, ok, 0, 0, false)
                    }
                    want_ng(0)
                }
                want_ng(0)
                stop()
                stop()
                stop()
                want_ng(0)
            })
            end += 1
        }
    }
}

// stable_num_goroutine is like NumGoroutine but tries to ensure stability of
// the value by letting any exiting tasks finish exiting.
function stable_num_goroutine() -> integer {
    defer runtime::gomaxprocs(runtime::gomaxprocs(1))
    let mutable c = 0
    let mutable ng = runtime::num_goroutine()
    {
        let mutable i = 0
        while i < 1000 {
            let nng = runtime::num_goroutine()
            if nng == ng {
                c += 1
            } else {
                c = 0
                ng = nng
            }
            if c >= 100 {
                return ng
            }
            runtime::gosched()
            i += 1
        }
    }
    panic("failed to stabilize NumGoroutine after 1000 iterations")
}

export function test_pull_double_next(mutable t: &testing::T) {
    let (next, _) = pull(do_double_next())
    next_slot = next
    next()
    if next_slot != nil {
        t.common.fatal("double next did not fail")
    }
}

let mutable next_slot: () -> (integer, boolean) = nil

function do_double_next() -> Seq<integer> {
    return function(_: (integer) -> boolean) {
        defer function() {
            if recover() != nil {
                next_slot = nil
            }
        }()
        next_slot()
    }
}

export function test_pull_double_next2(mutable t: &testing::T) {
    let (next, _) = pull2(do_double_next2())
    next_slot2 = next
    next()
    if next_slot2 != nil {
        t.common.fatal("double next did not fail")
    }
}

let mutable next_slot2: () -> (integer, integer, boolean) = nil

function do_double_next2() -> Seq2<integer, integer> {
    return function(_: (integer, integer) -> boolean) {
        defer function() {
            if recover() != nil {
                next_slot2 = nil
            }
        }()
        next_slot2()
    }
}

export function test_pull_double_yield(mutable t: &testing::T) {
    let (next, stop) = pull(store_yield())
    next()
    if yield_slot == nil {
        t.common.fatal("yield failed")
    }
    defer function() {
        if recover() != nil {
            yield_slot = nil
        }
        stop()
    }()
    yield_slot(5)
    if yield_slot != nil {
        t.common.fatal("double yield did not fail")
    }
}

function store_yield() -> Seq<integer> {
    return function(yield: (integer) -> boolean) {
        yield_slot = yield
        if not yield(5) {
            return
        }
    }
}

let mutable yield_slot: (integer) -> boolean = nil

export function test_pull_double_yield2(mutable t: &testing::T) {
    let (next, stop) = pull2(store_yield2())
    next()
    if yield_slot2 == nil {
        t.common.fatal("yield failed")
    }
    defer function() {
        if recover() != nil {
            yield_slot2 = nil
        }
        stop()
    }()
    yield_slot2(23, 77)
    if yield_slot2 != nil {
        t.common.fatal("double yield did not fail")
    }
}

function store_yield2() -> Seq2<integer, integer> {
    return function(yield: (integer, integer) -> boolean) {
        yield_slot2 = yield
        if not yield(23, 77) {
            return
        }
    }
}

let mutable yield_slot2: (integer, integer) -> boolean = nil

export function test_pull_panic(mutable t: &testing::T) {
    t.run("next", function(mutable t: &testing::T) {
        let (next, stop) = pull(panic_seq())
        if not panics_with("boom", function() {
            next()
        }) {
            t.common.fatal("failed to propagate panic on first next")
        }
        {
            let (_, ok) = next()
            if ok {
                t.common.fatal("next returned true after iterator panicked")
            }
        }
        stop()
    })
    t.run("stop", function(mutable t: &testing::T) {
        let (next, stop) = pull(panic_cleanup_seq())
        let (x, ok) = next()
        if not ok or x != 55 {
            t.common.fatalf("expected (55, true) from next, got (%d, %t)", x, ok)
        }
        if not panics_with("boom", function() {
            stop()
        }) {
            t.common.fatal("failed to propagate panic on stop")
        }
        {
            let (_, ok) = next()
            if ok {
                t.common.fatal("next returned true after iterator panicked")
            }
        }
        stop()
    })
}

function panic_seq() -> Seq<integer> {
    return function(yield: (integer) -> boolean) {
        panic("boom")
    }
}

function panic_cleanup_seq() -> Seq<integer> {
    return function(yield: (integer) -> boolean) {
        loop {
            if not yield(55) {
                panic("boom")
            }
        }
    }
}

export function test_pull2_panic(mutable t: &testing::T) {
    t.run("next", function(mutable t: &testing::T) {
        let (next, stop) = pull2(panic_seq2())
        if not panics_with("boom", function() {
            next()
        }) {
            t.common.fatal("failed to propagate panic on first next")
        }
        {
            let (_, _, ok) = next()
            if ok {
                t.common.fatal("next returned true after iterator panicked")
            }
        }
        stop()
    })
    t.run("stop", function(mutable t: &testing::T) {
        let (next, stop) = pull2(panic_cleanup_seq2())
        let (x, y, ok) = next()
        if not ok or x != 55 or y != 100 {
            t.common.fatalf("expected (55, 100, true) from next, got (%d, %d, %t)", x, y, ok)
        }
        if not panics_with("boom", function() {
            stop()
        }) {
            t.common.fatal("failed to propagate panic on stop")
        }
        {
            let (_, _, ok) = next()
            if ok {
                t.common.fatal("next returned true after iterator panicked")
            }
        }
        stop()
    })
}

function panic_seq2() -> Seq2<integer, integer> {
    return function(yield: (integer, integer) -> boolean) {
        panic("boom")
    }
}

function panic_cleanup_seq2() -> Seq2<integer, integer> {
    return function(yield: (integer, integer) -> boolean) {
        loop {
            if not yield(55, 100) {
                panic("boom")
            }
        }
    }
}

function panics_with(v: any, f: () -> unit) -> boolean {
    let mutable panicked: boolean = false
    defer function() {
        {
            let r = recover()
            if r != nil {
                if r != v {
                    panic(r)
                }
                panicked = true
            }
        }
    }()
    f()
    return panicked
}

export function test_pull_goexit(mutable t: &testing::T) {
    t.run("next", function(mutable t: &testing::T) {
        let mutable next: () -> (integer, boolean) = nil
        let mutable stop: () -> unit = nil
        if not goexits(t, function() {
            (next, stop) = pull(goexit_seq())
            next()
        }) {
            t.common.fatal("failed to Goexit from next")
        }
        {
            let (x, ok) = next()
            if x != 0 or ok {
                t.common.fatal("iterator returned valid value after iterator Goexited")
            }
        }
        stop()
    })
    t.run("stop", function(mutable t: &testing::T) {
        let (next, stop) = pull(goexit_cleanup_seq())
        let (x, ok) = next()
        if not ok or x != 55 {
            t.common.fatalf("expected (55, true) from next, got (%d, %t)", x, ok)
        }
        if not goexits(t, function() {
            stop()
        }) {
            t.common.fatal("failed to Goexit from stop")
        }
        {
            let (x, ok) = next()
            if x != 0 or ok {
                t.common.fatal("next returned true or non-zero value after iterator Goexited")
            }
        }
        stop()
    })
}

function goexit_seq() -> Seq<integer> {
    return function(yield: (integer) -> boolean) {
        runtime::goexit()
    }
}

function goexit_cleanup_seq() -> Seq<integer> {
    return function(yield: (integer) -> boolean) {
        loop {
            if not yield(55) {
                runtime::goexit()
            }
        }
    }
}

export function test_pull2_goexit(mutable t: &testing::T) {
    t.run("next", function(mutable t: &testing::T) {
        let mutable next: () -> (integer, integer, boolean) = nil
        let mutable stop: () -> unit = nil
        if not goexits(t, function() {
            (next, stop) = pull2(goexit_seq2())
            next()
        }) {
            t.common.fatal("failed to Goexit from next")
        }
        {
            let (x, y, ok) = next()
            if x != 0 or y != 0 or ok {
                t.common.fatal("iterator returned valid value after iterator Goexited")
            }
        }
        stop()
    })
    t.run("stop", function(mutable t: &testing::T) {
        let (next, stop) = pull2(goexit_cleanup_seq2())
        let (x, y, ok) = next()
        if not ok or x != 55 or y != 100 {
            t.common.fatalf("expected (55, 100, true) from next, got (%d, %d, %t)", x, y, ok)
        }
        if not goexits(t, function() {
            stop()
        }) {
            t.common.fatal("failed to Goexit from stop")
        }
        {
            let (x, y, ok) = next()
            if x != 0 or y != 0 or ok {
                t.common.fatal("next returned true or non-zero after iterator Goexited")
            }
        }
        stop()
    })
}

function goexit_seq2() -> Seq2<integer, integer> {
    return function(yield: (integer, integer) -> boolean) {
        runtime::goexit()
    }
}

function goexit_cleanup_seq2() -> Seq2<integer, integer> {
    return function(yield: (integer, integer) -> boolean) {
        loop {
            if not yield(55, 100) {
                runtime::goexit()
            }
        }
    }
}

function goexits(mutable t: &testing::T, f: () -> unit) -> boolean {
    t.common.helper()
    let exit = Channel<boolean>::new()
    concurrently { function() {
        let mutable clean_exit = false
        defer function() {
            exit.send(recover() == nil and not clean_exit)
        }()
        f()
        clean_exit = true
    }() }
    return exit.receive()
}

export function test_pull_immediate_stop(mutable t: &testing::T) {
    let (next, stop) = pull(panic_seq())
    stop()
    {
        let (_, ok) = next()
        if ok {
            t.common.fatal("next returned true after iterator was stopped")
        }
    }
}

export function test_pull2_immediate_stop(mutable t: &testing::T) {
    let (next, stop) = pull2(panic_seq2())
    stop()
    {
        let (_, _, ok) = next()
        if ok {
            t.common.fatal("next returned true after iterator was stopped")
        }
    }
}

export function benchmark_pull(b: &testing::B) {
    let seq = count(1)
    for _ in 0..<b.n {
        let (_, stop) = pull(seq)
        stop()
    }
}

export function benchmark_pull2(b: &testing::B) {
    let seq = squares(1)
    for _ in 0..<b.n {
        let (_, stop) = pull2(seq)
        stop()
    }
}
