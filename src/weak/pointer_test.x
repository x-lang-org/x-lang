// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/weak/pointer_test.go
module weak_test

import context
import internal.goarch
import runtime
import sync
import testing
import time
import unsafe
import weak

export struct T {
    t: &T,
    a: integer,
    b: integer,
}

export function test_pointer(mutable t: &testing::T) {
    let zero = weak::Pointer<T> {}
    if zero.value() != nil {
        t.common.error("Value of zero value of weak.Pointer is not nil")
    }
    let zero_nil = weak::make<T>(nil)
    if zero_nil.value() != nil {
        t.common.error("Value of weak.Make[T](nil) is not nil")
    }
    let bt = &T {}
    let wt = weak::make(bt)
    {
        let st = wt.value()
        if st != bt {
            t.common.fatalf("weak pointer is not the same as strong pointer: %p vs. %p", st, bt)
        }
    }
    runtime::gc()
    {
        let st = wt.value()
        if st != bt {
            t.common.fatalf("weak pointer is not the same as strong pointer after GC: %p vs. %p", st, bt)
        }
    }
    runtime::gc()
    {
        let st = wt.value()
        if st != nil {
            t.common.fatalf("expected weak pointer to be nil, got %p", st)
        }
    }
}

export function test_pointer_equality(mutable t: &testing::T) {
    let zero = weak::Pointer<T> {}
    let zero_nil = weak::make<T>(nil)
    if zero != zero_nil {
        t.common.error("weak.Make[T](nil) != zero value of weak.Pointer[T]")
    }
    let mutable bt = ([&T])::with_length(10)
    let mutable wt = ([weak::Pointer<T>])::with_length(10)
    let mutable wo = ([weak::Pointer<integer>])::with_length(10)
    for i in 0..<bt.length() {
        bt[i] = &T {}
        wt[i] = weak::make(bt[i])
        wo[i] = weak::make(&bt[i].a)
    }
    for i in 0..<bt.length() {
        let mutable st = wt[i].value()
        if st != bt[i] {
            t.common.fatalf("weak pointer is not the same as strong pointer: %p vs. %p", st, bt[i])
        }
        {
            let wp = weak::make(st)
            if wp != wt[i] {
                t.common.fatalf("new weak pointer not equal to existing weak pointer: %v vs. %v", wp, wt[i])
            }
        }
        {
            let wp = weak::make(&st.a)
            if wp != wo[i] {
                t.common.fatalf("new weak pointer not equal to existing weak pointer: %v vs. %v", wp, wo[i])
            }
        }
        if i == 0 {
            continue
        }
        if wt[i] == wt[i - 1] {
            t.common.fatalf("expected weak pointers to not be equal to each other, but got %v", wt[i])
        }
    }
    runtime::gc()
    for i in 0..<bt.length() {
        let mutable st = wt[i].value()
        if st != bt[i] {
            t.common.fatalf("weak pointer is not the same as strong pointer: %p vs. %p", st, bt[i])
        }
        {
            let wp = weak::make(st)
            if wp != wt[i] {
                t.common.fatalf("new weak pointer not equal to existing weak pointer: %v vs. %v", wp, wt[i])
            }
        }
        {
            let wp = weak::make(&st.a)
            if wp != wo[i] {
                t.common.fatalf("new weak pointer not equal to existing weak pointer: %v vs. %v", wp, wo[i])
            }
        }
        if i == 0 {
            continue
        }
        if wt[i] == wt[i - 1] {
            t.common.fatalf("expected weak pointers to not be equal to each other, but got %v", wt[i])
        }
    }
    bt = nil
    runtime::gc()
    for i in 0..<wt.length() {
        let st = wt[i].value()
        if st != nil {
            t.common.fatalf("expected weak pointer to be nil, got %p", st)
        }
        if i == 0 {
            continue
        }
        if wt[i] == wt[i - 1] {
            t.common.fatalf("expected weak pointers to not be equal to each other, but got %v", wt[i])
        }
    }
}

export function test_pointer_finalizer(mutable t: &testing::T) {
    let bt = &T {}
    let wt = weak::make(bt)
    let done = Channel<struct {}>::new(1)
    runtime::set_finalizer(bt, function(bt: &T) {
        if wt.value() != nil {
            t.common.errorf("weak pointer did not go nil before finalizer ran")
        }
        done.send(struct {})
    })
    runtime::gc()
    if wt.value() == nil {
        t.common.errorf("weak pointer went nil too soon")
    }
    runtime::keep_alive(bt)
    runtime::gc()
    if wt.value() != nil {
        t.common.errorf("weak pointer did not go nil when finalizer was enqueued")
    }
    done.receive()
    runtime::gc()
    if wt.value() != nil {
        t.common.errorf("weak pointer is non-nil even after finalization: %v", wt)
    }
}

