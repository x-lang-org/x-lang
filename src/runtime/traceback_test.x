// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/traceback_test.go
module runtime_test

import bytes
import context
import fmt
import internal.abi
import internal.asan
import internal.msan
import internal.race
import internal.testenv
import regexp
import runtime
import runtime.debug
import runtime.pprof
import strconv
import strings
import sync
import testing
import unsafe as _

//go:linkname test_traceback_inlined runtime.TestTracebackInlined
// Test traceback printing of inlined frames.
export function test_traceback_inlined(mutable t: &testing::T) {
    testenv::skip_if_optimization_off(t)
    let check = function(mutable t: &testing::T, r: &TtiResult, funcs: [string]...) {
        t.helper()
        let mutable frames = parse_traceback1(t, r.printed).frames
        t.log(r.printed)
        while frames.length() > 0 and frames[0].func_name != "runtime_test.ttiLeaf" {
            frames = frames[1..]
        }
        if frames.length() == 0 {
            t.errorf("missing runtime_test.ttiLeaf")
            return
        }
        frames = frames[1..]
        for (i, want) in funcs {
            let mutable got = "<end>"
            if i < frames.length() {
                got = frames[i].func_name
                if strings::has_suffix(want, ")") {
                    got += "(" + frames[i].args + ")"
                }
            }
            if got != want {
                t.errorf("got %s, want %s", got, want)
                return
            }
        }
    }
    t.run("simple", function(t: &testing::T) {
        let r = tti_simple1()
        check(t, r, "runtime_test.ttiSimple3(...)", "runtime_test.ttiSimple2(...)", "runtime_test.ttiSimple1()")
    })
    t.run("sigpanic", function(t: &testing::T) {
        let r = tti_sigpanic1()
        check(t, r, "runtime_test.ttiSigpanic1.func1()", "panic", "runtime_test.ttiSigpanic3(...)", "runtime_test.ttiSigpanic2(...)", "runtime_test.ttiSigpanic1()")
    })
    t.run("wrapper", function(t: &testing::T) {
        let r = tti_wrapper1()
        check(t, r, "runtime_test.ttiWrapper.m1(...)", "runtime_test.ttiWrapper1()")
    })
    t.run("excluded", function(t: &testing::T) {
        let r = tti_excluded1()
        check(t, r, "runtime_test.ttiExcluded3(...)", "runtime_test.ttiExcluded1()")
    })
}

struct TtiResult {
    printed: string,
}

//go:linkname tti_leaf runtime.ttiLeaf
//go:noinline
function tti_leaf() -> &TtiResult {
    let printed = debug::stack() as string
    return &TtiResult { printed: printed }
}

//go:linkname tti_simple1 runtime.ttiSimple1
//go:noinline
function tti_simple1() -> &TtiResult {
    return tti_simple2()
}

//go:linkname tti_simple2 runtime.ttiSimple2
function tti_simple2() -> &TtiResult {
    return tti_simple3()
}

//go:linkname tti_simple3 runtime.ttiSimple3
function tti_simple3() -> &TtiResult {
    return tti_leaf()
}

//go:linkname tti_sigpanic1 runtime.ttiSigpanic1
//go:noinline
function tti_sigpanic1() -> &TtiResult {
    let mutable res: &TtiResult = nil
    _ = res
    defer function() {
        res = tti_leaf()
        recover()
    }()
    tti_sigpanic2()
    if always_true {
        panic("did not panic")
    }
    return nil
}

//go:linkname tti_sigpanic2 runtime.ttiSigpanic2
function tti_sigpanic2() {
    tti_sigpanic3()
}

//go:linkname tti_sigpanic3 runtime.ttiSigpanic3
function tti_sigpanic3() {
    let mutable p: &integer = nil
    *p = 3
}

//go:linkname always_true runtime.alwaysTrue
let always_true = true

//go:linkname tti_wrapper1 runtime.ttiWrapper1
//go:noinline
function tti_wrapper1() -> &TtiResult {
    let mutable w = TtiWrapper {}
    let m = (&TtiWrapper)::m1
    return m(&w)
}

struct TtiWrapper {}

function (w: TtiWrapper).m1() -> &TtiResult {
    return tti_leaf()
}

//go:linkname tti_excluded1 runtime.ttiExcluded1
//go:noinline
function tti_excluded1() -> &TtiResult {
    return tti_excluded2()
}

// tti_excluded2 should be excluded from tracebacks. There are
// various ways this could come up. Linking it to a "runtime." name is
// rather synthetic, but it's easy and reliable. See issue #42754 for
// one way this happened in real code.
//go:linkname tti_excluded2 runtime.ttiExcluded2
//go:noinline
function tti_excluded2() -> &TtiResult {
    return tti_excluded3()
}

//go:linkname tti_excluded3 runtime.ttiExcluded3
function tti_excluded3() -> &TtiResult {
    return tti_leaf()
}

//go:linkname test_traceback_args_buf runtime.testTracebackArgsBuf
let mutable test_traceback_args_buf: [byte; 1000]

