// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Tests of generated equality functions.

// Translated from go1.27.5 src/cmd/compile/internal/test/eq_test.go
module test

import reflect
import testing
import unsafe

//go:noinline
function check_eq(mutable t: &testing::T, x: any, y: any) {
    if x != y {
        t.errorf("%#v != %#v, wanted equal", x, y)
    }
}

//go:noinline
function check_ne(mutable t: &testing::T, x: any, y: any) {
    if x == y {
        t.errorf("%#v == %#v, wanted not equal", x, y)
    }
}

//go:noinline
function check_panic(mutable t: &testing::T, x: any, y: any) {
    defer function() {
        if recover() == nil {
            t.errorf("%#v == %#v didn't panic", x, y)
        }
    }()
    _ = x == y
}

struct FooComparable {
    x: integer,
}

function (f: FooComparable).foo() {
}

struct FooIncomparable {
    b: () -> unit,
}

function (i: FooIncomparable).foo() {
}

type EqResult = integer

const EQ: EqResult = 0

const NE: EqResult = 1

const PANIC_: EqResult = 2

export function (x: EqResult).string() -> string {
    return ["eq", "ne", "panic"][x]
}

// test_eq returns eq if x==y, ne if x!=y, or panic_ if the comparison panics.
function test_eq(x: any, y: any) -> EqResult {
    let mutable r: EqResult = 0
    defer function() {
        {
            let e = recover()
            if e != nil {
                r = PANIC_
            }
        }
    }()
    r = NE
    if x == y {
        r = EQ
    }
    return r
}

// test_compare make two instances of struct type typ, then
// assigns its vals.length() fields one value from each slice in vals.
// Then it checks the results against a "manual" comparison field
// by field.
function test_compare(mutable t: &testing::T, typ: reflect::Type, vals: [[any]]) {
    if vals.length() != typ.num_field() {
        t.fatalf("bad test, have %d fields in the list, but %d fields in the type", vals.length(), typ.num_field())
    }
    let x = reflect::new(typ).elem()
    let y = reflect::new(typ).elem()
    let ps = power_set(vals)
    for xf in ps {
        for yf in ps {
            for (i, f) in xf {
                x.field(i).set(reflect::value_of(f))
            }
            for (i, f) in yf {
                y.field(i).set(reflect::value_of(f))
            }
            let mutable want = EQ
            for i in 0..<vals.length() {
                {
                    let c = test_eq(xf[i], yf[i])
                    if c != EQ {
                        want = c
                        break
                    }
                }
            }
            let got = test_eq(x.interface(), y.interface())
            if got != want {
                t.errorf("%#v == %#v, got %s want %s\n", x, y, got, want)
            }
        }
    }
}

// powerset returns all possible sequences of choosing one
// element from each entry in s.
// For instance, if s = {{1,2}, {a,b}}, then
// it returns {{1,a},{1,b},{2,a},{2,b}}.
function power_set(s: [[any]]) -> [[any]] {
    if s.length() == 0 {
        return [[]]
    }
    let p = power_set(s[..<s.length() - 1])
    let mutable r: [[any]] = nil
    for head in p {
        for v in s[s.length() - 1] {
            let mutable x = ([any])::with_capacity(s.length())
            x = x.extend(head)
            x = x.appending(v)
            r = r.appending(x)
        }
    }
    return r
}

export function test_compare_kinds1(t: &testing::T) {
    struct S {
        export x0: int8,
        export x1: int16,
        export x2: int32,
        export x3: int64,
        export x4: float32,
        export x5: float,
    }
    test_compare(t, reflect::type_of(S {}), [
        [0 as int8, 1 as int8], [0 as int16, 1 as int16, (1 << 14) as int16],
        [0 as int32, 1 as int32, (1 << 30) as int32], [0 as int64, 1 as int64, (1 << 62) as int64],
        [0 as float32, 1.0 as float32], [0.0, 1.0]
    ])
}

