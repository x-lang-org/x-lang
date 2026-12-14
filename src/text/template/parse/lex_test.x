// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/text/template/parse/lex_test.go
module parse

import fmt
import testing

// Make the types prettyprint.
let item_name = {
    ITEM_ERROR: "error",
    ITEM_BOOL: "bool",
    ITEM_CHAR: "char",
    ITEM_CHAR_CONSTANT: "charconst",
    ITEM_COMMENT: "comment",
    ITEM_COMPLEX: "complex",
    ITEM_DECLARE: ":=",
    ITEM_EOF: "EOF",
    ITEM_FIELD: "field",
    ITEM_IDENTIFIER: "identifier",
    ITEM_LEFT_DELIM: "left delim",
    ITEM_LEFT_PAREN: "(",
    ITEM_NUMBER: "number",
    ITEM_PIPE: "pipe",
    ITEM_RAW_STRING: "raw string",
    ITEM_RIGHT_DELIM: "right delim",
    ITEM_RIGHT_PAREN: ")",
    ITEM_SPACE: "space",
    ITEM_STRING: "string",
    ITEM_VARIABLE: "variable",
    ITEM_DOT: ".",
    ITEM_BLOCK: "block",
    ITEM_BREAK: "break",
    ITEM_CONTINUE: "continue",
    ITEM_DEFINE: "define",
    ITEM_ELSE: "else",
    ITEM_IF: "if",
    ITEM_END: "end",
    ITEM_NIL: "nil",
    ITEM_RANGE: "range",
    ITEM_TEMPLATE: "template",
    ITEM_WITH: "with",
}

export function (i: ItemType).string() -> string {
    let s = item_name[i]
    if s == "" {
        return fmt::sprintf("item%d", i as integer)
    }
    return s
}

struct LexTest {
    name: string,
    input: string,
    items: [Item],
}

function mk_item(typ: ItemType, text: string) -> Item {
    return Item { typ: typ, val: text }
}

let t_dot = mk_item(ITEM_DOT, ".")

let t_block = mk_item(ITEM_BLOCK, "block")

let t_eof = mk_item(ITEM_EOF, "")

let t_for = mk_item(ITEM_IDENTIFIER, "for")

let t_left = mk_item(ITEM_LEFT_DELIM, "{{")

let t_lpar = mk_item(ITEM_LEFT_PAREN, "(")

let t_pipe = mk_item(ITEM_PIPE, "|")

let t_quote = mk_item(ITEM_STRING, "\"abc \\n\\t\\\" \"")

let t_range = mk_item(ITEM_RANGE, "range")

let t_right = mk_item(ITEM_RIGHT_DELIM, "}}")

let t_rpar = mk_item(ITEM_RIGHT_PAREN, ")")

let t_space = mk_item(ITEM_SPACE, " ")

let raw = "`" + "abc\\n\\t\\\" " + "`"

let raw_nl = "`now is{{\n}}the time`"

let t_raw_quote = mk_item(ITEM_RAW_STRING, raw)

let t_raw_quote_nl = mk_item(ITEM_RAW_STRING, raw_nl)

