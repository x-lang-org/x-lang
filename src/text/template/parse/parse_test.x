// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/text/template/parse/parse_test.go
module parse

import flag
import fmt
import strings
import testing

let debug = flag::bool("debug", false, "show the errors produced by the main tests")

struct NumberTest {
    text: string,
    is_int: boolean,
    is_uint: boolean,
    is_float: boolean,
    is_complex: boolean,
    int64: int64,
    uint64: uint64,
    float64: float,
    complex128: complex64,
}

let number_tests: [NumberTest] = [NumberTest {
    text: "0",
    is_int: true,
    is_uint: true,
    is_float: true,
    is_complex: false,
    int64: 0,
    uint64: 0,
    float64: 0,
    complex128: 0,
}, NumberTest {
    text: "-0",
    is_int: true,
    is_uint: true,
    is_float: true,
    is_complex: false,
    int64: 0,
    uint64: 0,
    float64: 0,
    complex128: 0,
}, NumberTest {
    text: "73",
    is_int: true,
    is_uint: true,
    is_float: true,
    is_complex: false,
    int64: 73,
    uint64: 73,
    float64: 73,
    complex128: 0,
}, NumberTest {
    text: "7_3",
    is_int: true,
    is_uint: true,
    is_float: true,
    is_complex: false,
    int64: 73,
    uint64: 73,
    float64: 73,
    complex128: 0,
}, NumberTest {
    text: "0b10_010_01",
    is_int: true,
    is_uint: true,
    is_float: true,
    is_complex: false,
    int64: 73,
    uint64: 73,
    float64: 73,
    complex128: 0,
}, NumberTest {
    text: "0B10_010_01",
    is_int: true,
    is_uint: true,
    is_float: true,
    is_complex: false,
    int64: 73,
    uint64: 73,
    float64: 73,
    complex128: 0,
}, NumberTest {
    text: "073",
    is_int: true,
    is_uint: true,
    is_float: true,
    is_complex: false,
    int64: 0o73,
    uint64: 0o73,
    float64: 0o73,
    complex128: 0,
}, NumberTest {
    text: "0o73",
    is_int: true,
    is_uint: true,
    is_float: true,
    is_complex: false,
    int64: 0o73,
    uint64: 0o73,
    float64: 0o73,
    complex128: 0,
}, NumberTest {
    text: "0O73",
    is_int: true,
    is_uint: true,
    is_float: true,
    is_complex: false,
    int64: 0o73,
    uint64: 0o73,
    float64: 0o73,
    complex128: 0,
}, NumberTest {
    text: "0x73",
    is_int: true,
    is_uint: true,
    is_float: true,
    is_complex: false,
    int64: 0x73,
    uint64: 0x73,
    float64: 0x73,
    complex128: 0,
}, NumberTest {
    text: "0X73",
    is_int: true,
    is_uint: true,
    is_float: true,
    is_complex: false,
    int64: 0x73,
    uint64: 0x73,
    float64: 0x73,
    complex128: 0,
}, NumberTest {
    text: "0x7_3",
    is_int: true,
    is_uint: true,
    is_float: true,
    is_complex: false,
    int64: 0x73,
    uint64: 0x73,
    float64: 0x73,
    complex128: 0,
}, NumberTest {
    text: "-73",
    is_int: true,
    is_uint: false,
    is_float: true,
    is_complex: false,
    int64: -73,
    uint64: 0,
    float64: -73,
    complex128: 0,
}, NumberTest {
    text: "+73",
    is_int: true,
    is_uint: false,
    is_float: true,
    is_complex: false,
    int64: 73,
    uint64: 0,
    float64: 73,
    complex128: 0,
}, NumberTest {
    text: "100",
    is_int: true,
    is_uint: true,
    is_float: true,
    is_complex: false,
    int64: 100,
    uint64: 100,
    float64: 100,
    complex128: 0,
}, NumberTest {
    text: "1e9",
    is_int: true,
    is_uint: true,
    is_float: true,
    is_complex: false,
    int64: 1e9,
    uint64: 1e9,
    float64: 1e9,
    complex128: 0,
}, NumberTest {
    text: "-1e9",
    is_int: true,
    is_uint: false,
    is_float: true,
    is_complex: false,
    int64: -1e9,
    uint64: 0,
    float64: -1e9,
    complex128: 0,
}, NumberTest {
    text: "-1.2",
    is_int: false,
    is_uint: false,
    is_float: true,
    is_complex: false,
    int64: 0,
    uint64: 0,
    float64: -1.2,
    complex128: 0,
}, NumberTest {
    text: "1e19",
    is_int: false,
    is_uint: true,
    is_float: true,
    is_complex: false,
    int64: 0,
    uint64: 1e19,
    float64: 1e19,
    complex128: 0,
}, NumberTest {
    text: "1e1_9",
    is_int: false,
    is_uint: true,
    is_float: true,
    is_complex: false,
    int64: 0,
    uint64: 1e19,
    float64: 1e19,
    complex128: 0,
}, NumberTest {
    text: "1E19",
    is_int: false,
    is_uint: true,
    is_float: true,
    is_complex: false,
    int64: 0,
    uint64: 1e19,
    float64: 1e19,
    complex128: 0,
}, NumberTest {
    text: "-1e19",
    is_int: false,
    is_uint: false,
    is_float: true,
    is_complex: false,
    int64: 0,
    uint64: 0,
    float64: -1e19,
    complex128: 0,
}, NumberTest {
    text: "0x_1p4",
    is_int: true,
    is_uint: true,
    is_float: true,
    is_complex: false,
    int64: 16,
    uint64: 16,
    float64: 16,
    complex128: 0,
}, NumberTest {
    text: "0X_1P4",
    is_int: true,
    is_uint: true,
    is_float: true,
    is_complex: false,
    int64: 16,
    uint64: 16,
    float64: 16,
    complex128: 0,
}, NumberTest {
    text: "0x_1p-4",
    is_int: false,
    is_uint: false,
    is_float: true,
    is_complex: false,
    int64: 0,
    uint64: 0,
    float64: 1 / 16.,
    complex128: 0,
}, NumberTest {
    text: "4i",
    is_int: false,
    is_uint: false,
    is_float: false,
    is_complex: true,
    int64: 0,
    uint64: 0,
    float64: 0,
    complex128: 4i,
}, NumberTest {
    text: "-1.2+4.2i",
    is_int: false,
    is_uint: false,
    is_float: false,
    is_complex: true,
    int64: 0,
    uint64: 0,
    float64: 0,
    complex128: -1.2 + 4.2i,
}, NumberTest {
    text: "073i",
    is_int: false,
    is_uint: false,
    is_float: false,
    is_complex: true,
    int64: 0,
    uint64: 0,
    float64: 0,
    complex128: 73i,
}, NumberTest {
    text: "0i",
    is_int: true,
    is_uint: true,
    is_float: true,
    is_complex: true,
    int64: 0,
    uint64: 0,
    float64: 0,
    complex128: 0,
}, NumberTest {
    text: "-1.2+0i",
    is_int: false,
    is_uint: false,
    is_float: true,
    is_complex: true,
    int64: 0,
    uint64: 0,
    float64: -1.2,
    complex128: -1.2,
}, NumberTest {
    text: "-12+0i",
    is_int: true,
    is_uint: false,
    is_float: true,
    is_complex: true,
    int64: -12,
    uint64: 0,
    float64: -12,
    complex128: -12,
}, NumberTest {
    text: "13+0i",
    is_int: true,
    is_uint: true,
    is_float: true,
    is_complex: true,
    int64: 13,
    uint64: 13,
    float64: 13,
    complex128: 13,
}, NumberTest {
    text: "0123",
    is_int: true,
    is_uint: true,
    is_float: true,
    is_complex: false,
    int64: 0o123,
    uint64: 0o123,
    float64: 0o123,
    complex128: 0,
}, NumberTest {
    text: "-0x0",
    is_int: true,
    is_uint: true,
    is_float: true,
    is_complex: false,
    int64: 0,
    uint64: 0,
    float64: 0,
    complex128: 0,
}, NumberTest {
    text: "0xdeadbeef",
    is_int: true,
    is_uint: true,
    is_float: true,
    is_complex: false,
    int64: 0xdeadbeef,
    uint64: 0xdeadbeef,
    float64: 0xdeadbeef,
    complex128: 0,
}, NumberTest {
    text: "'a'",
    is_int: true,
    is_uint: true,
    is_float: true,
    is_complex: false,
    int64: 'a',
    uint64: 'a',
    float64: 'a',
    complex128: 0,
}, NumberTest {
    text: "'\\n'",
    is_int: true,
    is_uint: true,
    is_float: true,
    is_complex: false,
    int64: '\n',
    uint64: '\n',
    float64: '\n',
    complex128: 0,
}, NumberTest {
    text: "'\\\\'",
    is_int: true,
    is_uint: true,
    is_float: true,
    is_complex: false,
    int64: '\\',
    uint64: '\\',
    float64: '\\',
    complex128: 0,
}, NumberTest {
    text: "'\\''",
    is_int: true,
    is_uint: true,
    is_float: true,
    is_complex: false,
    int64: '\'',
    uint64: '\'',
    float64: '\'',
    complex128: 0,
}, NumberTest {
    text: "'\\xFF'",
    is_int: true,
    is_uint: true,
    is_float: true,
    is_complex: false,
    int64: 0xFF,
    uint64: 0xFF,
    float64: 0xFF,
    complex128: 0,
}, NumberTest {
    text: "'パ'",
    is_int: true,
    is_uint: true,
    is_float: true,
    is_complex: false,
    int64: 0x30d1,
    uint64: 0x30d1,
    float64: 0x30d1,
    complex128: 0,
}, NumberTest {
    text: "'\\u30d1'",
    is_int: true,
    is_uint: true,
    is_float: true,
    is_complex: false,
    int64: 0x30d1,
    uint64: 0x30d1,
    float64: 0x30d1,
    complex128: 0,
}, NumberTest {
    text: "'\\U000030d1'",
    is_int: true,
    is_uint: true,
    is_float: true,
    is_complex: false,
    int64: 0x30d1,
    uint64: 0x30d1,
    float64: 0x30d1,
    complex128: 0,
}, NumberTest { text: "+-2" }, NumberTest { text: "0x123." }, NumberTest { text: "1e." }, NumberTest { text: "0xi." }, NumberTest { text: "1+2." }, NumberTest { text: "'x" }, NumberTest { text: "'xx'" }, NumberTest { text: "'433937734937734969526500969526500'" }, NumberTest {
    text: "0xef",
    is_int: true,
    is_uint: true,
    is_float: true,
    is_complex: false,
    int64: 0xef,
    uint64: 0xef,
    float64: 0xef,
    complex128: 0,
}]

