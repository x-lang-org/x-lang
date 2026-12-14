// run
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 21048: s390x merged address generation into stores
// to unaligned global variables. This resulted in an illegal
// instruction.

// X 0.0.1 — test/fixedbugs/issue21048.x
module main

export struct T {
    _pad0: [byte; 1],
    a: [byte; 2],
    _pad1: [byte; 3],
    b: [uint16; 2],
    _pad2: [byte; 2],
    c: [uint32; 2],
    _pad3: [byte; 2],
    d: [int16; 2],
    _pad4: [byte; 2],
    e: [int32; 2],
}

export let mutable source: T

export let mutable sink: T

function new_t() -> T {
    return T {
        a: ([byte; 2]) { 1, 2 },
        b: ([uint16; 2]) { 1, 2 },
        c: ([uint32; 2]) { 1, 2 },
        d: ([int16; 2]) { 1, 2 },
        e: ([int32; 2]) { 1, 2 },
    }
}

//x:noinline
function moves() {
    sink.a = source.a
    sink.b = source.b
    sink.c = source.c
    sink.d = source.d
    sink.e = source.e
}

//x:noinline
function loads() -> &T {
    let mutable t = new_t()
    t.a = source.a
    t.b = source.b
    t.c = source.c
    t.d = source.d
    t.e = source.e
    return &t
}

//x:noinline
function stores() {
    let t = new_t()
    sink.a = t.a
    sink.b = t.b
    sink.c = t.c
    sink.d = t.d
    sink.e = t.e
}

function main() {
    moves()
    loads()
    stores()
}