//go:linkname test_traceback_elision runtime.TestTracebackElision
export function test_traceback_elision(mutable t: &testing::T) {
    for elided in [0, 1, 10] {
        t.run(fmt::sprintf("elided=%d", elided), function(mutable t: &testing::T) {
            let n = elided + runtime::traceback_inner_frames + runtime::traceback_outer_frames
            let stack_chan = Channel<string>::new()
            concurrently { tte_stack(n, stack_chan) }
            let stack = stack_chan.receive()
            let mutable tb = parse_traceback1(t, stack)
            let mutable i = 0
            while i < n {
                if tb.frames.length() == 0 {
                    t.errorf("traceback ended early")
                    break
                }
                let fr = tb.frames[0]
                if i == runtime::traceback_inner_frames and elided > 0 {
                    if fr.elided != elided {
                        t.errorf("want %d frames elided", elided)
                        break
                    }
                    i += fr.elided
                } else {
                    let mutable want = fmt::sprintf("runtime_test.tte%d", (i + 1) % 5)
                    if i == 0 {
                        want = "runtime/debug.Stack"
                    } else if i == n - 1 {
                        want = "runtime_test.tteStack"
                    }
                    if fr.func_name != want {
                        t.errorf("want %s, got %s", want, fr.func_name)
                        break
                    }
                    i += 1
                }
                tb.frames = tb.frames[1..]
            }
            if not t.failed() and tb.frames.length() > 0 {
                t.errorf("got %d more frames than expected", tb.frames.length())
            }
            if t.failed() {
                t.logf("traceback diverged at frame %d", i)
                let mutable off = stack.length()
                if tb.frames.length() > 0 {
                    off = tb.frames[0].off
                }
                t.logf("traceback before error:\n%s", stack[..<off])
                t.logf("traceback after error:\n%s", stack[off..])
            }
        })
    }
}

//go:linkname tte_stack runtime.tteStack
// tte_stack creates a stack of n logical frames and sends the traceback to
// stack. It cycles through 5 logical frames per physical frame to make it
// unlikely that any part of the traceback will end on a physical boundary.
function tte_stack(mutable n: integer, stack: Channel<string>) {
    n -= 1
    when n % 5 is {
        0 => {
            stack.send(tte0(n))
        }
        1 => {
            stack.send(tte1(n))
        }
        2 => {
            stack.send(tte2(n))
        }
        3 => {
            stack.send(tte3(n))
        }
        4 => {
            stack.send(tte4(n))
        }
        _ => {
            panic("unreachable")
        }
    }
}

function tte0(n: integer) -> string {
    return tte4(n - 1)
}

function tte1(n: integer) -> string {
    return tte0(n - 1)
}

function tte2(n: integer) -> string {
    if n < 2 {
        panic("bad n")
    }
    if n == 2 {
        return debug::stack() as string
    }
    return tte1(n - 1)
}

function tte3(n: integer) -> string {
    return tte2(n - 1)
}

function tte4(n: integer) -> string {
    return tte3(n - 1)
}

