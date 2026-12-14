// compile
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Check to make sure we don't try to constant fold a divide by zero.
// This is a tricky test, as we need a value that's not recognized as 0
// until lowering (otherwise it gets handled in a different path).

// X 0.0.1 — test/fixedbugs/issue43099.x
module p

function f() {
    let mutable i: integer = 0
    let s: string = ""
    while i > 0 {
        _ = s[0]
        i += 1
    }
    let c: Channel<integer> = nil
    c.send(1 % i)
}

function f32() -> uint32 {
    let s = "\x00\x00\x00\x00"
    let c = (s[0] as uint32) | ((s[1] as uint32) << 8) | ((s[2] as uint32) << 16) | ((s[3] as uint32) << 24)
    return 1 / c
}

function f64() -> uint64 {
    let s = "\x00\x00\x00\x00\x00\x00\x00\x00"
    let c = (s[0] as uint64) | ((s[1] as uint64) << 8) | ((s[2] as uint64) << 16) | ((s[3] as uint64) << 24) | ((s[4] as uint64) << 32) | ((s[5] as uint64) << 40) | ((s[6] as uint64) << 48) | ((s[7] as uint64) << 56)
    return 1 / c
}