function init() {
    max_stack_depth = 3
}

export function test_number_parse(mutable t: &testing::T) {
    for test in number_tests {
        let mutable c: complex64 = 0.0
        let mutable typ = ITEM_NUMBER
        let mutable tree: &Tree = nil
        if test.text[0] == '\'' {
            typ = ITEM_CHAR_CONSTANT
        } else {
            let (_, err) = fmt::sscan(test.text, &c)
            if err == nil {
                typ = ITEM_COMPLEX
            }
        }
        let (n, err) = tree.new_number(0, test.text, typ)
        let ok = test.is_int or test.is_uint or test.is_float or test.is_complex
        if ok and err != nil {
            t.common.errorf("unexpected error for %q: %s", test.text, err)
            continue
        }
        if not ok and err == nil {
            t.common.errorf("expected error for %q", test.text)
            continue
        }
        if not ok {
            if *debug {
                fmt::printf("%s\n\t%s\n", test.text, err)
            }
            continue
        }
        if n.is_complex != test.is_complex {
            t.common.errorf("complex incorrect for %q; should be %t", test.text, test.is_complex)
        }
        if test.is_int {
            if not n.is_int {
                t.common.errorf("expected integer for %q", test.text)
            }
            if n.int64 != test.int64 {
                t.common.errorf("int64 for %q should be %d Is %d", test.text, test.int64, n.int64)
            }
        } else if n.is_int {
            t.common.errorf("did not expect integer for %q", test.text)
        }
        if test.is_uint {
            if not n.is_uint {
                t.common.errorf("expected unsigned integer for %q", test.text)
            }
            if n.uint64 != test.uint64 {
                t.common.errorf("uint64 for %q should be %d Is %d", test.text, test.uint64, n.uint64)
            }
        } else if n.is_uint {
            t.common.errorf("did not expect unsigned integer for %q", test.text)
        }
        if test.is_float {
            if not n.is_float {
                t.common.errorf("expected float for %q", test.text)
            }
            if n.float64 != test.float64 {
                t.common.errorf("float64 for %q should be %g Is %g", test.text, test.float64, n.float64)
            }
        } else if n.is_float {
            t.common.errorf("did not expect float for %q", test.text)
        }
        if test.is_complex {
            if not n.is_complex {
                t.common.errorf("expected complex for %q", test.text)
            }
            if n.complex128 != test.complex128 {
                t.common.errorf("complex128 for %q should be %g Is %g", test.text, test.complex128, n.complex128)
            }
        } else if n.is_complex {
            t.common.errorf("did not expect complex for %q", test.text)
        }
    }
}

