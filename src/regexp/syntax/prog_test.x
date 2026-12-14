// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/regexp/syntax/prog_test.go
module syntax

import testing

let compile_tests: [struct { export regexp: string, export prog: string }] = [
    struct { export regexp: string, export prog: string } { regexp: "a", prog: "  0\tfail\n  1*\trune1 \"a\" -> 2\n  2\tmatch\n" },
    struct { export regexp: string, export prog: string } { regexp: "[A-M][n-z]", prog: "  0\tfail\n  1*\trune \"AM\" -> 2\n  2\trune \"nz\" -> 3\n  3\tmatch\n" },
    struct { export regexp: string, export prog: string } { regexp: "", prog: "  0\tfail\n  1*\tnop -> 2\n  2\tmatch\n" },
    struct { export regexp: string, export prog: string } { regexp: "a?", prog: "  0\tfail\n  1\trune1 \"a\" -> 3\n  2*\talt -> 1, 3\n  3\tmatch\n" },
    struct { export regexp: string, export prog: string } { regexp: "a??", prog: "  0\tfail\n  1\trune1 \"a\" -> 3\n  2*\talt -> 3, 1\n  3\tmatch\n" },
    struct { export regexp: string, export prog: string } { regexp: "a+", prog: "  0\tfail\n  1*\trune1 \"a\" -> 2\n  2\talt -> 1, 3\n  3\tmatch\n" },
    struct { export regexp: string, export prog: string } { regexp: "a+?", prog: "  0\tfail\n  1*\trune1 \"a\" -> 2\n  2\talt -> 3, 1\n  3\tmatch\n" },
    struct { export regexp: string, export prog: string } { regexp: "a*", prog: "  0\tfail\n  1\trune1 \"a\" -> 2\n  2*\talt -> 1, 3\n  3\tmatch\n" },
    struct { export regexp: string, export prog: string } { regexp: "a*?", prog: "  0\tfail\n  1\trune1 \"a\" -> 2\n  2*\talt -> 3, 1\n  3\tmatch\n" },
    struct { export regexp: string, export prog: string } { regexp: "a+b+", prog: "  0\tfail\n  1*\trune1 \"a\" -> 2\n  2\talt -> 1, 3\n  3\trune1 \"b\" -> 4\n  4\talt -> 3, 5\n  5\tmatch\n" },
    struct { export regexp: string, export prog: string } { regexp: "(a+)(b+)", prog: "  0\tfail\n  1*\tcap 2 -> 2\n  2\trune1 \"a\" -> 3\n  3\talt -> 2, 4\n  4\tcap 3 -> 5\n  5\tcap 4 -> 6\n  6\trune1 \"b\" -> 7\n  7\talt -> 6, 8\n  8\tcap 5 -> 9\n  9\tmatch\n" },
    struct { export regexp: string, export prog: string } { regexp: "a+|b+", prog: "  0\tfail\n  1\trune1 \"a\" -> 2\n  2\talt -> 1, 6\n  3\trune1 \"b\" -> 4\n  4\talt -> 3, 6\n  5*\talt -> 1, 3\n  6\tmatch\n" },
    struct { export regexp: string, export prog: string } { regexp: "A[Aa]", prog: "  0\tfail\n  1*\trune1 \"A\" -> 2\n  2\trune \"A\"/i -> 3\n  3\tmatch\n" },
    struct { export regexp: string, export prog: string } { regexp: "(?:(?:^).)", prog: "  0\tfail\n  1*\tempty 4 -> 2\n  2\tanynotnl -> 3\n  3\tmatch\n" },
    struct { export regexp: string, export prog: string } { regexp: "(?:|a)+", prog: "  0\tfail\n  1\tnop -> 4\n  2\trune1 \"a\" -> 4\n  3*\talt -> 1, 2\n  4\talt -> 3, 5\n  5\tmatch\n" },
    struct { export regexp: string, export prog: string } { regexp: "(?:|a)*", prog: "  0\tfail\n  1\tnop -> 4\n  2\trune1 \"a\" -> 4\n  3\talt -> 1, 2\n  4\talt -> 3, 6\n  5*\talt -> 3, 6\n  6\tmatch\n" }
]

export function test_compile(mutable t: &testing::T) {
    for tt in compile_tests {
        let (re, _) = parse(tt.regexp, PERL)
        let (mutable p, _) = compile(re)
        let s = p.string()
        if s != tt.prog {
            t.common.errorf("compiled %#q:\n--- have\n%s---\n--- want\n%s---", tt.regexp, s, tt.prog)
        }
    }
}

export function benchmark_empty_op_context(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            let mutable r1: character = -1
            for r2 in "foo, bar, baz\nsome input text.\n" {
                empty_op_context(r1, r2)
                r1 = r2
            }
            empty_op_context(r1, -1)
            i += 1
        }
    }
}

let mutable sink: any = nil

export function benchmark_is_word_char(mutable b: &testing::B) {
    const CHARS = "Don't communicate by sharing memory, share memory by communicating."
    {
        let mutable i = 0
        while i < b.n {
            for r in CHARS {
                sink = is_word_char(r)
            }
            i += 1
        }
    }
    if sink == nil {
        b.common.fatal("Benchmark did not run")
    }
    sink = nil
}
