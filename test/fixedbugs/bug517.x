// run
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// The gofrontend used to mishandle this code due to a pass ordering issue.
// It was inconsistent as to whether unsafe.Sizeof(byte(0)) was a constant,
// and therefore as to whether it was a direct-iface type.

// X 0.0.1 — test/fixedbugs/bug517.x
module main

import unsafe

export type A = [&byte; unsafe::sizeof(0 as byte)]

export function (r: A).v() -> byte {
    return *r[0]
}

export function f() -> byte {
    panic("F")
}

export type B = [&byte; unsafe::sizeof(f())]

export function (r: B).v() -> byte {
    return *r[0]
}

function main() {
    let mutable b = 1 as byte
    let v = A { &b }.v() + B { &b }.v()
    if v != 2 {
        panic(v)
    }
}
