// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/settable.x
module main

import fmt
import strconv

export interface Setter<B> {
    // satisfies: &B
    function set(_: string)
}

// Takes two type parameters where PT = *T
function from_strings1<T, PT: Setter<T>>(s: [string]) -> [T] {
    let mutable result = ([T])::with_length(s.length())
    for (i, v) in s {
        let p = (&result[i]) as PT
        p.set(v)
    }
    return result
}

function from_strings1a<T, PT: Setter<T>>(s: [string]) -> [PT] {
    let mutable result = ([PT])::with_length(s.length())
    for (i, v) in s {
        result[i] = (&T::zero()) as PT
        let p = result[i]
        p.set(v)
    }
    return result
}

// Takes one type parameter and a set function
function from_strings2<T>(s: [string], set: (&T, string) -> unit) -> [T] {
    let mutable results = ([T])::with_length(s.length())
    for (i, v) in s {
        set(&results[i], v)
    }
    return results
}

export interface Setter2 {
    function set(_: string)
}

// Takes only one type parameter, but causes a panic (see below)
function from_strings3<T: Setter2>(s: [string]) -> [T] {
    let results = ([T])::with_length(s.length())
    for (i, v) in s {
        results[i].set(v)
    }
    return results
}

export type SettableInt = integer

export function (mutable p: &SettableInt).set(s: string) {
    let (i, err) = strconv::atoi(s)
    if err != nil {
        panic(err)
    }
    *p = i as SettableInt
}

export struct SettableString {
    s: string,
}

export function (mutable x: &SettableString).set(s: string) {
    x.s = s
}

function main() {
    let mutable s = from_strings1<SettableInt, &SettableInt>(["1"])
    if s.length() != 1 or s[0] != 1 {
        panic(fmt::sprintf("got %v, want %v", s, ([integer]) { 1 }))
    }
    let s2 = from_strings1a<SettableInt, &SettableInt>(["1"])
    if s2.length() != 1 or *s2[0] != 1 {
        let mutable x = 1
        panic(fmt::sprintf("got %v, want %v", s2, ([&integer]) { &x }))
    }
    let ps = from_strings1<SettableString>(["x", "y"])
    if ps.length() != 2 or ps[0] != SettableString { s: "x" } or ps[1] != SettableString { s: "y" } {
        panic(s)
    }
    s = from_strings2(["1"], function(mutable p: &SettableInt, s: string) {
        p.set(s)
    })
    if s.length() != 1 or s[0] != 1 {
        panic(fmt::sprintf("got %v, want %v", s, ([integer]) { 1 }))
    }
    defer function() {
        if recover() == nil {
            panic("did not panic as expected")
        }
    }()
    from_strings3<&SettableInt>(["1"])
}
