// runoutput
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 7316
// This test exercises all types of numeric conversions, which was one
// of the sources of etype mismatch during register allocation in 8g.

// X 0.0.1 — test/fixedbugs/issue7316.x
module main

import fmt

const TPL = "\nfunc init() {\n\tvar i %s\n\tj := %s(i)\n\t_ = %s(j)\n}\n"

function main() {
    fmt::println("package main")
    let ntypes = [
        "byte", "rune", "uintptr", "float32", "float64", "int", "int8", "int16", "int32", "int64",
        "uint", "uint8", "uint16", "uint32", "uint64"
    ]
    for (i, from) in ntypes {
        for to in ntypes[i..] {
            fmt::printf(TPL, from, to, from)
        }
    }
    fmt::println("func main() {}")
}
