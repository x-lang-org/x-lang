// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/panic_test.go
module runtime_test

import runtime
import slices
import strings
import testing
import time
import unsafe as _

//go:linkname test_panic_with_directly_printable_custom_types runtime.TestPanicWithDirectlyPrintableCustomTypes
// Test that panics print out the underlying value
// when the underlying kind is directly printable.
// Issue: https://golang.org/issues/37531
export function test_panic_with_directly_printable_custom_types(t: &testing::T) {
    let tests: [struct { name: string, want_panic_prefix: string }] = [
        struct { name: string, want_panic_prefix: string } { name: "panicCustomBool", want_panic_prefix: "panic: main.MyBool(true)" },
        struct { name: string, want_panic_prefix: string } { name: "panicCustomComplex128", want_panic_prefix: "panic: main.MyComplex128(32.1+10i)" },
        struct { name: string, want_panic_prefix: string } { name: "panicCustomComplex64", want_panic_prefix: "panic: main.MyComplex64(0.11+3i)" },
        struct { name: string, want_panic_prefix: string } { name: "panicCustomFloat32", want_panic_prefix: "panic: main.MyFloat32(-93.7)" },
        struct { name: string, want_panic_prefix: string } { name: "panicCustomFloat64", want_panic_prefix: "panic: main.MyFloat64(-93.7)" },
        struct { name: string, want_panic_prefix: string } { name: "panicCustomInt", want_panic_prefix: "panic: main.MyInt(93)" },
        struct { name: string, want_panic_prefix: string } { name: "panicCustomInt8", want_panic_prefix: "panic: main.MyInt8(93)" },
        struct { name: string, want_panic_prefix: string } { name: "panicCustomInt16", want_panic_prefix: "panic: main.MyInt16(93)" },
        struct { name: string, want_panic_prefix: string } { name: "panicCustomInt32", want_panic_prefix: "panic: main.MyInt32(93)" },
        struct { name: string, want_panic_prefix: string } { name: "panicCustomInt64", want_panic_prefix: "panic: main.MyInt64(93)" },
        struct { name: string, want_panic_prefix: string } { name: "panicCustomString", want_panic_prefix: "panic: main.MyString(\"Panic" + "\n\t" + "line two\")" },
        struct { name: string, want_panic_prefix: string } { name: "panicCustomUint", want_panic_prefix: "panic: main.MyUint(93)" },
        struct { name: string, want_panic_prefix: string } { name: "panicCustomUint8", want_panic_prefix: "panic: main.MyUint8(93)" },
        struct { name: string, want_panic_prefix: string } { name: "panicCustomUint16", want_panic_prefix: "panic: main.MyUint16(93)" },
        struct { name: string, want_panic_prefix: string } { name: "panicCustomUint32", want_panic_prefix: "panic: main.MyUint32(93)" },
        struct { name: string, want_panic_prefix: string } { name: "panicCustomUint64", want_panic_prefix: "panic: main.MyUint64(93)" },
        struct { name: string, want_panic_prefix: string } { name: "panicCustomUintptr", want_panic_prefix: "panic: main.MyUintptr(93)" },
        struct { name: string, want_panic_prefix: string } { name: "panicDeferFatal", want_panic_prefix: "panic: runtime.errorString(\"invalid memory address or nil pointer dereference\")\n\tfatal error: sync: unlock of unlocked mutex" },
        struct { name: string, want_panic_prefix: string } { name: "panicDoublieDeferFatal", want_panic_prefix: "panic: runtime.errorString(\"invalid memory address or nil pointer dereference\") [recovered, repanicked]\n\tfatal error: sync: unlock of unlocked mutex" }
    ]
    for tt in tests {
        let mutable t = t
        t.run(tt.name, function(mutable t: &testing::T) {
            let output = run_test_prog(t, "testprog", tt.name)
            if not strings::has_prefix(output, tt.want_panic_prefix) {
                t.fatalf("%q\nis not present in\n%s", tt.want_panic_prefix, output)
            }
        })
    }
}

