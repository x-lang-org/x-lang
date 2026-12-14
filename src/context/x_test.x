// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/context/x_test.go
module context_test

import context as .
import errors
import fmt
import internal.asan
import math.rand
import runtime
import strings
import sync
import testing
import time

// Each XTestFoo in context_test.go must be called from a TestFoo here to run.
export function test_parent_finishes_child(t: &testing::T) {
    x_test_parent_finishes_child(t)
}

export function test_child_finishes_first(t: &testing::T) {
    x_test_child_finishes_first(t)
}

export function test_cancel_removes(t: &testing::T) {
    x_test_cancel_removes(t)
}

export function test_custom_context_goroutines(t: &testing::T) {
    x_test_custom_context_goroutines(t)
}

// OtherContext is a Context that's not one of the types defined in context.go.
// This lets us test code paths that differ based on the underlying type of the
// Context.
struct OtherContext {
    export context: Context,
}

export function (self_recv: OtherContext).deadline() -> (time::Time, boolean) {
    return self_recv.context.deadline()
}

export function (self_recv: OtherContext).done() -> Channel<struct {}> {
    return self_recv.context.done()
}

export function (self_recv: OtherContext).err() -> Error {
    return self_recv.context.err()
}

export function (self_recv: OtherContext).value(key: any) -> any {
    return self_recv.context.value(key)
}

const SHORT_DURATION = 1 * time::MILLISECOND

const VERY_LONG_DURATION = 1000 * time::HOUR

// quiescent returns an arbitrary duration by which the program should have
// completed any remaining work and reached a steady (idle) state.
function quiescent(mutable t: &testing::T) -> time::Duration {
    let (deadline, ok) = t.deadline()
    if not ok {
        return 5 * time::SECOND
    }
    const ARBITRARY_CLEANUP_MARGIN = 1 * time::SECOND
    return time::until(deadline) - ARBITRARY_CLEANUP_MARGIN
}

export function test_background(mutable t: &testing::T) {
    let c = background()
    if c == nil {
        t.common.fatalf("Background returned nil")
    }
    wait race {
        let x = c.done().receive() => {
            t.common.errorf("<-c.Done() == %v want nothing (it should block)", x)
        }
        _ => {
        }
    }
    {
        let got = fmt::sprint(c)
        let want = "context.Background"
        if got != want {
            t.common.errorf("Background().String() = %q want %q", got, want)
        }
    }
}

export function test_todo(mutable t: &testing::T) {
    let c = todo()
    if c == nil {
        t.common.fatalf("TODO returned nil")
    }
    wait race {
        let x = c.done().receive() => {
            t.common.errorf("<-c.Done() == %v want nothing (it should block)", x)
        }
        _ => {
        }
    }
    {
        let got = fmt::sprint(c)
        let want = "context.TODO"
        if got != want {
            t.common.errorf("TODO().String() = %q want %q", got, want)
        }
    }
}

export function test_with_cancel(mutable t: &testing::T) {
    let (c1, cancel) = with_cancel(background())
    {
        let got = fmt::sprint(c1)
        let want = "context.Background.WithCancel"
        if got != want {
            t.common.errorf("c1.String() = %q want %q", got, want)
        }
    }
    let o = OtherContext { context: c1 }
    let (c2, _) = with_cancel(o)
    let contexts: [Context] = [c1, o, c2]
    for (i, c) in contexts {
        {
            let d = c.done()
            if d == nil {
                t.common.errorf("c[%d].Done() == %v want non-nil", i, d)
            }
        }
        {
            let e = c.err()
            if e != nil {
                t.common.errorf("c[%d].Err() == %v want nil", i, e)
            }
        }
        wait race {
            let x = c.done().receive() => {
                t.common.errorf("<-c.Done() == %v want nothing (it should block)", x)
            }
            _ => {
            }
        }
    }
    cancel()
    for (i, c) in contexts {
        wait race {
            c.done().receive() => {
            }
            _ => {
                t.common.errorf("<-c[%d].Done() blocked, but shouldn't have", i)
            }
        }
        {
            let e = c.err()
            if e != canceled {
                t.common.errorf("c[%d].Err() == %v want %v", i, e, canceled)
            }
        }
    }
}

function test_deadline_inner(c: Context, name: string, mutable t: &testing::T) {
    t.common.helper()
    let d = quiescent(t)
    let mutable timer = time::new_timer(d)
    defer timer.stop()
    wait race {
        timer.c.receive() => {
            t.common.fatalf("%s: context not timed out after %v", name, d)
        }
        c.done().receive() => {
        }
    }
    {
        let e = c.err()
        if e != deadline_exceeded {
            t.common.errorf("%s: c.Err() == %v; want %v", name, e, deadline_exceeded)
        }
    }
}