struct ParseTest {
    name: string,
    input: string,
    ok: boolean,
    result: string,
}

const NO_ERROR = true

const HAS_ERROR = false

let parse_tests: [ParseTest] = [ParseTest { name: "empty", input: "", ok: NO_ERROR, result: "" }, ParseTest { name: "comment", input: "{{/*\n\n\n*/}}", ok: NO_ERROR, result: "" }, ParseTest { name: "spaces", input: " \t\n", ok: NO_ERROR, result: "\" \\t\\n\"" }, ParseTest { name: "text", input: "some text", ok: NO_ERROR, result: "\"some text\"" }, ParseTest { name: "emptyAction", input: "{{}}", ok: HAS_ERROR, result: "{{}}" }, ParseTest { name: "field", input: "{{.X}}", ok: NO_ERROR, result: "{{.X}}" }, ParseTest { name: "simple command", input: "{{printf}}", ok: NO_ERROR, result: "{{printf}}" }, ParseTest { name: "$ invocation", input: "{{$}}", ok: NO_ERROR, result: "{{$}}" }, ParseTest {
    name: "variable invocation",
    input: "{{with $x := 3}}{{$x 23}}{{end}}",
    ok: NO_ERROR,
    result: "{{with $x := 3}}{{$x 23}}{{end}}",
}, ParseTest { name: "variable with fields", input: "{{$.I}}", ok: NO_ERROR, result: "{{$.I}}" }, ParseTest { name: "multi-word command", input: "{{printf `%d` 23}}", ok: NO_ERROR, result: "{{printf `%d` 23}}" }, ParseTest { name: "pipeline", input: "{{.X|.Y}}", ok: NO_ERROR, result: "{{.X | .Y}}" }, ParseTest { name: "pipeline with decl", input: "{{$x := .X|.Y}}", ok: NO_ERROR, result: "{{$x := .X | .Y}}" }, ParseTest {
    name: "nested pipeline",
    input: "{{.X (.Y .Z) (.A | .B .C) (.E)}}",
    ok: NO_ERROR,
    result: "{{.X (.Y .Z) (.A | .B .C) (.E)}}",
}, ParseTest {
    name: "field applied to parentheses",
    input: "{{(.Y .Z).Field}}",
    ok: NO_ERROR,
    result: "{{(.Y .Z).Field}}",
}, ParseTest { name: "simple if", input: "{{if .X}}hello{{end}}", ok: NO_ERROR, result: "{{if .X}}\"hello\"{{end}}" }, ParseTest {
    name: "if with else",
    input: "{{if .X}}true{{else}}false{{end}}",
    ok: NO_ERROR,
    result: "{{if .X}}\"true\"{{else}}\"false\"{{end}}",
}, ParseTest {
    name: "if with else if",
    input: "{{if .X}}true{{else if .Y}}false{{end}}",
    ok: NO_ERROR,
    result: "{{if .X}}\"true\"{{else}}{{if .Y}}\"false\"{{end}}{{end}}",
}, ParseTest {
    name: "if else chain",
    input: "+{{if .X}}X{{else if .Y}}Y{{else if .Z}}Z{{end}}+",
    ok: NO_ERROR,
    result: "\"+\"{{if .X}}\"X\"{{else}}{{if .Y}}\"Y\"{{else}}{{if .Z}}\"Z\"{{end}}{{end}}{{end}}\"+\"",
}, ParseTest {
    name: "simple range",
    input: "{{range .X}}hello{{end}}",
    ok: NO_ERROR,
    result: "{{range .X}}\"hello\"{{end}}",
}, ParseTest {
    name: "chained field range",
    input: "{{range .X.Y.Z}}hello{{end}}",
    ok: NO_ERROR,
    result: "{{range .X.Y.Z}}\"hello\"{{end}}",
}, ParseTest {
    name: "nested range",
    input: "{{range .X}}hello{{range .Y}}goodbye{{end}}{{end}}",
    ok: NO_ERROR,
    result: "{{range .X}}\"hello\"{{range .Y}}\"goodbye\"{{end}}{{end}}",
}, ParseTest {
    name: "range with else",
    input: "{{range .X}}true{{else}}false{{end}}",
    ok: NO_ERROR,
    result: "{{range .X}}\"true\"{{else}}\"false\"{{end}}",
}, ParseTest {
    name: "range over pipeline",
    input: "{{range .X|.M}}true{{else}}false{{end}}",
    ok: NO_ERROR,
    result: "{{range .X | .M}}\"true\"{{else}}\"false\"{{end}}",
}, ParseTest { name: "range []int", input: "{{range .SI}}{{.}}{{end}}", ok: NO_ERROR, result: "{{range .SI}}{{.}}{{end}}" }, ParseTest {
    name: "range 1 var",
    input: "{{range $x := .SI}}{{.}}{{end}}",
    ok: NO_ERROR,
    result: "{{range $x := .SI}}{{.}}{{end}}",
}, ParseTest {
    name: "range 2 vars",
    input: "{{range $x, $y := .SI}}{{.}}{{end}}",
    ok: NO_ERROR,
    result: "{{range $x, $y := .SI}}{{.}}{{end}}",
}, ParseTest {
    name: "range with break",
    input: "{{range .SI}}{{.}}{{break}}{{end}}",
    ok: NO_ERROR,
    result: "{{range .SI}}{{.}}{{break}}{{end}}",
}, ParseTest {
    name: "range with continue",
    input: "{{range .SI}}{{.}}{{continue}}{{end}}",
    ok: NO_ERROR,
    result: "{{range .SI}}{{.}}{{continue}}{{end}}",
}, ParseTest {
    name: "constants",
    input: "{{range .SI 1 -3.2i true false 'a' nil}}{{end}}",
    ok: NO_ERROR,
    result: "{{range .SI 1 -3.2i true false 'a' nil}}{{end}}",
}, ParseTest { name: "template", input: "{{template `x`}}", ok: NO_ERROR, result: "{{template \"x\"}}" }, ParseTest { name: "template with arg", input: "{{template `x` .Y}}", ok: NO_ERROR, result: "{{template \"x\" .Y}}" }, ParseTest { name: "with", input: "{{with .X}}hello{{end}}", ok: NO_ERROR, result: "{{with .X}}\"hello\"{{end}}" }, ParseTest {
    name: "with with else",
    input: "{{with .X}}hello{{else}}goodbye{{end}}",
    ok: NO_ERROR,
    result: "{{with .X}}\"hello\"{{else}}\"goodbye\"{{end}}",
}, ParseTest {
    name: "with with else with",
    input: "{{with .X}}hello{{else with .Y}}goodbye{{end}}",
    ok: NO_ERROR,
    result: "{{with .X}}\"hello\"{{else}}{{with .Y}}\"goodbye\"{{end}}{{end}}",
}, ParseTest {
    name: "with else chain",
    input: "{{with .X}}X{{else with .Y}}Y{{else with .Z}}Z{{end}}",
    ok: NO_ERROR,
    result: "{{with .X}}\"X\"{{else}}{{with .Y}}\"Y\"{{else}}{{with .Z}}\"Z\"{{end}}{{end}}{{end}}",
}, ParseTest { name: "trim left", input: "x \r\n\t{{- 3}}", ok: NO_ERROR, result: "\"x\"{{3}}" }, ParseTest { name: "trim right", input: "{{3 -}}\n\n\ty", ok: NO_ERROR, result: "{{3}}\"y\"" }, ParseTest { name: "trim left and right", input: "x \r\n\t{{- 3 -}}\n\n\ty", ok: NO_ERROR, result: "\"x\"{{3}}\"y\"" }, ParseTest { name: "trim with extra spaces", input: "x\n{{-  3   -}}\ny", ok: NO_ERROR, result: "\"x\"{{3}}\"y\"" }, ParseTest { name: "comment trim left", input: "x \r\n\t{{- /* hi */}}", ok: NO_ERROR, result: "\"x\"" }, ParseTest { name: "comment trim right", input: "{{/* hi */ -}}\n\n\ty", ok: NO_ERROR, result: "\"y\"" }, ParseTest {
    name: "comment trim left and right",
    input: "x \r\n\t{{- /* */ -}}\n\n\ty",
    ok: NO_ERROR,
    result: "\"x\"\"y\"",
}, ParseTest {
    name: "block definition",
    input: "{{block \"foo\" .}}hello{{end}}",
    ok: NO_ERROR,
    result: "{{template \"foo\" .}}",
}, ParseTest { name: "newline in assignment", input: "{{ $x \n := \n 1 \n }}", ok: NO_ERROR, result: "{{$x := 1}}" }, ParseTest { name: "newline in empty action", input: "{{\n}}", ok: HAS_ERROR, result: "{{\n}}" }, ParseTest { name: "newline in pipeline", input: "{{\n\"x\"\n|\nprintf\n}}", ok: NO_ERROR, result: "{{\"x\" | printf}}" }, ParseTest { name: "newline in comment", input: "{{/*\nhello\n*/}}", ok: NO_ERROR, result: "" }, ParseTest { name: "newline in comment", input: "{{-\n/*\nhello\n*/\n-}}", ok: NO_ERROR, result: "" }, ParseTest {
    name: "spaces around continue",
    input: "{{range .SI}}{{.}}{{ continue }}{{end}}",
    ok: NO_ERROR,
    result: "{{range .SI}}{{.}}{{continue}}{{end}}",
}, ParseTest {
    name: "spaces around break",
    input: "{{range .SI}}{{.}}{{ break }}{{end}}",
    ok: NO_ERROR,
    result: "{{range .SI}}{{.}}{{break}}{{end}}",
}, ParseTest { name: "unclosed action", input: "hello{{range", ok: HAS_ERROR, result: "" }, ParseTest { name: "unmatched end", input: "{{end}}", ok: HAS_ERROR, result: "" }, ParseTest { name: "unmatched else", input: "{{else}}", ok: HAS_ERROR, result: "" }, ParseTest { name: "unmatched else after if", input: "{{if .X}}hello{{end}}{{else}}", ok: HAS_ERROR, result: "" }, ParseTest { name: "multiple else", input: "{{if .X}}1{{else}}2{{else}}3{{end}}", ok: HAS_ERROR, result: "" }, ParseTest { name: "missing end", input: "hello{{range .x}}", ok: HAS_ERROR, result: "" }, ParseTest { name: "missing end after else", input: "hello{{range .x}}{{else}}", ok: HAS_ERROR, result: "" }, ParseTest { name: "undefined function", input: "hello{{undefined}}", ok: HAS_ERROR, result: "" }, ParseTest { name: "undefined variable", input: "{{$x}}", ok: HAS_ERROR, result: "" }, ParseTest { name: "variable undefined after end", input: "{{with $x := 4}}{{end}}{{$x}}", ok: HAS_ERROR, result: "" }, ParseTest { name: "variable undefined in template", input: "{{template $v}}", ok: HAS_ERROR, result: "" }, ParseTest { name: "declare with field", input: "{{with $x.Y := 4}}{{end}}", ok: HAS_ERROR, result: "" }, ParseTest { name: "template with field ref", input: "{{template .X}}", ok: HAS_ERROR, result: "" }, ParseTest { name: "template with var", input: "{{template $v}}", ok: HAS_ERROR, result: "" }, ParseTest { name: "invalid punctuation", input: "{{printf 3, 4}}", ok: HAS_ERROR, result: "" }, ParseTest { name: "multidecl outside range", input: "{{with $v, $u := 3}}{{end}}", ok: HAS_ERROR, result: "" }, ParseTest { name: "too many decls in range", input: "{{range $u, $v, $w := 3}}{{end}}", ok: HAS_ERROR, result: "" }, ParseTest { name: "dot applied to parentheses", input: "{{printf (printf .).}}", ok: HAS_ERROR, result: "" }, ParseTest { name: "adjacent args", input: "{{printf 3`x`}}", ok: HAS_ERROR, result: "" }, ParseTest { name: "adjacent args with .", input: "{{printf `x`.}}", ok: HAS_ERROR, result: "" }, ParseTest { name: "extra end after if", input: "{{if .X}}a{{else if .Y}}b{{end}}{{end}}", ok: HAS_ERROR, result: "" }, ParseTest { name: "break outside range", input: "{{range .}}{{end}} {{break}}", ok: HAS_ERROR, result: "" }, ParseTest { name: "continue outside range", input: "{{range .}}{{end}} {{continue}}", ok: HAS_ERROR, result: "" }, ParseTest { name: "break in range else", input: "{{range .}}{{else}}{{break}}{{end}}", ok: HAS_ERROR, result: "" }, ParseTest { name: "continue in range else", input: "{{range .}}{{else}}{{continue}}{{end}}", ok: HAS_ERROR, result: "" }, ParseTest { name: "bug0a", input: "{{$x := 0}}{{$x}}", ok: NO_ERROR, result: "{{$x := 0}}{{$x}}" }, ParseTest { name: "bug0b", input: "{{$x += 1}}{{$x}}", ok: HAS_ERROR, result: "" }, ParseTest { name: "bug0c", input: "{{$x ! 2}}{{$x}}", ok: HAS_ERROR, result: "" }, ParseTest { name: "bug0d", input: "{{$x % 3}}{{$x}}", ok: HAS_ERROR, result: "" }, ParseTest { name: "bug0e", input: "{{range $x := $y := 3}}{{end}}", ok: HAS_ERROR, result: "" }, ParseTest { name: "bug1a", input: "{{$x:=.}}{{$x!2}}", ok: HAS_ERROR, result: "" }, ParseTest { name: "bug1b", input: "{{$x:=.}}{{$x+2}}", ok: HAS_ERROR, result: "" }, ParseTest { name: "bug1c", input: "{{$x:=.}}{{$x +2}}", ok: NO_ERROR, result: "{{$x := .}}{{$x +2}}" }, ParseTest {
    name: "bug2a",
    input: "{{range $x := 0}}{{$x}}{{end}}",
    ok: NO_ERROR,
    result: "{{range $x := 0}}{{$x}}{{end}}",
}, ParseTest {
    name: "bug2b",
    input: "{{range $x = 0}}{{$x}}{{end}}",
    ok: NO_ERROR,
    result: "{{range $x = 0}}{{$x}}{{end}}",
}, ParseTest { name: "dot after integer", input: "{{1.E}}", ok: HAS_ERROR, result: "" }, ParseTest { name: "dot after float", input: "{{0.1.E}}", ok: HAS_ERROR, result: "" }, ParseTest { name: "dot after boolean", input: "{{true.E}}", ok: HAS_ERROR, result: "" }, ParseTest { name: "dot after char", input: "{{'a'.any}}", ok: HAS_ERROR, result: "" }, ParseTest { name: "dot after string", input: "{{\"hello\".guys}}", ok: HAS_ERROR, result: "" }, ParseTest { name: "dot after dot", input: "{{..E}}", ok: HAS_ERROR, result: "" }, ParseTest { name: "dot after nil", input: "{{nil.E}}", ok: HAS_ERROR, result: "" }, ParseTest { name: "wrong pipeline dot", input: "{{12|.}}", ok: HAS_ERROR, result: "" }, ParseTest { name: "wrong pipeline number", input: "{{.|12|printf}}", ok: HAS_ERROR, result: "" }, ParseTest { name: "wrong pipeline string", input: "{{.|printf|\"error\"}}", ok: HAS_ERROR, result: "" }, ParseTest { name: "wrong pipeline char", input: "{{12|printf|'e'}}", ok: HAS_ERROR, result: "" }, ParseTest { name: "wrong pipeline boolean", input: "{{.|true}}", ok: HAS_ERROR, result: "" }, ParseTest { name: "wrong pipeline nil", input: "{{'c'|nil}}", ok: HAS_ERROR, result: "" }, ParseTest { name: "empty pipeline", input: "{{printf \"%d\" ( ) }}", ok: HAS_ERROR, result: "" }, ParseTest { name: "block definition", input: "{{block \"foo\"}}hello{{end}}", ok: HAS_ERROR, result: "" }, ParseTest { name: "paren nesting normal", input: "{{ (( 1 )) }}", ok: NO_ERROR, result: "{{((1))}}" }, ParseTest { name: "paren nesting at limit", input: "{{ ((( 1 ))) }}", ok: NO_ERROR, result: "{{(((1)))}}" }, ParseTest {
    name: "paren nesting exceeds limit",
    input: "{{ (((( 1 )))) }}",
    ok: HAS_ERROR,
    result: "template: test:1: max expression depth exceeded",
}, ParseTest {
    name: "paren nesting in pipeline",
    input: "{{ ((( 1 ))) | printf }}",
    ok: NO_ERROR,
    result: "{{(((1))) | printf}}",
}, ParseTest {
    name: "paren nesting in pipeline exceeds limit",
    input: "{{ (((( 1 )))) | printf }}",
    ok: HAS_ERROR,
    result: "template: test:1: max expression depth exceeded",
}, ParseTest {
    name: "paren nesting with other constructs",
    input: "{{ if ((( true ))) }}YES{{ end }}",
    ok: NO_ERROR,
    result: "{{if (((true)))}}\"YES\"{{end}}",
}, ParseTest {
    name: "paren nesting with other constructs exceeds limit",
    input: "{{ if (((( true )))) }}YES{{ end }}",
    ok: HAS_ERROR,
    result: "template: test:1: max expression depth exceeded",
}]