//go:linkname test_traceback_args runtime.TestTracebackArgs
export function test_traceback_args(mutable t: &testing::T) {
    if *flag_quick {
        t.skip("-quick")
    }
    let optimized = not testenv::optimization_off()
    let abi_sel = function(x: string, y: string) -> string {
        if optimized and abi::INT_ARG_REGS > 0 {
            return x
        }
        return y
    }
    let tests: [struct { fn: () -> integer, expect: string }] = [struct { fn: () -> integer, expect: string } { fn: function() -> integer {
        return test_traceback_args1(1, 2, 3, 4, 5)
    }, expect: "testTracebackArgs1(0x1, 0x2, 0x3, 0x4, 0x5)" }, struct { fn: () -> integer, expect: string } { fn: function() -> integer {
        return test_traceback_args2(false, struct { a: integer, b: integer, c: integer, x: [integer; 2] } { a: 1, b: 2, c: 3, x: ([integer; 2]) { 4, 5 } }, ([integer; 0])::zero(), ([byte; 3]) { 6, 7, 8 })
    }, expect: "testTracebackArgs2(0x0, {0x1, 0x2, 0x3, {0x4, 0x5}}, {}, {0x6, 0x7, 0x8})" }, struct { fn: () -> integer, expect: string } { fn: function() -> integer {
        return test_traceback_args3(([byte; 3]) { 1, 2, 3 }, 4, 5, 6, ([byte; 3]) { 7, 8, 9 })
    }, expect: "testTracebackArgs3({0x1, 0x2, 0x3}, 0x4, 0x5, 0x6, {0x7, 0x8, 0x9})" }, struct { fn: () -> integer, expect: string } { fn: function() -> integer {
        return test_traceback_args4(false, ([[[[[[[[[[integer; 1]; 1]; 1]; 1]; 1]; 1]; 1]; 1]; 1]; 1])::zero())
    }, expect: "testTracebackArgs4(0x0, {{{{{...}}}}})" }, struct { fn: () -> integer, expect: string } { fn: function() -> integer {
        let z = ([integer; 0])::zero()
        return test_traceback_args5(false, struct { x: integer, y: [integer; 0], z: [[integer; 0]; 2] } { x: 1, y: z, z: ([[integer; 0]; 2])::zero() }, z, z, z, z, z, z, z, z, z, z, z, z)
    }, expect: "testTracebackArgs5(0x0, {0x1, {}, {{}, {}}}, {}, {}, {}, {}, {}, ...)" }, struct { fn: () -> integer, expect: string } { fn: function() -> integer {
        return test_traceback_args6a(1, 2, 3, 4, 5, 6, 7, 8, 9, 10)
    }, expect: "testTracebackArgs6a(0x1, 0x2, 0x3, 0x4, 0x5, 0x6, 0x7, 0x8, 0x9, 0xa)" }, struct { fn: () -> integer, expect: string } { fn: function() -> integer {
        return test_traceback_args6b(1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11)
    }, expect: "testTracebackArgs6b(0x1, 0x2, 0x3, 0x4, 0x5, 0x6, 0x7, 0x8, 0x9, 0xa, ...)" }, struct { fn: () -> integer, expect: string } { fn: function() -> integer {
        return test_traceback_args7a(([integer; 10]) { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10 })
    }, expect: "testTracebackArgs7a({0x1, 0x2, 0x3, 0x4, 0x5, 0x6, 0x7, 0x8, 0x9, 0xa})" }, struct { fn: () -> integer, expect: string } { fn: function() -> integer {
        return test_traceback_args7b(([integer; 11]) { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11 })
    }, expect: "testTracebackArgs7b({0x1, 0x2, 0x3, 0x4, 0x5, 0x6, 0x7, 0x8, 0x9, 0xa, ...})" }, struct { fn: () -> integer, expect: string } { fn: function() -> integer {
        return test_traceback_args7c(([integer; 10]) { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10 }, 11)
    }, expect: "testTracebackArgs7c({0x1, 0x2, 0x3, 0x4, 0x5, 0x6, 0x7, 0x8, 0x9, 0xa}, ...)" }, struct { fn: () -> integer, expect: string } { fn: function() -> integer {
        return test_traceback_args7d(([integer; 11]) { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11 }, 12)
    }, expect: "testTracebackArgs7d({0x1, 0x2, 0x3, 0x4, 0x5, 0x6, 0x7, 0x8, 0x9, 0xa, ...}, ...)" }, struct { fn: () -> integer, expect: string } { fn: function() -> integer {
        return test_traceback_args8a(TestArgsType8a { a: 1, b: 2, c: 3, d: 4, e: 5, f: 6, g: 7, h: 8, i: ([integer; 2]) { 9, 10 } })
    }, expect: "testTracebackArgs8a({0x1, 0x2, 0x3, 0x4, 0x5, 0x6, 0x7, 0x8, {0x9, 0xa}})" }, struct { fn: () -> integer, expect: string } { fn: function() -> integer {
        return test_traceback_args8b(TestArgsType8b { a: 1, b: 2, c: 3, d: 4, e: 5, f: 6, g: 7, h: 8, i: ([integer; 3]) { 9, 10, 11 } })
    }, expect: "testTracebackArgs8b({0x1, 0x2, 0x3, 0x4, 0x5, 0x6, 0x7, 0x8, {0x9, 0xa, ...}})" }, struct { fn: () -> integer, expect: string } { fn: function() -> integer {
        return test_traceback_args8c(TestArgsType8c { a: 1, b: 2, c: 3, d: 4, e: 5, f: 6, g: 7, h: 8, i: ([integer; 2]) { 9, 10 }, j: 11 })
    }, expect: "testTracebackArgs8c({0x1, 0x2, 0x3, 0x4, 0x5, 0x6, 0x7, 0x8, {0x9, 0xa}, ...})" }, struct { fn: () -> integer, expect: string } { fn: function() -> integer {
        return test_traceback_args8d(TestArgsType8d { a: 1, b: 2, c: 3, d: 4, e: 5, f: 6, g: 7, h: 8, i: ([integer; 3]) { 9, 10, 11 }, j: 12 })
    }, expect: "testTracebackArgs8d({0x1, 0x2, 0x3, 0x4, 0x5, 0x6, 0x7, 0x8, {0x9, 0xa, ...}, ...})" }, struct { fn: () -> integer, expect: string } { fn: function() -> integer {
        poison_stack()
        return test_traceback_args9(1, 2, 3, 4, ([integer; 2]) { 5, 6 }, 7)
    }, expect: abi_sel("testTracebackArgs9(0x1, 0xffffffff?, 0x3, 0xff?, {0x5, 0x6}, 0x7)", "testTracebackArgs9(0x1, 0x2, 0x3, 0x4, {0x5, 0x6}, 0x7)") }, struct { fn: () -> integer, expect: string } { fn: function() -> integer {
        poison_stack()
        return test_traceback_args10(1, 2, 3, 4, 5)
    }, expect: abi_sel("testTracebackArgs10(0xffffffff?, 0xffffffff?, 0xffffffff?, 0xffffffff?, 0xffffffff?)", "testTracebackArgs10(0x1, 0x2, 0x3, 0x4, 0x5)") }, struct { fn: () -> integer, expect: string } { fn: function() -> integer {
        poison_stack()
        return test_traceback_args11a(1, 2, 3)
    }, expect: abi_sel("testTracebackArgs11a(0xffffffff?, 0xffffffff?, 0xffffffff?)", "testTracebackArgs11a(0x1, 0x2, 0x3)") }, struct { fn: () -> integer, expect: string } { fn: function() -> integer {
        poison_stack()
        return test_traceback_args11b(1, 2, 3, 4)
    }, expect: abi_sel("testTracebackArgs11b(0xffffffff?, 0xffffffff?, 0x3?, 0x4)", "testTracebackArgs11b(0x1, 0x2, 0x3, 0x4)") }, struct { fn: () -> integer, expect: string } { fn: function() -> integer {
        poison_stack()
        return test_traceback_args_slice(test_traceback_args_slice_backing_store[..])
    }, expect: fmt::sprintf("testTracebackArgsSlice({%p, 0x2, ", &test_traceback_args_slice_backing_store[0]) }]
    for test in tests {
        let n = test.fn()
        let got = test_traceback_args_buf[..<n]
        if not bytes::contains(got, test.expect as [byte]) {
            t.errorf("traceback does not contain expected string: want %q, got\n%s", test.expect, got)
        }
    }
}