export function test_deadline(mutable t: &testing::T) {
    t.parallel()
    let (mutable c, _) = with_deadline(background(), time::now().add(SHORT_DURATION))
    {
        let got = fmt::sprint(c)
        let prefix = "context.Background.WithDeadline("
        if not strings::has_prefix(got, prefix) {
            t.common.errorf("c.String() = %q want prefix %q", got, prefix)
        }
    }
    test_deadline_inner(c, "WithDeadline", t)
    (c, _) = with_deadline(background(), time::now().add(SHORT_DURATION))
    let mutable o = OtherContext { context: c }
    test_deadline_inner(o, "WithDeadline+otherContext", t)
    (c, _) = with_deadline(background(), time::now().add(SHORT_DURATION))
    o = OtherContext { context: c }
    (c, _) = with_deadline(o, time::now().add(VERY_LONG_DURATION))
    test_deadline_inner(c, "WithDeadline+otherContext+WithDeadline", t)
    (c, _) = with_deadline(background(), time::now().add(-SHORT_DURATION))
    test_deadline_inner(c, "WithDeadline+inthepast", t)
    (c, _) = with_deadline(background(), time::now())
    test_deadline_inner(c, "WithDeadline+now", t)
}

export function test_timeout(mutable t: &testing::T) {
    t.parallel()
    let (mutable c, _) = with_timeout(background(), SHORT_DURATION)
    {
        let got = fmt::sprint(c)
        let prefix = "context.Background.WithDeadline("
        if not strings::has_prefix(got, prefix) {
            t.common.errorf("c.String() = %q want prefix %q", got, prefix)
        }
    }
    test_deadline_inner(c, "WithTimeout", t)
    (c, _) = with_timeout(background(), SHORT_DURATION)
    let mutable o = OtherContext { context: c }
    test_deadline_inner(o, "WithTimeout+otherContext", t)
    (c, _) = with_timeout(background(), SHORT_DURATION)
    o = OtherContext { context: c }
    (c, _) = with_timeout(o, VERY_LONG_DURATION)
    test_deadline_inner(c, "WithTimeout+otherContext+WithTimeout", t)
}

export function test_canceled_timeout(mutable t: &testing::T) {
    let (mutable c, _) = with_timeout(background(), time::SECOND)
    let o = OtherContext { context: c }
    let mutable cancel: context::CancelFunc = nil
    (c, cancel) = with_timeout(o, VERY_LONG_DURATION)
    cancel()
    wait race {
        c.done().receive() => {
        }
        _ => {
            t.common.errorf("<-c.Done() blocked, but shouldn't have")
        }
    }
    {
        let e = c.err()
        if e != canceled {
            t.common.errorf("c.Err() == %v want %v", e, canceled)
        }
    }
}

type Key1 = integer

type Key2 = integer

export function (k: Key2).string() -> string {
    return fmt::sprintf("%[1]T(%[1]d)", k)
}

let k1 = 1 as Key1

let k2 = 1 as Key2

let k3 = 3 as Key2

export function test_values(mutable t: &testing::T) {
    let check = function(c: Context, nm: string, v1: string, v2: string, v3: string) {
        {
            let (v, ok) = try_as<string>(c.value(k1))
            if ok == (v1.length() == 0) or v != v1 {
                t.common.errorf("%s.Value(k1).(string) = %q, %t want %q, %t", nm, v, ok, v1, v1.length() != 0)
            }
        }
        {
            let (v, ok) = try_as<string>(c.value(k2))
            if ok == (v2.length() == 0) or v != v2 {
                t.common.errorf("%s.Value(k2).(string) = %q, %t want %q, %t", nm, v, ok, v2, v2.length() != 0)
            }
        }
        {
            let (v, ok) = try_as<string>(c.value(k3))
            if ok == (v3.length() == 0) or v != v3 {
                t.common.errorf("%s.Value(k3).(string) = %q, %t want %q, %t", nm, v, ok, v3, v3.length() != 0)
            }
        }
    }
    let c0 = background()
    check(c0, "c0", "", "", "")
    let c1 = with_value(background(), k1, "c1k1")
    check(c1, "c1", "c1k1", "", "")
    {
        let got = fmt::sprint(c1)
        let want = "context.Background.WithValue(context_test.key1, c1k1)"
        if got != want {
            t.common.errorf("c.String() = %q want %q", got, want)
        }
    }
    let c2 = with_value(c1, k2, "c2k2")
    check(c2, "c2", "c1k1", "c2k2", "")
    {
        let got = fmt::sprint(c2)
        let want = "context.Background.WithValue(context_test.key1, c1k1).WithValue(context_test.key2(1), c2k2)"
        if got != want {
            t.common.errorf("c.String() = %q want %q", got, want)
        }
    }
    let c3 = with_value(c2, k3, "c3k3")
    check(c3, "c2", "c1k1", "c2k2", "c3k3")
    let c4 = with_value(c3, k1, nil)
    check(c4, "c4", "", "c2k2", "c3k3")
    {
        let got = fmt::sprint(c4)
        let want = "context.Background.WithValue(context_test.key1, c1k1).WithValue(context_test.key2(1), c2k2).WithValue(context_test.key2(3), c3k3).WithValue(context_test.key1, <nil>)"
        if got != want {
            t.common.errorf("c.String() = %q want %q", got, want)
        }
    }
    let o0 = OtherContext { context: background() }
    check(o0, "o0", "", "", "")
    let o1 = OtherContext { context: with_value(background(), k1, "c1k1") }
    check(o1, "o1", "c1k1", "", "")
    let o2 = with_value(o1, k2, "o2k2")
    check(o2, "o2", "c1k1", "o2k2", "")
    let o3 = OtherContext { context: c4 }
    check(o3, "o3", "", "c2k2", "c3k3")
    let o4 = with_value(o3, k3, nil)
    check(o4, "o4", "", "c2k2", "")
}