let lex_tests: [LexTest] = [LexTest { name: "empty", input: "", items: [t_eof] }, LexTest { name: "spaces", input: " \t\n", items: [mk_item(ITEM_TEXT, " \t\n"), t_eof] }, LexTest { name: "text", input: "now is the time", items: [mk_item(ITEM_TEXT, "now is the time"), t_eof] }, LexTest { name: "text with comment", input: "hello-{{/* this is a comment */}}-world", items: [mk_item(ITEM_TEXT, "hello-"), mk_item(ITEM_COMMENT, "/* this is a comment */"), mk_item(ITEM_TEXT, "-world"), t_eof] }, LexTest { name: "punctuation", input: "{{,@% }}", items: [
    t_left, mk_item(ITEM_CHAR, ","), mk_item(ITEM_CHAR, "@"), mk_item(ITEM_CHAR, "%"), t_space,
    t_right, t_eof
] }, LexTest { name: "parens", input: "{{((3))}}", items: [t_left, t_lpar, t_lpar, mk_item(ITEM_NUMBER, "3"), t_rpar, t_rpar, t_right, t_eof] }, LexTest { name: "empty action", input: "{{}}", items: [t_left, t_right, t_eof] }, LexTest { name: "for", input: "{{for}}", items: [t_left, t_for, t_right, t_eof] }, LexTest { name: "block", input: "{{block \"foo\" .}}", items: [t_left, t_block, t_space, mk_item(ITEM_STRING, "\"foo\""), t_space, t_dot, t_right, t_eof] }, LexTest { name: "quote", input: "{{\"abc \\n\\t\\\" \"}}", items: [t_left, t_quote, t_right, t_eof] }, LexTest { name: "raw quote", input: "{{" + raw + "}}", items: [t_left, t_raw_quote, t_right, t_eof] }, LexTest { name: "raw quote with newline", input: "{{" + raw_nl + "}}", items: [t_left, t_raw_quote_nl, t_right, t_eof] }, LexTest { name: "numbers", input: "{{1 02 0x14 0X14 -7.2i 1e3 1E3 +1.2e-4 4.2i 1+2i 1_2 0x1.e_fp4 0X1.E_FP4}}", items: [
    t_left, mk_item(ITEM_NUMBER, "1"), t_space, mk_item(ITEM_NUMBER, "02"), t_space,
    mk_item(ITEM_NUMBER, "0x14"), t_space, mk_item(ITEM_NUMBER, "0X14"), t_space,
    mk_item(ITEM_NUMBER, "-7.2i"), t_space, mk_item(ITEM_NUMBER, "1e3"), t_space,
    mk_item(ITEM_NUMBER, "1E3"), t_space, mk_item(ITEM_NUMBER, "+1.2e-4"), t_space,
    mk_item(ITEM_NUMBER, "4.2i"), t_space, mk_item(ITEM_COMPLEX, "1+2i"), t_space,
    mk_item(ITEM_NUMBER, "1_2"), t_space, mk_item(ITEM_NUMBER, "0x1.e_fp4"), t_space,
    mk_item(ITEM_NUMBER, "0X1.E_FP4"), t_right, t_eof
] }, LexTest { name: "characters", input: "{{'a' '\\n' '\\'' '\\\\' '\\u00FF' '\\xFF' '本'}}", items: [
    t_left, mk_item(ITEM_CHAR_CONSTANT, "'a'"), t_space, mk_item(ITEM_CHAR_CONSTANT, "'\\n'"),
    t_space, mk_item(ITEM_CHAR_CONSTANT, "'\\''"), t_space,
    mk_item(ITEM_CHAR_CONSTANT, "'\\\\'"), t_space, mk_item(ITEM_CHAR_CONSTANT, "'\\u00FF'"),
    t_space, mk_item(ITEM_CHAR_CONSTANT, "'\\xFF'"), t_space,
    mk_item(ITEM_CHAR_CONSTANT, "'本'"), t_right, t_eof
] }, LexTest { name: "bools", input: "{{true false}}", items: [t_left, mk_item(ITEM_BOOL, "true"), t_space, mk_item(ITEM_BOOL, "false"), t_right, t_eof] }, LexTest { name: "dot", input: "{{.}}", items: [t_left, t_dot, t_right, t_eof] }, LexTest { name: "nil", input: "{{nil}}", items: [t_left, mk_item(ITEM_NIL, "nil"), t_right, t_eof] }, LexTest { name: "dots", input: "{{.x . .2 .x.y.z}}", items: [
    t_left, mk_item(ITEM_FIELD, ".x"), t_space, t_dot, t_space, mk_item(ITEM_NUMBER, ".2"),
    t_space, mk_item(ITEM_FIELD, ".x"), mk_item(ITEM_FIELD, ".y"), mk_item(ITEM_FIELD, ".z"),
    t_right, t_eof
] }, LexTest { name: "keywords", input: "{{range if else end with}}", items: [
    t_left, mk_item(ITEM_RANGE, "range"), t_space, mk_item(ITEM_IF, "if"), t_space,
    mk_item(ITEM_ELSE, "else"), t_space, mk_item(ITEM_END, "end"), t_space,
    mk_item(ITEM_WITH, "with"), t_right, t_eof
] }, LexTest { name: "variables", input: "{{$c := printf $ $hello $23 $ $var.Field .Method}}", items: [
    t_left, mk_item(ITEM_VARIABLE, "$c"), t_space, mk_item(ITEM_DECLARE, ":="), t_space,
    mk_item(ITEM_IDENTIFIER, "printf"), t_space, mk_item(ITEM_VARIABLE, "$"), t_space,
    mk_item(ITEM_VARIABLE, "$hello"), t_space, mk_item(ITEM_VARIABLE, "$23"), t_space,
    mk_item(ITEM_VARIABLE, "$"), t_space, mk_item(ITEM_VARIABLE, "$var"),
    mk_item(ITEM_FIELD, ".Field"), t_space, mk_item(ITEM_FIELD, ".Method"), t_right, t_eof
] }, LexTest { name: "variable invocation", input: "{{$x 23}}", items: [t_left, mk_item(ITEM_VARIABLE, "$x"), t_space, mk_item(ITEM_NUMBER, "23"), t_right, t_eof] }, LexTest { name: "pipeline", input: "intro {{echo hi 1.2 |noargs|args 1 \"hi\"}} outro", items: [
    mk_item(ITEM_TEXT, "intro "), t_left, mk_item(ITEM_IDENTIFIER, "echo"), t_space,
    mk_item(ITEM_IDENTIFIER, "hi"), t_space, mk_item(ITEM_NUMBER, "1.2"), t_space, t_pipe,
    mk_item(ITEM_IDENTIFIER, "noargs"), t_pipe, mk_item(ITEM_IDENTIFIER, "args"), t_space,
    mk_item(ITEM_NUMBER, "1"), t_space, mk_item(ITEM_STRING, "\"hi\""), t_right,
    mk_item(ITEM_TEXT, " outro"), t_eof
] }, LexTest { name: "declaration", input: "{{$v := 3}}", items: [
    t_left, mk_item(ITEM_VARIABLE, "$v"), t_space, mk_item(ITEM_DECLARE, ":="), t_space,
    mk_item(ITEM_NUMBER, "3"), t_right, t_eof
] }, LexTest { name: "2 declarations", input: "{{$v , $w := 3}}", items: [
    t_left, mk_item(ITEM_VARIABLE, "$v"), t_space, mk_item(ITEM_CHAR, ","), t_space,
    mk_item(ITEM_VARIABLE, "$w"), t_space, mk_item(ITEM_DECLARE, ":="), t_space,
    mk_item(ITEM_NUMBER, "3"), t_right, t_eof
] }, LexTest { name: "field of parenthesized expression", input: "{{(.X).Y}}", items: [t_left, t_lpar, mk_item(ITEM_FIELD, ".X"), t_rpar, mk_item(ITEM_FIELD, ".Y"), t_right, t_eof] }, LexTest { name: "trimming spaces before and after", input: "hello- {{- 3 -}} -world", items: [
    mk_item(ITEM_TEXT, "hello-"), t_left, mk_item(ITEM_NUMBER, "3"), t_right,
    mk_item(ITEM_TEXT, "-world"), t_eof
] }, LexTest { name: "trimming spaces before and after comment", input: "hello- {{- /* hello */ -}} -world", items: [mk_item(ITEM_TEXT, "hello-"), mk_item(ITEM_COMMENT, "/* hello */"), mk_item(ITEM_TEXT, "-world"), t_eof] }, LexTest { name: "badchar", input: "#{{\x01}}", items: [mk_item(ITEM_TEXT, "#"), t_left, mk_item(ITEM_ERROR, "unrecognized character in action: U+0001")] }, LexTest { name: "unclosed action", input: "{{", items: [t_left, mk_item(ITEM_ERROR, "unclosed action")] }, LexTest { name: "EOF in action", input: "{{range", items: [t_left, t_range, mk_item(ITEM_ERROR, "unclosed action")] }, LexTest { name: "unclosed quote", input: "{{\"\n\"}}", items: [t_left, mk_item(ITEM_ERROR, "unterminated quoted string")] }, LexTest { name: "unclosed raw quote", input: "{{`xx}}", items: [t_left, mk_item(ITEM_ERROR, "unterminated raw quoted string")] }, LexTest { name: "unclosed char constant", input: "{{'\n}}", items: [t_left, mk_item(ITEM_ERROR, "unterminated character constant")] }, LexTest { name: "bad number", input: "{{3k}}", items: [t_left, mk_item(ITEM_ERROR, "bad number syntax: \"3k\"")] }, LexTest { name: "unclosed paren", input: "{{(3}}", items: [t_left, t_lpar, mk_item(ITEM_NUMBER, "3"), mk_item(ITEM_ERROR, "unclosed left paren")] }, LexTest { name: "extra right paren", input: "{{3)}}", items: [t_left, mk_item(ITEM_NUMBER, "3"), mk_item(ITEM_ERROR, "unexpected right paren")] }, LexTest { name: "long pipeline deadlock", input: "{{|||||}}", items: [t_left, t_pipe, t_pipe, t_pipe, t_pipe, t_pipe, t_right, t_eof] }, LexTest { name: "text with bad comment", input: "hello-{{/*/}}-world", items: [mk_item(ITEM_TEXT, "hello-"), mk_item(ITEM_ERROR, "unclosed comment")] }, LexTest { name: "text with comment close separated from delim", input: "hello-{{/* */ }}-world", items: [mk_item(ITEM_TEXT, "hello-"), mk_item(ITEM_ERROR, "comment ends before closing delimiter")] }, LexTest { name: "unmatched right delimiter", input: "hello-{.}}-world", items: [mk_item(ITEM_TEXT, "hello-{.}}-world"), t_eof] }]

