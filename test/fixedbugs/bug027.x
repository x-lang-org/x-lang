// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug027.x
module main

import fmt

export interface Element {}

export struct Vector {
    nelem: integer,
    elem: [Element],
}

export function new() -> &Vector {
    let mutable v = &Vector {}
    v.nelem = 0
    v.elem = ([Element])::with_length(10)
    return v
}

export function (v: &Vector).at(i: integer) -> Element {
    return v.elem[i]
}

export function (mutable v: &Vector).insert(e: Element) {
    v.elem[v.nelem] = e
    v.nelem += 1
}

function main() {
    struct I {
        val: integer,
    }
    let mutable i0 = &I {}
    i0.val = 0
    let mutable i1 = &I {}
    i1.val = 11
    let mutable i2 = &I {}
    i2.val = 222
    let mutable i3 = &I {}
    i3.val = 3333
    let mutable i4 = &I {}
    i4.val = 44444
    let mutable v = new()
    let mutable r = "hi\n"
    v.insert(i4)
    v.insert(i3)
    v.insert(i2)
    v.insert(i1)
    v.insert(i0)
    {
        let mutable i = 0
        while i < v.nelem {
            let mutable x: &I = nil
            x = assert_as<&I>(v.at(i))
            r += fmt::sprintln(i, x.val)
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < v.nelem {
            r += fmt::sprintln(i, (assert_as<&I>(v.at(i))).val)
            i += 1
        }
    }
    let expect = "hi\n0 44444\n1 3333\n2 222\n3 11\n4 0\n0 44444\n1 3333\n2 222\n3 11\n4 0\n"
    if r != expect {
        panic(r)
    }
}
