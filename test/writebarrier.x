// errorcheck -0 -l -d=wb
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test where write barriers are and are not emitted.

// X 0.0.1 — test/writebarrier.x
module p

import unsafe

function f(mutable x: &&byte, y: &byte) {
    *x = y
    let z = y
    *x = z
}

function f1(mutable x: &[byte], y: [byte]) {
    *x = y
    let z = y
    *x = z
}

function f1a(mutable x: &[byte], y: &[byte]) {
    *x = *y
    let z = *y
    *x = z
}

function f2(mutable x: &any, y: any) {
    *x = y
    let z = y
    *x = z
}

function f2a(mutable x: &any, y: &any) {
    *x = *y
    let z = y
    *x = z
}

function f3(mutable x: &string, y: string) {
    *x = y
    let z = y
    *x = z
}

function f3a(mutable x: &string, y: &string) {
    *x = *y
    let z = *y
    *x = z
}

function f4(mutable x: &[string; 2], y: [string; 2]) {
    *x = y
    let z = y
    *x = z
}

function f4a(mutable x: &[string; 2], y: &[string; 2]) {
    *x = *y
    let z = *y
    *x = z
}

export struct T {
    export x: &integer,
    export y: integer,
    export m: {integer: integer},
}

function f5(mutable t: &T, mutable u: &T) {
    t.x = &u.y
}

function f6(mutable t: &T) {
    t.m = { 1: 2 }
}

function f7(x: &integer, y: &integer) -> [&integer] {
    let mutable z: [&integer; 3] = ([&integer; 3])::zero()
    let mutable i = 0
    z[i] = x
    i += 1
    z[i] = y
    i += 1
    return z[..<i]
}

function f9(mutable x: &any, v: &byte) {
    *x = v
}

function f10(x: &byte, f: (any) -> unit) {
    f(x)
}

function f11(mutable x: &unsafe::Pointer, y: unsafe::Pointer) {
    *x = ((y as uintptr) + 1) as unsafe::Pointer
}

function f12(mutable x: [&integer], y: &integer) -> [&integer] {
    x = x.appending(y)
    return x
}

function f12a(mutable x: [integer], y: integer) -> [integer] {
    x = x.appending(y)
    return x
}

function f13(x: [integer], mutable y: &[integer]) {
    *y = x.appending(1)
}

function f14(mutable y: &[integer]) {
    *y = (*y).appending(1)
}

export struct T1 {
    export x: &integer,
}

function f15(x: [T1], y: T1) -> [T1] {
    return x.appending(y)
}

export struct T8 {
    export x: [&integer; 8],
}

function f16(x: [T8], y: T8) -> [T8] {
    return x.appending(y)
}

function t1(i: any) -> &&integer {
    when i is {
        &integer as x => {
            return &x
        }
    }
    when i is {
        &&integer as y => {
            return y
        }
    }
    return nil
}

export struct T17 {
    f: (&T17) -> unit,
}

function f17(mutable x: &T17) {
    x.f = f17
    x.f = function(mutable y: &T17) {
        *y = *x
    }
}

export struct T18 {
    a: [integer],
    s: string,
}

function f18(mutable p: &T18, mutable x: &[integer]) {
    p.a = p.a[..<5]
    *x = (*x)[0..<5]
    p.a = p.a[3..<5]
    p.a = p.a[1..<2].with_max_capacity(3)
    p.s = p.s[8..<9]
    *x = (*x)[3..<5]
}

function f19(x: &integer, y: &integer, i: integer) -> integer {
    let a: [&integer] = [x, y]
    return *a[i]
}

function f20(x: &integer, y: &integer, i: integer) -> [&integer] {
    let a: [&integer] = [x, y]
    return a
}

let mutable x21: &integer

let mutable y21: struct { x: &integer }

let mutable z21: integer

// f21x: Global -> heap pointer updates must have write barriers.
function f21a(x: &integer) {
    x21 = x
    y21.x = x
}

function f21b(x: &integer) {
    x21 = &z21
    y21.x = &z21
}

function f21c(x: &integer) {
    y21 = struct { x: &integer } { x: x }
}

function f22(x: &integer) -> &integer {
    let mutable y: &integer = nil
    let mutable p = &y
    *p = x
    return y
}

export struct T23 {
    p: &integer,
    a: integer,
}

let mutable t23: T23

let mutable i23: integer

// f23x: zeroing global needs write barrier for the hybrid barrier.
function f23a() {
    t23 = T23 {}
}

function f23b() {
    t23 = T23 { a: 1 }
}

function f23c() {
    t23 = T23 {}
    t23 = T23 { p: &i23 }
}

let mutable g: integer

function f24() -> &&integer {
    let mutable p = &(&integer)::zero()
    *p = &g
    return p
}

function f25() -> [string] {
    return ["abc", "def", "ghi"]
}

export struct T26 {
    a: integer,
    b: integer,
    c: integer,
    d: &integer,
    e: &integer,
    f: &integer,
}

let mutable g26: integer

function f26(p: &integer) -> &T26 {
    return &T26 { a: 5, b: 6, c: 7, d: &g26, e: nil, f: p }
}

function f27(p: &integer) -> [any] {
    return [nil, nil as &T26, &g26, 7, p]
}

let mutable g28: [uint64; 256]

function f28() -> [any] {
    return [false, true, 0, 1, 127 as uint8, (-4) as int8, &g28[5]]
}
