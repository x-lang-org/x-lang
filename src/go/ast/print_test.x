// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/go/ast/print_test.x
module ast

import strings
import testing

let tests: [struct { x: any, s: string }] = [
    struct { x: any, s: string } { x: nil, s: "0  nil" },
    struct { x: any, s: string } { x: true, s: "0  true" },
    struct { x: any, s: string } { x: 42, s: "0  42" },
    struct { x: any, s: string } { x: 3.14, s: "0  3.14" },
    struct { x: any, s: string } { x: 1 + 2.718i, s: "0  (1+2.718i)" },
    struct { x: any, s: string } { x: "foobar", s: "0  \"foobar\"" },
    struct { x: any, s: string } { x: ({Expr: string})::new(), s: "0  map[ast.Expr]string (len = 0) {}" },
    struct { x: any, s: string } { x: ({string: integer}) { "a": 1 }, s: "0  map[string]int (len = 1) {\n\t\t1  .  \"a\": 1\n\t\t2  }" },
    struct { x: any, s: string } { x: &integer::zero(), s: "0  *0" },
    struct { x: any, s: string } { x: ([integer; 0])::zero(), s: "0  [0]int {}" },
    struct { x: any, s: string } { x: ([integer; 3]) { 1, 2, 3 }, s: "0  [3]int {\n\t\t1  .  0: 1\n\t\t2  .  1: 2\n\t\t3  .  2: 3\n\t\t4  }" },
    struct { x: any, s: string } { x: ([integer; 1]) { 42 }, s: "0  [1]int {\n\t\t1  .  0: 42\n\t\t2  }" },
    struct { x: any, s: string } { x: ([integer])::with_length(0), s: "0  []int (len = 0) {}" },
    struct { x: any, s: string } { x: ([integer]) { 1, 2, 3 }, s: "0  []int (len = 3) {\n\t\t1  .  0: 1\n\t\t2  .  1: 2\n\t\t3  .  2: 3\n\t\t4  }" },
    struct { x: any, s: string } { x: struct {}, s: "0  struct {} {}" },
    struct { x: any, s: string } { x: struct { x: integer } { x: 0o07 }, s: "0  struct { x int } {}" },
    struct { x: any, s: string } { x: struct { export x: integer, y: integer } { x: 42, y: 991 }, s: "0  struct { x int; y int } {\n\t\t1  .  x: 42\n\t\t2  }" },
    struct { x: any, s: string } { x: struct { export x: integer, export y: integer } { x: 42, y: 991 }, s: "0  struct { x int; y int } {\n\t\t1  .  x: 42\n\t\t2  .  y: 991\n\t\t3  }" }
]

// Split s into lines, trim whitespace from all lines, and return
// the concatenated non-empty lines.
function trim(s: string) -> string {
    let mutable lines = strings::split(s, "\n")
    let mutable i = 0
    for line in lines {
        line = strings::trim_space(line)
        if line != "" {
            lines[i] = line
            i += 1
        }
    }
    return strings::join(lines[0..<i], "\n")
}

export function test_print(mutable t: &testing::T) {
    let mutable buf = strings::Builder {}
    for test in tests {
        buf.reset()
        {
            let err = fprint(&buf, nil, test.x, nil)
            if err != nil {
                t.errorf("Fprint failed: %s", err)
            }
        }
        {
            let s = trim(buf.string())
            let ts = trim(test.s)
            if s != ts {
                t.errorf("got:\n%s\nexpected:\n%s\n", s, ts)
            }
        }
    }
}
