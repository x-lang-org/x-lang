// X stage1 self-hosting compiler: layout selftest body (template)
//
// This file holds the layout assertions that are bundled by
//   python -I compiler/stage1/tools/layout_generate_selftest.py
// with src/stage1_token.x, src/stage1_lexer.x and src/stage1_layout.x into
// tests/layout_selftest.x.  The resulting file is self-contained and runs
// without X_STDLIB:
//   ./compiler/_build/default/bin/x.exe run compiler/stage1/tests/layout_selftest.x
//
// In X source string literals a literal `{` must be written `{{` and a
// literal `}` as `}}`; the expected-signature strings below therefore encode
// brace operators as LB/RB instead of emitting braces.
//
// Signature encoding (one symbol per emitted token, space separated):
//   keyword -> kw:<name>      identifier -> id:<name>
//   integer_literal -> int:<n>   float -> flt / char -> chr / string -> str
//   raw_string_literal -> raw   underscore -> _
//   operator -> op:<text> (with `{` -> LB and `}` -> RB)
//   statement_separator -> SEP  eof -> EOF  newline -> NL (must never appear)

function layout_tokens_for(source: string) -> [Stage1Token] {
    when stage1_lexer_tokenize(source) is {
        Result.ok(value: raw) => {
            return stage1_layout_apply_layout(raw)
        }
        Result.error(problem: e) => {
            testing.fail("expected tokenize+layout to succeed for `" + source + "`: " + e.message)
            let empty: [Stage1Token] = []
            return empty
        }
    }
    let empty: [Stage1Token] = []
    return empty
}

function layout_token_symbol(token: Stage1Token) -> string {
    when token.kind is {
        Stage1TokenKind.keyword(name: name) => { return "kw:" + name }
        Stage1TokenKind.identifier(name: name) => { return "id:" + name }
        Stage1TokenKind.integer_literal(value: value) => { return "int:" + string(value) }
        Stage1TokenKind.float_literal(value: _) => { return "flt" }
        Stage1TokenKind.character_literal(value: _) => { return "chr" }
        Stage1TokenKind.string_literal(fragments: _) => { return "str" }
        Stage1TokenKind.raw_string_literal(value: _) => { return "raw" }
        Stage1TokenKind.operator(text: text) => {
            if text == "{{" then {
                return "LB"
            }
            if text == "}}" then {
                return "RB"
            }
            return "op:" + text
        }
        Stage1TokenKind.underscore => { return "_" }
        Stage1TokenKind.newline => { return "NL" }
        Stage1TokenKind.statement_separator => { return "SEP" }
        Stage1TokenKind.eof => { return "EOF" }
    }
    return "???"
}

function layout_signature(tokens: [Stage1Token]) -> string {
    let mutable out = ""
    let mutable i = 0
    while i < tokens.length() {
        if i > 0 then {
            out = out + " "
        }
        out = out + layout_token_symbol(tokens[i])
        i += 1
    }
    return out
}

function layout_expect(source: string, expected: string) {
    let laid = layout_tokens_for(source)
    let actual = layout_signature(laid)
    testing.equal(actual, expected, "layout signature of `" + source + "`")
}

function layout_count_tag(tokens: [Stage1Token], tag: string) -> integer {
    let mutable n = 0
    let mutable i = 0
    while i < tokens.length() {
        if stage1_token_kind_tag(tokens[i].kind) == tag then {
            n += 1
        }
        i += 1
    }
    return n
}

// Every layout result must drop all Newline tokens and end in a single Eof.
function layout_expect_clean(source: string) {
    let laid = layout_tokens_for(source)
    testing.equal(layout_count_tag(laid, "newline"), 0,
        "laid-out stream of `" + source + "` must contain no Newline tokens")
    testing.equal(layout_count_tag(laid, "eof"), 1,
        "laid-out stream of `" + source + "` must contain exactly one Eof")
    testing.is_true(laid.length() > 0, "laid-out stream of `" + source + "` must not be empty")
    let last = laid[laid.length() - 1]
    testing.equal(stage1_token_kind_tag(last.kind), "eof",
        "last laid-out token of `" + source + "` must be Eof")
}

