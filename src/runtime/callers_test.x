// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/callers_test.go
module runtime_test

import runtime
import slices
import strings
import testing
import unsafe as _

function f1(pan: boolean) -> [uintptr] {
    return f2(pan)
}

function f2(pan: boolean) -> [uintptr] {
    return f3(pan)
}

function f3(pan: boolean) -> [uintptr] {
    if pan {
        panic("f3")
    }
    let ret = ([uintptr])::with_length(20)
    return ret[..<runtime::callers(0, ret)]
}

//go:linkname test_callers_inner runtime.testCallers
function test_callers_inner(mutable t: &testing::T, pcs: [uintptr], pan: boolean) {
    let mutable m = ({string: integer})::with_capacity(pcs.length())
    let mutable frames = runtime::callers_frames(pcs)
    loop {
        let (frame, more) = frames.next()
        if frame.function != "" {
            m[frame.function] = frame.line
        }
        if not more {
            break
        }
    }
    let mutable seen: [string] = nil
    for k in m.keys() {
        seen = seen.appending(k)
    }
    t.logf("functions seen: %s", strings::join(seen, " "))
    let mutable f3_line: integer = 0
    if pan {
        f3_line = 24
    } else {
        f3_line = 27
    }
    let want: [struct { name: string, line: integer }] = [struct { name: string, line: integer } { name: "f1", line: 15 }, struct { name: string, line: integer } { name: "f2", line: 19 }, struct { name: string, line: integer } { name: "f3", line: f3_line }]
    for w in want {
        {
            let got = m["runtime_test." + w.name]
            if got != w.line {
                t.errorf("%s is line %d, want %d", w.name, got, w.line)
            }
        }
    }
}

//go:linkname test_callers_equal runtime.testCallersEqual
function test_callers_equal(mutable t: &testing::T, pcs: [uintptr], want: [string]) {
    t.helper()
    let mutable got = ([string])::with_capacity(want.length())
    let mutable frames = runtime::callers_frames(pcs)
    loop {
        let (frame, more) = frames.next()
        if not more or got.length() >= want.length() {
            break
        }
        got = got.appending(frame.function)
    }
    if not slices::equal(want, got) {
        t.fatalf("wanted %v, got %v", want, got)
    }
}

//go:linkname test_callers runtime.TestCallers
export function test_callers(t: &testing::T) {
    test_callers_inner(t, f1(false), false)
}

//go:linkname test_callers_panic runtime.TestCallersPanic
export function test_callers_panic(mutable t: &testing::T) {
    let want = [
        "runtime.Callers", "runtime_test.TestCallersPanic.func1", "runtime.gopanic",
        "runtime_test.f3", "runtime_test.f2", "runtime_test.f1", "runtime_test.TestCallersPanic"
    ]
    defer function() {
        {
            let r = recover()
            if r == nil {
                t.fatal("did not panic")
            }
        }
        let mutable pcs = ([uintptr])::with_length(20)
        pcs = pcs[..<runtime::callers(0, pcs)]
        test_callers_inner(t, pcs, true)
        test_callers_equal(t, pcs, want)
    }()
    f1(true)
}

//go:linkname test_callers_double_panic runtime.TestCallersDoublePanic
export function test_callers_double_panic(mutable t: &testing::T) {
    let want = [
        "runtime.Callers", "runtime_test.TestCallersDoublePanic.func1.1", "runtime.gopanic",
        "runtime_test.TestCallersDoublePanic.func1", "runtime.gopanic",
        "runtime_test.TestCallersDoublePanic"
    ]
    defer function() {
        defer function() {
            let mutable pcs = ([uintptr])::with_length(20)
            pcs = pcs[..<runtime::callers(0, pcs)]
            if recover() == nil {
                t.fatal("did not panic")
            }
            test_callers_equal(t, pcs, want)
        }()
        if recover() == nil {
            t.fatal("did not panic")
        }
        panic(2)
    }()
    panic(1)
}

//go:linkname test_callers_after_recovery runtime.TestCallersAfterRecovery
// Test that a defer after a successful recovery looks like it is called directly
// from the function with the defers.
export function test_callers_after_recovery(mutable t: &testing::T) {
    let want = ["runtime.Callers", "runtime_test.TestCallersAfterRecovery.func1", "runtime_test.TestCallersAfterRecovery"]
    defer function() {
        let mutable pcs = ([uintptr])::with_length(20)
        pcs = pcs[..<runtime::callers(0, pcs)]
        test_callers_equal(t, pcs, want)
    }()
    defer function() {
        if recover() == nil {
            t.fatal("did not recover from panic")
        }
    }()
    panic(1)
}