export function test_allocs(mutable t: &testing::T) {
    if asan::ENABLED {
        t.common.skip("test allocates more with -asan")
    }
    let bg = background()
    for test in [struct { desc: string, f: () -> unit, limit: float, gccgo_limit: float } {
        desc: "Background()",
        f: function() {
            background()
        },
        limit: 0,
        gccgo_limit: 0,
    }, struct { desc: string, f: () -> unit, limit: float, gccgo_limit: float } {
        desc: fmt::sprintf("WithValue(bg, %v, nil)", k1),
        f: function() {
            let c = with_value(bg, k1, nil)
            c.value(k1)
        },
        limit: 3,
        gccgo_limit: 3,
    }, struct { desc: string, f: () -> unit, limit: float, gccgo_limit: float } {
        desc: "WithTimeout(bg, 1*time.Nanosecond)",
        f: function() {
            let (c, _) = with_timeout(bg, 1 * time::NANOSECOND)
            c.done().receive()
        },
        limit: 12,
        gccgo_limit: 15,
    }, struct { desc: string, f: () -> unit, limit: float, gccgo_limit: float } {
        desc: "WithCancel(bg)",
        f: function() {
            let (c, cancel) = with_cancel(bg)
            cancel()
            c.done().receive()
        },
        limit: 5,
        gccgo_limit: 8,
    }, struct { desc: string, f: () -> unit, limit: float, gccgo_limit: float } {
        desc: "WithTimeout(bg, 5*time.Millisecond)",
        f: function() {
            let (c, cancel) = with_timeout(bg, 5 * time::MILLISECOND)
            cancel()
            c.done().receive()
        },
        limit: 8,
        gccgo_limit: 25,
    }] {
        let mutable limit = test.limit
        if runtime::COMPILER == "gccgo" {
            limit = test.gccgo_limit
        }
        let mutable num_runs = 100
        if testing::short() {
            num_runs = 10
        }
        {
            let n = testing::allocs_per_run(num_runs, test.f)
            if n > limit {
                t.common.errorf("%s allocs = %f want %d", test.desc, n, limit as integer)
            }
        }
    }
}

export function test_simultaneous_cancels(mutable t: &testing::T) {
    let (root, cancel) = with_cancel(background())
    let mutable m = { root: cancel }
    let mutable q: [Context] = [root]
    while q.length() != 0 and m.length() < 100 {
        let parent = q[0]
        q = q[1..]
        {
            let mutable i = 0
            while i < 4 {
                let (ctx, cancel) = with_cancel(parent)
                m[ctx] = cancel
                q = q.appending(ctx)
                i += 1
            }
        }
    }
    let mutable wg = sync::WaitGroup {}
    wg.add(m.length())
    for cancel in m.values() {
        concurrently { function(cancel: CancelFunc) {
            cancel()
            wg.done()
        }(cancel) }
    }
    let d = quiescent(t)
    let stuck = Channel<struct {}>::new()
    let mutable timer = time::after_func(d, function() {
        stuck.close()
    })
    defer timer.stop()
    for ctx in m.keys() {
        wait race {
            ctx.done().receive() => {
            }
            stuck.receive() => {
                let buf = ([byte])::with_length(10 << 10)
                let n = runtime::stack(buf, true)
                t.common.fatalf("timed out after %v waiting for <-ctx.Done(); stacks:\n%s", d, buf[..<n])
            }
        }
    }
    let done = Channel<struct {}>::new()
    concurrently { function() {
        wg.wait()
        done.close()
    }() }
    wait race {
        done.receive() => {
        }
        stuck.receive() => {
            let buf = ([byte])::with_length(10 << 10)
            let n = runtime::stack(buf, true)
            t.common.fatalf("timed out after %v waiting for cancel functions; stacks:\n%s", d, buf[..<n])
        }
    }
}

export function test_interlocked_cancels(mutable t: &testing::T) {
    let (parent, cancel_parent) = with_cancel(background())
    let (child, cancel_child) = with_cancel(parent)
    concurrently { function() {
        parent.done().receive()
        cancel_child()
    }() }
    cancel_parent()
    let d = quiescent(t)
    let mutable timer = time::new_timer(d)
    defer timer.stop()
    wait race {
        child.done().receive() => {
        }
        timer.c.receive() => {
            let buf = ([byte])::with_length(10 << 10)
            let n = runtime::stack(buf, true)
            t.common.fatalf("timed out after %v waiting for child.Done(); stacks:\n%s", d, buf[..<n])
        }
    }
}

export function test_layers_cancel(t: &testing::T) {
    test_layers(t, time::now().unix_nano(), false)
}

export function test_layers_timeout(t: &testing::T) {
    test_layers(t, time::now().unix_nano(), true)
}