//go:linkname test_panic_recover_speed runtime.TestPanicRecoverSpeed
export function test_panic_recover_speed(mutable t: &testing::T) {
    t.skip("This test is too flaky at the moment. But it does normally pass. Suggestions for making it less flaky are welcome.")
    let mutable f: (integer) -> unit = nil
    f = function(n: integer) {
        if n == 0 {
            panic("done")
        }
        defer function() {
            let err = recover()
            panic(err)
        }()
        f(n - 1)
    }
    let time = function(f: () -> unit) -> time::Duration {
        let mutable times: [time::Duration] = nil
        for _ in 0..<10 {
            let start = time::now()
            f()
            times = times.appending(time::since(start))
        }
        slices::sort(times)
        times = times[1..<times.length() - 1]
        let mutable avg: time::Duration = 0
        for v in times {
            avg += v / (times.length() as time::Duration)
        }
        return avg
    }
    let a = time(function() {
        defer function() {
            recover()
        }()
        f(1024)
    })
    let b = time(function() {
        defer function() {
            recover()
        }()
        f(2048)
    })
    let m = b.seconds() / a.seconds()
    t.logf("a: %v, b: %v, m: %v", a, b, m)
    if m > 3.5 {
        t.errorf("more than 2x time increase: %v", m)
    }
}

//go:linkname test_panic_nil_error_prefix runtime.TestPanicNilErrorPrefix
// Test that panics with nil arguments produce the prefix
// "runtime error:" per https://golang.org/issues/63813.
export function test_panic_nil_error_prefix(mutable t: &testing::T) {
    let tests: [struct { name: string, want_panic: string, fn: () -> unit }] = [struct { name: string, want_panic: string, fn: () -> unit } { name: "panic(nil)", want_panic: "runtime error: panic with nil argument", fn: function() {
        panic(nil)
    } }, struct { name: string, want_panic: string, fn: () -> unit } { name: "panic((any)(nil))", want_panic: "runtime error: panic with nil argument", fn: function() {
        let foo: any = nil
        panic(foo)
    } }, struct { name: string, want_panic: string, fn: () -> unit } { name: "panic((error)(nil))", want_panic: "runtime error: panic with nil argument", fn: function() {
        let err: Error = nil
        panic(err)
    } }]
    for tt in tests {
        let tt = tt
        t.run(tt.name, function(mutable t: &testing::T) {
            defer function() {
                let r = recover()
                if r == nil {
                    t.fatal("expected a panic")
                }
                let (re, ok) = try_as<runtime::ErrorValue>(r)
                if not ok {
                    t.fatalf("wrong panic type: got %T, want runtime.Error", r)
                }
                if not strings::contains(re.error(), "runtime error: panic called with nil argument") {
                    t.fatalf("mismatched message, missing `runtime error: panic with nil`, : got:\n%s", re.error())
                }
            }()
            tt.fn()
        })
    }
}

// Issue 81959: nil-pointer panic in a promoted-method wrapper should not cause
// "traceback did not unwind completely" when an intervening frame has a linked defer.
interface WrapperTestI {
    private function m() -> WrapperTestI
}

struct WrapperTestT {
    x: integer,
}

function (t: &WrapperTestT).m() -> WrapperTestI {
    return t
}

struct WrapperTestW {
    wrapper_test_t: WrapperTestT,
}

function (self_recv: &WrapperTestW).m() -> WrapperTestI {
    return self_recv.wrapper_test_t.m()
}

//go:linkname test_wrapper_panic_linked runtime.testWrapperPanicLinked
//go:noinline
function test_wrapper_panic_linked(i: WrapperTestI) -> WrapperTestI {
    for _ in 0..<1 {
        defer function() {
        }()
    }
    return i.m()
}

//go:linkname test_wrapper_panic_open runtime.testWrapperPanicOpen
//go:noinline
function test_wrapper_panic_open(i: WrapperTestI) -> WrapperTestI {
    defer function() {
    }()
    return i.m()
}

//go:linkname test_wrapper_panic_unwind runtime.TestWrapperPanicUnwind
export function test_wrapper_panic_unwind(mutable t: &testing::T) {
    t.run("OpenCoded", function(mutable t: &testing::T) {
        defer function() {
            let r = recover()
            if r == nil {
                t.fatal("expected panic, got nil")
            }
        }()
        test_wrapper_panic_open(nil as &WrapperTestW)
    })
    t.run("Linked", function(mutable t: &testing::T) {
        defer function() {
            let r = recover()
            if r == nil {
                t.fatal("expected panic, got nil")
            }
        }()
        test_wrapper_panic_linked(nil as &WrapperTestW)
    })
}