//go:linkname test_callers_aborted_panic runtime.TestCallersAbortedPanic
export function test_callers_aborted_panic(mutable t: &testing::T) {
    let want = ["runtime.Callers", "runtime_test.TestCallersAbortedPanic.func2", "runtime_test.TestCallersAbortedPanic"]
    defer function() {
        let r = recover()
        if r != nil {
            t.fatalf("should be no panic remaining to recover")
        }
    }()
    defer function() {
        let mutable pcs = ([uintptr])::with_length(20)
        pcs = pcs[..<runtime::callers(0, pcs)]
        test_callers_equal(t, pcs, want)
    }()
    defer function() {
        let r = recover()
        if r != "panic2" {
            t.fatalf("got %v, wanted %v", r, "panic2")
        }
    }()
    defer function() {
        panic("panic2")
    }()
    panic("panic1")
}

//go:linkname test_callers_aborted_panic2 runtime.TestCallersAbortedPanic2
export function test_callers_aborted_panic2(mutable t: &testing::T) {
    let want = ["runtime.Callers", "runtime_test.TestCallersAbortedPanic2.func2", "runtime_test.TestCallersAbortedPanic2"]
    defer function() {
        let r = recover()
        if r != nil {
            t.fatalf("should be no panic remaining to recover")
        }
    }()
    defer function() {
        let mutable pcs = ([uintptr])::with_length(20)
        pcs = pcs[..<runtime::callers(0, pcs)]
        test_callers_equal(t, pcs, want)
    }()
    function() {
        defer function() {
            let r = recover()
            if r != "panic2" {
                t.fatalf("got %v, wanted %v", r, "panic2")
            }
        }()
        function() {
            defer function() {
                panic("panic2")
            }()
            panic("panic1")
        }()
    }()
}

//go:linkname test_callers_nil_pointer_panic runtime.TestCallersNilPointerPanic
export function test_callers_nil_pointer_panic(mutable t: &testing::T) {
    let want = [
        "runtime.Callers", "runtime_test.TestCallersNilPointerPanic.func1", "runtime.gopanic",
        "runtime.panicmem", "runtime.sigpanic", "runtime_test.TestCallersNilPointerPanic"
    ]
    defer function() {
        {
            let r = recover()
            if r == nil {
                t.fatal("did not panic")
            }
        }
        let mutable pcs = ([uintptr])::with_length(20)
        pcs = pcs[..<runtime::callers(0, pcs)]
        test_callers_equal(t, pcs, want)
    }()
    let p: &integer = nil
    if *p == 3 {
        t.fatal("did not see nil pointer panic")
    }
}

//go:linkname test_callers_div_zero_panic runtime.TestCallersDivZeroPanic
export function test_callers_div_zero_panic(mutable t: &testing::T) {
    let want = [
        "runtime.Callers", "runtime_test.TestCallersDivZeroPanic.func1", "runtime.gopanic",
        "runtime.panicdivide", "runtime_test.TestCallersDivZeroPanic"
    ]
    defer function() {
        {
            let r = recover()
            if r == nil {
                t.fatal("did not panic")
            }
        }
        let mutable pcs = ([uintptr])::with_length(20)
        pcs = pcs[..<runtime::callers(0, pcs)]
        test_callers_equal(t, pcs, want)
    }()
    let n: integer = 0
    if 5 / n == 1 {
        t.fatal("did not see divide-by-sizer panic")
    }
}

//go:linkname test_callers_defer_nil_func_panic runtime.TestCallersDeferNilFuncPanic
export function test_callers_defer_nil_func_panic(mutable t: &testing::T) {
    let mutable state = 1
    let want = [
        "runtime.Callers", "runtime_test.TestCallersDeferNilFuncPanic.func1", "runtime.gopanic",
        "runtime.panicmem", "runtime.sigpanic"
    ]
    defer function() {
        {
            let r = recover()
            if r == nil {
                t.fatal("did not panic")
            }
        }
        let mutable pcs = ([uintptr])::with_length(20)
        pcs = pcs[..<runtime::callers(0, pcs)]
        test_callers_equal(t, pcs, want)
        if state == 1 {
            t.fatal("nil defer func panicked at defer time rather than function exit time")
        }
    }()
    let f: () -> unit = nil
    defer f()
    state = 2
}

