// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This test illustrates how a type bound method (String below) can be implemented
// either by a concrete type (myint below) or an instantiated generic type
// (StringInt[myint] below).

// X 0.0.1 — test/typeparam/boundmethod.x
module main

import fmt
import reflect
import strconv

type Myint = integer

//x:noinline
export function (m: Myint).string() -> string {
    return strconv::itoa(m as integer)
}

export interface Stringer {
    function string() -> string
}

function stringify<T: Stringer>(s: [T]) -> [string] {
    let mutable ret: [string] = nil
    for v in s {
        let x1 = v.string()
        let v1 = v as Stringer
        let x2 = v1.string()
        let f1 = T::string
        let x3 = f1(v)
        let f2 = function(v1: T) -> string {
            return (v1 as Stringer).string()
        }
        let x4 = f2(v)
        if x1 != x2 or x2 != x3 or x3 != x4 {
            panic(fmt::sprintf("Mismatched values %v, %v, %v, %v\n", x1, x2, x3, x4))
        }
        ret = ret.appending(v.string())
    }
    return ret
}

export interface Ints = int32 | integer

export struct StringStruct<T: Ints> {
    f: T,
}

export function (m: StringStruct<T>).string() -> string {
    return strconv::itoa(m.f as integer)
}

function main() {
    let x: [Myint] = [1 as Myint, 2 as Myint, 3 as Myint]
    let got = stringify(x)
    let want = ["1", "2", "3"]
    if not reflect::deep_equal(got, want) {
        panic(fmt::sprintf("got %s, want %s", got, want))
    }
    let x3: [StringStruct<Myint>] = [StringStruct<Myint> { f: 11 }, StringStruct<Myint> { f: 10 }, StringStruct<Myint> { f: 9 }]
    let got3 = stringify(x3)
    let want3 = ["11", "10", "9"]
    if not reflect::deep_equal(got3, want3) {
        panic(fmt::sprintf("got %s, want %s", got3, want3))
    }
}