function test_layers(mutable t: &testing::T, seed: int64, test_timeout: boolean) {
    t.parallel()
    let mutable r = rand::new(rand::new_source(seed))
    let prefix = fmt::sprintf("seed=%d", seed)
    let errorf = function(format: string, a: [any]...) {
        t.common.errorf(prefix + format, a...)
    }
    const MIN_LAYERS = 30
    type Value = integer
    let mutable vals: [&Value] = nil
    let mutable cancels: [CancelFunc] = nil
    let mutable num_timers: integer = 0
    let mutable ctx = background()
    {
        let mutable i = 0
        while i < MIN_LAYERS or num_timers == 0 or cancels.length() == 0 or vals.length() == 0 {
            when r.intn(3) is {
                0 => {
                    let v = &Value::zero()
                    ctx = with_value(ctx, v, v)
                    vals = vals.appending(v)
                }
                1 => {
                    let mutable cancel: CancelFunc = nil
                    (ctx, cancel) = with_cancel(ctx)
                    cancels = cancels.appending(cancel)
                }
                2 => {
                    let mutable cancel: CancelFunc = nil
                    let mutable d = VERY_LONG_DURATION
                    if test_timeout {
                        d = SHORT_DURATION
                    }
                    (ctx, cancel) = with_timeout(ctx, d)
                    cancels = cancels.appending(cancel)
                    num_timers += 1
                }
            }
            i += 1
        }
    }
    let check_values = function(when_val: string) {
        for key in vals {
            {
                let val = assert_as<&Value>(ctx.value(key))
                if key != val {
                    errorf("%s: ctx.Value(%p) = %p want %p", when_val, key, val, key)
                }
            }
        }
    }
    if not test_timeout {
        wait race {
            ctx.done().receive() => {
                errorf("ctx should not be canceled yet")
            }
            _ => {
            }
        }
    }
    {
        let s = fmt::sprint(ctx)
        let prefix = "context.Background."
        if not strings::has_prefix(s, prefix) {
            t.common.errorf("ctx.String() = %q want prefix %q", s, prefix)
        }
    }
    t.common.log(ctx)
    check_values("before cancel")
    if test_timeout {
        let d = quiescent(t)
        let mutable timer = time::new_timer(d)
        defer timer.stop()
        wait race {
            ctx.done().receive() => {
            }
            timer.c.receive() => {
                errorf("ctx should have timed out after %v", d)
            }
        }
        check_values("after timeout")
    } else {
        let cancel = cancels[r.intn(cancels.length())]
        cancel()
        wait race {
            ctx.done().receive() => {
            }
            _ => {
                errorf("ctx should be canceled")
            }
        }
        check_values("after cancel")
    }
}

export function test_with_cancel_canceled_parent(mutable t: &testing::T) {
    let (parent, pcancel) = with_cancel_cause(background())
    let cause = fmt::errorf("Because!")
    pcancel(cause)
    let (c, _) = with_cancel(parent)
    wait race {
        c.done().receive() => {
        }
        _ => {
            t.common.errorf("child not done immediately upon construction")
        }
    }
    {
        let got = c.err()
        let want = canceled
        if got != want {
            t.common.errorf("child not canceled; got = %v, want = %v", got, want)
        }
    }
    {
        let got = cause(c)
        let want = cause
        if got != want {
            t.common.errorf("child has wrong cause; got = %v, want = %v", got, want)
        }
    }
}

export function test_with_cancel_simultaneously_canceled_parent(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i < 100 {
            let (parent, pcancel) = with_cancel_cause(background())
            let cause = fmt::errorf("Because!")
            concurrently { pcancel(cause) }
            let (c, _) = with_cancel(parent)
            c.done().receive()
            {
                let got = c.err()
                let want = canceled
                if got != want {
                    t.common.errorf("child not canceled; got = %v, want = %v", got, want)
                }
            }
            {
                let got = cause(c)
                let want = cause
                if got != want {
                    t.common.errorf("child has wrong cause; got = %v, want = %v", got, want)
                }
            }
            i += 1
        }
    }
}

export function test_with_value_checks_key(mutable t: &testing::T) {
    let mutable panic_val = recovered_value(function() {
        _ = with_value(background(), "foo" as [byte], "bar")
    })
    if panic_val == nil {
        t.common.error("expected panic")
    }
    panic_val = recovered_value(function() {
        _ = with_value(background(), nil, "bar")
    })
    {
        let got = fmt::sprint(panic_val)
        let want = "nil key"
        if got != want {
            t.common.errorf("panic = %q; want %q", got, want)
        }
    }
}

export function test_invalid_derived_fail(mutable t: &testing::T) {
    let mutable panic_val = recovered_value(function() {
        (_, _) = with_cancel(nil)
    })
    if panic_val == nil {
        t.common.error("expected panic")
    }
    panic_val = recovered_value(function() {
        (_, _) = with_deadline(nil, time::now().add(SHORT_DURATION))
    })
    if panic_val == nil {
        t.common.error("expected panic")
    }
    panic_val = recovered_value(function() {
        _ = with_value(nil, "foo", "bar")
    })
    if panic_val == nil {
        t.common.error("expected panic")
    }
}

function recovered_value(fn: () -> unit) -> any {
    let mutable v: any = nil
    defer function() {
        v = recover()
    }()
    fn()
    return v
}

export function test_deadline_exceeded_supports_timeout(mutable t: &testing::T) {
    let (i, ok) = try_as<interface { function timeout() -> boolean }>(deadline_exceeded)
    if not ok {
        t.common.fatal("DeadlineExceeded does not support Timeout interface")
    }
    if not i.timeout() {
        t.common.fatal("wrong value for timeout")
    }
}

