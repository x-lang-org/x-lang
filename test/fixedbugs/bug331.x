// run
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug331.x
module main

import io

function f() -> (string, float, Error) {
    let x: float = 0.0
    let err: Error = nil
    return ("", x, err)
}

function g() -> (string, float, Error) {
    return ("hello", 3.14, io::eof)
}

function main() {
    let (x, y, z) = g()
    if x != "hello" or y != 3.14 or z != io::eof {
        println("wrong", x, x.length(), y, z)
    }
}