// collect gathers the emitted items into a slice.
function collect(t: &LexTest, left: string, right: string) -> [Item] {
    let mutable items: [Item] = nil
    let mutable l = lex(t.name, t.input, left, right)
    l.options = LexOptions { emit_comment: true, break_ok: true, continue_ok: true }
    loop {
        let item = l.next_item()
        items = items.appending(item)
        if item.typ == ITEM_EOF or item.typ == ITEM_ERROR {
            break
        }
    }
    return items
}

function equal(i1: [Item], i2: [Item], check_pos: boolean) -> boolean {
    if i1.length() != i2.length() {
        return false
    }
    for k in 0..<i1.length() {
        if i1[k].typ != i2[k].typ {
            return false
        }
        if i1[k].val != i2[k].val {
            return false
        }
        if check_pos and i1[k].pos != i2[k].pos {
            return false
        }
        if check_pos and i1[k].line != i2[k].line {
            return false
        }
    }
    return true
}

export function test_lex(mutable t: &testing::T) {
    for test in lex_tests {
        let items = collect(&test, "", "")
        if not equal(items, test.items, false) {
            t.common.errorf("%s: got\n\t%+v\nexpected\n\t%v", test.name, items, test.items)
            return
        }
        t.common.log(test.name, "OK")
    }
}

