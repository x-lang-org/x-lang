// run
// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue66575.x
module main

let v0 = initv0()

let v1 = initv1()

const C = "c"

function initv0() -> string {
    println("initv0")
    if C != "" {
        return ""
    }
    return ""
}

function initv1() -> string {
    println("initv1")
    return ""
}

function main() {
}
