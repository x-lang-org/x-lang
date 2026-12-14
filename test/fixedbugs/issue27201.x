// run
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue27201.x
module main

import runtime
import strings

function main() {
    f(nil)
}

function f(p: &int32) {
    defer checkstack()
    let v = *p
    sink = v as int64
}

let mutable sink: int64

function checkstack() {
    _ = recover()
    let buf: [byte; 1024] = ([byte; 1024])::zero()
    let n = runtime::stack(buf[..], false)
    let s = buf[..<n] as string
    if strings::contains(s, "issue27201.go:21 ") {
        panic("panic at wrong location")
    }
    if not strings::contains(s, "issue27201.go:20 ") {
        panic("no panic at correct location")
    }
}
