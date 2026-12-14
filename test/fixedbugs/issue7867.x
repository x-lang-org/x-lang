// runoutput
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 7867.

// X 0.0.1 — test/fixedbugs/issue7867.x
module main

import fmt

const TPL = "\nfunc Test%d(t %s) {\n\t_ = t\n\t_ = t\n}\n"

function main() {
    fmt::println("package main")
    let types = [
        "bool", "int", "rune", "*int", "uintptr", "float32", "float64", "chan struct{}",
        "map[string]struct{}", "func()", "func(string)error", "complex64", "complex128",
        "struct{}", "struct{n int}", "struct{e error}", "struct{m map[string]string}", "string",
        "[4]byte", "[]byte", "interface{}", "error"
    ]
    for (i, typ) in types {
        fmt::printf(TPL, i, typ)
    }
    fmt::println("func main() {}")
}