// ---------------------------------------------------------------- newlines / EOF

function test_newlines_and_eof() {
    layout_expect("", "EOF")
    layout_expect("   \t  ", "EOF")
    layout_expect("\n\n", "EOF")
    layout_expect("\n\n\n   \n", "EOF")
    layout_expect("a", "id:a EOF")
    layout_expect("a\nb", "id:a SEP id:b EOF")
    layout_expect("a\nb\n", "id:a SEP id:b SEP EOF")
    layout_expect("a\n\n\nb", "id:a SEP id:b EOF")
    layout_expect("a\n\n\n", "id:a SEP EOF")
    let laid = layout_tokens_for("a\nb\n")
    testing.equal(laid.length(), 5, "a\\nb\\n -> a SEP b SEP EOF")
    testing.equal(stage1_token_kind_tag(laid[0].kind), "identifier")
    testing.equal(stage1_token_kind_tag(laid[1].kind), "statement_separator")
    testing.equal(stage1_token_kind_tag(laid[2].kind), "identifier")
    testing.equal(stage1_token_kind_tag(laid[3].kind), "statement_separator")
    testing.equal(stage1_token_kind_tag(laid[4].kind), "eof")
    // Eof is carried through unchanged, including position.
    layout_expect_clean("a\nb\n")
    layout_expect_clean("")
    layout_expect_clean("\n\n")
    let eof_source = layout_tokens_for("a\n")
    let eof_tok = eof_source[eof_source.length() - 1]
    testing.equal(eof_tok.line, 2, "EOF line after trailing newline")
    testing.equal(eof_tok.column, 1, "EOF column after trailing newline")
}

// ---------------------------------------------------------------- parentheses / brackets

function test_parens_and_brackets() {
    // Line breaks inside (...) or [...] never produce separators.
    layout_expect("f(1,\n2)", "id:f op:( int:1 op:, int:2 op:) EOF")
    layout_expect("f(\n1\n)\nx", "id:f op:( int:1 op:) SEP id:x EOF")
    layout_expect("f(a\n+b)", "id:f op:( id:a op:+ id:b op:) EOF")
    layout_expect("f(g(\n1)\n, 2)", "id:f op:( id:g op:( int:1 op:) op:, int:2 op:) EOF")
    layout_expect("a[0\n]", "id:a op:[ int:0 op:] EOF")
    layout_expect("a[\n1\n]\nb", "id:a op:[ int:1 op:] SEP id:b EOF")
    // A break between `)` and the following token is outside the parens.
    layout_expect(")\nx", "op:) SEP id:x EOF")
    layout_expect("]\nx", "op:] SEP id:x EOF")
    // Paren depth never drops below zero on stray closers.
    layout_expect("))\nx", "op:) op:) SEP id:x EOF")
    layout_expect_clean("f(\n1\n)\nx")
    layout_expect_clean("a[\n1\n]\nb")
}

// ---------------------------------------------------------------- braces and brace_stack

