// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/print_quoted_test.go
module runtime_test

import runtime
import testing
import unsafe as _

//go:linkname test_print_quoted runtime.TestPrintQuoted
export function test_print_quoted(mutable t: &testing::T) {
    for tbl in [
        struct { in: string, expected: string } { in: "baz", expected: "\"baz\"" },
        struct { in: string, expected: string } { in: "foobar", expected: "\"foobar\"" },
        struct { in: string, expected: string } { in: "baz\n", expected: "\"baz\\n\"" },
        struct { in: string, expected: string } { in: "b\033it", expected: "\"b\\x1bit\"" },
        struct { in: string, expected: string } { in: "b\000ar", expected: "\"b\\x00ar\"" },
        struct { in: string, expected: string } { in: "b\xfdar", expected: "\"b\\xfdar\"" },
        struct { in: string, expected: string } { in: "b\xfda", expected: "\"b\\xfda\"" },
        struct { in: string, expected: string } { in: "b\xfd\xffar", expected: "\"b\\xfd\\xffar\"" },
        struct { in: string, expected: string } { in: "\ufffd!!!!", expected: "\"\\ufffd!!!!\"" },
        struct { in: string, expected: string } { in: "\u1234Σ", expected: "\"\\u1234\\u03a3\"" },
        struct { in: string, expected: string } { in: "fizz\tle", expected: "\"fizz\\tle\"" },
        struct { in: string, expected: string } { in: "\U00045678boop", expected: "\"\\U00045678boop\"" },
        struct { in: string, expected: string } { in: "fiz\\zl\re", expected: "\"fiz\\\\zl\\re\"" }
    ] {
        t.run(tbl.in, function(mutable t: &testing::T) {
            let out = runtime::dump_print_quoted(tbl.in)
            if out != tbl.expected {
                t.errorf("unexpected output for print(escaped(%q));\n got: %s\nwant: %s", tbl.in, out, tbl.expected)
            }
        })
    }
}