let builtins = { "printf": fmt::sprintf, "contains": strings::contains }

function test_parse_inner(do_copy: boolean, mutable t: &testing::T) {
    text_format = "%q"
    defer function() {
        text_format = "%s"
    }()
    for test in parse_tests {
        let (mutable tmpl, err) = new(test.name).parse(test.input, "", "", ({string: &Tree})::new(), builtins)
        when {
            err == nil and not test.ok => {
                t.common.errorf("%q: expected error; got none", test.name)
                continue
            }
            err != nil and test.ok => {
                t.common.errorf("%q: unexpected error: %v", test.name, err)
                continue
            }
            err != nil and not test.ok => {
                if *debug {
                    fmt::printf("%s: %s\n\t%s\n", test.name, test.input, err)
                }
                continue
            }
        }
        let mutable result: string = ""
        if do_copy {
            result = tmpl.root.copy().string()
        } else {
            result = tmpl.root.string()
        }
        if result != test.result {
            t.common.errorf("%s=(%q): got\n\t%v\nexpected\n\t%v", test.name, test.input, result, test.result)
        }
    }
}

export function test_parse(t: &testing::T) {
    test_parse_inner(false, t)
}

// Same as TestParse, but we copy the node first
export function test_parse_copy(t: &testing::T) {
    test_parse_inner(true, t)
}

