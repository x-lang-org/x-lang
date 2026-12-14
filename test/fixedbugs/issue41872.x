// run
// Copyright 2020 The Go Authors. All rights reserved.  Use of this
// source code is governed by a BSD-style license that can be found in
// the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue41872.x
module main

//x:noinline
function f8(x: int32) -> boolean {
    return (x & 0xc0) as byte == 64
}

//x:noinline
function f16(x: int32) -> boolean {
    return (x & 0x8040) as uint16 == 64
}

function main() {
    if not f8(64) {
        panic("wanted true, got false")
    }
    if not f16(64) {
        panic("wanted true, got false")
    }
}
