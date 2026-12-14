// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/defer_test.go
module runtime_test

import runtime
import slices
import testing
import unsafe as _

//go:linkname test_unconditional_panic runtime.TestUnconditionalPanic
// Make sure open-coded defer exit code is not lost, even when there is an
// unconditional panic (hence no return from the function)
export function test_unconditional_panic(mutable t: &testing::T) {
    defer function() {
        if recover() != "testUnconditional" {
            t.fatal("expected unconditional panic")
        }
    }()
    panic("testUnconditional")
}

let glob: integer = 3

//go:linkname test_open_and_non_open_defers runtime.TestOpenAndNonOpenDefers
// Test an open-coded defer and non-open-coded defer - make sure both defers run
// and call recover()
export function test_open_and_non_open_defers(mutable t: &testing::T) {
    loop {
        defer function(n: integer) {
            if recover() != "testNonOpenDefer" {
                t.fatal("expected testNonOpen panic")
            }
        }(3)
        if glob > 2 {
            break
        }
    }
    test_open(t, 47)
    panic("testNonOpenDefer")
}

//go:linkname test_open runtime.testOpen
//go:noinline
function test_open(mutable t: &testing::T, arg: integer) {
    defer function(n: integer) {
        if recover() != "testOpenDefer" {
            t.fatal("expected testOpen panic")
        }
    }(4)
    if arg > 2 {
        panic("testOpenDefer")
    }
}

//go:linkname test_non_open_and_open_defers runtime.TestNonOpenAndOpenDefers
// Test a non-open-coded defer and an open-coded defer - make sure both defers run
// and call recover()
export function test_non_open_and_open_defers(mutable t: &testing::T) {
    test_open(t, 47)
    loop {
        defer function(n: integer) {
            if recover() != "testNonOpenDefer" {
                t.fatal("expected testNonOpen panic")
            }
        }(3)
        if glob > 2 {
            break
        }
    }
    panic("testNonOpenDefer")
}

let mutable list: [integer]

//go:linkname test_conditional_defers runtime.TestConditionalDefers
// Make sure that conditional open-coded defers are activated correctly and run in
// the correct order.
export function test_conditional_defers(mutable t: &testing::T) {
    list = ([integer])::with_capacity(10)
    defer function() {
        if recover() != "testConditional" {
            t.fatal("expected panic")
        }
        let want = [4, 2, 1]
        if not slices::equal(want, list) {
            t.fatalf("wanted %v, got %v", want, list)
        }
    }()
    test_conditional_defers_inner(8)
}

//go:linkname test_conditional_defers_inner runtime.testConditionalDefers
function test_conditional_defers_inner(n: integer) {
    let doappend = function(i: integer) {
        list = list.appending(i)
    }
    defer doappend(1)
    if n > 5 {
        defer doappend(2)
        if n > 8 {
            defer doappend(3)
        } else {
            defer doappend(4)
        }
    }
    panic("testConditional")
}

//go:linkname test_disappearing_defer runtime.TestDisappearingDefer
// Test that there is no compile-time or run-time error if an open-coded defer
// call is removed by constant propagation and dead-code elimination.
export function test_disappearing_defer(mutable t: &testing::T) {
    when runtime::GOOS is {
        "invalidOS" => {
            defer function() {
                t.fatal("Defer shouldn't run")
            }()
        }
    }
}

//go:linkname test_aborted_panic runtime.TestAbortedPanic
// This tests an extra recursive panic behavior that is only specified in the
// code. Suppose a first panic P1 happens and starts processing defer calls. If a
// second panic P2 happens while processing defer call D in frame F, then defer
// call processing is restarted (with some potentially new defer calls created by
// D or its callees). If the defer processing reaches the started defer call D
// again in the defer stack, then the original panic P1 is aborted and cannot
// continue panic processing or be recovered. If the panic P2 does a recover at
// some point, it will naturally remove the original panic P1 from the stack
// (since the original panic had to be in frame F or a descendant of F).
export function test_aborted_panic(mutable t: &testing::T) {
    defer function() {
        let r = recover()
        if r != nil {
            t.fatalf("wanted nil recover, got %v", r)
        }
    }()
    defer function() {
        let r = recover()
        if r != "panic2" {
            t.fatalf("wanted %v, got %v", "panic2", r)
        }
    }()
    defer function() {
        panic("panic2")
    }()
    panic("panic1")
}

//go:linkname test_recover_matching runtime.TestRecoverMatching
// This tests that recover() does not succeed unless it is called directly from a
// defer function that is directly called by the panic.  Here, we first call it
// from a defer function that is created by the defer function called directly by
// the panic.
export function test_recover_matching(mutable t: &testing::T) {
    defer function() {
        let r = recover()
        if r != "panic1" {
            t.fatalf("wanted %v, got %v", "panic1", r)
        }
    }()
    defer function() {
        defer function() {
            let r = recover()
            if r != nil {
                t.fatalf("wanted nil recover, got %v", r)
            }
        }()
    }()
    panic("panic1")
}

type NonSSAable = [byte; 128]