function test_braces() {
    // Inside a brace block line breaks produce separators again.
    layout_expect("{{\na\n}}", "LB id:a SEP RB EOF")
    layout_expect("{{\na\nb\n}}", "LB id:a SEP id:b SEP RB EOF")
    // First line break after `{` has `{` as previous token, which cannot end
    // a statement, so no separator is emitted before `a`.
    layout_expect("{{\n\na\n}}", "LB id:a SEP RB EOF")
    // `{` resets paren depth: a function body inside call parens gets layout.
    layout_expect(
        "f(function() {{\nreturn 1\n}})\nx",
        "id:f op:( kw:function op:( op:) LB kw:return int:1 SEP RB op:) SEP id:x EOF")
    // `}` restores the surrounding paren depth: the break after `}` before
    // `)` is ignored, the break after `)` is not.
    layout_expect(
        "f(\n{{\n a\n }}\n)\nx",
        "id:f op:( LB id:a SEP RB op:) SEP id:x EOF")
    // `{` inside call parens: inner newlines separate, and after `}` the
    // restored depth hides the newline before the next argument.
    layout_expect(
        "f({{ a\nb }}\nc)",
        "id:f op:( LB id:a SEP id:b RB id:c op:) EOF")
    // Stray `}` with an empty brace stack leaves paren depth untouched.
    layout_expect("}}\nx", "RB SEP id:x EOF")
    layout_expect("a }}\nb", "id:a RB SEP id:b EOF")
    layout_expect_clean("if x then {{\n a\n}} else {{\nb\n}}")
    layout_expect_clean("f(function() {{\nreturn 1\n}})\nx")
}

// ---------------------------------------------------------------- else / catch / finally

function test_else_catch_finally() {
    // `}` followed by else/catch/finally continues the statement: no SEP.
    layout_expect(
        "if x then {{\na\n}} else {{\nb\n}}",
        "kw:if id:x kw:then LB id:a SEP RB kw:else LB id:b SEP RB EOF")
    layout_expect(
        "try {{\na\n}} catch e {{\nb\n}} finally {{\nc\n}}",
        "kw:try LB id:a SEP RB kw:catch id:e LB id:b SEP RB kw:finally LB id:c SEP RB EOF")
    // The look-ahead skips line breaks between `}` and else/catch/finally.
    layout_expect(
        "if x then {{\na\n}}\nelse {{\nb\n}}",
        "kw:if id:x kw:then LB id:a SEP RB kw:else LB id:b SEP RB EOF")
    layout_expect(
        "if x then {{\na\n}}\n\n\nelse {{\nb\n}}",
        "kw:if id:x kw:then LB id:a SEP RB kw:else LB id:b SEP RB EOF")
    layout_expect(
        "try {{\na\n}}\ncatch e {{\nb\n}}\nfinally {{\nc\n}}",
        "kw:try LB id:a SEP RB kw:catch id:e LB id:b SEP RB kw:finally LB id:c SEP RB EOF")
    layout_expect(
        "if x then {{\na\n}}\nelse\n{{\n b\n}}",
        "kw:if id:x kw:then LB id:a SEP RB kw:else LB id:b SEP RB EOF")
    // Any other token after `}` still ends the statement.
    layout_expect(
        "if x then {{\na\n}}\nx",
        "kw:if id:x kw:then LB id:a SEP RB SEP id:x EOF")
    layout_expect(
        "try {{\na\n}}\n\nx",
        "kw:try LB id:a SEP RB SEP id:x EOF")
    layout_expect(
        "if x then {{\na\n}}\nwhen y {{\nb\n}}",
        "kw:if id:x kw:then LB id:a SEP RB SEP kw:when id:y LB id:b SEP RB EOF")
    // Only a `}` immediately before the look-ahead triggers continuation:
    // `then` is not a statement end, so no SEP appears before `else`.
    layout_expect("if x then\nelse", "kw:if id:x kw:then kw:else EOF")
    layout_expect_clean("if x then {{\na\n}}\nelse {{\nb\n}}")
}

// ---------------------------------------------------------------- semicolons / dedupe