//go:linkname test_traceback_args1 runtime.testTracebackArgs1
//go:noinline
function test_traceback_args1(a: integer, b: integer, c: integer, d: integer, e: integer) -> integer {
    let n = runtime::stack(test_traceback_args_buf[..], false)
    if a < 0 {
        return a + b + c + d + e
    }
    return n
}

//go:linkname test_traceback_args2 runtime.testTracebackArgs2
//go:noinline
function test_traceback_args2(a: boolean, b: struct { a: integer, b: integer, c: integer, x: [integer; 2] }, _: [integer; 0], d: [byte; 3]) -> integer {
    let n = runtime::stack(test_traceback_args_buf[..], false)
    if a {
        return b.a + b.b + b.c + b.x[0] + b.x[1] + (d[0] as integer) + (d[1] as integer) + (d[2] as integer)
    }
    return n
}

//go:linkname test_traceback_args3 runtime.testTracebackArgs3
//go:noinline
//go:registerparams
function test_traceback_args3(x: [byte; 3], a: integer, b: integer, c: integer, y: [byte; 3]) -> integer {
    let n = runtime::stack(test_traceback_args_buf[..], false)
    if a < 0 {
        return (x[0] as integer) + (x[1] as integer) + (x[2] as integer) + a + b + c + (y[0] as integer) + (y[1] as integer) + (y[2] as integer)
    }
    return n
}

//go:linkname test_traceback_args4 runtime.testTracebackArgs4
//go:noinline
function test_traceback_args4(a: boolean, x: [[[[[[[[[[integer; 1]; 1]; 1]; 1]; 1]; 1]; 1]; 1]; 1]; 1]) -> integer {
    let n = runtime::stack(test_traceback_args_buf[..], false)
    if a {
        panic(x)
    }
    return n
}

//go:linkname test_traceback_args5 runtime.testTracebackArgs5
//go:noinline
function test_traceback_args5(a: boolean, x: struct { x: integer, y: [integer; 0], z: [[integer; 0]; 2] }, _: [integer; 0], _: [integer; 0], _: [integer; 0], _: [integer; 0], _: [integer; 0], _: [integer; 0], _: [integer; 0], _: [integer; 0], _: [integer; 0], _: [integer; 0], _: [integer; 0], _: [integer; 0]) -> integer {
    let n = runtime::stack(test_traceback_args_buf[..], false)
    if a {
        panic(x)
    }
    return n
}

//go:linkname test_traceback_args6a runtime.testTracebackArgs6a
//go:noinline
function test_traceback_args6a(a: integer, b: integer, c: integer, d: integer, e: integer, f: integer, g: integer, h: integer, i: integer, j: integer) -> integer {
    let n = runtime::stack(test_traceback_args_buf[..], false)
    if a < 0 {
        return a + b + c + d + e + f + g + h + i + j
    }
    return n
}

//go:linkname test_traceback_args6b runtime.testTracebackArgs6b
//go:noinline
function test_traceback_args6b(a: integer, b: integer, c: integer, d: integer, e: integer, f: integer, g: integer, h: integer, i: integer, j: integer, k: integer) -> integer {
    let n = runtime::stack(test_traceback_args_buf[..], false)
    if a < 0 {
        return a + b + c + d + e + f + g + h + i + j + k
    }
    return n
}

//go:linkname test_traceback_args7a runtime.testTracebackArgs7a
//go:noinline
function test_traceback_args7a(a: [integer; 10]) -> integer {
    let n = runtime::stack(test_traceback_args_buf[..], false)
    if a[0] < 0 {
        return a[1] + a[2] + a[3] + a[4] + a[5] + a[6] + a[7] + a[8] + a[9]
    }
    return n
}