// Some easy cases from above, but with delimiters $$ and @@
let lex_delim_tests: [LexTest] = [LexTest { name: "punctuation", input: "$$,@%{{}}@@", items: [
    t_left_delim, mk_item(ITEM_CHAR, ","), mk_item(ITEM_CHAR, "@"), mk_item(ITEM_CHAR, "%"),
    mk_item(ITEM_CHAR, "{"), mk_item(ITEM_CHAR, "{"), mk_item(ITEM_CHAR, "}"),
    mk_item(ITEM_CHAR, "}"), t_right_delim, t_eof
] }, LexTest { name: "empty action", input: "$$@@", items: [t_left_delim, t_right_delim, t_eof] }, LexTest { name: "for", input: "$$for@@", items: [t_left_delim, t_for, t_right_delim, t_eof] }, LexTest { name: "quote", input: "$$\"abc \\n\\t\\\" \"@@", items: [t_left_delim, t_quote, t_right_delim, t_eof] }, LexTest { name: "raw quote", input: "$$" + raw + "@@", items: [t_left_delim, t_raw_quote, t_right_delim, t_eof] }]

let t_left_delim = mk_item(ITEM_LEFT_DELIM, "$$")

let t_right_delim = mk_item(ITEM_RIGHT_DELIM, "@@")

