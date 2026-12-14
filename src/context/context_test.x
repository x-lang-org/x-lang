// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/context/context_test.go
module context

import time

interface TestingT {
    function deadline() -> (time::Time, boolean)
    function error(args: [any]...)
    function errorf(format: string, args: [any]...)
    function fail()
    function fail_now()
    function failed() -> boolean
    function fatal(args: [any]...)
    function fatalf(format: string, args: [any]...)
    function helper()
    function log(args: [any]...)
    function logf(format: string, args: [any]...)
    function name() -> string
    function parallel()
    function skip(args: [any]...)
    function skip_now()
    function skipf(format: string, args: [any]...)
    function skipped() -> boolean
}

const VERY_LONG_DURATION = 1000 * time::HOUR

function contains(m: {Canceler: struct {}}, key: Canceler) -> boolean {
    let (_, ret) = m[key]
    return ret
}

export function x_test_parent_finishes_child(t: TestingT) {
    let (parent, cancel) = with_cancel(background())
    let (cancel_child, mutable stop) = with_cancel(parent)
    defer stop()
    let value_child = with_value(parent, "key", "value")
    let mutable timer_child: Context = nil
    (timer_child, stop) = with_timeout(value_child, VERY_LONG_DURATION)
    defer stop()
    let after_stop = after_func(parent, function() {
    })
    defer after_stop()
    wait race {
        let x = parent.done().receive() => {
            t.errorf("<-parent.Done() == %v want nothing (it should block)", x)
        }
        let x = cancel_child.done().receive() => {
            t.errorf("<-cancelChild.Done() == %v want nothing (it should block)", x)
        }
        let x = timer_child.done().receive() => {
            t.errorf("<-timerChild.Done() == %v want nothing (it should block)", x)
        }
        let x = value_child.done().receive() => {
            t.errorf("<-valueChild.Done() == %v want nothing (it should block)", x)
        }
        _ => {
        }
    }
    let mutable pc = assert_as<&CancelCtx>(parent)
    let cc = assert_as<&CancelCtx>(cancel_child)
    let tc = assert_as<&TimerCtx>(timer_child)
    pc.mu.lock()
    let mutable ac: &AfterFuncCtx = nil
    for c in pc.children.keys() {
        {
            let (a, ok) = try_as<&AfterFuncCtx>(c)
            if ok {
                ac = a
                break
            }
        }
    }
    if pc.children.length() != 3 or not contains(pc.children, cc) or not contains(pc.children, tc) or ac == nil {
        t.errorf("bad linkage: pc.children = %v, want %v, %v, and an afterFunc", pc.children, cc, tc)
    }
    pc.mu.unlock()
    {
        let (p, ok) = parent_cancel_ctx(cc.context)
        if not ok or p != pc {
            t.errorf("bad linkage: parentCancelCtx(cancelChild.Context) = %v, %v want %v, true", p, ok, pc)
        }
    }
    {
        let (p, ok) = parent_cancel_ctx(tc.cancel_ctx.context)
        if not ok or p != pc {
            t.errorf("bad linkage: parentCancelCtx(timerChild.Context) = %v, %v want %v, true", p, ok, pc)
        }
    }
    {
        let (p, ok) = parent_cancel_ctx(ac.cancel_ctx.context)
        if not ok or p != pc {
            t.errorf("bad linkage: parentCancelCtx(afterChild.Context) = %v, %v want %v, true", p, ok, pc)
        }
    }
    cancel()
    pc.mu.lock()
    if pc.children.length() != 0 {
        t.errorf("pc.cancel didn't clear pc.children = %v", pc.children)
    }
    pc.mu.unlock()
    let check = function(ctx: Context, name: string) {
        wait race {
            ctx.done().receive() => {
            }
            _ => {
                t.errorf("<-%s.Done() blocked, but shouldn't have", name)
            }
        }
        {
            let e = ctx.err()
            if e != canceled {
                t.errorf("%s.Err() == %v want %v", name, e, canceled)
            }
        }
    }
    check(parent, "parent")
    check(cancel_child, "cancelChild")
    check(value_child, "valueChild")
    check(timer_child, "timerChild")
    let precanceled_child = with_value(parent, "key", "value")
    wait race {
        precanceled_child.done().receive() => {
        }
        _ => {
            t.errorf("<-precanceledChild.Done() blocked, but shouldn't have")
        }
    }
    {
        let e = precanceled_child.err()
        if e != canceled {
            t.errorf("precanceledChild.Err() == %v want %v", e, canceled)
        }
    }
}