export function test_cause(mutable t: &testing::T) {
    let forever = 1e6 * time::SECOND
    let parent_cause = fmt::errorf("parentCause")
    let child_cause = fmt::errorf("childCause")
    let too_slow = fmt::errorf("tooSlow")
    let finished_early = fmt::errorf("finishedEarly")
    for test in [struct { name: string, ctx: () -> context::Context, err: Error, cause: Error } {
        name: "Background",
        ctx: background,
        err: nil,
        cause: nil,
    }, struct { name: string, ctx: () -> context::Context, err: Error, cause: Error } {
        name: "TODO",
        ctx: todo,
        err: nil,
        cause: nil,
    }, struct { name: string, ctx: () -> context::Context, err: Error, cause: Error } {
        name: "WithCancel",
        ctx: function() -> Context {
            let (ctx, cancel) = with_cancel(background())
            cancel()
            return ctx
        },
        err: canceled,
        cause: canceled,
    }, struct { name: string, ctx: () -> context::Context, err: Error, cause: Error } {
        name: "WithCancelCause",
        ctx: function() -> Context {
            let (ctx, cancel) = with_cancel_cause(background())
            cancel(parent_cause)
            return ctx
        },
        err: canceled,
        cause: parent_cause,
    }, struct { name: string, ctx: () -> context::Context, err: Error, cause: Error } {
        name: "WithCancelCause nil",
        ctx: function() -> Context {
            let (ctx, cancel) = with_cancel_cause(background())
            cancel(nil)
            return ctx
        },
        err: canceled,
        cause: canceled,
    }, struct { name: string, ctx: () -> context::Context, err: Error, cause: Error } {
        name: "WithCancelCause: parent cause before child",
        ctx: function() -> Context {
            let (mutable ctx, cancel_parent) = with_cancel_cause(background())
            let mutable cancel_child: context::CancelCauseFunc = nil
            (ctx, cancel_child) = with_cancel_cause(ctx)
            cancel_parent(parent_cause)
            cancel_child(child_cause)
            return ctx
        },
        err: canceled,
        cause: parent_cause,
    }, struct { name: string, ctx: () -> context::Context, err: Error, cause: Error } {
        name: "WithCancelCause: parent cause after child",
        ctx: function() -> Context {
            let (mutable ctx, cancel_parent) = with_cancel_cause(background())
            let mutable cancel_child: context::CancelCauseFunc = nil
            (ctx, cancel_child) = with_cancel_cause(ctx)
            cancel_child(child_cause)
            cancel_parent(parent_cause)
            return ctx
        },
        err: canceled,
        cause: child_cause,
    }, struct { name: string, ctx: () -> context::Context, err: Error, cause: Error } {
        name: "WithCancelCause: parent cause before nil",
        ctx: function() -> Context {
            let (mutable ctx, cancel_parent) = with_cancel_cause(background())
            let mutable cancel_child: context::CancelFunc = nil
            (ctx, cancel_child) = with_cancel(ctx)
            cancel_parent(parent_cause)
            cancel_child()
            return ctx
        },
        err: canceled,
        cause: parent_cause,
    }, struct { name: string, ctx: () -> context::Context, err: Error, cause: Error } {
        name: "WithCancelCause: parent cause after nil",
        ctx: function() -> Context {
            let (mutable ctx, cancel_parent) = with_cancel_cause(background())
            let mutable cancel_child: context::CancelFunc = nil
            (ctx, cancel_child) = with_cancel(ctx)
            cancel_child()
            cancel_parent(parent_cause)
            return ctx
        },
        err: canceled,
        cause: canceled,
    }, struct { name: string, ctx: () -> context::Context, err: Error, cause: Error } {
        name: "WithCancelCause: child cause after nil",
        ctx: function() -> Context {
            let (mutable ctx, cancel_parent) = with_cancel(background())
            let mutable cancel_child: context::CancelCauseFunc = nil
            (ctx, cancel_child) = with_cancel_cause(ctx)
            cancel_parent()
            cancel_child(child_cause)
            return ctx
        },
        err: canceled,
        cause: canceled,
    }, struct { name: string, ctx: () -> context::Context, err: Error, cause: Error } {
        name: "WithCancelCause: child cause before nil",
        ctx: function() -> Context {
            let (mutable ctx, cancel_parent) = with_cancel(background())
            let mutable cancel_child: context::CancelCauseFunc = nil
            (ctx, cancel_child) = with_cancel_cause(ctx)
            cancel_child(child_cause)
            cancel_parent()
            return ctx
        },
        err: canceled,
        cause: child_cause,
    }, struct { name: string, ctx: () -> context::Context, err: Error, cause: Error } {
        name: "WithTimeout",
        ctx: function() -> Context {
            let (ctx, cancel) = with_timeout(background(), 0)
            cancel()
            return ctx
        },
        err: deadline_exceeded,
        cause: deadline_exceeded,
    }, struct { name: string, ctx: () -> context::Context, err: Error, cause: Error } {
        name: "WithTimeout canceled",
        ctx: function() -> Context {
            let (ctx, cancel) = with_timeout(background(), forever)
            cancel()
            return ctx
        },
        err: canceled,
        cause: canceled,
    }, struct { name: string, ctx: () -> context::Context, err: Error, cause: Error } {
        name: "WithTimeoutCause",
        ctx: function() -> Context {
            let (ctx, cancel) = with_timeout_cause(background(), 0, too_slow)
            cancel()
            return ctx
        },
        err: deadline_exceeded,
        cause: too_slow,
    }, struct { name: string, ctx: () -> context::Context, err: Error, cause: Error } {
        name: "WithTimeoutCause canceled",
        ctx: function() -> Context {
            let (ctx, cancel) = with_timeout_cause(background(), forever, too_slow)
            cancel()
            return ctx
        },
        err: canceled,
        cause: canceled,
    }, struct { name: string, ctx: () -> context::Context, err: Error, cause: Error } {
        name: "WithTimeoutCause stacked",
        ctx: function() -> Context {
            let (mutable ctx, cancel) = with_cancel_cause(background())
            (ctx, _) = with_timeout_cause(ctx, 0, too_slow)
            cancel(finished_early)
            return ctx
        },
        err: deadline_exceeded,
        cause: too_slow,
    }, struct { name: string, ctx: () -> context::Context, err: Error, cause: Error } {
        name: "WithTimeoutCause stacked canceled",
        ctx: function() -> Context {
            let (mutable ctx, cancel) = with_cancel_cause(background())
            (ctx, _) = with_timeout_cause(ctx, forever, too_slow)
            cancel(finished_early)
            return ctx
        },
        err: canceled,
        cause: finished_early,
    }, struct { name: string, ctx: () -> context::Context, err: Error, cause: Error } {
        name: "WithoutCancel",
        ctx: function() -> Context {
            return without_cancel(background())
        },
        err: nil,
        cause: nil,
    }, struct { name: string, ctx: () -> context::Context, err: Error, cause: Error } {
        name: "WithoutCancel canceled",
        ctx: function() -> Context {
            let (mutable ctx, cancel) = with_cancel_cause(background())
            ctx = without_cancel(ctx)
            cancel(finished_early)
            return ctx
        },
        err: nil,
        cause: nil,
    }, struct { name: string, ctx: () -> context::Context, err: Error, cause: Error } {
        name: "WithoutCancel timeout",
        ctx: function() -> Context {
            let (mutable ctx, cancel) = with_timeout_cause(background(), 0, too_slow)
            ctx = without_cancel(ctx)
            cancel()
            return ctx
        },
        err: nil,
        cause: nil,
    }, struct { name: string, ctx: () -> context::Context, err: Error, cause: Error } {
        name: "parent of custom context not canceled",
        ctx: function() -> Context {
            let (mutable ctx, _) = with_cancel_cause(background())
            let mutable cancel2: context::CancelFunc = nil
            (ctx, cancel2) = new_custom_context(ctx)
            cancel2()
            return ctx
        },
        err: canceled,
        cause: canceled,
    }, struct { name: string, ctx: () -> context::Context, err: Error, cause: Error } {
        name: "parent of custom context is canceled before",
        ctx: function() -> Context {
            let (mutable ctx, cancel1) = with_cancel_cause(background())
            let mutable cancel2: context::CancelFunc = nil
            (ctx, cancel2) = new_custom_context(ctx)
            cancel1(parent_cause)
            cancel2()
            return ctx
        },
        err: canceled,
        cause: parent_cause,
    }, struct { name: string, ctx: () -> context::Context, err: Error, cause: Error } {
        name: "parent of custom context is canceled after",
        ctx: function() -> Context {
            let (mutable ctx, cancel1) = with_cancel_cause(background())
            let mutable cancel2: context::CancelFunc = nil
            (ctx, cancel2) = new_custom_context(ctx)
            cancel2()
            cancel1(parent_cause)
            return ctx
        },
        err: canceled,
        cause: parent_cause,
    }] {
        t.run(test.name, function(mutable t: &testing::T) {
            t.parallel()
            let ctx = test.ctx()
            {
                let got = ctx.err()
                let want = test.err
                if want != got {
                    t.common.errorf("ctx.Err() = %v want %v", got, want)
                }
            }
            {
                let got = cause(ctx)
                let want = test.cause
                if want != got {
                    t.common.errorf("Cause(ctx) = %v want %v", got, want)
                }
            }
        })
    }
}

