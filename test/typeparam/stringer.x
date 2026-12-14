// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test method calls on type parameters

// X 0.0.1 — test/typeparam/stringer.x
module main

import fmt
import reflect
import strconv

// Simple constraint
export interface Stringer {
    function string() -> string
}

function stringify<T: Stringer>(s: [T]) -> [string] {
    let mutable ret: [string] = nil
    for v in s {
        ret = ret.appending(v.string())
    }
    return ret
}

type Myint = integer

export function (i: Myint).string() -> string {
    return strconv::itoa(i as integer)
}

// Constraint with an embedded interface, but still only requires String()
export interface Stringer2 extends SubStringer2 {
    function can_be_stringer2() -> integer
}

export interface SubStringer2 {
    function can_be_sub_stringer2() -> integer
    function string() -> string
}

function stringify2<T: Stringer2>(s: [T]) -> [string] {
    let mutable ret: [string] = nil
    for v in s {
        ret = ret.appending(v.string())
    }
    return ret
}

export function (Myint).can_be_stringer2() -> integer {
    return 0
}

export function (Myint).can_be_sub_stringer2() -> integer {
    return 0
}

// Test use of method values that are not called
function stringify3<T: Stringer>(s: [T]) -> [string] {
    let mutable ret: [string] = nil
    for v in s {
        let f = v.string
        ret = ret.appending(f())
    }
    return ret
}

function main() {
    let x: [Myint] = [1 as Myint, 2 as Myint, 3 as Myint]
    let mutable got = stringify(x)
    let want = ["1", "2", "3"]
    if not reflect::deep_equal(got, want) {
        panic(fmt::sprintf("got %s, want %s", got, want))
    }
    got = stringify2(x)
    if not reflect::deep_equal(got, want) {
        panic(fmt::sprintf("got %s, want %s", got, want))
    }
    got = stringify3(x)
    if not reflect::deep_equal(got, want) {
        panic(fmt::sprintf("got %s, want %s", got, want))
    }
}
