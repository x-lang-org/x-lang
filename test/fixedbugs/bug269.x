// run
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// https://golang.org/issue/749

// X 0.0.1 — test/fixedbugs/bug269.x
module main

function f() -> boolean {
    return false
}

function main() {
    let mutable i: any = nil
    i = f
    _ = assert_as<() -> boolean>(i)
    _ = assert_as<() -> boolean>(i)
}
