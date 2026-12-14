// errorcheck
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that erroneous switch statements are detected by the compiler.
// Does not compile.

// X 0.0.1 — test/switch4.x
module main

export interface I {
    function m()
}

function bad() {
    let i5 = 5
    when i5 is {
        5 => {
        }
    }
}

function good() {
    let i: any = nil
    let s: string = ""
    when i is {
        s => {
        }
    }
    when s is {
        i => {
        }
    }
}