//go:linkname test_callers_defer_nil_func_panic_with_loop runtime.TestCallersDeferNilFuncPanicWithLoop
// Same test, but forcing non-open-coded defer by putting the defer in a loop.  See
// issue #36050
export function test_callers_defer_nil_func_panic_with_loop(mutable t: &testing::T) {
    let mutable state = 1
    let want = [
        "runtime.Callers", "runtime_test.TestCallersDeferNilFuncPanicWithLoop.func1",
        "runtime.gopanic", "runtime.panicmem", "runtime.sigpanic", "runtime.deferreturn",
        "runtime_test.TestCallersDeferNilFuncPanicWithLoop"
    ]
    defer function() {
        {
            let r = recover()
            if r == nil {
                t.fatal("did not panic")
            }
        }
        let mutable pcs = ([uintptr])::with_length(20)
        pcs = pcs[..<runtime::callers(0, pcs)]
        test_callers_equal(t, pcs, want)
        if state == 1 {
            t.fatal("nil defer func panicked at defer time rather than function exit time")
        }
    }()
    {
        let mutable i = 0
        while i < 1 {
            let f: () -> unit = nil
            defer f()
            i += 1
        }
    }
    state = 2
}

//go:linkname test_callers_endlineno runtime.TestCallersEndlineno
// issue #51988
// Func.Endlineno was lost when instantiating generic functions, leading to incorrect
// stack trace positions.
export function test_callers_endlineno(t: &testing::T) {
    test_normal_endlineno(t)
    test_generic_endlineno<integer>(t)
}

//go:linkname test_normal_endlineno runtime.testNormalEndlineno
function test_normal_endlineno(t: &testing::T) {
    defer test_caller_line(t, caller_line(t, 0) + 1)
}

function test_generic_endlineno<_>(t: &testing::T) {
    defer test_caller_line(t, caller_line(t, 0) + 1)
}

//go:linkname test_caller_line runtime.testCallerLine
function test_caller_line(mutable t: &testing::T, want: integer) {
    {
        let have = caller_line(t, 1)
        if have != want {
            t.errorf("callerLine(1) returned %d, but want %d\n", have, want)
        }
    }
}

//go:linkname caller_line runtime.callerLine
function caller_line(mutable t: &testing::T, skip: integer) -> integer {
    let (_, _, line, ok) = runtime::caller(skip + 1)
    if not ok {
        t.fatalf("runtime.Caller(%d) failed", skip + 1)
    }
    return line
}

//go:linkname benchmark_callers runtime.BenchmarkCallers
export function benchmark_callers(mutable b: &testing::B) {
    b.run("cached", function(b: &testing::B) {
        callers_cached(b, 100)
    })
    b.run("inlined", function(b: &testing::B) {
        callers_inlined(b, 100)
    })
    b.run("no-cache", function(b: &testing::B) {
        callers_no_cache(b, 100)
    })
}

//go:linkname callers_cached runtime.callersCached
function callers_cached(mutable b: &testing::B, n: integer) -> integer {
    if n <= 0 {
        let pcs = ([uintptr])::with_length(32)
        b.reset_timer()
        {
            let mutable i = 0
            while i < b.n {
                runtime::callers(0, pcs)
                i += 1
            }
        }
        b.stop_timer()
        return 0
    }
    return 1 + callers_cached(b, n - 1)
}

//go:linkname callers_inlined runtime.callersInlined
function callers_inlined(mutable b: &testing::B, n: integer) -> integer {
    if n <= 0 {
        let pcs = ([uintptr])::with_length(32)
        b.reset_timer()
        {
            let mutable i = 0
            while i < b.n {
                runtime::callers(0, pcs)
                i += 1
            }
        }
        b.stop_timer()
        return 0
    }
    return 1 + callers_inlined1(b, n - 1)
}

//go:linkname callers_inlined1 runtime.callersInlined1
function callers_inlined1(b: &testing::B, n: integer) -> integer {
    return callers_inlined2(b, n)
}