struct BigStruct_inner {
    x: int64,
    y: int64,
    z: int64,
    w: int64,
    p: int64,
    q: int64,
}

struct ContainsBigStruct {
    element: BigStruct_inner,
}

//go:linkname mknon_ss_aable runtime.mknonSSAable
function mknon_ss_aable() -> NonSSAable {
    globint1 += 1
    return NonSSAable { 0, 0, 0, 0, 5 }
}

let mutable globint1: integer

let mutable globint2: integer

let mutable globint3: integer

//go:noinline
function sideeffect(n: int64) -> int64 {
    globint2 += 1
    return n
}

function sideeffect2(in: ContainsBigStruct) -> ContainsBigStruct {
    globint3 += 1
    return in
}

//go:linkname test_non_ss_aable_args runtime.TestNonSSAableArgs
// Test that nonSSAable arguments to defer are handled correctly and only evaluated once.
export function test_non_ss_aable_args(mutable t: &testing::T) {
    globint1 = 0
    globint2 = 0
    globint3 = 0
    let mutable save1: byte = 0
    let mutable save2: int64 = 0
    let mutable save3: int64 = 0
    let mutable save4: int64 = 0
    defer function() {
        if globint1 != 1 {
            t.fatalf("globint1:  wanted: 1, got %v", globint1)
        }
        if save1 != 5 {
            t.fatalf("save1:  wanted: 5, got %v", save1)
        }
        if globint2 != 1 {
            t.fatalf("globint2:  wanted: 1, got %v", globint2)
        }
        if save2 != 2 {
            t.fatalf("save2:  wanted: 2, got %v", save2)
        }
        if save3 != 4 {
            t.fatalf("save3:  wanted: 4, got %v", save3)
        }
        if globint3 != 1 {
            t.fatalf("globint3:  wanted: 1, got %v", globint3)
        }
        if save4 != 4 {
            t.fatalf("save1:  wanted: 4, got %v", save4)
        }
    }()
    defer function(n: NonSSAable) {
        save1 = n[4]
    }(mknon_ss_aable())
    defer function(b: BigStruct_inner) {
        save2 = b.y
    }(BigStruct_inner { x: 1, y: 2, z: 3, w: 4, p: 5, q: sideeffect(6) })
    let mutable foo = ContainsBigStruct {}
    foo.element.z = 4
    defer function(element: BigStruct_inner) {
        save3 = element.z
    }(foo.element)
    defer function(element: BigStruct_inner) {
        save4 = element.z
    }(sideeffect2(foo).element)
}

//go:linkname do_panic runtime.doPanic
//go:noinline
function do_panic() {
    panic("Test panic")
}

//go:linkname test_defer_for_func_with_no_exit runtime.TestDeferForFuncWithNoExit
export function test_defer_for_func_with_no_exit(mutable t: &testing::T) {
    let mutable cond = 1
    defer function() {
        if cond != 2 {
            t.fatalf("cond: wanted 2, got %v", cond)
        }
        if recover() != "Test panic" {
            t.fatal("Didn't find expected panic")
        }
    }()
    let mutable x = 0
    grow_stack_iter(&x, 1000)
    cond = 2
    do_panic()
    loop {
    }
}

//go:linkname test_defer_with_repeated_repanics runtime.TestDeferWithRepeatedRepanics
// Test case approximating issue #37664, where a recursive function (interpreter)
// may do repeated recovers/re-panics until it reaches the frame where the panic
// can actually be handled. The recurseFnPanicRec() function is testing that there
// are no stale defer structs on the defer chain after the interpreter() sequence,
// by writing a bunch of 0xffffffffs into several recursive stack frames, and then
// doing a single panic-recover which would invoke any such stale defer structs.
export function test_defer_with_repeated_repanics(t: &testing::T) {
    interpreter(0, 6, 2)
    recurse_fn_panic_rec(0, 10)
    interpreter(0, 5, 1)
    recurse_fn_panic_rec(0, 10)
    interpreter(0, 6, 3)
    recurse_fn_panic_rec(0, 10)
}

function interpreter(level: integer, maxlevel: integer, rec: integer) {
    defer function() {
        let e = recover()
        if e == nil {
            return
        }
        if level != assert_as<integer>(e) {
            panic(e)
        }
    }()
    if level + 1 < maxlevel {
        interpreter(level + 1, maxlevel, rec)
    } else {
        panic(rec)
    }
}

//go:linkname recurse_fn_panic_rec runtime.recurseFnPanicRec
function recurse_fn_panic_rec(level: integer, maxlevel: integer) {
    defer function() {
        recover()
    }()
    recurse_fn(level, maxlevel)
}

//go:linkname save_int runtime.saveInt
let mutable save_int: uint32

