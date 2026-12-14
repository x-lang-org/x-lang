// runoutput
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Generate test of strength reduction for multiplications
// with constants. Especially useful for amd64/386.

// X 0.0.1 — test/strength.x
module main

import fmt

function test_mul(fact: integer, bits: integer) -> string {
    let n = fmt::sprintf("testMul_%d_%d", fact, bits)
    fmt::printf("func %s(s int%d) {\n", n, bits)
    let mutable want = 0
    {
        let mutable i = 0
        while i < 200 {
            fmt::printf("\tif want, got := int%d(%d), s*%d; want != got {\n\t\tfailed = true\n\t\tfmt.Printf(\"got %d * %%d == %%d, wanted %d\\n\",  s, got)\n\t}\n", bits, want, i, i, want)
            want += fact
            i += 1
        }
    }
    fmt::printf("}\n")
    return fmt::sprintf("%s(%d)", n, fact)
}

function main() {
    fmt::printf("package main\n")
    fmt::printf("import \"fmt\"\n")
    fmt::printf("var failed = false\n")
    let f1 = test_mul(17, 32)
    let f2 = test_mul(131, 64)
    fmt::printf("func main() {\n")
    fmt::println(f1)
    fmt::println(f2)
    fmt::printf("if failed {\n	panic(\"multiplication failed\")\n}\n")
    fmt::printf("}\n")
}