//go:linkname callers_inlined2 runtime.callersInlined2
function callers_inlined2(b: &testing::B, n: integer) -> integer {
    return callers_inlined3(b, n)
}

//go:linkname callers_inlined3 runtime.callersInlined3
function callers_inlined3(b: &testing::B, n: integer) -> integer {
    return callers_inlined4(b, n)
}

//go:linkname callers_inlined4 runtime.callersInlined4
function callers_inlined4(b: &testing::B, n: integer) -> integer {
    return callers_inlined(b, n)
}

//go:linkname callers_no_cache runtime.callersNoCache
function callers_no_cache(mutable b: &testing::B, n: integer) -> integer {
    if n <= 0 {
        let pcs = ([uintptr])::with_length(32)
        b.reset_timer()
        {
            let mutable i = 0
            while i < b.n {
                runtime::callers(0, pcs)
                i += 1
            }
        }
        b.stop_timer()
        return 0
    }
    when n % 16 is {
        0 => {
            return 1 + callers_no_cache(b, n - 1)
        }
        1 => {
            return 1 + callers_no_cache(b, n - 1)
        }
        2 => {
            return 1 + callers_no_cache(b, n - 1)
        }
        3 => {
            return 1 + callers_no_cache(b, n - 1)
        }
        4 => {
            return 1 + callers_no_cache(b, n - 1)
        }
        5 => {
            return 1 + callers_no_cache(b, n - 1)
        }
        6 => {
            return 1 + callers_no_cache(b, n - 1)
        }
        7 => {
            return 1 + callers_no_cache(b, n - 1)
        }
        8 => {
            return 1 + callers_no_cache(b, n - 1)
        }
        9 => {
            return 1 + callers_no_cache(b, n - 1)
        }
        10 => {
            return 1 + callers_no_cache(b, n - 1)
        }
        11 => {
            return 1 + callers_no_cache(b, n - 1)
        }
        12 => {
            return 1 + callers_no_cache(b, n - 1)
        }
        13 => {
            return 1 + callers_no_cache(b, n - 1)
        }
        14 => {
            return 1 + callers_no_cache(b, n - 1)
        }
        _ => {
            return 1 + callers_no_cache(b, n - 1)
        }
    }
}

//go:linkname benchmark_fp_callers runtime.BenchmarkFPCallers
export function benchmark_fp_callers(mutable b: &testing::B) {
    b.run("cached", function(b: &testing::B) {
        fp_callers_cached(b, 100)
    })
}

//go:linkname fp_callers_cached runtime.fpCallersCached
function fp_callers_cached(mutable b: &testing::B, n: integer) -> integer {
    if n <= 0 {
        let pcs = ([uintptr])::with_length(32)
        b.reset_timer()
        {
            let mutable i = 0
            while i < b.n {
                runtime::fp_callers(pcs)
                i += 1
            }
        }
        b.stop_timer()
        return 0
    }
    return 1 + fp_callers_cached(b, n - 1)
}

//go:linkname test_fp_unwind_after_recovery runtime.TestFPUnwindAfterRecovery
export function test_fp_unwind_after_recovery(mutable t: &testing::T) {
    if not runtime::frame_pointer_enabled {
        t.skip("frame pointers not supported for this architecture")
    }
    defer function() {
        let mutable pcs = ([uintptr])::with_length(32)
        for i in 0..<pcs.length() {
            pcs[i] = 10
        }
        runtime::fp_callers(pcs)
        t.logf("%v", pcs)
    }()
    defer function() {
        if recover() == nil {
            t.fatal("did not recover from panic")
        }
    }()
    panic(1)
}

//go:noinline
function deref() -> integer {
    let mutable i: &integer = nil
    runtime::keep_alive(&i)
    return *i
}

//go:linkname test_fp_unwind_stack_growth_after_recovery runtime.TestFPUnwindStackGrowthAfterRecovery
export function test_fp_unwind_stack_growth_after_recovery(mutable t: &testing::T) {
    if not runtime::frame_pointer_enabled {
        t.skip("frame pointers not supported for this architecture")
    }
    let state = runtime::stack_poison_copy()
    defer state.restore()
    defer function() {
        if recover() == nil {
            t.fatal("did not recover from panic")
        }
        grow_stack(nil)
        let pcs: [uintptr; 32] = ([uintptr; 32])::zero()
        runtime::fp_callers(pcs[..])
    }()
    deref()
}