//go:linkname test_traceback_args7b runtime.testTracebackArgs7b
//go:noinline
function test_traceback_args7b(a: [integer; 11]) -> integer {
    let n = runtime::stack(test_traceback_args_buf[..], false)
    if a[0] < 0 {
        return a[1] + a[2] + a[3] + a[4] + a[5] + a[6] + a[7] + a[8] + a[9] + a[10]
    }
    return n
}

//go:linkname test_traceback_args7c runtime.testTracebackArgs7c
//go:noinline
function test_traceback_args7c(a: [integer; 10], b: integer) -> integer {
    let n = runtime::stack(test_traceback_args_buf[..], false)
    if a[0] < 0 {
        return a[1] + a[2] + a[3] + a[4] + a[5] + a[6] + a[7] + a[8] + a[9] + b
    }
    return n
}

//go:linkname test_traceback_args7d runtime.testTracebackArgs7d
//go:noinline
function test_traceback_args7d(a: [integer; 11], b: integer) -> integer {
    let n = runtime::stack(test_traceback_args_buf[..], false)
    if a[0] < 0 {
        return a[1] + a[2] + a[3] + a[4] + a[5] + a[6] + a[7] + a[8] + a[9] + a[10] + b
    }
    return n
}

struct TestArgsType8a {
    a: integer,
    b: integer,
    c: integer,
    d: integer,
    e: integer,
    f: integer,
    g: integer,
    h: integer,
    i: [integer; 2],
}

struct TestArgsType8b {
    a: integer,
    b: integer,
    c: integer,
    d: integer,
    e: integer,
    f: integer,
    g: integer,
    h: integer,
    i: [integer; 3],
}

struct TestArgsType8c {
    a: integer,
    b: integer,
    c: integer,
    d: integer,
    e: integer,
    f: integer,
    g: integer,
    h: integer,
    i: [integer; 2],
    j: integer,
}

struct TestArgsType8d {
    a: integer,
    b: integer,
    c: integer,
    d: integer,
    e: integer,
    f: integer,
    g: integer,
    h: integer,
    i: [integer; 3],
    j: integer,
}

//go:linkname test_traceback_args8a runtime.testTracebackArgs8a
//go:noinline
function test_traceback_args8a(a: TestArgsType8a) -> integer {
    let n = runtime::stack(test_traceback_args_buf[..], false)
    if a.a < 0 {
        return a.b + a.c + a.d + a.e + a.f + a.g + a.h + a.i[0] + a.i[1]
    }
    return n
}

//go:linkname test_traceback_args8b runtime.testTracebackArgs8b
//go:noinline
function test_traceback_args8b(a: TestArgsType8b) -> integer {
    let n = runtime::stack(test_traceback_args_buf[..], false)
    if a.a < 0 {
        return a.b + a.c + a.d + a.e + a.f + a.g + a.h + a.i[0] + a.i[1] + a.i[2]
    }
    return n
}

//go:linkname test_traceback_args8c runtime.testTracebackArgs8c
//go:noinline
function test_traceback_args8c(a: TestArgsType8c) -> integer {
    let n = runtime::stack(test_traceback_args_buf[..], false)
    if a.a < 0 {
        return a.b + a.c + a.d + a.e + a.f + a.g + a.h + a.i[0] + a.i[1] + a.j
    }
    return n
}

//go:linkname test_traceback_args8d runtime.testTracebackArgs8d
//go:noinline
function test_traceback_args8d(a: TestArgsType8d) -> integer {
    let n = runtime::stack(test_traceback_args_buf[..], false)
    if a.a < 0 {
        return a.b + a.c + a.d + a.e + a.f + a.g + a.h + a.i[0] + a.i[1] + a.i[2] + a.j
    }
    return n
}

//go:linkname test_traceback_args9 runtime.testTracebackArgs9
// nosplit to avoid preemption or morestack spilling registers.
//go:nosplit
//go:noinline
function test_traceback_args9(a: int64, b: int32, c: int16, d: int8, x: [integer; 2], mutable y: integer) -> integer {
    if a < 0 {
        println(&y)
    }
    let n = runtime::stack(test_traceback_args_buf[..], false)
    if a < 0 {
        return (a as integer) + (c as integer)
    }
    return n
}

//go:linkname test_traceback_args10 runtime.testTracebackArgs10
// nosplit to avoid preemption or morestack spilling registers.
//go:nosplit
//go:noinline
function test_traceback_args10(a: int32, b: int32, c: int32, d: int32, e: int32) -> integer {
    return runtime::stack(test_traceback_args_buf[..], false)
}

//go:linkname test_traceback_args11a runtime.testTracebackArgs11a
// norace to avoid race instrumentation changing spill locations.
// nosplit to avoid preemption or morestack spilling registers.
//go:norace
//go:nosplit
//go:noinline
function test_traceback_args11a(a: int32, b: int32, c: int32) -> integer {
    if a < 0 {
        println(a, b, c)
    }
    if b < 0 {
        return (a + b + c) as integer
    }
    return runtime::stack(test_traceback_args_buf[..], false)
}