export function test_parse_with_comments(mutable t: &testing::T) {
    text_format = "%q"
    defer function() {
        text_format = "%s"
    }()
    let tests: [ParseTest; 4] = [ParseTest { name: "comment", input: "{{/*\n\n\n*/}}", ok: NO_ERROR, result: "{{/*\n\n\n*/}}" }, ParseTest { name: "comment trim left", input: "x \r\n\t{{- /* hi */}}", ok: NO_ERROR, result: "\"x\"{{/* hi */}}" }, ParseTest { name: "comment trim right", input: "{{/* hi */ -}}\n\n\ty", ok: NO_ERROR, result: "{{/* hi */}}\"y\"" }, ParseTest {
        name: "comment trim left and right",
        input: "x \r\n\t{{- /* */ -}}\n\n\ty",
        ok: NO_ERROR,
        result: "\"x\"{{/* */}}\"y\"",
    }]
    for test in tests {
        t.run(test.name, function(mutable t: &testing::T) {
            let mutable tr = new(test.name)
            tr.mode = PARSE_COMMENTS
            let (mutable tmpl, err) = tr.parse(test.input, "", "", ({string: &Tree})::new())
            if err != nil {
                t.common.errorf("%q: expected error; got none", test.name)
            }
            {
                let result = tmpl.root.string()
                if result != test.result {
                    t.common.errorf("%s=(%q): got\n\t%v\nexpected\n\t%v", test.name, test.input, result, test.result)
                }
            }
        })
    }
}