export function test_compare_kinds2(t: &testing::T) {
    struct S {
        export x0: uint8,
        export x1: uint16,
        export x2: uint32,
        export x3: uint64,
        export x4: uintptr,
        export x5: boolean,
    }
    test_compare(t, reflect::type_of(S {}), [
        [0 as uint8, 1 as uint8], [0 as uint16, 1 as uint16, (1 << 15) as uint16],
        [0 as uint32, 1 as uint32, (1 << 31) as uint32],
        [0 as uint64, 1 as uint64, (1 << 63) as uint64], [0 as uintptr, 1 as uintptr], [false, true]
    ])
}

export function test_compare_kinds3(t: &testing::T) {
    struct S {
        export x0: complex32,
        export x1: complex64,
        export x2: &byte,
        export x3: Channel<integer>,
        export x4: unsafe::Pointer,
    }
    test_compare(t, reflect::type_of(S {}), [
        [(1 + 1i) as complex32, (1 + 2i) as complex32, (2 + 1i) as complex32],
        [(1 + 1i) as complex64, (1 + 2i) as complex64, (2 + 1i) as complex64],
        [&byte::zero(), &byte::zero()], [Channel<integer>::new(), Channel<integer>::new()],
        [(&byte::zero()) as unsafe::Pointer, (&byte::zero()) as unsafe::Pointer]
    ])
}

export function test_compare_ordering(t: &testing::T) {
    struct S {
        export a: string,
        export e: any,
        export b: string,
    }
    test_compare(t, reflect::type_of(S {}), [["a", "b", "cc"], [3, ([byte]) { 0 }, ([byte]) { 1 }], ["a", "b", "cc"]])
}

export function test_compare_interfaces(t: &testing::T) {
    struct S {
        export a: any,
        export b: Fooer,
    }
    test_compare(t, reflect::type_of(S {}), [[3, ([byte]) { 0 }], [FooComparable { x: 3 }, FooIncomparable { b: nil }]])
}

export function test_compare_skip(mutable t: &testing::T) {
    struct S {
        export a: int8,
        export b: int16,
    }
    struct S2 {
        export a: int8,
        padding: int8,
        export b: int16,
    }
    let mutable x = S { a: 1, b: 3 }
    let mutable y = S { a: 1, b: 3 }
    ((&x) as unsafe::Pointer as &S2).padding = 88
    ((&y) as unsafe::Pointer as &S2).padding = 99
    let want = EQ
    {
        let got = test_eq(x, y)
        if got != want {
            t.errorf("%#v == %#v, got %s want %s", x, y, got, want)
        }
    }
}

export function test_compare_memequal(t: &testing::T) {
    struct S {
        s1: string,
        d: [byte; 100],
        s2: string,
    }
    let x = S {}
    let mutable y = S {}
    check_eq(t, x, y)
    y.d[0] = 1
    check_ne(t, x, y)
    y.d[0] = 0
    y.d[99] = 1
    check_ne(t, x, y)
}

export function test_compare_panic(t: &testing::T) {
    struct S {
        export x0: string,
        export x1: any,
        export x2: string,
        export x3: Fooer,
        export x4: string,
    }
    test_compare(t, reflect::type_of(S {}), [
        ["a", "b", "cc"], [3, ([byte]) { 1 }], ["a", "b", "cc"],
        [FooComparable { x: 3 }, FooIncomparable { b: nil }], ["a", "b", "cc"]
    ])
}

export function test_compare_array(t: &testing::T) {
    struct S {
        export x0: string,
        export x1: [string; 100],
        export x2: string,
    }
    let mutable x = S { x0: "a", x2: "b" }
    let mutable y = x
    check_eq(t, x, y)
    x.x0 = "c"
    check_ne(t, x, y)
    x.x0 = "a"
    x.x2 = "c"
    check_ne(t, x, y)
    x.x2 = "b"
    check_eq(t, x, y)
    {
        let mutable i = 0
        while i < 100 {
            x.x1[i] = "d"
            check_ne(t, x, y)
            y.x1[i] = "e"
            check_ne(t, x, y)
            x.x1[i] = ""
            y.x1[i] = ""
            check_eq(t, x, y)
            i += 1
        }
    }
}
