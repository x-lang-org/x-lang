// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test var x = x + 1 works.

// X 0.0.1 — test/varinit.x
module main

function main() {
    let x: integer = 1
    if x != 1 {
        print("found ", x, ", expected 1\n")
        panic("fail")
    }
    {
        let x: integer = x + 1
        if x != 2 {
            print("found ", x, ", expected 2\n")
            panic("fail")
        }
    }
    {
        let x = x + 1
        if x != 2 {
            print("found ", x, ", expected 2\n")
            panic("fail")
        }
    }
}
