// run
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue80004.x
module main

import runtime
import unsafe

// 1 of these is 28 bytes.
// When allocating 1 of them in a 32-byte size class,
// we accidentally write 2 pointer bitmasks, which
// marks the first 6 fields of the following object
// as pointers.
export struct E {
    a: [&byte; 7],
}

// 32 bytes, and has pointers.
// First field is not a pointer, but will contain
// a badPtr value.
export struct Victim {
    a: uintptr,
    b: [int32; 6],
    c: &byte,
}

//x:noinline
function f(n: integer) -> [E] {
    let mutable r: [E] = nil
    for _ in 0..<n {
        r = r.appending(E {})
    }
    return r
}

//x:noinline
function new_victim() -> &Victim {
    return &Victim { a: bad_ptr }
}

let mutable bad_ptr: uintptr

function init() {
    let mutable x = ([byte])::with_length((1 << 18) - 8)
    sink = &x[0]
    bad_ptr = ((&x[x.length() - 1]) as unsafe::Pointer as uintptr) + 5
}

function main() {
    let mutable fs = ([&Victim])::with_length(1000)
    for i in 0..<fs.length() {
        fs[i] = new_victim()
    }
    for i in 0..<fs.length() {
        if i % 2 == 1 {
            fs[i] = nil
        }
    }
    runtime::gc()
    for _ in 0..<fs.length() / 2 {
        _ = f(1)
    }
    runtime::gc()
    sink = &fs[0]
}

let mutable sink: any