//go:linkname test_traceback_args11b runtime.testTracebackArgs11b
// norace to avoid race instrumentation changing spill locations.
// nosplit to avoid preemption or morestack spilling registers.
//go:norace
//go:nosplit
//go:noinline
function test_traceback_args11b(a: int32, b: int32, c: int32, d: int32) -> integer {
    let mutable x: int32 = 0
    if a < 0 {
        print()
        x = b
    } else {
        print()
        x = c
    }
    if d < 0 {
        return (x + d) as integer
    }
    return runtime::stack(test_traceback_args_buf[..], false)
}

//go:linkname test_traceback_args_slice runtime.testTracebackArgsSlice
// norace to avoid race instrumentation changing spill locations.
// nosplit to avoid preemption or morestack spilling registers.
//go:norace
//go:nosplit
//go:noinline
function test_traceback_args_slice(a: [integer]) -> integer {
    let n = runtime::stack(test_traceback_args_buf[..], false)
    return a[1] + n
}

//go:linkname test_traceback_args_slice_backing_store runtime.testTracebackArgsSliceBackingStore
let mutable test_traceback_args_slice_backing_store: [integer; 2]

//go:linkname poison_stack runtime.poisonStack
// Poison the arg area with deterministic values.
//go:noinline
function poison_stack() -> [integer; 20] {
    return ([integer; 20]) { -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1 }
}

//go:linkname test_traceback_parent_child_goroutines runtime.TestTracebackParentChildGoroutines
export function test_traceback_parent_child_goroutines(mutable t: &testing::T) {
    let parent = fmt::sprintf("goroutine %d", runtime::goid())
    let mutable wg = sync::WaitGroup {}
    wg.add(1)
    concurrently { function() {
        defer wg.done()
        let buf = ([byte])::with_length(1 << 10)
        let stack = buf[..<runtime::stack(buf, false)] as string
        let child = fmt::sprintf("goroutine %d", runtime::goid())
        if not strings::contains(stack, parent) or not strings::contains(stack, child) {
            t.errorf("did not see parent (%s) and child (%s) IDs in stack, got %s", parent, child, stack)
        }
    }() }
    wg.wait()
}

struct Traceback {
    frames: [&TbFrame],
    created_by: &TbFrame,
}

struct TbFrame {
    func_name: string,
    args: string,
    inlined: boolean,
    elided: integer,
    off: integer,
}

//go:linkname parse_traceback runtime.parseTraceback
// parse_traceback parses a printed traceback to make it easier for tests to
// check the result.
function parse_traceback(mutable t: &testing::T, mutable tb: string) -> [&Traceback] {
    let mutable off = 0
    let mutable line_no = 0
    let fatal = function(f: string, args: [any]...) {
        let msg = fmt::sprintf(f, args...)
        t.fatalf("%s (line %d):\n%s", msg, line_no, tb)
    }
    let parse_frame = function(func_name: string, args: string) -> &TbFrame {
        if not strings::has_prefix(tb, "\t") {
            fatal("missing source line")
        }
        (_, tb, _) = strings::cut(tb, "\n")
        line_no += 1
        let inlined = args == "..."
        return &TbFrame { func_name: func_name, args: args, inlined: inlined, off: off }
    }
    let mutable elided_re = regexp::must_compile("^\\.\\.\\.([0-9]+) frames elided\\.\\.\\.$")
    let mutable tbs: [&Traceback] = nil
    let mutable cur: &Traceback = nil
    let tb_len = tb.length()
    while tb.length() > 0 {
        let mutable line: string = ""
        off = tb_len - tb.length()
        (line, tb, _) = strings::cut(tb, "\n")
        line_no += 1
        when {
            strings::has_prefix(line, "goroutine ") => {
                cur = &Traceback {}
                tbs = tbs.appending(cur)
            }
            line == "" => {
                cur = nil
            }
            line[0] == '\t' => {
                fatal("unexpected indent")
            }
            strings::has_prefix(line, "created by ") => {
                let func_name = line["created by ".length()..]
                cur.created_by = parse_frame(func_name, "")
            }
            strings::has_suffix(line, ")") => {
                line = line[..<line.length() - 1]
                let (func_name, args, found) = strings::cut(line, "(")
                if not found {
                    fatal("missing (")
                }
                let frame = parse_frame(func_name, args)
                cur.frames = cur.frames.appending(frame)
            }
            elided_re.match_string(line) => {
                let n_str = elided_re.find_string_submatch(line)
                let (n, _) = strconv::atoi(n_str[1])
                let frame = &TbFrame { elided: n }
                cur.frames = cur.frames.appending(frame)
            }
        }
    }
    return tbs
}

//go:linkname parse_traceback1 runtime.parseTraceback1
// parse_traceback1 is like parseTraceback, but expects tb to contain exactly one
// task.
function parse_traceback1(mutable t: &testing::T, tb: string) -> &Traceback {
    let tbs = parse_traceback(t, tb)
    if tbs.length() != 1 {
        t.fatalf("want 1 goroutine, got %d:\n%s", tbs.length(), tb)
    }
    return tbs[0]
}

