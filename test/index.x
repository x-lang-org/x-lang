// skip
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Generate test of index and slice bounds checks.
// The actual tests are index0.go, index1.go, index2.go.

// X 0.0.1 — test/index.x
module main

import bufio
import fmt
import os
import unsafe

const PROLOG = "\n\npackage main\n\nimport (\n\t\"runtime\"\n)\n\ntype quad struct { x, y, z, w int }\n\nconst (\n\tcj = 100011\n\tci int = 100012\n\tci8 int8 = 115\n\tci16 int16 = 10016\n\tci32 int32 = 100013\n\tci64 int64 = 100014\n\tci64big int64 = 1<<31\n\tci64bigger int64 = 1<<32\n\tchuge = 1<<100\n\tcfgood = 2.0\n\tcfbad = 2.1\n\n\tcnj = -2\n\tcni int = -3\n\tcni8 int8 = -6\n\tcni16 int16 = -7\n\tcni32 int32 = -4\n\tcni64 int64 = -5\n\tcni64big int64 = -1<<31\n\tcni64bigger int64 = -1<<32\n\tcnhuge = -1<<100\n\tcnfgood = -2.0\n\tcnfbad = -2.1\n)\n\nvar j int = 100020\nvar i int = 100021\nvar i8 int8 = 126\nvar i16 int16 = 10025\nvar i32 int32 = 100022\nvar i64 int64 = 100023\nvar i64big int64 = 1<<31\nvar i64bigger int64 = 1<<32\nvar huge uint64 = 1<<64 - 1\nvar fgood float64 = 2.0\nvar fbad float64 = 2.1\n\nvar nj int = -10\nvar ni int = -11\nvar ni8 int8 = -14\nvar ni16 int16 = -15\nvar ni32 int32 = -12\nvar ni64 int64 = -13\nvar ni64big int64 = -1<<31\nvar ni64bigger int64 = -1<<32\nvar nhuge int64 = -1<<63\nvar nfgood float64 = -2.0\nvar nfbad float64 = -2.1\n\nvar si []int = make([]int, 10)\nvar ai [10]int\nvar pai *[10]int = &ai\n\nvar sq []quad = make([]quad, 10)\nvar aq [10]quad\nvar paq *[10]quad = &aq\n\nvar sib []int = make([]int, 100000)\nvar aib [100000]int\nvar paib *[100000]int = &aib\n\nvar sqb []quad = make([]quad, 100000)\nvar aqb [100000]quad\nvar paqb *[100000]quad = &aqb\n\ntype T struct {\n\tsi []int\n\tai [10]int\n\tpai *[10]int\n\tsq []quad\n\taq [10]quad\n\tpaq *[10]quad\n\n\tsib []int\n\taib [100000]int\n\tpaib *[100000]int\n\tsqb []quad\n\taqb [100000]quad\n\tpaqb *[100000]quad\n}\n\nvar t = T{si, ai, pai, sq, aq, paq, sib, aib, paib, sqb, aqb, paqb}\n\nvar pt = &T{si, ai, pai, sq, aq, paq, sib, aib, paib, sqb, aqb, paqb}\n\n// test that f panics\nfunc test(f func(), s string) {\n\tdefer func() {\n\t\tif err := recover(); err == nil {\n\t\t\t_, file, line, _ := runtime.Caller(2)\n\t\t\tbug()\n\t\t\tprint(file, \":\", line, \": \", s, \" did not panic\\n\")\n\t\t} else if !contains(err.(error).Error(), \"out of range\") {\n\t\t\t_, file, line, _ := runtime.Caller(2)\n\t\t\tbug()\n\t\t\tprint(file, \":\", line, \": \", s, \" unexpected panic: \", err.(error).Error(), \"\\n\")\n\t\t}\n\t}()\n\tf()\n}\n\nfunc contains(x, y string) bool {\n\tfor i := 0; i+len(y) <= len(x); i++ {\n\t\tif x[i:i+len(y)] == y {\n\t\t\treturn true\n\t\t}\n\t}\n\treturn false\n}\n\n\nvar X interface{}\nfunc use(y interface{}) {\n\tX = y\n}\n\nvar didBug = false\n\nfunc bug() {\n\tif !didBug {\n\t\tdidBug = true\n\t\tprintln(\"BUG\")\n\t}\n}\n\nfunc main() {\n"

