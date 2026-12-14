// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/asm/internal/asm/pseudo_test.go
module asm

import strings
import testing
import cmd.asm.internal.lex

function tokenize(s: string) -> [[lex::Token]] {
    let mutable res: [[lex::Token]] = []
    if s.length() == 0 {
        return res
    }
    for o in strings::split(s, ",") {
        res = res.appending(lex::tokenize(o))
    }
    return res
}

export function test_erroneous(mutable t: &testing::T) {
    struct Errtest {
        pseudo: string,
        operands: string,
        expected: string,
    }
    let non_runtime_tests: [Errtest] = [
        Errtest { pseudo: "TEXT", operands: "", expected: "expect two or three operands for TEXT" },
        Errtest { pseudo: "TEXT", operands: "%", expected: "expect two or three operands for TEXT" },
        Errtest { pseudo: "TEXT", operands: "1, 1", expected: "TEXT symbol \"<erroneous symbol>\" must be a symbol(SB)" },
        Errtest { pseudo: "TEXT", operands: "$\"foo\", 0, $1", expected: "TEXT symbol \"<erroneous symbol>\" must be a symbol(SB)" },
        Errtest { pseudo: "TEXT", operands: "$0É:0, 0, $1", expected: "expected end of operand, found É" },
        Errtest { pseudo: "TEXT", operands: "$:0:(SB, 0, $1", expected: "expected '(', found 0" },
        Errtest { pseudo: "TEXT", operands: "@B(SB),0,$0", expected: "expected '(', found B" },
        Errtest { pseudo: "TEXT", operands: "foo<ABIInternal>(SB),0", expected: "ABI selector only permitted when compiling runtime, reference was to \"foo\"" },
        Errtest { pseudo: "FUNCDATA", operands: "", expected: "expect two operands for FUNCDATA" },
        Errtest { pseudo: "FUNCDATA", operands: "(SB ", expected: "expect two operands for FUNCDATA" },
        Errtest { pseudo: "DATA", operands: "", expected: "expect two operands for DATA" },
        Errtest { pseudo: "DATA", operands: "0", expected: "expect two operands for DATA" },
        Errtest { pseudo: "DATA", operands: "(0), 1", expected: "expect /size for DATA argument" },
        Errtest { pseudo: "DATA", operands: "@B(SB)/4,0", expected: "expected '(', found B" },
        Errtest { pseudo: "DATA", operands: "·A(SB)/4,0", expected: "DATA value must be an immediate constant or address" },
        Errtest { pseudo: "DATA", operands: "·B(SB)/4,$0", expected: "" },
        Errtest { pseudo: "DATA", operands: "·C(SB)/5,$0", expected: "bad int size for DATA argument: 5" },
        Errtest { pseudo: "DATA", operands: "·D(SB)/5,$0.0", expected: "bad float size for DATA argument: 5" },
        Errtest { pseudo: "DATA", operands: "·E(SB)/4,$·A(SB)", expected: "bad addr size for DATA argument: 4" },
        Errtest { pseudo: "DATA", operands: "·F(SB)/8,$·A(SB)", expected: "" },
        Errtest { pseudo: "DATA", operands: "·G(SB)/5,$\"abcde\"", expected: "" },
        Errtest { pseudo: "GLOBL", operands: "", expected: "expect two or three operands for GLOBL" },
        Errtest { pseudo: "GLOBL", operands: "0,1", expected: "GLOBL symbol \"<erroneous symbol>\" must be a symbol(SB)" },
        Errtest { pseudo: "GLOBL", operands: "@B(SB), 0", expected: "expected '(', found B" },
        Errtest { pseudo: "PCDATA", operands: "", expected: "expect two operands for PCDATA" },
        Errtest { pseudo: "PCDATA", operands: "1", expected: "expect two operands for PCDATA" }
    ]
    let runtime_tests: [Errtest] = [Errtest { pseudo: "TEXT", operands: "foo<ABIInternal>(SB),0", expected: "TEXT \"foo\": ABIInternal requires NOSPLIT" }]
    let testcats: [struct { allow_abi: boolean, tests: [Errtest] }] = [struct { allow_abi: boolean, tests: [Errtest] } { allow_abi: false, tests: non_runtime_tests }, struct { allow_abi: boolean, tests: [Errtest] } { allow_abi: true, tests: runtime_tests }]
    let mutable parser = new_parser_inner("amd64")
    let mutable buf = strings::Builder {}
    parser.error_writer = &buf
    for cat in testcats {
        for test in cat.tests {
            parser.allow_abi = cat.allow_abi
            parser.error_count = 0
            parser.line_num += 1
            if not parser.pseudo(test.pseudo, tokenize(test.operands)) {
                t.fatalf("Wrong pseudo-instruction: %s", test.pseudo)
            }
            let error_line = buf.string()
            if test.expected != error_line {
                t.errorf("Unexpected error %q; expected %q", error_line, test.expected)
            }
            buf.reset()
        }
    }
}