//go:noinline
function test_traceback_generic_fn<T>(buf: [byte]) -> integer {
    return runtime::stack(buf[..], false)
}

function test_traceback_generic_fn_inlined<T>(buf: [byte]) -> integer {
    return runtime::stack(buf[..], false)
}

struct TestTracebackGenericTyp<P> {
    x: P,
}

//go:noinline
export function (t: TestTracebackGenericTyp<P>).m(buf: [byte]) -> integer {
    return runtime::stack(buf[..], false)
}

//go:noinline
export function (t: TestTracebackGenericTyp<P>).g<R>(buf: [byte]) -> R {
    let mutable r: R = R::zero()
    when (&r) as any is {
        &integer as p => {
            *p = runtime::stack(buf[..], false)
        }
    }
    return r
}

export function (t: TestTracebackGenericTyp<P>).inlined(buf: [byte]) -> integer {
    return runtime::stack(buf[..], false)
}

export function (t: TestTracebackGenericTyp<P>).inlined_generic<R>(buf: [byte]) -> R {
    let mutable r: R = R::zero()
    when (&r) as any is {
        &integer as p => {
            *p = runtime::stack(buf[..], false)
        }
    }
    return r
}

//go:linkname test_trace_back_pieces runtime.TestTraceBackPieces
export function test_trace_back_pieces(mutable t: &testing::T) {
    let tests: [struct { name: string, expect: string }] = [
        struct { name: string, expect: string } { name: "a[b]", expect: "a|[...]|||" },
        struct { name: string, expect: string } { name: "a[b]c", expect: "a|[...]|c||" },
        struct { name: string, expect: string } { name: "a[[b]]c", expect: "a|[...]|c||" },
        struct { name: string, expect: string } { name: "a[b]]c", expect: "a|[...]|c||" },
        struct { name: string, expect: string } { name: "a[[]b]c", expect: "a|[...]|c||" },
        struct { name: string, expect: string } { name: "a[b].c[d]e", expect: "a|[...]|.c|[...]|e" },
        struct { name: string, expect: string } { name: "a[[b]].c[d]e", expect: "a|[...]|.c|[...]|e" },
        struct { name: string, expect: string } { name: "a[b].c[[d]]e", expect: "a|[...]|.c|[...]|e" },
        struct { name: string, expect: string } { name: "a.c[[d]]e", expect: "a.c|[...]|e||" },
        struct { name: string, expect: string } { name: "a[b].c[[d]]e", expect: "a|[...]|.c|[...]|e" },
        struct { name: string, expect: string } { name: "a[b].c[d].e[f].g", expect: "a|[...]|.c|[...]|.g" },
        struct { name: string, expect: string } { name: "a[b[[[].c[[d]]e", expect: "a[b[[[].c[[d]]e||||" },
        struct { name: string, expect: string } { name: "a[[b].c[[d]]e", expect: "a[[b].c[[d]]e||||" },
        struct { name: string, expect: string } { name: "a[[b]].c[d]]e", expect: "a|[...]|.c|[...]|e" }
    ]
    for (i, test) in tests {
        let (a, b, c, d, e) = runtime::func_name_pieces_for_print(test.name)
        let got = a + "|" + b + "|" + c + "|" + d + "|" + e
        if test.expect != got {
            t.errorf("for %s (test %d) expected %s but got %s", test.name, i, test.expect, got)
        }
    }
}

//go:linkname test_traceback_generic runtime.TestTracebackGeneric
export function test_traceback_generic(mutable t: &testing::T) {
    if *flag_quick {
        t.skip("-quick")
    }
    let x = TestTracebackGenericTyp<integer> {}
    let tests: [struct { fn: ([byte]) -> integer, expect: string }] = [struct { fn: ([byte]) -> integer, expect: string } { fn: test_traceback_generic_fn<integer>, expect: "testTracebackGenericFn[...](" }, struct { fn: ([byte]) -> integer, expect: string } { fn: function(buf: [byte]) -> integer {
        return test_traceback_generic_fn_inlined<integer>(buf)
    }, expect: "testTracebackGenericFnInlined[...](" }, struct { fn: ([byte]) -> integer, expect: string } { fn: x.m, expect: "testTracebackGenericTyp[...].M(" }, struct { fn: ([byte]) -> integer, expect: string } { fn: function(buf: [byte]) -> integer {
        return x.inlined(buf)
    }, expect: "testTracebackGenericTyp[...].Inlined(" }, struct { fn: ([byte]) -> integer, expect: string } { fn: x.g<integer>, expect: "testTracebackGenericTyp[...].G[...](" }, struct { fn: ([byte]) -> integer, expect: string } { fn: function(buf: [byte]) -> integer {
        return x.inlined_generic<integer>(buf)
    }, expect: "testTracebackGenericTyp[...].InlinedGeneric[...](" }]
    let buf: [byte; 1000] = ([byte; 1000])::zero()
    for test in tests {
        let n = test.fn(buf[..])
        let got = buf[..<n]
        if not bytes::contains(got, test.expect as [byte]) {
            t.errorf("traceback does not contain expected string: want %q, got\n%s", test.expect, got)
        }
        if bytes::contains(got, "shape" as [byte]) {
            t.errorf("traceback contains shape name: got\n%s", got)
        }
    }
}