function test_semicolons_and_dedupe() {
    layout_expect("a; b", "id:a SEP id:b EOF")
    layout_expect("a;b", "id:a SEP id:b EOF")
    layout_expect("a;;b", "id:a SEP id:b EOF")
    layout_expect("a; ; b", "id:a SEP id:b EOF")
    layout_expect("a;\nb", "id:a SEP id:b EOF")
    layout_expect("a\n;b", "id:a SEP id:b EOF")
    layout_expect("a\n;\nb", "id:a SEP id:b EOF")
    layout_expect("a;\n\n;b", "id:a SEP id:b EOF")
    layout_expect("a;;\nb", "id:a SEP id:b EOF")
    layout_expect("let a = 1; let b = 2", "kw:let id:a op:= int:1 SEP kw:let id:b op:= int:2 EOF")
    // `;` emits a separator regardless of paren/bracket depth (lexer.ml).
    layout_expect("f(a; b)", "id:f op:( id:a SEP id:b op:) EOF")
    layout_expect("[a; b]", "op:[ id:a SEP id:b op:] EOF")
    layout_expect("f(a;\nb)", "id:f op:( id:a SEP id:b op:) EOF")
    // Separator at the very start is emitted once; trailing `;` stays.
    layout_expect(";a", "SEP id:a EOF")
    layout_expect(";", "SEP EOF")
    layout_expect("a;", "id:a SEP EOF")
    layout_expect("a\n;", "id:a SEP EOF")
    layout_expect("f(); g()", "id:f op:( op:) SEP id:g op:( op:) EOF")
    layout_expect("a;\n\nb\n\nc", "id:a SEP id:b SEP id:c EOF")
    layout_expect_clean("a;;;b")
    layout_expect_clean("let a = 1; let b = 2")
}

// ---------------------------------------------------------------- can_end_statement

function test_can_end_statement() {
    // Keywords that can end a statement.
    let ending_keywords: [string] = ["true", "false", "none", "self", "return", "break", "continue", "any"]
    let mutable i = 0
    while i < ending_keywords.length() {
        let keyword_name = ending_keywords[i]
        layout_expect(keyword_name + "\nx", "kw:" + keyword_name + " SEP id:x EOF")
        i += 1
    }
    // All other X keywords cannot end a statement.
    let non_ending_keywords: [string] = [
        "module", "import", "export", "function", "record", "choice", "interface",
        "newtype", "alias", "constant", "let", "mutable", "if", "then", "else",
        "when", "while", "loop", "for", "in", "type", "named", "is", "as",
        "where", "and", "or", "not", "until", "through", "from", "concurrently",
        "wait", "try", "catch", "finally", "throw", "asm", "naked", "naked_asm",
    ]
    i = 0
    while i < non_ending_keywords.length() {
        let keyword_name = non_ending_keywords[i]
        layout_expect(keyword_name + "\nx", "kw:" + keyword_name + " id:x EOF")
        i += 1
    }
    // Literals, identifiers, raw strings and `_` can end a statement.
    layout_expect("a\nx", "id:a SEP id:x EOF")
    layout_expect("1\nx", "int:1 SEP id:x EOF")
    layout_expect("1.5\nx", "flt SEP id:x EOF")
    layout_expect("'c'\nx", "chr SEP id:x EOF")
    layout_expect("\"s\"\nx", "str SEP id:x EOF")
    layout_expect("`r`\nx", "raw SEP id:x EOF")
    layout_expect("_\nx", "_ SEP id:x EOF")
    // Only `)`, `]` and `}` can end a statement among operators.
    layout_expect(")\nx", "op:) SEP id:x EOF")
    layout_expect("]\nx", "op:] SEP id:x EOF")
    layout_expect("}}\nx", "RB SEP id:x EOF")
    let non_ending_ops: [string] = ["+", ".", ",", "=", "*", ":", "<", "->"]
    i = 0
    while i < non_ending_ops.length() {
        let op = non_ending_ops[i]
        layout_expect(op + "\nx", "op:" + op + " id:x EOF")
        i += 1
    }
    // An opening delimiter cannot end a statement; `(` and `[` also suppress
    // the line break via paren depth, while `{` resets depth to 0 and still
    // does not produce a separator because `{` itself cannot end.
    layout_expect("(\nx", "op:( id:x EOF")
    layout_expect("[\nx", "op:[ id:x EOF")
    layout_expect("{{\nx", "LB id:x EOF")
    // A line break after an incomplete binary operator is ignored.
    layout_expect("let a = 1 +\n2", "kw:let id:a op:= int:1 op:+ int:2 EOF")
    layout_expect("a = 1 +\n2\nb", "id:a op:= int:1 op:+ int:2 SEP id:b EOF")
    layout_expect("if x then\ny", "kw:if id:x kw:then id:y EOF")
    layout_expect("a.\nb", "id:a op:. id:b EOF")
    layout_expect_clean("let a = 1 +\n2\nb")
}

