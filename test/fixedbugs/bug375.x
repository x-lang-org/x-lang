// run
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 2423

// X 0.0.1 — test/fixedbugs/bug375.x
module main

function main() {
    let x: any = "hello"
    when x is {
        "hello" => {
        }
        _ => {
            println("FAIL")
        }
    }
}