export function test_delims(mutable t: &testing::T) {
    for test in lex_delim_tests {
        let items = collect(&test, "$$", "@@")
        if not equal(items, test.items, false) {
            t.common.errorf("%s: got\n\t%v\nexpected\n\t%v", test.name, items, test.items)
        }
    }
}

export function test_delims_alpha_numeric(mutable t: &testing::T) {
    let mutable test = LexTest { name: "right delimiter with alphanumeric start", input: "{{hub .host hub}}", items: [
        mk_item(ITEM_LEFT_DELIM, "{{hub"), mk_item(ITEM_SPACE, " "), mk_item(ITEM_FIELD, ".host"),
        mk_item(ITEM_SPACE, " "), mk_item(ITEM_RIGHT_DELIM, "hub}}"), t_eof
    ] }
    let items = collect(&test, "{{hub", "hub}}")
    if not equal(items, test.items, false) {
        t.common.errorf("%s: got\n\t%v\nexpected\n\t%v", test.name, items, test.items)
    }
}

export function test_delims_and_markers(mutable t: &testing::T) {
    let mutable test = LexTest { name: "delims that look like markers", input: "{{- .x -}} {{- - .x - -}}", items: [
        mk_item(ITEM_LEFT_DELIM, "{{- "), mk_item(ITEM_FIELD, ".x"),
        mk_item(ITEM_RIGHT_DELIM, " -}}"), mk_item(ITEM_LEFT_DELIM, "{{- "),
        mk_item(ITEM_FIELD, ".x"), mk_item(ITEM_RIGHT_DELIM, " -}}"), t_eof
    ] }
    let items = collect(&test, "{{- ", " -}}")
    if not equal(items, test.items, false) {
        t.common.errorf("%s: got\n\t%v\nexpected\n\t%v", test.name, items, test.items)
    }
}

