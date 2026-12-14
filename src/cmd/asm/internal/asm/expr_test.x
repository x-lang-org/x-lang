// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/asm/internal/asm/expr_test.go
module asm

import cmd.asm.internal.lex
import strings
import testing
import text.scanner

struct ExprTest {
    input: string,
    output: int64,
    at_eof: boolean,
}

let expr_tests: [ExprTest] = [
    ExprTest { input: "0", output: 0, at_eof: true },
    ExprTest { input: "3", output: 3, at_eof: true },
    ExprTest { input: "070", output: 8 * 7, at_eof: true },
    ExprTest { input: "0x0f", output: 15, at_eof: true },
    ExprTest { input: "0xFF", output: 255, at_eof: true },
    ExprTest { input: "9223372036854775807", output: 9223372036854775807, at_eof: true },
    ExprTest { input: "-0", output: 0, at_eof: true },
    ExprTest { input: "~0", output: -1, at_eof: true },
    ExprTest { input: "~0*0", output: 0, at_eof: true },
    ExprTest { input: "+3", output: 3, at_eof: true },
    ExprTest { input: "-3", output: -3, at_eof: true },
    ExprTest { input: "-9223372036854775808", output: -9223372036854775808, at_eof: true },
    ExprTest { input: "3+4", output: 3 + 4, at_eof: true },
    ExprTest { input: "3-4", output: 3 - 4, at_eof: true },
    ExprTest { input: "2|5", output: 2 | 5, at_eof: true },
    ExprTest { input: "3^4", output: 3 ^ 4, at_eof: true },
    ExprTest { input: "3*4", output: 3 * 4, at_eof: true },
    ExprTest { input: "14/4", output: 14 / 4, at_eof: true },
    ExprTest { input: "3<<4", output: 3 << 4, at_eof: true },
    ExprTest { input: "48>>3", output: 48 >> 3, at_eof: true },
    ExprTest { input: "3&9", output: 3 & 9, at_eof: true },
    ExprTest { input: "3*2+3", output: 3 * 2 + 3, at_eof: true },
    ExprTest { input: "3+2*3", output: 3 + 2 * 3, at_eof: true },
    ExprTest { input: "3*(2+3)", output: 3 * (2 + 3), at_eof: true },
    ExprTest { input: "3*-(2+3)", output: 3 * -(2 + 3), at_eof: true },
    ExprTest { input: "3<<2+4", output: (3 << 2) + 4, at_eof: true },
    ExprTest { input: "3<<2+4", output: (3 << 2) + 4, at_eof: true },
    ExprTest { input: "3<<(2+4)", output: 3 << (2 + 4), at_eof: true },
    ExprTest { input: "3 x", output: 3, at_eof: false },
    ExprTest { input: "4611686018427387904", output: 4611686018427387904, at_eof: true }
]

export function test_expr(mutable t: &testing::T) {
    let mutable p = new_parser(nil, nil, nil)
    for (i, test) in expr_tests {
        p.start(lex::tokenize(test.input))
        let result = p.expr() as int64
        if result != test.output {
            t.common.errorf("%d: %q evaluated to %d; expected %d", i, test.input, result, test.output)
        }
        let tok = p.next()
        if test.at_eof and tok.scan_token != scanner::EOF {
            t.common.errorf("%d: %q: at EOF got %s", i, test.input, tok)
        } else if not test.at_eof and tok.scan_token == scanner::EOF {
            t.common.errorf("%d: %q: expected not EOF but at EOF", i, test.input)
        }
    }
}

struct BadExprTest {
    input: string,
    error: string,
}

let bad_expr_tests: [BadExprTest] = [
    BadExprTest { input: "0/0", error: "division by zero" },
    BadExprTest { input: "3/0", error: "division by zero" },
    BadExprTest { input: "(1<<63)/0", error: "divide of value with high bit set" },
    BadExprTest { input: "3%0", error: "modulo by zero" },
    BadExprTest { input: "(1<<63)%0", error: "modulo of value with high bit set" },
    BadExprTest { input: "3<<-4", error: "negative left shift count" },
    BadExprTest { input: "3<<(1<<63)", error: "negative left shift count" },
    BadExprTest { input: "3>>-4", error: "negative right shift count" },
    BadExprTest { input: "3>>(1<<63)", error: "negative right shift count" },
    BadExprTest { input: "(1<<63)>>2", error: "right shift of value with high bit set" },
    BadExprTest { input: "(1<<62)>>2", error: "" },
    BadExprTest { input: "'\\x80'", error: "illegal UTF-8 encoding for character constant" },
    BadExprTest { input: "(23*4", error: "missing closing paren" },
    BadExprTest { input: ")23*4", error: "unexpected ) evaluating expression" },
    BadExprTest { input: "18446744073709551616", error: "value out of range" }
]

export function test_bad_expr(mutable t: &testing::T) {
    for (i, test) in bad_expr_tests {
        let err = run_bad_test(i, test, t)
        if err == nil {
            if test.error != "" {
                t.common.errorf("#%d: %q: expected error %q; got none", i, test.input, test.error)
            }
            continue
        }
        if not strings::contains(err.error(), test.error) {
            t.common.errorf("#%d: expected error %q; got %q", i, test.error, err)
            continue
        }
    }
}

function run_bad_test(i: integer, test: BadExprTest, t: &testing::T) -> Error {
    let mutable p = new_parser(nil, nil, nil)
    p.start(lex::tokenize(test.input))
    return try_parse(t, function() {
        p.expr()
    })
}