export function x_test_child_finishes_first(t: TestingT) {
    let (cancelable, stop) = with_cancel(background())
    defer stop()
    for parent in [background(), cancelable] {
        let (child, cancel) = with_cancel(parent)
        wait race {
            let x = parent.done().receive() => {
                t.errorf("<-parent.Done() == %v want nothing (it should block)", x)
            }
            let x = child.done().receive() => {
                t.errorf("<-child.Done() == %v want nothing (it should block)", x)
            }
            _ => {
            }
        }
        let cc = assert_as<&CancelCtx>(child)
        let (mutable pc, pcok) = try_as<&CancelCtx>(parent)
        {
            let (p, ok) = parent_cancel_ctx(cc.context)
            if ok != pcok or (ok and pc != p) {
                t.errorf("bad linkage: parentCancelCtx(cc.Context) = %v, %v want %v, %v", p, ok, pc, pcok)
            }
        }
        if pcok {
            pc.mu.lock()
            if pc.children.length() != 1 or not contains(pc.children, cc) {
                t.errorf("bad linkage: pc.children = %v, cc = %v", pc.children, cc)
            }
            pc.mu.unlock()
        }
        cancel()
        if pcok {
            pc.mu.lock()
            if pc.children.length() != 0 {
                t.errorf("child's cancel didn't remove self from pc.children = %v", pc.children)
            }
            pc.mu.unlock()
        }
        wait race {
            child.done().receive() => {
            }
            _ => {
                t.errorf("<-child.Done() blocked, but shouldn't have")
            }
        }
        {
            let e = child.err()
            if e != canceled {
                t.errorf("child.Err() == %v want %v", e, canceled)
            }
        }
        wait race {
            let x = parent.done().receive() => {
                t.errorf("<-parent.Done() == %v want nothing (it should block)", x)
            }
            _ => {
            }
        }
        {
            let e = parent.err()
            if e != nil {
                t.errorf("parent.Err() == %v want nil", e)
            }
        }
    }
}

export function x_test_cancel_removes(t: TestingT) {
    let check_children = function(when_val: string, ctx: Context, want: integer) {
        {
            let got = (assert_as<&CancelCtx>(ctx)).children.length()
            if got != want {
                t.errorf("%s: context has %d children, want %d", when_val, got, want)
            }
        }
    }
    let (mutable ctx, _) = with_cancel(background())
    check_children("after creation", ctx, 0)
    let (_, mutable cancel) = with_cancel(ctx)
    check_children("with WithCancel child ", ctx, 1)
    cancel()
    check_children("after canceling WithCancel child", ctx, 0)
    (ctx, _) = with_cancel(background())
    check_children("after creation", ctx, 0)
    (_, cancel) = with_timeout(ctx, 60 * time::MINUTE)
    check_children("with WithTimeout child ", ctx, 1)
    cancel()
    check_children("after canceling WithTimeout child", ctx, 0)
    (ctx, _) = with_cancel(background())
    check_children("after creation", ctx, 0)
    let stop = after_func(ctx, function() {
    })
    check_children("with AfterFunc child ", ctx, 1)
    stop()
    check_children("after stopping AfterFunc child ", ctx, 0)
}

struct MyCtx {
    export context: Context,
}

export function (self_recv: MyCtx).deadline() -> (time::Time, boolean) {
    return self_recv.context.deadline()
}

export function (self_recv: MyCtx).done() -> Channel<struct {}> {
    return self_recv.context.done()
}

export function (self_recv: MyCtx).err() -> Error {
    return self_recv.context.err()
}

export function (self_recv: MyCtx).value(key: any) -> any {
    return self_recv.context.value(key)
}

struct MyDoneCtx {
    export context: Context,
}

export function (self_recv: MyDoneCtx).deadline() -> (time::Time, boolean) {
    return self_recv.context.deadline()
}

export function (self_recv: MyDoneCtx).err() -> Error {
    return self_recv.context.err()
}

export function (self_recv: MyDoneCtx).value(key: any) -> any {
    return self_recv.context.value(key)
}

export function (d: &MyDoneCtx).done() -> Channel<struct {}> {
    let c = Channel<struct {}>::new()
    return c
}

export function x_test_custom_context_goroutines(t: TestingT) {
    let mutable g = goroutines.load()
    let check_no_goroutine = function() {
        t.helper()
        let now = goroutines.load()
        if now != g {
            t.fatalf("%d goroutines created", now - g)
        }
    }
    let check_created_goroutine = function() {
        t.helper()
        let now = goroutines.load()
        if now != g + 1 {
            t.fatalf("%d goroutines created, want 1", now - g)
        }
        g = now
    }
    let (_, mutable cancel0) = with_cancel(&MyDoneCtx { context: background() })
    cancel0()
    check_created_goroutine()
    (_, cancel0) = with_timeout(&MyDoneCtx { context: background() }, VERY_LONG_DURATION)
    cancel0()
    check_created_goroutine()
    check_no_goroutine()
    defer check_no_goroutine()
    let (ctx1, cancel1) = with_cancel(background())
    defer cancel1()
    check_no_goroutine()
    let ctx2 = &MyCtx { context: ctx1 }
    let (ctx3, cancel3) = with_cancel(ctx2)
    defer cancel3()
    check_no_goroutine()
    let (_, cancel3b) = with_cancel(&MyDoneCtx { context: ctx2 })
    defer cancel3b()
    check_created_goroutine()
    let (ctx4, cancel4) = with_timeout(ctx3, VERY_LONG_DURATION)
    defer cancel4()
    check_no_goroutine()
    let (ctx5, cancel5) = with_cancel(ctx4)
    defer cancel5()
    check_no_goroutine()
    cancel5()
    check_no_goroutine()
    let (_, cancel6) = with_timeout(ctx5, VERY_LONG_DURATION)
    defer cancel6()
    check_no_goroutine()
    cancel6()
    cancel1()
    let (_, cancel7) = with_cancel(ctx5)
    defer cancel7()
    check_no_goroutine()
}