export function test_delims_string_roundtrip(mutable t: &testing::T) {
    const LEFT = "[["
    const RIGHT = "]]"
    for input in [
        "[[.X]]", "[[/* a comment */]]", "[[if .X]]y[[else]]z[[end]]",
        "[[range .X]][[break]][[continue]][[end]]", "[[with .X]]y[[end]]", "[[template \"name\" .]]"
    ] {
        let mutable tr = new("test")
        tr.mode = PARSE_COMMENTS
        let (mutable tmpl, err) = tr.parse(input, LEFT, RIGHT, ({string: &Tree})::new())
        if err != nil {
            t.common.errorf("%q: unexpected parse error: %v", input, err)
            continue
        }
        {
            let got = tmpl.root.string()
            if got != input {
                t.common.errorf("got\n\t%q\nexpected\n\t%q", got, input)
            }
        }
    }
}

export function test_keywords_and_funcs(mutable t: &testing::T) {
    text_format = "%q"
    defer function() {
        text_format = "%s"
    }()
    let inp = "{{range .X}}{{break 20}}{{end}}"
    {
        let funcs_with_keyword_func = { "break": function(in: any) -> any {
            return in
        } }
        let (tmpl, err) = new("").parse(inp, "", "", ({string: &Tree})::new(), funcs_with_keyword_func)
        if err != nil or tmpl == nil {
            t.common.errorf("with break func: unexpected error: %v", err)
        }
    }
    {
        let (tmpl, err) = new("").parse(inp, "", "", ({string: &Tree})::new(), ({string: any})::new())
        if err == nil or tmpl != nil {
            t.common.errorf("without break func: expected error; got none")
        }
    }
}

export function test_skip_func_check(mutable t: &testing::T) {
    let old_text_format = text_format
    text_format = "%q"
    defer function() {
        text_format = old_text_format
    }()
    let mutable tr = new("skip func check")
    tr.mode = SKIP_FUNC_CHECK
    let (mutable tmpl, err) = tr.parse("{{fn 1 2}}", "", "", ({string: &Tree})::new())
    if err != nil {
        t.common.fatalf("unexpected error: %v", err)
    }
    let expected = "{{fn 1 2}}"
    {
        let result = tmpl.root.string()
        if result != expected {
            t.common.errorf("got\n\t%v\nexpected\n\t%v", result, expected)
        }
    }
}

