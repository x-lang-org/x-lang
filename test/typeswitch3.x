// errorcheck
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that erroneous type switches are caught by the compiler.
// Issue 2700, among other things.
// Does not compile.

// X 0.0.1 — test/typeswitch3.x
module main

import io

export interface I {
    function m()
}

function main() {
    let x: I = nil
    when x is {
        string => {
            println("FAIL")
        }
    }
    let r: io::Reader = nil
    (_, _) = try_as<io::Writer>(r)
    when r is {
        io::Writer => {
        }
    }
    when r is {
    }
}

function noninterface() {
    let i: integer = 0
    when i is {
        string => {
        }
        integer => {
        }
    }
    struct S {
        name: string,
    }
    let s = S {}
    when s is {
    }
}
