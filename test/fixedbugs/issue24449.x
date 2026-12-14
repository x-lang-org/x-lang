// run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue24449.x
module main

import sync.atomic

let mutable cnt32: int32

//x:noinline
function test32(a: [integer], b: [integer]) -> boolean {
    atomic::add_int32(&cnt32, 1)
    if a.length() == b.length() {
        atomic::add_int32(&cnt32, 2)
    }
    atomic::add_int32(&cnt32, 4)
    if a.length() >= b.length() {
        atomic::add_int32(&cnt32, 8)
    }
    if a.length() <= b.length() {
        atomic::add_int32(&cnt32, 16)
    }
    return atomic::load_int32(&cnt32) == 31
}

let mutable cnt64: int64

//x:noinline
function test64(a: [integer], b: [integer]) -> boolean {
    atomic::add_int64(&cnt64, 1)
    if a.length() == b.length() {
        atomic::add_int64(&cnt64, 2)
    }
    atomic::add_int64(&cnt64, 4)
    if a.length() >= b.length() {
        atomic::add_int64(&cnt64, 8)
    }
    if a.length() <= b.length() {
        atomic::add_int64(&cnt64, 16)
    }
    return atomic::load_int64(&cnt64) == 31
}

function main() {
    if not test32([], []) {
        panic("test32")
    }
    if not test64([], []) {
        panic("test64")
    }
}
