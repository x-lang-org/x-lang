// runoutput
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/mergemul.x
module main

import fmt

// Generate a MergeTest that looks like this:
// a8, b8 = m1*n8 + m2*(n8+k), (m1+m2)*n8 + m2*k
// if a8 != b8 {
// // print error msg and panic
// }
function make_merge_add_test(m1: integer, m2: integer, k: integer, size: string) -> string {
    let mutable model = "    a" + size + ", b" + size
    model += fmt::sprintf(" = %%d*n%s + %%d*(n%s+%%d), (%%d+%%d)*n%s + (%%d*%%d)", size, size, size)
    let mutable test = fmt::sprintf(model, m1, m2, k, m1, m2, m2, k)
    test += fmt::sprintf("\n    if a%s != b%s {\n        fmt.Printf(\"MergeAddTest(%d, %d, %d, %s) failed\\n\")\n        fmt.Printf(\"%%d != %%d\\n\", a%s, b%s)\n        panic(\"FAIL\")\n    }\n", size, size, m1, m2, k, size, size, size)
    return test + "\n"
}

// Generate a MergeTest that looks like this:
// a8, b8 = m1*n8 - m2*(n8+k), (m1-m2)*n8 - m2*k
// if a8 != b8 {
// // print error msg and panic
// }
function make_merge_sub_test(m1: integer, m2: integer, k: integer, size: string) -> string {
    let mutable model = "    a" + size + ", b" + size
    model += fmt::sprintf(" = %%d*n%s - %%d*(n%s+%%d), (%%d-%%d)*n%s - (%%d*%%d)", size, size, size)
    let mutable test = fmt::sprintf(model, m1, m2, k, m1, m2, m2, k)
    test += fmt::sprintf("\n    if a%s != b%s {\n        fmt.Printf(\"MergeSubTest(%d, %d, %d, %s) failed\\n\")\n        fmt.Printf(\"%%d != %%d\\n\", a%s, b%s)\n        panic(\"FAIL\")\n    }\n", size, size, m1, m2, k, size, size, size)
    return test + "\n"
}

function make_all_sizes(m1: integer, m2: integer, k: integer) -> string {
    let mutable tests: string = ""
    tests += make_merge_add_test(m1, m2, k, "8")
    tests += make_merge_add_test(m1, m2, k, "16")
    tests += make_merge_add_test(m1, m2, k, "32")
    tests += make_merge_add_test(m1, m2, k, "64")
    tests += make_merge_sub_test(m1, m2, k, "8")
    tests += make_merge_sub_test(m1, m2, k, "16")
    tests += make_merge_sub_test(m1, m2, k, "32")
    tests += make_merge_sub_test(m1, m2, k, "64")
    tests += "\n"
    return tests
}

function main() {
    fmt::println("package main\n\nimport \"fmt\"\n\nvar n8 int8 = 42\nvar n16 int16 = 42\nvar n32 int32 = 42\nvar n64 int64 = 42\n\nfunc main() {\n    var a8, b8 int8\n    var a16, b16 int16\n    var a32, b32 int32\n    var a64, b64 int64\n")
    fmt::println(make_all_sizes(0o3, 0o5, 0))
    fmt::println(make_all_sizes(17, 33, 0))
    fmt::println(make_all_sizes(80, 45, 0))
    fmt::println(make_all_sizes(32, 64, 0))
    fmt::println(make_all_sizes(7, 11, +1))
    fmt::println(make_all_sizes(9, 13, +2))
    fmt::println(make_all_sizes(11, 16, -1))
    fmt::println(make_all_sizes(17, 9, -2))
    fmt::println("}")
}
