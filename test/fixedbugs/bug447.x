// runoutput
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 3804
// test all possible float -> integer conversions

// X 0.0.1 — test/fixedbugs/bug447.x
module main

import bytes
import fmt
import strings

let int_widths = [8, 16, 32, 64]

let float_widths = [32, 64]

function main() {
    let mutable names = bytes::Buffer {}
    let mutable funcs = bytes::Buffer {}
    for i_width in int_widths {
        for typ in ["int", "uint"] {
            let mutable segs = bytes::Buffer {}
            let itype = fmt::sprintf("%s%d", typ, i_width)
            names.write_string("\ttest" + itype + ",\n")
            for f_width in float_widths {
                let ftype = fmt::sprintf("float%d", f_width)
                let mutable seg = strings::replace(TEST_SEGMENT, "$F", ftype, -1)
                seg = strings::replace(seg, "$I", itype, -1)
                segs.write_string(seg)
            }
            let mutable body = strings::replace(TEST_FUNC, "$I", itype, -1)
            if typ[0] == 'u' {
                body = strings::replace(body, "$TEST", " || i < 0", 1)
            } else {
                body = strings::replace(body, "$TEST", "", 1)
            }
            body = strings::replace(body, "$TESTSEGMENTS", segs.string(), 1)
            funcs.write_string(body)
        }
    }
    program = strings::replace(program, "$NAMES", names.string(), 1)
    program = strings::replace(program, "$FUNCS", funcs.string(), 1)
    fmt::print(program)
}

const TEST_SEGMENT = "\n\tf$F := $F(f)\n\tif math.Abs(float64(f$F) - f) < 0.05 {\n\t\tif v := $I(f$F); v != $I(i) {\n\t\t\tfmt.Printf(\"$I($F(%f)) = %v, expected %v\\n\", f, v, i)\n\t\t}\n\t}"

const TEST_FUNC = "func test$I(f float64, i int64) {\n\tif i != int64($I(i))$TEST {\n\t\treturn\n\t}\n$TESTSEGMENTS\n}\n"

let program = "package main\n\nimport (\n\t\"fmt\"\n\t\"math\"\n)\n\nvar tests = []struct {\n\tf float64\n\ti int64\n}{\n\t{39.7, 39},\n\t{-39.7, -39},\n\t{258.6, 258},\n\t{-258.6, -258},\n\t{65538.9, 65538},\n\t{-65538.9, -65538},\n\t{4294967298.8, 4294967298},\n\t{-4294967298.8, -4294967298},\n}\n\nvar funcs = []func(float64, int64){\n$NAMES\n}\n\n$FUNCS\nfunc main() {\n\tfor _, t := range tests {\n\t\tfor _, f := range funcs {\n\t\t\tf(t.f, t.i)\n\t\t}\n\t}\n}\n"