// ---------------------------------------------------------------- keyword after dot

function test_keyword_after_dot() {
    // The token before the line break is a keyword preceded (among significant
    // tokens) by `.`: after_dot makes it able to end the statement.
    layout_expect("x.\nnot\ny", "id:x op:. kw:not SEP id:y EOF")
    layout_expect("x.not\ny", "id:x op:. kw:not SEP id:y EOF")
    layout_expect("x.\nelse\ny", "id:x op:. kw:else SEP id:y EOF")
    layout_expect("x.\nreturn\ny", "id:x op:. kw:return SEP id:y EOF")
    // Without the dot the same keyword cannot end the statement.
    layout_expect("x not\ny", "id:x kw:not id:y EOF")
    layout_expect("a\nnot\ny", "id:a SEP kw:not id:y EOF")
    // The break directly after the dot is governed by the dot itself, which
    // cannot end a statement.
    layout_expect("x.\nnot", "id:x op:. kw:not EOF")
    layout_expect("x.\nreturn", "id:x op:. kw:return EOF")
    // More than one token between probe and dot: `prev2_sig` is the token
    // immediately before the keyword, so a keyword after `x.y.` still works.
    layout_expect("x.y.\nnot\nz", "id:x op:. id:y op:. kw:not SEP id:z EOF")
    // A separator is not significant, so after a separator prev2_sig is still
    // `.`: the keyword after the separator still sees after_dot and ends the
    // statement again.
    layout_expect("x.\n;not\ny", "id:x op:. SEP kw:not SEP id:y EOF")
    layout_expect_clean("x.\nnot\ny")
}

// ---------------------------------------------------------------- positions / CRLF / comments

function test_positions_and_crlf() {
    // `let x = 1\n  x\n`
    let laid = layout_tokens_for("let x = 1\n  x\n")
    testing.equal(layout_signature(laid), "kw:let id:x op:= int:1 SEP id:x SEP EOF")
    testing.equal(laid.length(), 8)
    testing.equal(laid[0].line, 1)
    testing.equal(laid[0].column, 1)
    testing.equal(laid[0].offset, 0)
    testing.equal(laid[3].line, 1)
    testing.equal(laid[3].column, 9)
    testing.equal(laid[3].offset, 8)
    testing.equal(laid[4].line, 1)
    testing.equal(laid[4].column, 10)
    testing.equal(laid[4].offset, 9)
    testing.equal(laid[5].line, 2)
    testing.equal(laid[5].column, 3)
    testing.equal(laid[5].offset, 12)
    testing.equal(laid[6].line, 2)
    testing.equal(laid[6].column, 4)
    testing.equal(laid[6].offset, 13)
    testing.equal(laid[7].line, 3)
    testing.equal(laid[7].column, 1)
    testing.equal(laid[7].offset, 14)
    // Semicolon-created separator keeps the `;` position.
    let semi = layout_tokens_for("a; b")
    testing.equal(layout_signature(semi), "id:a SEP id:b EOF")
    testing.equal(semi.length(), 4)
    testing.equal(semi[1].line, 1)
    testing.equal(semi[1].column, 2)
    testing.equal(semi[1].offset, 1)
    testing.equal(semi[2].line, 1)
    testing.equal(semi[2].column, 4)
    testing.equal(semi[2].offset, 3)
    // CRLF: `\r\n` is one newline token; separator inherits its position.
    layout_expect("a\r\nb", "id:a SEP id:b EOF")
    layout_expect("a\r\nb\r\n", "id:a SEP id:b SEP EOF")
    layout_expect("a\r\nb\rc", "id:a SEP id:b SEP id:c EOF")
    layout_expect("a;\r\nb", "id:a SEP id:b EOF")
    layout_expect("f(\r\n1\r\n)\r\nb", "id:f op:( int:1 op:) SEP id:b EOF")
    let crlf = layout_tokens_for("a\r\nb\r\n")
    testing.equal(crlf.length(), 5)
    testing.equal(crlf[1].line, 1, "CRLF separator line")
    testing.equal(crlf[1].column, 2, "CRLF separator column")
    testing.equal(crlf[1].offset, 1, "CRLF separator offset")
    testing.equal(crlf[2].line, 2, "token after CRLF line")
    testing.equal(crlf[2].column, 1, "token after CRLF column")
    testing.equal(crlf[2].offset, 3, "token after CRLF offset")
    testing.equal(crlf[3].line, 2, "CRLF trailing separator line")
    testing.equal(crlf[3].column, 2, "CRLF trailing separator column")
    testing.equal(crlf[3].offset, 4, "CRLF trailing separator offset")
    testing.equal(crlf[4].line, 3, "EOF line after CRLF")
    // Comments produce no tokens of their own; the surrounding break remains.
    layout_expect("a // c\nb", "id:a SEP id:b EOF")
    layout_expect("a /* c */\nb", "id:a SEP id:b EOF")
    layout_expect("a /* c\nd */ b", "id:a id:b EOF")
    layout_expect_clean("a\r\nb\r\n")
}