struct IsEmptyTest {
    name: string,
    input: string,
    empty: boolean,
}

let is_empty_tests: [IsEmptyTest] = [
    IsEmptyTest { name: "empty", input: "", empty: true },
    IsEmptyTest { name: "nonempty", input: "hello", empty: false },
    IsEmptyTest { name: "spaces only", input: " \t\n \t\n", empty: true },
    IsEmptyTest { name: "comment only", input: "{{/* comment */}}", empty: true },
    IsEmptyTest { name: "definition", input: "{{define \"x\"}}something{{end}}", empty: true },
    IsEmptyTest { name: "definitions and space", input: "{{define `x`}}something{{end}}\n\n{{define `y`}}something{{end}}\n\n", empty: true },
    IsEmptyTest { name: "definitions and text", input: "{{define `x`}}something{{end}}\nx\n{{define `y`}}something{{end}}\ny\n", empty: false },
    IsEmptyTest { name: "definition and action", input: "{{define `x`}}something{{end}}{{if 3}}foo{{end}}", empty: false }
]

export function test_is_empty(mutable t: &testing::T) {
    if not is_empty_tree(nil) {
        t.common.errorf("nil tree is not empty")
    }
    for test in is_empty_tests {
        let (tree, err) = new("root").parse(test.input, "", "", ({string: &Tree})::new(), nil)
        if err != nil {
            t.common.errorf("%q: unexpected error: %v", test.name, err)
            continue
        }
        {
            let empty = is_empty_tree(tree.root)
            if empty != test.empty {
                t.common.errorf("%q: expected %t got %t", test.name, test.empty, empty)
            }
        }
    }
}

export function test_error_context_with_tree_copy(mutable t: &testing::T) {
    let (mutable tree, err) = new("root").parse("{{if true}}{{end}}", "", "", ({string: &Tree})::new(), nil)
    if err != nil {
        t.common.fatalf("unexpected tree parse failure: %v", err)
    }
    let mutable tree_copy = tree.copy()
    let (want_location, want_context) = tree.error_context(tree.root.nodes[0])
    let (got_location, got_context) = tree_copy.error_context(tree_copy.root.nodes[0])
    if want_location != got_location {
        t.common.errorf("wrong error location want %q got %q", want_location, got_location)
    }
    if want_context != got_context {
        t.common.errorf("wrong error location want %q got %q", want_context, got_context)
    }
}

// All failures, and the result is a string that must appear in the error message.
let error_tests: [ParseTest] = [ParseTest { name: "unclosed1", input: "line1\n{{", ok: HAS_ERROR, result: "unclosed1:2: unclosed action" }, ParseTest {
    name: "unclosed2",
    input: "line1\n{{define `x`}}line2\n{{",
    ok: HAS_ERROR,
    result: "unclosed2:3: unclosed action",
}, ParseTest {
    name: "unclosed3",
    input: "line1\n{{\"x\"\n\"y\"\n",
    ok: HAS_ERROR,
    result: "unclosed3:4: unclosed action started at unclosed3:2",
}, ParseTest {
    name: "unclosed4",
    input: "{{\n\n\n\n\n",
    ok: HAS_ERROR,
    result: "unclosed4:6: unclosed action started at unclosed4:1",
}, ParseTest { name: "var1", input: "line1\n{{\nx\n}}", ok: HAS_ERROR, result: "var1:3: function \"x\" not defined" }, ParseTest { name: "function", input: "{{foo}}", ok: HAS_ERROR, result: "function \"foo\" not defined" }, ParseTest { name: "comment1", input: "{{/*}}", ok: HAS_ERROR, result: "comment1:1: unclosed comment" }, ParseTest { name: "comment2", input: "{{/*\nhello\n}}", ok: HAS_ERROR, result: "comment2:1: unclosed comment" }, ParseTest { name: "lparen", input: "{{.X (1 2 3}}", ok: HAS_ERROR, result: "unclosed left paren" }, ParseTest { name: "rparen", input: "{{.X 1 2 3 ) }}", ok: HAS_ERROR, result: "unexpected right paren" }, ParseTest { name: "rparen2", input: "{{(.X 1 2 3", ok: HAS_ERROR, result: "unclosed action" }, ParseTest { name: "space", input: "{{`x`3}}", ok: HAS_ERROR, result: "in operand" }, ParseTest { name: "idchar", input: "{{a#}}", ok: HAS_ERROR, result: "'#'" }, ParseTest { name: "charconst", input: "{{'a}}", ok: HAS_ERROR, result: "unterminated character constant" }, ParseTest { name: "stringconst", input: "{{\"a}}", ok: HAS_ERROR, result: "unterminated quoted string" }, ParseTest { name: "rawstringconst", input: "{{`a}}", ok: HAS_ERROR, result: "unterminated raw quoted string" }, ParseTest { name: "number", input: "{{0xi}}", ok: HAS_ERROR, result: "number syntax" }, ParseTest {
    name: "multidefine",
    input: "{{define `a`}}a{{end}}{{define `a`}}b{{end}}",
    ok: HAS_ERROR,
    result: "multiple definition of template",
}, ParseTest { name: "eof", input: "{{range .X}}", ok: HAS_ERROR, result: "unexpected EOF" }, ParseTest {
    name: "variable",
    input: "{{$x := 23}}{{with $x.y := 3}}{{$x 23}}{{end}}",
    ok: HAS_ERROR,
    result: "unexpected \":=\"",
}, ParseTest { name: "multidecl", input: "{{$a,$b,$c := 23}}", ok: HAS_ERROR, result: "too many declarations" }, ParseTest { name: "undefvar", input: "{{$a}}", ok: HAS_ERROR, result: "undefined variable" }, ParseTest { name: "wrongdot", input: "{{true.any}}", ok: HAS_ERROR, result: "unexpected . after term" }, ParseTest { name: "wrongpipeline", input: "{{12|false}}", ok: HAS_ERROR, result: "non executable command in pipeline" }, ParseTest {
    name: "emptypipeline",
    input: "{{ ( ) }}",
    ok: HAS_ERROR,
    result: "missing value for parenthesized pipeline",
}, ParseTest {
    name: "multilinerawstring",
    input: "{{ $v := `\n` }} {{",
    ok: HAS_ERROR,
    result: "multilinerawstring:2: unclosed action",
}, ParseTest { name: "rangeundefvar", input: "{{range $k}}{{end}}", ok: HAS_ERROR, result: "undefined variable" }, ParseTest { name: "rangeundefvars", input: "{{range $k, $v}}{{end}}", ok: HAS_ERROR, result: "undefined variable" }, ParseTest {
    name: "rangemissingvalue1",
    input: "{{range $k,}}{{end}}",
    ok: HAS_ERROR,
    result: "missing value for range",
}, ParseTest {
    name: "rangemissingvalue2",
    input: "{{range $k, $v := }}{{end}}",
    ok: HAS_ERROR,
    result: "missing value for range",
}, ParseTest {
    name: "rangenotvariable1",
    input: "{{range $k, .}}{{end}}",
    ok: HAS_ERROR,
    result: "range can only initialize variables",
}, ParseTest {
    name: "rangenotvariable2",
    input: "{{range $k, 123 := .}}{{end}}",
    ok: HAS_ERROR,
    result: "range can only initialize variables",
}]

