// run
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug329.x
module main

export struct Value {
    export x: any,
    export y: integer,
}

export struct Struct {
    export x: complex64,
}

const MAGIC = 1 + 2i

export function (Value).complex(x: complex64) {
    if x != MAGIC {
        println(x)
        panic("bad complex magic")
    }
}

function f(x: &byte, y: integer, z: integer) -> complex64 {
    return MAGIC
}

export function (Value).struct(x: Struct) {
    if x.x != MAGIC {
        println(x.x)
        panic("bad struct magic")
    }
}

function f1(x: &byte, y: integer, z: integer) -> Struct {
    return Struct { x: MAGIC }
}

function main() {
    let v = Value {}
    v.struct(f1(nil, 0, 0))
    v.complex(f(nil, 0, 0))
}