// ---------------------------------------------------------------- bundled source smoke

function layout_smoke_source(label: string, path: string, fallback: string) -> integer {
    let mutable text = fallback
    when filesystem.read_text(path) is {
        Result.ok(value: content) => {
            text = content
        }
        Result.error(problem: _) => {
            text = fallback
        }
    }
    when stage1_lexer_tokenize(text) is {
        Result.ok(value: raw) => {
            let laid = stage1_layout_apply_layout(raw)
            testing.is_true(laid.length() > 0, label + ": laid-out token count must be positive")
            testing.equal(layout_count_tag(laid, "newline"), 0, label + ": no Newline tokens survive layout")
            let last = laid[laid.length() - 1]
            testing.equal(stage1_token_kind_tag(last.kind), "eof", label + ": last token must be Eof")
            return laid.length()
        }
        Result.error(problem: e) => {
            testing.fail(label + ": tokenize failed at " + string(e.line) + ":" + string(e.column) + ": " + e.message)
            return 0
        }
    }
    return 0
}

function test_source_smoke() {
    let fallback_source = "module fallback\nfunction f(x: integer) -> integer {{ return x + 1 }}\n"
    let c1 = layout_smoke_source("layout source", "compiler/stage1/src/stage1_layout.x", fallback_source)
    let c2 = layout_smoke_source("layout fixture", "compiler/tests/lexer_parser/fixtures/positive/lexer_layout.x", fallback_source)
    testing.is_true(c1 > 0, "stage1_layout.x laid out")
    testing.is_true(c2 > 0, "lexer_layout fixture laid out")
    print("smoke tokens: " + string(c1) + ", " + string(c2))
}

function main() {
    test_newlines_and_eof()
    print("ok newlines/eof")
    test_parens_and_brackets()
    print("ok parens/brackets")
    test_braces()
    print("ok braces")
    test_else_catch_finally()
    print("ok else/catch/finally")
    test_semicolons_and_dedupe()
    print("ok semicolons/dedupe")
    test_can_end_statement()
    print("ok can_end_statement")
    test_keyword_after_dot()
    print("ok keyword-after-dot")
    test_positions_and_crlf()
    print("ok positions/crlf/comments")
    test_source_smoke()
    print("stage1 layout selftest: all checks passed")
}
