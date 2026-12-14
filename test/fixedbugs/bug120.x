// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug120.x
module main

import os
import strconv

export struct Test {
    f: float,
    in: string,
    out: string,
}

let tests: [Test] = [
    Test { f: 123.5, in: "123.5", out: "123.5" }, Test { f: 456.7, in: "456.7", out: "456.7" },
    Test { f: 1e23 + 8.5e6, in: "1e23+8.5e6", out: "1.0000000000000001e+23" },
    Test { f: 100000000000000008388608, in: "100000000000000008388608", out: "1.0000000000000001e+23" },
    Test { f: 1e23 + 8388609, in: "1e23+8388609", out: "1.0000000000000001e+23" },
    Test { f: 1e23 + 8.388608e6, in: "1e23+8.388608e6", out: "1.0000000000000001e+23" },
    Test { f: 1e23 + 1, in: "1e23+1", out: "1.0000000000000001e+23" }
]

function main() {
    let mutable ok = true
    {
        let mutable i = 0
        while i < tests.length() {
            let t = tests[i]
            let v = strconv::format_float(t.f, 'g', -1, 64)
            if v != t.out {
                println("Bad float64 const:", t.in, "want", t.out, "got", v)
                let (x, err) = strconv::parse_float(t.out, 64)
                if err != nil {
                    println("bug120: strconv.Atof64", t.out)
                    panic("fail")
                }
                println("\twant exact:", strconv::format_float(x, 'g', 1000, 64))
                println("\tgot exact: ", strconv::format_float(t.f, 'g', 1000, 64))
                ok = false
            }
            i += 1
        }
    }
    if not ok {
        os::exit(1)
    }
}