//go:linkname recurse_fn runtime.recurseFn
function recurse_fn(level: integer, maxlevel: integer) {
    let a = ([uint32; 40]) { 0xffffffff, 0xffffffff, 0xffffffff, 0xffffffff, 0xffffffff, 0xffffffff, 0xffffffff, 0xffffffff, 0xffffffff, 0xffffffff, 0xffffffff, 0xffffffff, 0xffffffff, 0xffffffff, 0xffffffff, 0xffffffff, 0xffffffff, 0xffffffff, 0xffffffff, 0xffffffff, 0xffffffff, 0xffffffff, 0xffffffff, 0xffffffff, 0xffffffff, 0xffffffff, 0xffffffff, 0xffffffff, 0xffffffff, 0xffffffff, 0xffffffff, 0xffffffff, 0xffffffff, 0xffffffff, 0xffffffff, 0xffffffff, 0xffffffff, 0xffffffff, 0xffffffff, 0xffffffff }
    if level + 1 < maxlevel {
        save_int = a[4]
        recurse_fn(level + 1, maxlevel)
    } else {
        panic("recurseFn panic")
    }
}

//go:linkname test_issue37688 runtime.TestIssue37688
// Try to reproduce issue #37688, where a pointer to an open-coded defer struct is
// mistakenly held, and that struct keeps a pointer to a stack-allocated defer
// struct, and that stack-allocated struct gets overwritten or the stack gets
// moved, so a memory error happens on GC.
export function test_issue37688(t: &testing::T) {
    {
        let mutable j = 0
        while j < 10 {
            g2()
            g3()
            j += 1
        }
    }
}

struct Foo {}

//go:noinline
function (f: &Foo).method1() {
}

//go:noinline
function (f: &Foo).method2() {
}

function g2() {
    let mutable a = Foo {}
    let mutable ap = &a
    {
        let mutable i = 0
        while i < 1 {
            defer ap.method1()
            i += 1
        }
    }
    defer ap.method2()
    defer ap.method1()
    ff1(ap, 1, 2, 3, 4, 5, 6, 7, 8, 9)
    rec1(2000)
}

function g3() {
    g2()
}

let mutable globstruct: struct { a: integer, b: integer, c: integer, d: integer, e: integer, f: integer, g: integer, h: integer, i: integer }

function ff1(mutable ap: &Foo, a: integer, b: integer, c: integer, d: integer, e: integer, f: integer, g: integer, h: integer, i: integer) {
    defer ap.method1()
    defer function(ap: &Foo, a: integer, b: integer, c: integer, d: integer, e: integer, f: integer, g: integer, h: integer, i: integer) {
        {
            let v = recover()
            if v != nil {
            }
        }
        globstruct.a = a
        globstruct.b = b
        globstruct.c = c
        globstruct.d = d
        globstruct.e = e
        globstruct.f = f
        globstruct.g = g
        globstruct.h = h
    }(ap, a, b, c, d, e, f, g, h, i)
    panic("ff1 panic")
}

function rec1(max: integer) {
    if max > 0 {
        rec1(max - 1)
    }
}

//go:linkname test_issue43921 runtime.TestIssue43921
export function test_issue43921(t: &testing::T) {
    defer function() {
        expect(t, 1, recover())
    }()
    function() {
        loop {
            defer function() {
            }()
            break
        }
        defer function() {
            defer function() {
                expect(t, 4, recover())
            }()
            panic(4)
        }()
        panic(1)
    }()
}

function expect(mutable t: &testing::T, n: integer, err: any) {
    if n != err {
        t.fatalf("have %v, want %v", err, n)
    }
}

//go:linkname test_issue43920 runtime.TestIssue43920
export function test_issue43920(t: &testing::T) {
    let mutable steps: integer = 0
    defer function() {
        expect(t, 1, recover())
    }()
    defer function() {
        defer function() {
            defer function() {
                expect(t, 5, recover())
            }()
            defer panic(5)
            function() {
                panic(4)
            }()
        }()
        defer function() {
            expect(t, 3, recover())
        }()
        defer panic(3)
    }()
    function() {
        defer step(t, &steps, 1)
        panic(1)
    }()
}

function step(mutable t: &testing::T, mutable steps: &integer, want: integer) {
    *steps += 1
    if *steps != want {
        t.fatalf("have %v, want %v", *steps, want)
    }
}

//go:linkname test_issue43941 runtime.TestIssue43941
export function test_issue43941(t: &testing::T) {
    let mutable steps: integer = 7
    defer function() {
        step(t, &steps, 14)
        expect(t, 4, recover())
    }()
    function() {
        function() {
            defer function() {
                defer function() {
                    expect(t, 3, recover())
                }()
                defer panic(3)
                panic(2)
            }()
            defer function() {
                expect(t, 1, recover())
            }()
            defer panic(1)
        }()
        defer function() {
        }()
        defer function() {
        }()
        defer step(t, &steps, 10)
        defer step(t, &steps, 9)
        step(t, &steps, 8)
    }()
    function() {
        defer step(t, &steps, 13)
        defer step(t, &steps, 12)
        function() {
            defer step(t, &steps, 11)
            panic(4)
        }()
        defer function() {
        }()
        defer panic(-1)
        defer step(t, &steps, -1)
        defer step(t, &steps, -1)
        defer function() {
        }()
    }()
}
