// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/context/afterfunc_test.go
module context_test

import context
import sync
import testing
import time

// AfterFuncContext is a context that's not one of the types
// defined in context.go, that supports registering AfterFuncs.
struct AfterFuncContext {
    mu: sync::Mutex,
    after_funcs: {&byte: () -> unit},
    done_field: Channel<struct {}>,
    err_field: Error,
}

export function (c: &AfterFuncContext).deadline() -> (time::Time, boolean) {
    return (time::Time {}, false)
}

export function (mutable c: &AfterFuncContext).done() -> Channel<struct {}> {
    c.mu.lock()
    defer c.mu.unlock()
    if c.done_field == nil {
        c.done_field = Channel<struct {}>::new()
    }
    return c.done_field
}

export function (mutable c: &AfterFuncContext).err() -> Error {
    c.mu.lock()
    defer c.mu.unlock()
    return c.err_field
}

export function (c: &AfterFuncContext).value(key: any) -> any {
    return nil
}

export function (mutable c: &AfterFuncContext).after_func(f: () -> unit) -> () -> boolean {
    c.mu.lock()
    defer c.mu.unlock()
    let k = &byte::zero()
    if c.after_funcs == nil {
        c.after_funcs = ({&byte: () -> unit})::new()
    }
    c.after_funcs[k] = f
    return function() -> boolean {
        c.mu.lock()
        defer c.mu.unlock()
        let (_, ok) = c.after_funcs[k]
        c.after_funcs.remove(k)
        return ok
    }
}

function (mutable c: &AfterFuncContext).cancel(err: Error) {
    c.mu.lock()
    defer c.mu.unlock()
    if c.err_field != nil {
        return
    }
    c.err_field = err
    for f in c.after_funcs.values() {
        concurrently { f() }
    }
    c.after_funcs = nil
}

export function test_custom_context_after_func_cancel(t: &testing::T) {
    let mutable ctx0 = &AfterFuncContext {}
    let (ctx1, cancel) = context::with_cancel(ctx0)
    defer cancel()
    ctx0.cancel(context::canceled)
    ctx1.done().receive()
}

export function test_custom_context_after_func_timeout(t: &testing::T) {
    let mutable ctx0 = &AfterFuncContext {}
    let (ctx1, cancel) = context::with_timeout(ctx0, VERY_LONG_DURATION)
    defer cancel()
    ctx0.cancel(context::canceled)
    ctx1.done().receive()
}

export function test_custom_context_after_func_after_func(t: &testing::T) {
    let mutable ctx0 = &AfterFuncContext {}
    let donec = Channel<struct {}>::new()
    let stop = context::after_func(ctx0, function() {
        donec.close()
    })
    defer stop()
    ctx0.cancel(context::canceled)
    donec.receive()
}

export function test_custom_context_after_func_unregister_cancel(mutable t: &testing::T) {
    let ctx0 = &AfterFuncContext {}
    let (_, cancel1) = context::with_cancel(ctx0)
    let (_, cancel2) = context::with_cancel(ctx0)
    {
        let got = ctx0.after_funcs.length()
        let want = 2
        if got != want {
            t.common.errorf("after WithCancel(ctx0): ctx0 has %v afterFuncs, want %v", got, want)
        }
    }
    cancel1()
    cancel2()
    {
        let got = ctx0.after_funcs.length()
        let want = 0
        if got != want {
            t.common.errorf("after canceling WithCancel(ctx0): ctx0 has %v afterFuncs, want %v", got, want)
        }
    }
}

export function test_custom_context_after_func_unregister_timeout(mutable t: &testing::T) {
    let ctx0 = &AfterFuncContext {}
    let (_, cancel) = context::with_timeout(ctx0, VERY_LONG_DURATION)
    {
        let got = ctx0.after_funcs.length()
        let want = 1
        if got != want {
            t.common.errorf("after WithTimeout(ctx0, d): ctx0 has %v afterFuncs, want %v", got, want)
        }
    }
    cancel()
    {
        let got = ctx0.after_funcs.length()
        let want = 0
        if got != want {
            t.common.errorf("after canceling WithTimeout(ctx0, d): ctx0 has %v afterFuncs, want %v", got, want)
        }
    }
}

export function test_custom_context_after_func_unregister_after_func(mutable t: &testing::T) {
    let ctx0 = &AfterFuncContext {}
    let stop = context::after_func(ctx0, function() {
    })
    {
        let got = ctx0.after_funcs.length()
        let want = 1
        if got != want {
            t.common.errorf("after AfterFunc(ctx0, f): ctx0 has %v afterFuncs, want %v", got, want)
        }
    }
    stop()
    {
        let got = ctx0.after_funcs.length()
        let want = 0
        if got != want {
            t.common.errorf("after stopping AfterFunc(ctx0, f): ctx0 has %v afterFuncs, want %v", got, want)
        }
    }
}