export function test_cause_race(mutable t: &testing::T) {
    let cause = errors::new("TestCauseRace")
    let (ctx, cancel) = with_cancel_cause(background())
    concurrently { function() {
        cancel(cause)
    }() }
    loop {
        {
            let err = cause(ctx)
            if err != nil {
                if err != cause {
                    t.common.errorf("Cause returned %v, want %v", err, cause)
                }
                break
            }
        }
        runtime::gosched()
    }
}

export function test_without_cancel(mutable t: &testing::T) {
    let key = "key"
    let value = "value"
    let mutable ctx = with_value(background(), key, value)
    ctx = without_cancel(ctx)
    {
        let (d, ok) = ctx.deadline()
        if not d.is_zero() or ok != false {
            t.common.errorf("ctx.Deadline() = %v, %v want zero, false", d, ok)
        }
    }
    {
        let done = ctx.done()
        if done != nil {
            t.common.errorf("ctx.Deadline() = %v want nil", done)
        }
    }
    {
        let err = ctx.err()
        if err != nil {
            t.common.errorf("ctx.Err() = %v want nil", err)
        }
    }
    {
        let v = ctx.value(key)
        if v != value {
            t.common.errorf("ctx.Value(%q) = %q want %q", key, v, value)
        }
    }
}

struct CustomDoneContext {
    export context: Context,
    donec: Channel<struct {}>,
}

