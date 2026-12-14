// run
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// issue 5056: escape analysis not applied to wrapper functions

// X 0.0.1 — test/fixedbugs/issue5056.x
module main

export type Foo = int16

export function (f: Foo).esc() -> &integer {
    let mutable x = f as integer
    return &x
}

interface Iface {
    function esc() -> &integer
}

let mutable bar: &integer

let mutable foobar: &integer

function main() {
    let mutable quux: Iface = nil
    let x: Foo = 0
    quux = x
    bar = quux.esc()
    foobar = quux.esc()
    if bar == foobar {
        panic("bar == foobar")
    }
}
