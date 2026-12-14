// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/mdempsky/13.x
module main

// Interface which will be used as a regular interface type and as a type bound.
export interface Mer {
    function m()
}

// Interface that is a superset of Mer.
export interface Mer2 {
    function m()
    function string() -> string
}

export function f<T: Mer>(t: T) {
    T::m(t)
    t.m()
}

export type MyMer = integer

export function (MyMer).m() {
}

export function (MyMer).string() -> string {
    return "aa"
}

// Parameterized interface
export interface Abs<T> {
    function abs() -> T
}

export function g<T: Abs<U>, U>(t: T) {
    T::abs(t)
    t.abs()
}

export type MyInt = integer

export function (m: MyInt).abs() -> MyInt {
    if m < 0 {
        return -m
    }
    return m
}

export interface Abs2 {
    function abs() -> MyInt
}

function main() {
    let mutable mm = 3 as MyMer
    let mutable ms = struct { export mer: Mer } { mer: mm }
    f<Mer>(mm)
    f<Mer2>(mm)
    f<struct { export mer: Mer }>(ms)
    f<&struct { export mer: Mer }>(&ms)
    let mutable ms2 = struct { export my_mer: MyMer } { my_mer: mm }
    let mutable ms3 = struct { export my_mer: &MyMer } { my_mer: &mm }
    f<MyMer>(mm)
    f<&MyMer>(&mm)
    f<struct { export my_mer: MyMer }>(ms2)
    f<struct { export my_mer: &MyMer }>(ms3)
    f<&struct { export my_mer: MyMer }>(&ms2)
    f<&struct { export my_mer: &MyMer }>(&ms3)
    let mi = (-3) as MyInt
    g<MyInt, MyInt>(mi)
    let int_mi = mi as Abs<MyInt>
    g<Abs<MyInt>, MyInt>(int_mi)
}