export function test_errors(mutable t: &testing::T) {
    for test in error_tests {
        t.run(test.name, function(mutable t: &testing::T) {
            let (_, err) = new(test.name).parse(test.input, "", "", ({string: &Tree})::new())
            if err == nil {
                t.common.fatalf("expected error %q, got nil", test.result)
            }
            if not strings::contains(err.error(), test.result) {
                t.common.fatalf("error %q does not contain %q", err, test.result)
            }
        })
    }
}

export function test_block(mutable t: &testing::T) {
    const INPUT = "a{{block \"inner\" .}}bar{{.}}baz{{end}}b"
    const OUTER = "a{{template \"inner\" .}}b"
    const INNER = "bar{{.}}baz"
    let tree_set = ({string: &Tree})::new()
    let (mutable tmpl, err) = new("outer").parse(INPUT, "", "", tree_set, nil)
    if err != nil {
        t.common.fatal(err)
    }
    {
        let g = tmpl.root.string()
        let w = OUTER
        if g != w {
            t.common.errorf("outer template = %q, want %q", g, w)
        }
    }
    let mutable in_tmpl = tree_set["inner"]
    if in_tmpl == nil {
        t.common.fatal("block did not define template")
    }
    {
        let g = in_tmpl.root.string()
        let w = INNER
        if g != w {
            t.common.errorf("inner template = %q, want %q", g, w)
        }
    }
}

export function test_line_num(mutable t: &testing::T) {
    // const count = 100
    const COUNT = 3
    let text = strings::repeat("{{printf 1234}}\n", COUNT)
    let (tree, err) = new("bench").parse(text, "", "", ({string: &Tree})::new(), builtins)
    if err != nil {
        t.common.fatal(err)
    }
    let nodes = tree.root.nodes
    {
        let mutable i = 0
        while i < nodes.length() {
            let line = 1 + i / 2
            let action = assert_as<&ActionNode>(nodes[i])
            if action.line != line {
                t.common.errorf("line %d: action is line %d", line, action.line)
            }
            let pipe = action.pipe
            if pipe.line != line {
                t.common.errorf("line %d: pipe is line %d", line, pipe.line)
            }
            i += 2
        }
    }
}

export function benchmark_parse_large(mutable b: &testing::B) {
    let text = strings::repeat("{{1234}}\n", 10000)
    {
        let mutable i = 0
        while i < b.n {
            let (_, err) = new("bench").parse(text, "", "", ({string: &Tree})::new(), builtins)
            if err != nil {
                b.common.fatal(err)
            }
            i += 1
        }
    }
}

let mutable sinkv: string = ""

let mutable sinkl: string = ""

export function benchmark_variable_string(mutable b: &testing::B) {
    let mutable v = &VariableNode { ident: ["$", "A", "BB", "CCC", "THIS_IS_THE_VARIABLE_BEING_PROCESSED"] }
    b.reset_timer()
    b.report_allocs()
    {
        let mutable i = 0
        while i < b.n {
            sinkv = v.string()
            i += 1
        }
    }
    if sinkv == "" {
        b.common.fatal("Benchmark was not run")
    }
}

export function benchmark_list_string(mutable b: &testing::B) {
    let text = "\n{{(printf .Field1.Field2.Field3).Value}}\n{{$x := (printf .Field1.Field2.Field3).Value}}\n{{$y := (printf $x.Field1.Field2.Field3).Value}}\n{{$z := $y.Field1.Field2.Field3}}\n{{if contains $y $z}}\n\t{{printf \"%q\" $y}}\n{{else}}\n\t{{printf \"%q\" $x}}\n{{end}}\n{{with $z.Field1 | contains \"boring\"}}\n\t{{printf \"%q\" . | printf \"%s\"}}\n{{else}}\n\t{{printf \"%d %d %d\" 11 11 11}}\n\t{{printf \"%d %d %s\" 22 22 $x.Field1.Field2.Field3 | printf \"%s\"}}\n\t{{printf \"%v\" (contains $z.Field1.Field2 $y)}}\n{{end}}\n"
    let (mutable tree, err) = new("bench").parse(text, "", "", ({string: &Tree})::new(), builtins)
    if err != nil {
        b.common.fatal(err)
    }
    b.reset_timer()
    b.report_allocs()
    {
        let mutable i = 0
        while i < b.n {
            sinkl = tree.root.string()
            i += 1
        }
    }
    if sinkl == "" {
        b.common.fatal("Benchmark was not run")
    }
}