let lex_pos_tests: [LexTest] = [LexTest { name: "empty", input: "", items: [Item { typ: ITEM_EOF, pos: 0, val: "", line: 1 }] }, LexTest { name: "punctuation", input: "{{,@%#}}", items: [
    Item { typ: ITEM_LEFT_DELIM, pos: 0, val: "{{", line: 1 },
    Item { typ: ITEM_CHAR, pos: 2, val: ",", line: 1 },
    Item { typ: ITEM_CHAR, pos: 3, val: "@", line: 1 },
    Item { typ: ITEM_CHAR, pos: 4, val: "%", line: 1 },
    Item { typ: ITEM_CHAR, pos: 5, val: "#", line: 1 },
    Item { typ: ITEM_RIGHT_DELIM, pos: 6, val: "}}", line: 1 },
    Item { typ: ITEM_EOF, pos: 8, val: "", line: 1 }
] }, LexTest { name: "sample", input: "0123{{hello}}xyz", items: [
    Item { typ: ITEM_TEXT, pos: 0, val: "0123", line: 1 },
    Item { typ: ITEM_LEFT_DELIM, pos: 4, val: "{{", line: 1 },
    Item { typ: ITEM_IDENTIFIER, pos: 6, val: "hello", line: 1 },
    Item { typ: ITEM_RIGHT_DELIM, pos: 11, val: "}}", line: 1 },
    Item { typ: ITEM_TEXT, pos: 13, val: "xyz", line: 1 },
    Item { typ: ITEM_EOF, pos: 16, val: "", line: 1 }
] }, LexTest { name: "trimafter", input: "{{x -}}\n{{y}}", items: [
    Item { typ: ITEM_LEFT_DELIM, pos: 0, val: "{{", line: 1 },
    Item { typ: ITEM_IDENTIFIER, pos: 2, val: "x", line: 1 },
    Item { typ: ITEM_RIGHT_DELIM, pos: 5, val: "}}", line: 1 },
    Item { typ: ITEM_LEFT_DELIM, pos: 8, val: "{{", line: 2 },
    Item { typ: ITEM_IDENTIFIER, pos: 10, val: "y", line: 2 },
    Item { typ: ITEM_RIGHT_DELIM, pos: 11, val: "}}", line: 2 },
    Item { typ: ITEM_EOF, pos: 13, val: "", line: 2 }
] }, LexTest { name: "trimbefore", input: "{{x}}\n{{- y}}", items: [
    Item { typ: ITEM_LEFT_DELIM, pos: 0, val: "{{", line: 1 },
    Item { typ: ITEM_IDENTIFIER, pos: 2, val: "x", line: 1 },
    Item { typ: ITEM_RIGHT_DELIM, pos: 3, val: "}}", line: 1 },
    Item { typ: ITEM_LEFT_DELIM, pos: 6, val: "{{", line: 2 },
    Item { typ: ITEM_IDENTIFIER, pos: 10, val: "y", line: 2 },
    Item { typ: ITEM_RIGHT_DELIM, pos: 11, val: "}}", line: 2 },
    Item { typ: ITEM_EOF, pos: 13, val: "", line: 2 }
] }, LexTest { name: "longcomment", input: "{{/*\n*/}}\n{{undefinedFunction \"test\"}}", items: [
    Item { typ: ITEM_COMMENT, pos: 2, val: "/*\n*/", line: 1 },
    Item { typ: ITEM_TEXT, pos: 9, val: "\n", line: 2 },
    Item { typ: ITEM_LEFT_DELIM, pos: 10, val: "{{", line: 3 },
    Item { typ: ITEM_IDENTIFIER, pos: 12, val: "undefinedFunction", line: 3 },
    Item { typ: ITEM_SPACE, pos: 29, val: " ", line: 3 },
    Item { typ: ITEM_STRING, pos: 30, val: "\"test\"", line: 3 },
    Item { typ: ITEM_RIGHT_DELIM, pos: 36, val: "}}", line: 3 },
    Item { typ: ITEM_EOF, pos: 38, val: "", line: 3 }
] }]

// The other tests don't check position, to make the test cases easier to construct.
// This one does.
export function test_pos(mutable t: &testing::T) {
    for test in lex_pos_tests {
        let items = collect(&test, "", "")
        if not equal(items, test.items, true) {
            t.common.errorf("%s: got\n\t%v\nexpected\n\t%v", test.name, items, test.items)
            if items.length() == test.items.length() {
                for i in 0..<items.length() {
                    if not equal(items[i..<i + 1], test.items[i..<i + 1], true) {
                        let i1 = items[i]
                        let i2 = test.items[i]
                        t.common.errorf("\t#%d: got {%v %d %q %d} expected {%v %d %q %d}", i, i1.typ, i1.pos, i1.val, i1.line, i2.typ, i2.pos, i2.val, i2.line)
                    }
                }
            }
        }
    }
}