export function (self_recv: CustomDoneContext).deadline() -> (time::Time, boolean) {
    return self_recv.context.deadline()
}

export function (self_recv: CustomDoneContext).err() -> Error {
    return self_recv.context.err()
}

export function (self_recv: CustomDoneContext).value(key: any) -> any {
    return self_recv.context.value(key)
}

export function (c: &CustomDoneContext).done() -> Channel<struct {}> {
    return c.donec
}

export function test_custom_context_propagation(mutable t: &testing::T) {
    let cause = errors::new("TestCustomContextPropagation")
    let donec = Channel<struct {}>::new()
    let (ctx1, cancel1) = with_cancel_cause(background())
    let ctx2 = &CustomDoneContext { context: ctx1, donec: donec }
    let (ctx3, cancel3) = with_cancel(ctx2)
    defer cancel3()
    cancel1(cause)
    donec.close()
    ctx3.done().receive()
    {
        let got = ctx3.err()
        let want = canceled
        if got != want {
            t.common.errorf("child not canceled; got = %v, want = %v", got, want)
        }
    }
    {
        let got = cause(ctx3)
        let want = cause
        if got != want {
            t.common.errorf("child has wrong cause; got = %v, want = %v", got, want)
        }
    }
}

// CustomCauseContext is a custom Context used to test context.Cause.
struct CustomCauseContext {
    mu: sync::Mutex,
    done_field: Channel<struct {}>,
    err_field: Error,
    cancel_child: CancelFunc,
}

export function (ccc: &CustomCauseContext).deadline() -> (time::Time, boolean) {
    let deadline = time::Time {}
    let ok: boolean = false
    return (deadline, ok)
}

export function (mutable ccc: &CustomCauseContext).done() -> Channel<struct {}> {
    ccc.mu.lock()
    defer ccc.mu.unlock()
    return ccc.done_field
}

export function (mutable ccc: &CustomCauseContext).err() -> Error {
    ccc.mu.lock()
    defer ccc.mu.unlock()
    return ccc.err_field
}

export function (ccc: &CustomCauseContext).value(key: any) -> any {
    return nil
}

function (mutable ccc: &CustomCauseContext).cancel() {
    ccc.mu.lock()
    ccc.err_field = canceled
    ccc.done_field.close()
    let cancel_child = ccc.cancel_child
    ccc.mu.unlock()
    if cancel_child != nil {
        cancel_child()
    }
}

function (mutable ccc: &CustomCauseContext).set_cancel_child(cancel_child: CancelFunc) {
    ccc.cancel_child = cancel_child
}

export function test_custom_context_cause(mutable t: &testing::T) {
    let mutable ccc = &CustomCauseContext { done_field: Channel<struct {}>::new() }
    ccc.cancel()
    {
        let got = ccc.err()
        if got != canceled {
            t.common.errorf("ccc.Err() = %v, want %v", got, canceled)
        }
    }
    {
        let got = cause(ccc)
        if got != canceled {
            t.common.errorf("Cause(ccc) = %v, want %v", got, canceled)
        }
    }
    ccc = &CustomCauseContext { done_field: Channel<struct {}>::new() }
    let (mutable ctx, cause_func) = with_cancel_cause(ccc)
    let cause = errors::new("TestCustomContextCause")
    cause_func(cause)
    {
        let got = ctx.err()
        if got != canceled {
            t.common.errorf("after CancelCauseFunc ctx.Err() = %v, want %v", got, canceled)
        }
    }
    {
        let got = cause(ctx)
        if got != cause {
            t.common.errorf("after CancelCauseFunc Cause(ctx) = %v, want %v", got, cause)
        }
    }
    {
        let got = ccc.err()
        if got != nil {
            t.common.errorf("after CancelCauseFunc ccc.Err() = %v, want %v", got, nil)
        }
    }
    {
        let got = cause(ccc)
        if got != nil {
            t.common.errorf("after CancelCauseFunc Cause(ccc) = %v, want %v", got, nil)
        }
    }
    ccc.cancel()
    {
        let got = ctx.err()
        if got != canceled {
            t.common.errorf("after CancelCauseFunc ctx.Err() = %v, want %v", got, canceled)
        }
    }
    {
        let got = cause(ctx)
        if got != cause {
            t.common.errorf("after CancelCauseFunc Cause(ctx) = %v, want %v", got, cause)
        }
    }
    {
        let got = ccc.err()
        if got != canceled {
            t.common.errorf("after CancelCauseFunc ccc.Err() = %v, want %v", got, canceled)
        }
    }
    {
        let got = cause(ccc)
        if got != canceled {
            t.common.errorf("after CancelCauseFunc Cause(ccc) = %v, want %v", got, canceled)
        }
    }
    ccc = &CustomCauseContext { done_field: Channel<struct {}>::new() }
    let mutable cancel_func: context::CancelFunc = nil
    (ctx, cancel_func) = with_cancel(ccc)
    ccc.set_cancel_child(cancel_func)
    ccc.cancel()
    {
        let got = ctx.err()
        if got != canceled {
            t.common.errorf("after CancelCauseFunc ctx.Err() = %v, want %v", got, canceled)
        }
    }
    {
        let got = cause(ctx)
        if got != canceled {
            t.common.errorf("after CancelCauseFunc Cause(ctx) = %v, want %v", got, canceled)
        }
    }
    {
        let got = ccc.err()
        if got != canceled {
            t.common.errorf("after CancelCauseFunc ccc.Err() = %v, want %v", got, canceled)
        }
    }
    {
        let got = cause(ccc)
        if got != canceled {
            t.common.errorf("after CancelCauseFunc Cause(ccc) = %v, want %v", got, canceled)
        }
    }
}