function test_expr(b: &bufio::Writer, expr: string) {
    if pass == 0 {
        fmt::fprintf(b, "\ttest(func(){use(%s)}, %q)\n", expr, expr)
    } else {
        fmt::fprintf(b, "\tuse(%s)  // ERROR \"index|overflow|truncated|must be integer\"\n", expr)
    }
}

function main() {
    let mutable b = bufio::new_writer(os::stdout)
    if pass == 0 {
        fmt::fprint(b, "// run\n\n")
    } else {
        fmt::fprint(b, "// errorcheck\n\n")
    }
    fmt::fprint(b, PROLOG)
    let choices: [[string]] = [
        ["", "t.", "pt."], ["a", "pa", "s"], ["i", "q"], ["", "b"], ["", "c"], ["", "n"],
        ["j", "i", "i8", "i16", "i32", "i64", "i64big", "i64bigger", "huge", "fgood", "fbad"]
    ]
    forall(choices, function(x: [string]) {
        let p = x[0]
        let a = x[1]
        let e = x[2]
        let big = x[3]
        let c = x[4]
        let n = x[5]
        let i = x[6]
        let mutable this_pass = 0
        if c == "c" and (a == "a" or a == "pa" or n == "n" or i == "i64big" or i == "i64bigger" or i == "huge" or i == "fbad") {
            if i == "huge" {
                this_pass = 1
            } else if a == "s" and n == "" and (i == "i64big" or i == "i64bigger") and unsafe::sizeof(0 as integer) > 4 {
                this_pass = 0
            } else {
                this_pass = 2
            }
        }
        let pae = p + a + e + big
        let cni = c + n + i
        if big == "b" and n == "" and (i == "i8" or i == "i16") {
            if pass == 0 {
                fmt::fprintf(b, "\tuse(%s[%s])\n", pae, cni)
                fmt::fprintf(b, "\tuse(%s[0:%s])\n", pae, cni)
                fmt::fprintf(b, "\tuse(%s[1:%s])\n", pae, cni)
                fmt::fprintf(b, "\tuse(%s[%s:])\n", pae, cni)
                fmt::fprintf(b, "\tuse(%s[%s:%s])\n", pae, cni, cni)
            }
            return
        }
        if c == "" and (i == "fgood" or i == "fbad") {
            return
        }
        if c == "c" and n == "" and i == "fgood" {
            if pass == 0 {
                fmt::fprintf(b, "\tuse(%s[%s])\n", pae, cni)
                fmt::fprintf(b, "\tuse(%s[0:%s])\n", pae, cni)
                fmt::fprintf(b, "\tuse(%s[1:%s])\n", pae, cni)
                fmt::fprintf(b, "\tuse(%s[%s:])\n", pae, cni)
                fmt::fprintf(b, "\tuse(%s[%s:%s])\n", pae, cni, cni)
            }
            return
        }
        if this_pass == pass {
            test_expr(b, pae + "[" + cni + "]")
            test_expr(b, pae + "[0:" + cni + "]")
            test_expr(b, pae + "[1:" + cni + "]")
            test_expr(b, pae + "[" + cni + ":]")
            test_expr(b, pae + "[" + cni + ":" + cni + "]")
        }
    })
    fmt::fprintln(b, "}")
    b.flush()
}

function forall(choices: [[string]], f: ([string]) -> unit) {
    let mutable x = ([string])::with_length(choices.length())
    let mutable recurse: (integer) -> unit = nil
    recurse = function(d: integer) {
        if d >= choices.length() {
            f(x)
            return
        }
        for _range_v in choices[d] {
            x[d] = _range_v
            recurse(d + 1)
        }
    }
    recurse(0)
}
