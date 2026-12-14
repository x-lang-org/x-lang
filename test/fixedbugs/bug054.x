// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug054.x
module main

export interface Element {}

export struct Vector {
    elem: [Element],
}

export function (v: &Vector).at(i: integer) -> Element {
    return v.elem[i]
}

export struct TStruct {
    name: string,
    fields: &Vector,
}

function (mutable s: &TStruct).field(i: integer) -> &TStruct {
    return assert_as<&TStruct>(s.fields.at(i))
}

function main() {
    let mutable v = &Vector {}
    v.elem = ([Element])::with_length(10)
    let mutable t = &TStruct {}
    t.name = "hi"
    v.elem[0] = t
    let mutable s = &TStruct {}
    s.name = "foo"
    s.fields = v
    if s.field(0).name != "hi" {
        panic("bad name")
    }
}