export function test_after_func_called_after_cancel(mutable t: &testing::T) {
    let (ctx, cancel) = with_cancel(background())
    let donec = Channel<struct {}>::new()
    let stop = after_func(ctx, function() {
        donec.close()
    })
    wait race {
        donec.receive() => {
            t.common.fatalf("AfterFunc called before context is done")
        }
        time::after(SHORT_DURATION).receive() => {
        }
    }
    cancel()
    wait race {
        donec.receive() => {
        }
        time::after(VERY_LONG_DURATION).receive() => {
            t.common.fatalf("AfterFunc not called after context is canceled")
        }
    }
    if stop() {
        t.common.fatalf("stop() = true, want false")
    }
}

export function test_after_func_called_after_timeout(mutable t: &testing::T) {
    let (ctx, cancel) = with_timeout(background(), SHORT_DURATION)
    defer cancel()
    let donec = Channel<struct {}>::new()
    after_func(ctx, function() {
        donec.close()
    })
    wait race {
        donec.receive() => {
        }
        time::after(VERY_LONG_DURATION).receive() => {
            t.common.fatalf("AfterFunc not called after context is canceled")
        }
    }
}

export function test_after_func_called_immediately(mutable t: &testing::T) {
    let (ctx, cancel) = with_cancel(background())
    cancel()
    let donec = Channel<struct {}>::new()
    after_func(ctx, function() {
        donec.close()
    })
    wait race {
        donec.receive() => {
        }
        time::after(VERY_LONG_DURATION).receive() => {
            t.common.fatalf("AfterFunc not called for already-canceled context")
        }
    }
}

export function test_after_func_not_called_after_stop(mutable t: &testing::T) {
    let (ctx, cancel) = with_cancel(background())
    let donec = Channel<struct {}>::new()
    let stop = after_func(ctx, function() {
        donec.close()
    })
    if not stop() {
        t.common.fatalf("stop() = false, want true")
    }
    cancel()
    wait race {
        donec.receive() => {
            t.common.fatalf("AfterFunc called for already-canceled context")
        }
        time::after(SHORT_DURATION).receive() => {
        }
    }
    if stop() {
        t.common.fatalf("stop() = true, want false")
    }
}

// This test verifies that canceling a context does not block waiting for AfterFuncs to finish.
export function test_after_func_called_asynchronously(mutable t: &testing::T) {
    let (ctx, cancel) = with_cancel(background())
    let donec = Channel<struct {}>::new()
    let stop = after_func(ctx, function() {
        donec.send(struct {})
    })
    defer stop()
    cancel()
    wait race {
        donec.receive() => {
        }
        time::after(VERY_LONG_DURATION).receive() => {
            t.common.fatalf("AfterFunc not called after context is canceled")
        }
    }
}

// CustomContext is a custom Context implementation.
struct CustomContext {
    parent: Context,
    done_once: sync::Once,
    donec: Channel<struct {}>,
    err_field: Error,
}

function new_custom_context(parent: Context) -> (Context, CancelFunc) {
    let mutable c = &CustomContext { parent: parent, donec: Channel<struct {}>::new() }
    after_func(parent, function() {
        c.done_once.do(function() {
            c.err_field = parent.err()
            c.donec.close()
        })
    })
    return (c, function() {
        c.done_once.do(function() {
            c.err_field = canceled
            c.donec.close()
        })
    })
}

export function (c: &CustomContext).deadline() -> (time::Time, boolean) {
    return c.parent.deadline()
}

export function (c: &CustomContext).done() -> Channel<struct {}> {
    return c.donec
}

export function (c: &CustomContext).err() -> Error {
    wait race {
        c.donec.receive() => {
            return c.err_field
        }
        _ => {
            return nil
        }
    }
}

export function (c: &CustomContext).value(key: any) -> any {
    return c.parent.value(key)
}

// Issue #75533.
export function test_context_err_done_race(mutable t: &testing::T) {
    for _ in 0..<10 {
        let (ctx, cancel) = with_cancel(background())
        let donec = ctx.done()
        concurrently { cancel() }
        while ctx.err() == nil {
            if runtime::GOARCH == "wasm" {
                runtime::gosched()
            }
        }
        wait race {
            donec.receive() => {
            }
            _ => {
                t.common.fatalf("ctx.Err is non-nil, but ctx.Done is not closed")
            }
        }
    }
}
