// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test interface comparisons using types hidden
// inside reflected-on structs.

// X 0.0.1 — test/interface/fake.x
module main

import reflect

export struct T {
    export f: float32,
    export g: float32,
    export s: string,
    export t: string,
    export u: uint32,
    export v: uint32,
    export w: uint32,
    export x: uint32,
    export y: uint32,
    export z: uint32,
}

function add(s: string, t: string) -> string {
    return s + t
}

function assert(b: boolean) {
    if not b {
        panic("assert")
    }
}

function main() {
    let mutable x = T {}
    x.f = 1.0
    x.g = x.f
    x.s = add("abc", "def")
    x.t = add("abc", "def")
    x.u = 1
    x.v = 2
    x.w = 1 << 28
    x.x = 2 << 28
    x.y = 0x12345678
    x.z = x.y
    let v = reflect::value_of(x)
    let mutable i = v.field(0)
    let mutable j = v.field(1)
    assert(i.interface() == j.interface())
    let s = v.field(2)
    let t = v.field(3)
    assert(s.interface() == t.interface())
    i = v.field(4)
    j = v.field(5)
    assert(i.interface() != j.interface())
    i = v.field(6)
    j = v.field(7)
    assert(i.interface() != j.interface())
    i = v.field(8)
    j = v.field(9)
    assert(i.interface() == j.interface())
}
