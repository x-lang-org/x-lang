// compile
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// these used to fail because the runtime
// functions that get called to implement them
// expected string, not T.

// X 0.0.1 — test/fixedbugs/bug173.x
module main

export type T = string

function main() {
    let t: T = "hello"
    println(t[0..<4], t[4])
    for _ in t {
    }
    for _ in t {
    }
    for _ in t {
    }
}
