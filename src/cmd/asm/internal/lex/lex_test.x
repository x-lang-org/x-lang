// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/asm/internal/lex/lex_test.go
module lex

import strings
import testing
import text.scanner

struct LexTest {
    name: string,
    input: string,
    output: string,
}

let lex_tests: [LexTest] = [
    LexTest { name: "empty", input: "", output: "" },
    LexTest { name: "simple", input: "1 (a)", output: "1.(.a.)" },
    LexTest { name: "simple define", input: lines("#define A 1234", "A"), output: "1234.\n" },
    LexTest { name: "define without value", input: "#define A", output: "" },
    LexTest { name: "macro without arguments", input: "#define A() 1234\n" + "A()\n", output: "1234.\n" },
    LexTest { name: "macro with just parens as body", input: "#define A () \n" + "A\n", output: "(.).\n" },
    LexTest { name: "macro with parens but no arguments", input: "#define A (x) \n" + "A\n", output: "(.x.).\n" },
    LexTest { name: "macro with arguments", input: "#define A(x, y, z) x+z+y\n" + "A(1, 2, 3)\n", output: "1.+.3.+.2.\n" },
    LexTest { name: "argumented macro invoked without arguments", input: lines("#define X() foo ", "X()", "X"), output: "foo.\n.X.\n" },
    LexTest { name: "multiline macro without arguments", input: lines("#define A 1\\", "\t2\\", "\t3", "before", "A", "after"), output: "before.\n.1.\n.2.\n.3.\n.after.\n" },
    LexTest { name: "multiline macro with arguments", input: lines("#define A(a, b, c) a\\", "\tb\\", "\tc", "before", "A(1, 2, 3)", "after"), output: "before.\n.1.\n.2.\n.3.\n.after.\n" },
    LexTest { name: "LOAD macro", input: lines("#define LOAD(off, reg) \\", "\tMOVBLZX	(off*4)(R12),	reg \\", "\tADDB	reg,		DX", "", "LOAD(8, AX)"), output: "\n.\n.MOVBLZX.(.8.*.4.).(.R12.).,.AX.\n.ADDB.AX.,.DX.\n" },
    LexTest { name: "nested multiline macro", input: lines("#define KEYROUND(xmm, load, off, r1, r2, index) \\", "\tMOVBLZX	(BP)(DX*4),	R8 \\", "\tload((off+1), r2) \\", "\tMOVB	R8,		(off*4)(R12) \\", "\tPINSRW	$index, (BP)(R8*4), xmm", "#define LOAD(off, reg) \\", "\tMOVBLZX	(off*4)(R12),	reg \\", "\tADDB	reg,		DX", "KEYROUND(X0, LOAD, 8, AX, BX, 0)"), output: "\n.MOVBLZX.(.BP.).(.DX.*.4.).,.R8.\n.\n.MOVBLZX.(.(.8.+.1.).*.4.).(.R12.).,.BX.\n.ADDB.BX.,.DX.\n.MOVB.R8.,.(.8.*.4.).(.R12.).\n.PINSRW.$.0.,.(.BP.).(.R8.*.4.).,.X0.\n" },
    LexTest { name: "taken #ifdef", input: lines("#define A", "#ifdef A", "#define B 1234", "#endif", "B"), output: "1234.\n" },
    LexTest { name: "not taken #ifdef", input: lines("#ifdef A", "#define B 1234", "#endif", "B"), output: "B.\n" },
    LexTest { name: "taken #ifdef with else", input: lines("#define A", "#ifdef A", "#define B 1234", "#else", "#define B 5678", "#endif", "B"), output: "1234.\n" },
    LexTest { name: "not taken #ifdef with else", input: lines("#ifdef A", "#define B 1234", "#else", "#define B 5678", "#endif", "B"), output: "5678.\n" },
    LexTest { name: "nested taken/taken #ifdef", input: lines("#define A", "#define B", "#ifdef A", "#ifdef B", "#define C 1234", "#else", "#define C 5678", "#endif", "#endif", "C"), output: "1234.\n" },
    LexTest { name: "nested taken/not-taken #ifdef", input: lines("#define A", "#ifdef A", "#ifdef B", "#define C 1234", "#else", "#define C 5678", "#endif", "#endif", "C"), output: "5678.\n" },
    LexTest { name: "nested not-taken/would-be-taken #ifdef", input: lines("#define B", "#ifdef A", "#ifdef B", "#define C 1234", "#else", "#define C 5678", "#endif", "#endif", "C"), output: "C.\n" },
    LexTest { name: "nested not-taken/not-taken #ifdef", input: lines("#ifdef A", "#ifdef B", "#define C 1234", "#else", "#define C 5678", "#endif", "#endif", "C"), output: "C.\n" },
    LexTest { name: "nested #define", input: lines("#define A #define B THIS", "A", "B"), output: "THIS.\n" },
    LexTest { name: "nested #define with args", input: lines("#define A #define B(x) x", "A", "B(THIS)"), output: "THIS.\n" }
]

export function test_lex(mutable t: &testing::T) {
    for test in lex_tests {
        let mutable input = new_input(test.name)
        input.push(new_tokenizer(test.name, strings::new_reader(test.input), nil))
        let result = drain(input)
        if result != test.output {
            t.errorf("%s: got %q expected %q", test.name, result, test.output)
        }
    }
}

// lines joins the arguments together as complete lines.
function lines(a: [string]...) -> string {
    return strings::join(a, "\n") + "\n"
}

// drain returns a single string representing the processed input tokens.
function drain(mutable input: &Input) -> string {
    let mutable buf = strings::Builder {}
    loop {
        let tok = input.next()
        if tok == scanner::EOF {
            return buf.string()
        }
        if tok == '#' {
            continue
        }
        if buf.len() > 0 {
            buf.write_byte('.')
        }
        buf.write_string(input.text())
    }
}

struct BadLexTest {
    input: string,
    error: string,
}

let bad_lex_tests: [BadLexTest] = [
    BadLexTest { input: "3 #define foo bar\n", error: "'#' must be first item on line" },
    BadLexTest { input: "#ifdef foo\nhello", error: "unclosed #ifdef or #ifndef" },
    BadLexTest { input: "#ifndef foo\nhello", error: "unclosed #ifdef or #ifndef" },
    BadLexTest { input: "#ifdef foo\nhello\n#else\nbye", error: "unclosed #ifdef or #ifndef" },
    BadLexTest { input: "#define A() A()\nA()", error: "recursive macro invocation" },
    BadLexTest { input: "#define A a\n#define A a\n", error: "redefinition of macro" },
    BadLexTest { input: "#define A a", error: "no newline after macro definition" }
]

export function test_bad_lex(mutable t: &testing::T) {
    for test in bad_lex_tests {
        let mutable input = new_input(test.error)
        input.push(new_tokenizer(test.error, strings::new_reader(test.input), nil))
        let err = first_error(input)
        if err == nil {
            t.errorf("%s: got no error", test.error)
            continue
        }
        if not strings::contains(err.error(), test.error) {
            t.errorf("got error %q expected %q", err.error(), test.error)
        }
    }
}

// first_error returns the first error value triggered by the input.
function first_error(mutable input: &Input) -> Error {
    let mutable err: Error = nil
    panic_on_error = true
    defer function() {
        panic_on_error = false
        {
            let e = recover()
            let e = e
            when e is {
                nil => {
                }
                Error as e => {
                    err = e
                }
                _ => {
                    panic(e)
                }
            }
        }
    }()
    loop {
        let tok = input.next()
        if tok == scanner::EOF {
            return err
        }
    }
}
