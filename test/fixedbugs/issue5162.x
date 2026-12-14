// runoutput
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// issue 5162: bad array equality when multiple comparisons
// happen in the same expression.

// X 0.0.1 — test/fixedbugs/issue5162.x
module main

import fmt
import strings

const TEMPLATE = "\nfunc CheckEqNNN_TTT() {\n\tonesA := [NNN]ttt{ONES}\n\tonesB := [NNN]ttt{ONES}\n\ttwos := [NNN]ttt{TWOS}\n\tif onesA != onesB {\n\t\tprintln(\"onesA != onesB in CheckEqNNN_TTT\")\n\t}\n\tif onesA == twos {\n\t\tprintln(\"onesA == twos in CheckEqNNN_TTT\")\n\t}\n\tif onesB == twos {\n\t\tprintln(\"onesB == twos in CheckEqNNN_TTT\")\n\t}\n\tif s := fmt.Sprint(onesA == onesB, onesA != twos, onesB != twos); s != \"true true true\" {\n\t\tprintln(\"fail in CheckEqNNN_TTT:\", s)\n\t}\n}\n\nfunc CheckEqNNN_TTTExtraVar() {\n\tonesA := [NNN]ttt{ONES}\n\tonesB := [NNN]ttt{ONES}\n\ttwos := [NNN]ttt{TWOS}\n\tonesX := onesA\n\tif onesA != onesB {\n\t\tprintln(\"onesA != onesB in CheckEqNNN_TTTExtraVar\")\n\t}\n\tif onesA == twos {\n\t\tprintln(\"onesA == twos in CheckEqNNN_TTTExtraVar\")\n\t}\n\tif onesB == twos {\n\t\tprintln(\"onesB == twos in CheckEqNNN_TTTExtraVar\")\n\t}\n\tif s := fmt.Sprint(onesA == onesB, onesA != twos, onesB != twos); s != \"true true true\" {\n\t\tprintln(\"fail in CheckEqNNN_TTTExtraVar:\", s)\n\t}\n\tif s := fmt.Sprint(onesB == onesX); s != \"true\" {\n\t\tprintln(\"extra var fail in CheckEqNNN_TTTExtraVar\")\n\t}\n}\n"

function main() {
    fmt::print("// run\n\n")
    fmt::print("// THIS FILE IS AUTO-GENERATED\n\n")
    fmt::print("package main\n\n")
    fmt::println("import \"fmt\"")
    let types = [
        "int", "int8", "int16", "int32", "int64", "uint", "uint8", "uint16", "uint32", "uint64",
        "float32", "float64"
    ]
    let mutable tocall = ([string])::with_capacity(32 * types.length())
    {
        let mutable i = 1
        while i <= 32 {
            for typ in types {
                let mutable src = TEMPLATE
                src = strings::replace(src, "NNN", fmt::sprint(i), -1)
                src = strings::replace(src, "TTT", strings::title(typ), -1)
                src = strings::replace(src, "ttt", typ, -1)
                src = strings::replace(src, "ONES", "1" + strings::repeat(", 1", i - 1), -1)
                src = strings::replace(src, "TWOS", "2" + strings::repeat(", 2", i - 1), -1)
                fmt::print(src)
                tocall = tocall.appending(fmt::sprintf("CheckEq%d_%s", i, strings::title(typ)))
            }
            i += 1
        }
    }
    fmt::println("func main() {")
    for fun in tocall {
        fmt::printf("\t%s()\n", fun)
        fmt::printf("\t%sExtraVar()\n", fun)
    }
    fmt::println("}")
}