export function test_pointer_cleanup(mutable t: &testing::T) {
    let bt = &T {}
    let wt = weak::make(bt)
    let done = Channel<struct {}>::new(1)
    runtime::add_cleanup(bt, function(_: boolean) {
        if wt.value() != nil {
            t.common.errorf("weak pointer did not go nil before cleanup was executed")
        }
        done.send(struct {})
    }, true)
    runtime::gc()
    if wt.value() == nil {
        t.common.errorf("weak pointer went nil too soon")
    }
    runtime::keep_alive(bt)
    runtime::gc()
    if wt.value() != nil {
        t.common.errorf("weak pointer did not go nil when cleanup was enqueued")
    }
    done.receive()
    runtime::gc()
    if wt.value() != nil {
        t.common.errorf("weak pointer is non-nil even after cleanup: %v", wt)
    }
}

export function test_pointer_size(mutable t: &testing::T) {
    let p = weak::Pointer<T> {}
    let size = unsafe::sizeof(p)
    if size != goarch::PTR_SIZE {
        t.common.errorf("weak.Pointer[T] size = %d, want %d", size, goarch::PTR_SIZE)
    }
}

// Regression test for issue 69210.
// Weak-to-strong conversions must shade the new strong pointer, otherwise
// that might be creating the only strong pointer to a white object which
// is hidden in a blackened stack.
// Never fails if correct, fails with some high probability if incorrect.
export function test_issue69210(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("this is a stress test that takes seconds to run on its own")
    }
    let (ctx, cancel) = context::with_timeout(context::background(), 1 * time::SECOND)
    defer cancel()
    let mutable wg = sync::WaitGroup {}
    wg.add(1)
    concurrently { function() {
        defer wg.done()
        loop {
            runtime::gc()
            wait race {
                ctx.done().receive() => {
                    return
                }
                _ => {
                }
            }
        }
    }() }
    for _ in 0..<max(runtime::gomaxprocs(-1) - 1, 1) {
        wg.add(1)
        concurrently { function() {
            defer wg.done()
            loop {
                for _ in 0..<5 {
                    let mutable bt = &T {}
                    let wt = weak::make(bt)
                    bt = nil
                    time::sleep(1 * time::MILLISECOND)
                    bt = wt.value()
                    if bt != nil {
                        time::sleep(4 * time::MILLISECOND)
                        bt.t = bt
                        bt.a = 12
                    }
                    runtime::keep_alive(bt)
                }
                wait race {
                    ctx.done().receive() => {
                        return
                    }
                    _ => {
                    }
                }
            }
        }() }
    }
    wg.wait()
}

export function test_issue70739(mutable t: &testing::T) {
    let mutable x = ([&integer])::with_length(4 << 16)
    let wx1 = weak::make(&x[1 << 16])
    let wx2 = weak::make(&x[1 << 16])
    if wx1 != wx2 {
        t.common.fatal("failed to look up special and made duplicate weak handle; see issue #70739")
    }
}

let mutable immortal = T {}

export function test_immortal_pointer(mutable t: &testing::T) {
    let w0 = weak::make(&immortal)
    if weak::make(&immortal) != w0 {
        t.common.error("immortal weak pointers to the same pointer not equal")
    }
    let w0a = weak::make(&immortal.a)
    let w0b = weak::make(&immortal.b)
    if w0a == w0b {
        t.common.error("separate immortal pointers (same object) have the same pointer")
    }
    {
        let got = w0.value()
        let want = &immortal
        if got != want {
            t.common.errorf("immortal weak pointer to %p has unexpected Value %p", want, got)
        }
    }
    {
        let got = w0a.value()
        let want = &immortal.a
        if got != want {
            t.common.errorf("immortal weak pointer to %p has unexpected Value %p", want, got)
        }
    }
    {
        let got = w0b.value()
        let want = &immortal.b
        if got != want {
            t.common.errorf("immortal weak pointer to %p has unexpected Value %p", want, got)
        }
    }
    runtime::gc()
    runtime::gc()
    {
        let got = w0.value()
        let want = &immortal
        if got != want {
            t.common.errorf("immortal weak pointer to %p has unexpected Value %p", want, got)
        }
    }
    {
        let got = w0a.value()
        let want = &immortal.a
        if got != want {
            t.common.errorf("immortal weak pointer to %p has unexpected Value %p", want, got)
        }
    }
    {
        let got = w0b.value()
        let want = &immortal.b
        if got != want {
            t.common.errorf("immortal weak pointer to %p has unexpected Value %p", want, got)
        }
    }
}

export function test_pointer_tiny(mutable t: &testing::T) {
    runtime::gc()
    const N = 1000
    let mutable wps = ([weak::Pointer<integer>])::with_length(N)
    for i in 0..<N {
        let mutable x = &integer::zero()
        *x = i
        wps[i] = weak::make(x)
    }
    runtime::gc()
    let mutable n = 0
    for wp in wps {
        if wp.value() == nil {
            n += 1
        }
    }
    const WANT = 3 * N / 4
    if n < WANT {
        t.common.fatalf("not enough weak pointers are nil: expected at least %v, got %v", WANT, n)
    }
}