//go:linkname test_set_cgo_traceback_no_cgo runtime.TestSetCgoTracebackNoCgo
export function test_set_cgo_traceback_no_cgo(mutable t: &testing::T) {
    if asan::ENABLED or msan::ENABLED or race::ENABLED {
        t.skip("skipped test: sanitizer builds use cgo")
    }
    let output = run_test_prog(t, "testprog", "SetCgoTracebackNoCgo")
    let want = "OK\n"
    if output != want {
        t.fatalf("want %s, got %s\n", want, output)
    }
}

//go:linkname test_traceback_goroutine_labels runtime.TestTracebackGoroutineLabels
export function test_traceback_goroutine_labels(mutable t: &testing::T) {
    t.setenv("GODEBUG", "tracebacklabels=1")
    for tbl in [
        struct { l: pprof::LabelSet, exp_tb: string } { l: pprof::labels("foobar", "baz"), exp_tb: "{foobar: baz}" },
        struct { l: pprof::LabelSet, exp_tb: string } { l: pprof::labels("foobar", "baz", "fizzle", "bit"), exp_tb: "{fizzle: bit, foobar: baz}" },
        struct { l: pprof::LabelSet, exp_tb: string } { l: pprof::labels("foo_bar", "baz.", "/fizzle", "bit"), exp_tb: "{/fizzle: bit, foo_bar: baz.}" },
        struct { l: pprof::LabelSet, exp_tb: string } { l: pprof::labels("foobar:", "baz", "fizzle", "bit"), exp_tb: "{fizzle: bit, \"foobar:\": baz}" },
        struct { l: pprof::LabelSet, exp_tb: string } { l: pprof::labels("fizzle", "bit", "foobar", "baz\n"), exp_tb: "{fizzle: bit, foobar: \"baz\\n\"}" },
        struct { l: pprof::LabelSet, exp_tb: string } { l: pprof::labels("fizzle", "b\033it", "foo\"ba\x00r", "baz\n"), exp_tb: "{fizzle: \"b\\x1bit\", \"foo\\\"ba\\x00r\": \"baz\\n\"}" },
        struct { l: pprof::LabelSet, exp_tb: string } { l: pprof::labels("fizzle", "\u1234Σ", "fooba\x00r", "baz\n"), exp_tb: "{fizzle: \"\\u1234\\u03a3\", \"fooba\\x00r\": \"baz\\n\"}" },
        struct { l: pprof::LabelSet, exp_tb: string } { l: pprof::labels("fizz\tle", "\U00045678boop", "fooba\x00r", "baz\n"), exp_tb: "{\"fizz\\tle\": \"\\U00045678boop\", \"fooba\\x00r\": \"baz\\n\"}" },
        struct { l: pprof::LabelSet, exp_tb: string } { l: pprof::labels("fiz\\zl\re", "\U00045678boop", "fooba\x00r", "baz\n"), exp_tb: "{\"fiz\\\\zl\\re\": \"\\U00045678boop\", \"fooba\\x00r\": \"baz\\n\"}" }
    ] {
        t.run(tbl.exp_tb, function(mutable t: &testing::T) {
            let verify_labels = function() {
                t.helper()
                let buf = ([byte])::with_length(1 << 10)
                let stack = buf[..<runtime::stack(buf, false)] as string
                if not strings::contains(stack, tbl.exp_tb + ":") {
                    t.errorf("failed to find goroutine labels with labels %s (as %s) got:\n%s\n---", tbl.l, tbl.exp_tb, stack)
                }
            }
            let lbl_ctx = pprof::with_labels(context::background(), tbl.l)
            pprof::set_goroutine_labels(lbl_ctx)
            let mutable wg = sync::WaitGroup {}
            wg.go(verify_labels)
            verify_labels()
            wg.wait()
        })
    }
}

//go:linkname test_traceback_goroutine_labels_disabled_godebug runtime.TestTracebackGoroutineLabelsDisabledGODEBUG
export function test_traceback_goroutine_labels_disabled_godebug(mutable t: &testing::T) {
    t.setenv("GODEBUG", "tracebacklabels=0")
    let lbls = pprof::labels("foobar", "baz")
    let verify_labels = function() {
        t.helper()
        let buf = ([byte])::with_length(1 << 10)
        let stack = buf[..<runtime::stack(buf, false)] as string
        if strings::contains(stack, " {foobar: baz}:") {
            t.errorf("found goroutine labels with labels %s  got:\n%s\n---", lbls, stack)
        }
    }
    let lbl_ctx = pprof::with_labels(context::background(), lbls)
    pprof::set_goroutine_labels(lbl_ctx)
    let mutable wg = sync::WaitGroup {}
    wg.go(verify_labels)
    verify_labels()
    wg.wait()
}
