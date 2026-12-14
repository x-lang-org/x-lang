// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/scanner/scanner_test.go
module scanner

import fmt
import go.token
import os
import path.filepath
import runtime
import slices
import strings
import testing

let mutable fset = token::new_file_set()

const SPECIAL = 0

const LITERAL = 1

const OPERATOR = 2

const KEYWORD = 3

function tokenclass(tok: token::Token) -> integer {
    when {
        tok.is_literal() => {
            return LITERAL
        }
        tok.is_operator() => {
            return OPERATOR
        }
        tok.is_keyword() => {
            return KEYWORD
        }
    }
    return SPECIAL
}

struct Elt {
    tok: token::Token,
    lit: string,
    class: integer,
}

let tokens: [Elt] = [
    Elt { tok: token::COMMENT, lit: "/* a comment */", class: SPECIAL },
    Elt { tok: token::COMMENT, lit: "// a comment \n", class: SPECIAL },
    Elt { tok: token::COMMENT, lit: "/*\r*/", class: SPECIAL },
    Elt { tok: token::COMMENT, lit: "/**\r/*/", class: SPECIAL },
    Elt { tok: token::COMMENT, lit: "/**\r\r/*/", class: SPECIAL },
    Elt { tok: token::COMMENT, lit: "//\r\n", class: SPECIAL },
    Elt { tok: token::IDENT, lit: "foobar", class: LITERAL },
    Elt { tok: token::IDENT, lit: "a۰۱۸", class: LITERAL },
    Elt { tok: token::IDENT, lit: "foo६४", class: LITERAL },
    Elt { tok: token::IDENT, lit: "bar９８７６", class: LITERAL },
    Elt { tok: token::IDENT, lit: "ŝ", class: LITERAL },
    Elt { tok: token::IDENT, lit: "ŝfoo", class: LITERAL },
    Elt { tok: token::INT, lit: "0", class: LITERAL },
    Elt { tok: token::INT, lit: "1", class: LITERAL },
    Elt { tok: token::INT, lit: "123456789012345678890", class: LITERAL },
    Elt { tok: token::INT, lit: "01234567", class: LITERAL },
    Elt { tok: token::INT, lit: "0xcafebabe", class: LITERAL },
    Elt { tok: token::FLOAT, lit: "0.", class: LITERAL },
    Elt { tok: token::FLOAT, lit: ".0", class: LITERAL },
    Elt { tok: token::FLOAT, lit: "3.14159265", class: LITERAL },
    Elt { tok: token::FLOAT, lit: "1e0", class: LITERAL },
    Elt { tok: token::FLOAT, lit: "1e+100", class: LITERAL },
    Elt { tok: token::FLOAT, lit: "1e-100", class: LITERAL },
    Elt { tok: token::FLOAT, lit: "2.71828e-1000", class: LITERAL },
    Elt { tok: token::IMAG, lit: "0i", class: LITERAL },
    Elt { tok: token::IMAG, lit: "1i", class: LITERAL },
    Elt { tok: token::IMAG, lit: "012345678901234567889i", class: LITERAL },
    Elt { tok: token::IMAG, lit: "123456789012345678890i", class: LITERAL },
    Elt { tok: token::IMAG, lit: "0.i", class: LITERAL },
    Elt { tok: token::IMAG, lit: ".0i", class: LITERAL },
    Elt { tok: token::IMAG, lit: "3.14159265i", class: LITERAL },
    Elt { tok: token::IMAG, lit: "1e0i", class: LITERAL },
    Elt { tok: token::IMAG, lit: "1e+100i", class: LITERAL },
    Elt { tok: token::IMAG, lit: "1e-100i", class: LITERAL },
    Elt { tok: token::IMAG, lit: "2.71828e-1000i", class: LITERAL },
    Elt { tok: token::CHAR, lit: "'a'", class: LITERAL },
    Elt { tok: token::CHAR, lit: "'\\000'", class: LITERAL },
    Elt { tok: token::CHAR, lit: "'\\xFF'", class: LITERAL },
    Elt { tok: token::CHAR, lit: "'\\uff16'", class: LITERAL },
    Elt { tok: token::CHAR, lit: "'\\U0000ff16'", class: LITERAL },
    Elt { tok: token::STRING, lit: "`foobar`", class: LITERAL },
    Elt { tok: token::STRING, lit: "`" + "foo\n\t                        bar" + "`", class: LITERAL },
    Elt { tok: token::STRING, lit: "`\r`", class: LITERAL },
    Elt { tok: token::STRING, lit: "`foo\r\nbar`", class: LITERAL },
    Elt { tok: token::ADD, lit: "+", class: OPERATOR },
    Elt { tok: token::SUB, lit: "-", class: OPERATOR },
    Elt { tok: token::MUL, lit: "*", class: OPERATOR },
    Elt { tok: token::QUO, lit: "/", class: OPERATOR },
    Elt { tok: token::REM, lit: "%", class: OPERATOR },
    Elt { tok: token::AND, lit: "&", class: OPERATOR },
    Elt { tok: token::OR, lit: "|", class: OPERATOR },
    Elt { tok: token::XOR, lit: "^", class: OPERATOR },
    Elt { tok: token::SHL, lit: "<<", class: OPERATOR },
    Elt { tok: token::SHR, lit: ">>", class: OPERATOR },
    Elt { tok: token::AND_NOT, lit: "&^", class: OPERATOR },
    Elt { tok: token::ADD_ASSIGN, lit: "+=", class: OPERATOR },
    Elt { tok: token::SUB_ASSIGN, lit: "-=", class: OPERATOR },
    Elt { tok: token::MUL_ASSIGN, lit: "*=", class: OPERATOR },
    Elt { tok: token::QUO_ASSIGN, lit: "/=", class: OPERATOR },
    Elt { tok: token::REM_ASSIGN, lit: "%=", class: OPERATOR },
    Elt { tok: token::AND_ASSIGN, lit: "&=", class: OPERATOR },
    Elt { tok: token::OR_ASSIGN, lit: "|=", class: OPERATOR },
    Elt { tok: token::XOR_ASSIGN, lit: "^=", class: OPERATOR },
    Elt { tok: token::SHL_ASSIGN, lit: "<<=", class: OPERATOR },
    Elt { tok: token::SHR_ASSIGN, lit: ">>=", class: OPERATOR },
    Elt { tok: token::AND_NOT_ASSIGN, lit: "&^=", class: OPERATOR },
    Elt { tok: token::LAND, lit: "&&", class: OPERATOR },
    Elt { tok: token::LOR, lit: "||", class: OPERATOR },
    Elt { tok: token::ARROW, lit: "<-", class: OPERATOR },
    Elt { tok: token::INC, lit: "++", class: OPERATOR },
    Elt { tok: token::DEC, lit: "--", class: OPERATOR },
    Elt { tok: token::EQL, lit: "==", class: OPERATOR },
    Elt { tok: token::LSS, lit: "<", class: OPERATOR },
    Elt { tok: token::GTR, lit: ">", class: OPERATOR },
    Elt { tok: token::ASSIGN, lit: "=", class: OPERATOR },
    Elt { tok: token::NOT, lit: "!", class: OPERATOR },
    Elt { tok: token::NEQ, lit: "!=", class: OPERATOR },
    Elt { tok: token::LEQ, lit: "<=", class: OPERATOR },
    Elt { tok: token::GEQ, lit: ">=", class: OPERATOR },
    Elt { tok: token::DEFINE, lit: ":=", class: OPERATOR },
    Elt { tok: token::ELLIPSIS, lit: "...", class: OPERATOR },
    Elt { tok: token::LPAREN, lit: "(", class: OPERATOR },
    Elt { tok: token::LBRACK, lit: "[", class: OPERATOR },
    Elt { tok: token::LBRACE, lit: "{", class: OPERATOR },
    Elt { tok: token::COMMA, lit: ",", class: OPERATOR },
    Elt { tok: token::PERIOD, lit: ".", class: OPERATOR },
    Elt { tok: token::RPAREN, lit: ")", class: OPERATOR },
    Elt { tok: token::RBRACK, lit: "]", class: OPERATOR },
    Elt { tok: token::RBRACE, lit: "}", class: OPERATOR },
    Elt { tok: token::SEMICOLON, lit: ";", class: OPERATOR },
    Elt { tok: token::COLON, lit: ":", class: OPERATOR },
    Elt { tok: token::TILDE, lit: "~", class: OPERATOR },
    Elt { tok: token::BREAK, lit: "break", class: KEYWORD },
    Elt { tok: token::CASE, lit: "case", class: KEYWORD },
    Elt { tok: token::CHAN, lit: "chan", class: KEYWORD },
    Elt { tok: token::CONST, lit: "const", class: KEYWORD },
    Elt { tok: token::CONTINUE, lit: "continue", class: KEYWORD },
    Elt { tok: token::DEFAULT, lit: "default", class: KEYWORD },
    Elt { tok: token::DEFER, lit: "defer", class: KEYWORD },
    Elt { tok: token::ELSE, lit: "else", class: KEYWORD },
    Elt { tok: token::FALLTHROUGH, lit: "fallthrough", class: KEYWORD },
    Elt { tok: token::FOR, lit: "for", class: KEYWORD },
    Elt { tok: token::FUNC, lit: "func", class: KEYWORD },
    Elt { tok: token::GO, lit: "go", class: KEYWORD },
    Elt { tok: token::GOTO, lit: "goto", class: KEYWORD },
    Elt { tok: token::IF, lit: "if", class: KEYWORD },
    Elt { tok: token::IMPORT, lit: "import", class: KEYWORD },
    Elt { tok: token::INTERFACE, lit: "interface", class: KEYWORD },
    Elt { tok: token::MAP, lit: "map", class: KEYWORD },
    Elt { tok: token::PACKAGE, lit: "package", class: KEYWORD },
    Elt { tok: token::RANGE, lit: "range", class: KEYWORD },
    Elt { tok: token::RETURN, lit: "return", class: KEYWORD },
    Elt { tok: token::SELECT, lit: "select", class: KEYWORD },
    Elt { tok: token::STRUCT, lit: "struct", class: KEYWORD },
    Elt { tok: token::SWITCH, lit: "switch", class: KEYWORD },
    Elt { tok: token::TYPE, lit: "type", class: KEYWORD },
    Elt { tok: token::VAR, lit: "var", class: KEYWORD }
]

const WHITESPACE = "  \t  \n\n\n"

let source = function() -> [byte] {
    let mutable src: [byte] = nil
    for t in tokens {
        src = src.extend(t.lit)
        src = src.extend(WHITESPACE)
    }
    return src
}()

function newline_count(s: string) -> integer {
    let mutable n = 0
    {
        let mutable i = 0
        while i < s.length() {
            if s[i] == '\n' {
                n += 1
            }
            i += 1
        }
    }
    return n
}

function check_pos(mutable t: &testing::T, lit: string, p: token::Pos, expected: token::Position) {
    let pos = fset.position(p)
    if pos.filename != expected.filename and filepath::clean(pos.filename) != filepath::clean(expected.filename) {
        t.common.errorf("bad filename for %q: got %s, expected %s", lit, pos.filename, expected.filename)
    }
    if pos.offset != expected.offset {
        t.common.errorf("bad position for %q: got %d, expected %d", lit, pos.offset, expected.offset)
    }
    if pos.line != expected.line {
        t.common.errorf("bad line for %q: got %d, expected %d", lit, pos.line, expected.line)
    }
    if pos.column != expected.column {
        t.common.errorf("bad column for %q: got %d, expected %d", lit, pos.column, expected.column)
    }
}

// Verify that calling Scan() provides the correct results.
export function test_scan(mutable t: &testing::T) {
    let whitespace_linecount = newline_count(WHITESPACE)
    let eh = function(_: token::Position, msg: string) {
        t.common.errorf("error handler called (msg = %s)", msg)
    }
    let mutable s = Scanner {}
    s.init(fset.add_file("", fset.base(), source.length()), source, eh, SCAN_COMMENTS | DONT_INSERT_SEMIS)
    let mutable epos = token::Position { filename: "", offset: 0, line: 1, column: 1 }
    let mutable index = 0
    loop {
        let (pos, tok, lit) = s.scan()
        if tok == token::EOF {
            epos.line = newline_count(source as string)
            epos.column = 2
        }
        check_pos(t, lit, pos, epos)
        let mutable e = Elt { tok: token::EOF, lit: "", class: SPECIAL }
        if index < tokens.length() {
            e = tokens[index]
            index += 1
        }
        if tok != e.tok {
            t.common.errorf("bad token for %q: got %s, expected %s", lit, tok, e.tok)
        }
        if tokenclass(tok) != e.class {
            t.common.errorf("bad class for %q: got %d, expected %d", lit, tokenclass(tok), e.class)
        }
        let mutable elit = ""
        when e.tok is {
            token::COMMENT => {
                elit = strip_cr(e.lit as [byte], e.lit[1] == '*') as string
                if elit[1] == '/' {
                    elit = elit[0..<elit.length() - 1]
                }
            }
            token::IDENT => {
                elit = e.lit
            }
            token::SEMICOLON => {
                elit = ";"
            }
            _ => {
                if e.tok.is_literal() {
                    elit = e.lit
                    if elit[0] == '`' {
                        elit = strip_cr(elit as [byte], false) as string
                    }
                } else if e.tok.is_keyword() {
                    elit = e.lit
                }
            }
        }
        if lit != elit {
            t.common.errorf("bad literal for %q: got %q, expected %q", lit, lit, elit)
        }
        if tok == token::EOF {
            break
        }
        epos.offset += e.lit.length() + WHITESPACE.length()
        epos.line += newline_count(e.lit) + whitespace_linecount
    }
    if s.error_count != 0 {
        t.common.errorf("found %d errors", s.error_count)
    }
}

export function test_strip_cr(mutable t: &testing::T) {
    for test in [
        struct { have: string, want: string } { have: "//\n", want: "//\n" },
        struct { have: string, want: string } { have: "//\r\n", want: "//\n" },
        struct { have: string, want: string } { have: "//\r\r\r\n", want: "//\n" },
        struct { have: string, want: string } { have: "//\r*\r/\r\n", want: "//*/\n" },
        struct { have: string, want: string } { have: "/**/", want: "/**/" },
        struct { have: string, want: string } { have: "/*\r/*/", want: "/*/*/" },
        struct { have: string, want: string } { have: "/*\r*/", want: "/**/" },
        struct { have: string, want: string } { have: "/**\r/*/", want: "/**\r/*/" },
        struct { have: string, want: string } { have: "/*\r/\r*\r/*/", want: "/*/*\r/*/" },
        struct { have: string, want: string } { have: "/*\r\r\r\r*/", want: "/**/" }
    ] {
        let got = strip_cr(test.have as [byte], test.have.length() >= 2 and test.have[1] == '*') as string
        if got != test.want {
            t.common.errorf("stripCR(%q) = %q; want %q", test.have, got, test.want)
        }
    }
}

function check_semi(mutable t: &testing::T, input: string, mutable want: string, mode: Mode) {
    if mode & SCAN_COMMENTS == 0 {
        want = strings::replace_all(want, "COMMENT ", "")
        want = strings::replace_all(want, " COMMENT", "")
        want = strings::replace_all(want, "COMMENT", "")
    }
    let mutable file = fset.add_file("TestSemis", fset.base(), input.length())
    let mutable scan = Scanner {}
    scan.init(file, input as [byte], nil, mode)
    let mutable tokens: [string] = nil
    loop {
        let (pos, tok, mutable lit) = scan.scan()
        if tok == token::EOF {
            break
        }
        if tok == token::SEMICOLON and lit != ";" {
            let off = file.offset(pos)
            if off != input.length() and input[off] != '\n' {
                t.common.errorf("scanning <<%s>>, got SEMICOLON at offset %d, want newline or EOF", input, off)
            }
        }
        lit = tok.string()
        tokens = tokens.appending(lit)
    }
    {
        let got = strings::join(tokens, " ")
        if got != want {
            t.common.errorf("scanning <<%s>>, got [%s], want [%s]", input, got, want)
        }
    }
}

let semicolon_tests: [struct { input: string, want: string }; 101] = [
    struct { input: string, want: string } { input: "", want: "" },
    struct { input: string, want: string } { input: "\ufeff;", want: ";" },
    struct { input: string, want: string } { input: ";", want: ";" },
    struct { input: string, want: string } { input: "foo\n", want: "IDENT ;" },
    struct { input: string, want: string } { input: "123\n", want: "INT ;" },
    struct { input: string, want: string } { input: "1.2\n", want: "FLOAT ;" },
    struct { input: string, want: string } { input: "'x'\n", want: "CHAR ;" },
    struct { input: string, want: string } { input: "\"x\"" + "\n", want: "STRING ;" },
    struct { input: string, want: string } { input: "`x`\n", want: "STRING ;" },
    struct { input: string, want: string } { input: "+\n", want: "+" },
    struct { input: string, want: string } { input: "-\n", want: "-" },
    struct { input: string, want: string } { input: "*\n", want: "*" },
    struct { input: string, want: string } { input: "/\n", want: "/" },
    struct { input: string, want: string } { input: "%\n", want: "%" },
    struct { input: string, want: string } { input: "&\n", want: "&" },
    struct { input: string, want: string } { input: "|\n", want: "|" },
    struct { input: string, want: string } { input: "^\n", want: "^" },
    struct { input: string, want: string } { input: "<<\n", want: "<<" },
    struct { input: string, want: string } { input: ">>\n", want: ">>" },
    struct { input: string, want: string } { input: "&^\n", want: "&^" },
    struct { input: string, want: string } { input: "+=\n", want: "+=" },
    struct { input: string, want: string } { input: "-=\n", want: "-=" },
    struct { input: string, want: string } { input: "*=\n", want: "*=" },
    struct { input: string, want: string } { input: "/=\n", want: "/=" },
    struct { input: string, want: string } { input: "%=\n", want: "%=" },
    struct { input: string, want: string } { input: "&=\n", want: "&=" },
    struct { input: string, want: string } { input: "|=\n", want: "|=" },
    struct { input: string, want: string } { input: "^=\n", want: "^=" },
    struct { input: string, want: string } { input: "<<=\n", want: "<<=" },
    struct { input: string, want: string } { input: ">>=\n", want: ">>=" },
    struct { input: string, want: string } { input: "&^=\n", want: "&^=" },
    struct { input: string, want: string } { input: "&&\n", want: "&&" },
    struct { input: string, want: string } { input: "||\n", want: "||" },
    struct { input: string, want: string } { input: "<-\n", want: "<-" },
    struct { input: string, want: string } { input: "++\n", want: "++ ;" },
    struct { input: string, want: string } { input: "--\n", want: "-- ;" },
    struct { input: string, want: string } { input: "==\n", want: "==" },
    struct { input: string, want: string } { input: "<\n", want: "<" },
    struct { input: string, want: string } { input: ">\n", want: ">" },
    struct { input: string, want: string } { input: "=\n", want: "=" },
    struct { input: string, want: string } { input: "!\n", want: "!" },
    struct { input: string, want: string } { input: "!=\n", want: "!=" },
    struct { input: string, want: string } { input: "<=\n", want: "<=" },
    struct { input: string, want: string } { input: ">=\n", want: ">=" },
    struct { input: string, want: string } { input: ":=\n", want: ":=" },
    struct { input: string, want: string } { input: "...\n", want: "..." },
    struct { input: string, want: string } { input: "(\n", want: "(" },
    struct { input: string, want: string } { input: "[\n", want: "[" },
    struct { input: string, want: string } { input: "{\n", want: "{" },
    struct { input: string, want: string } { input: ",\n", want: "," },
    struct { input: string, want: string } { input: ".\n", want: "." },
    struct { input: string, want: string } { input: ")\n", want: ") ;" },
    struct { input: string, want: string } { input: "]\n", want: "] ;" },
    struct { input: string, want: string } { input: "}\n", want: "} ;" },
    struct { input: string, want: string } { input: ";\n", want: ";" },
    struct { input: string, want: string } { input: ":\n", want: ":" },
    struct { input: string, want: string } { input: "break\n", want: "break ;" },
    struct { input: string, want: string } { input: "case\n", want: "case" },
    struct { input: string, want: string } { input: "chan\n", want: "chan" },
    struct { input: string, want: string } { input: "const\n", want: "const" },
    struct { input: string, want: string } { input: "continue\n", want: "continue ;" },
    struct { input: string, want: string } { input: "default\n", want: "default" },
    struct { input: string, want: string } { input: "defer\n", want: "defer" },
    struct { input: string, want: string } { input: "else\n", want: "else" },
    struct { input: string, want: string } { input: "fallthrough\n", want: "fallthrough ;" },
    struct { input: string, want: string } { input: "for\n", want: "for" },
    struct { input: string, want: string } { input: "func\n", want: "func" },
    struct { input: string, want: string } { input: "go\n", want: "go" },
    struct { input: string, want: string } { input: "goto\n", want: "goto" },
    struct { input: string, want: string } { input: "if\n", want: "if" },
    struct { input: string, want: string } { input: "import\n", want: "import" },
    struct { input: string, want: string } { input: "interface\n", want: "interface" },
    struct { input: string, want: string } { input: "map\n", want: "map" },
    struct { input: string, want: string } { input: "package\n", want: "package" },
    struct { input: string, want: string } { input: "range\n", want: "range" },
    struct { input: string, want: string } { input: "return\n", want: "return ;" },
    struct { input: string, want: string } { input: "select\n", want: "select" },
    struct { input: string, want: string } { input: "struct\n", want: "struct" },
    struct { input: string, want: string } { input: "switch\n", want: "switch" },
    struct { input: string, want: string } { input: "type\n", want: "type" },
    struct { input: string, want: string } { input: "var\n", want: "var" },
    struct { input: string, want: string } { input: "foo//comment\n", want: "IDENT COMMENT ;" },
    struct { input: string, want: string } { input: "foo//comment", want: "IDENT COMMENT ;" },
    struct { input: string, want: string } { input: "foo/*comment*/\n", want: "IDENT COMMENT ;" },
    struct { input: string, want: string } { input: "foo/*\n*/", want: "IDENT COMMENT ;" },
    struct { input: string, want: string } { input: "foo/*comment*/    \n", want: "IDENT COMMENT ;" },
    struct { input: string, want: string } { input: "foo/*\n*/    ", want: "IDENT COMMENT ;" },
    struct { input: string, want: string } { input: "foo    // comment\n", want: "IDENT COMMENT ;" },
    struct { input: string, want: string } { input: "foo    // comment", want: "IDENT COMMENT ;" },
    struct { input: string, want: string } { input: "foo    /*comment*/\n", want: "IDENT COMMENT ;" },
    struct { input: string, want: string } { input: "foo    /*\n*/", want: "IDENT COMMENT ;" },
    struct { input: string, want: string } { input: "foo    /*  */ /* \n */ bar/**/\n", want: "IDENT COMMENT COMMENT ; IDENT COMMENT ;" },
    struct { input: string, want: string } { input: "foo    /*0*/ /*1*/ /*2*/\n", want: "IDENT COMMENT COMMENT COMMENT ;" },
    struct { input: string, want: string } { input: "foo    /*comment*/    \n", want: "IDENT COMMENT ;" },
    struct { input: string, want: string } { input: "foo    /*0*/ /*1*/ /*2*/    \n", want: "IDENT COMMENT COMMENT COMMENT ;" },
    struct { input: string, want: string } { input: "foo	/**/ /*-------------*/       /*----\n*/bar       /*  \n*/baa\n", want: "IDENT COMMENT COMMENT COMMENT ; IDENT COMMENT ; IDENT ;" },
    struct { input: string, want: string } { input: "foo    /* an EOF terminates a line */", want: "IDENT COMMENT ;" },
    struct { input: string, want: string } { input: "foo    /* an EOF terminates a line */ /*", want: "IDENT COMMENT COMMENT ;" },
    struct { input: string, want: string } { input: "foo    /* an EOF terminates a line */ //", want: "IDENT COMMENT COMMENT ;" },
    struct { input: string, want: string } { input: "package main\n\nfunc main() {\n\tif {\n\t\treturn /* */ }\n}\n", want: "package IDENT ; func IDENT ( ) { if { return COMMENT } ; } ;" },
    struct { input: string, want: string } { input: "package main", want: "package IDENT ;" }
]

export function test_semicolons(t: &testing::T) {
    for test in semicolon_tests {
        let input = test.input
        let want = test.want
        check_semi(t, input, want, 0)
        check_semi(t, input, want, SCAN_COMMENTS)
        {
            let mutable i = input.length() - 1
            while i >= 0 and input[i] == '\n' {
                check_semi(t, input[0..<i], want, 0)
                check_semi(t, input[0..<i], want, SCAN_COMMENTS)
                i -= 1
            }
        }
    }
}

struct Segment {
    srcline: string,
    filename: string,
    line: integer,
    column: integer,
}

let segments: [Segment] = [
    Segment { srcline: "  line1", filename: "TestLineDirectives", line: 1, column: 3 },
    Segment { srcline: "\nline2", filename: "TestLineDirectives", line: 2, column: 1 },
    Segment { srcline: "\nline3  //line File1.go:100", filename: "TestLineDirectives", line: 3, column: 1 },
    Segment { srcline: "\nline4", filename: "TestLineDirectives", line: 4, column: 1 },
    Segment { srcline: "\n//line File1.go:100\n  line100", filename: "File1.go", line: 100, column: 0 },
    Segment { srcline: "\n//line  \t :42\n  line1", filename: " \t ", line: 42, column: 0 },
    Segment { srcline: "\n//line File2.go:200\n  line200", filename: "File2.go", line: 200, column: 0 },
    Segment { srcline: "\n//line foo\t:42\n  line42", filename: "foo\t", line: 42, column: 0 },
    Segment { srcline: "\n //line foo:42\n  line43", filename: "foo\t", line: 44, column: 0 },
    Segment { srcline: "\n//line foo 42\n  line44", filename: "foo\t", line: 46, column: 0 },
    Segment { srcline: "\n//line /bar:42\n  line45", filename: "/bar", line: 42, column: 0 },
    Segment { srcline: "\n//line ./foo:42\n  line46", filename: "foo", line: 42, column: 0 },
    Segment { srcline: "\n//line a/b/c/File1.go:100\n  line100", filename: "a/b/c/File1.go", line: 100, column: 0 },
    Segment { srcline: "\n//line c:\\bar:42\n  line200", filename: "c:\\bar", line: 42, column: 0 },
    Segment { srcline: "\n//line c:\\dir\\File1.go:100\n  line201", filename: "c:\\dir\\File1.go", line: 100, column: 0 },
    Segment { srcline: "\n//line :100\na1", filename: "", line: 100, column: 0 },
    Segment { srcline: "\n//line bar:100\nb1", filename: "bar", line: 100, column: 0 },
    Segment { srcline: "\n//line :100:10\nc1", filename: "bar", line: 100, column: 10 },
    Segment { srcline: "\n//line foo:100:10\nd1", filename: "foo", line: 100, column: 10 },
    Segment { srcline: "\n/*line :100*/a2", filename: "", line: 100, column: 0 },
    Segment { srcline: "\n/*line bar:100*/b2", filename: "bar", line: 100, column: 0 },
    Segment { srcline: "\n/*line :100:10*/c2", filename: "bar", line: 100, column: 10 },
    Segment { srcline: "\n/*line foo:100:10*/d2", filename: "foo", line: 100, column: 10 },
    Segment { srcline: "\n/*line foo:100:10*/    e2", filename: "foo", line: 100, column: 14 },
    Segment { srcline: "\n/*line foo:100:10*/\n\nf2", filename: "foo", line: 102, column: 1 }
]

let dirsegments: [Segment] = [Segment { srcline: "  line1", filename: "TestLineDir/TestLineDirectives", line: 1, column: 3 }, Segment { srcline: "\n//line File1.go:100\n  line100", filename: "TestLineDir/File1.go", line: 100, column: 0 }]

let dir_unix_segments: [Segment] = [Segment { srcline: "\n//line /bar:42\n  line42", filename: "/bar", line: 42, column: 0 }]

let dir_windows_segments: [Segment] = [Segment { srcline: "\n//line c:\\bar:42\n  line42", filename: "c:\\bar", line: 42, column: 0 }]

// Verify that line directives are interpreted correctly.
export function test_line_directives(t: &testing::T) {
    test_segments(t, segments, "TestLineDirectives")
    test_segments(t, dirsegments, "TestLineDir/TestLineDirectives")
    if runtime::GOOS == "windows" {
        test_segments(t, dir_windows_segments, "TestLineDir/TestLineDirectives")
    } else {
        test_segments(t, dir_unix_segments, "TestLineDir/TestLineDirectives")
    }
}

function test_segments(mutable t: &testing::T, segments: [Segment], filename: string) {
    let mutable src: string = ""
    for e in segments {
        src += e.srcline
    }
    let mutable s_1 = Scanner {}
    let mutable file = fset.add_file(filename, fset.base(), src.length())
    s_1.init(file, src as [byte], function(pos: token::Position, msg: string) {
        t.common.error(&ErrorValue { pos: pos, msg: msg })
    }, DONT_INSERT_SEMIS)
    for s in segments {
        let (p, _, lit) = s_1.scan()
        let pos = file.position(p)
        check_pos(t, lit, p, token::Position { filename: s.filename, offset: pos.offset, line: s.line, column: s.column })
    }
    if s_1.error_count != 0 {
        t.common.errorf("got %d errors", s_1.error_count)
    }
}

// The filename is used for the error message in these test cases.
// The first line directive is valid and used to control the expected error line.
let invalid_segments: [Segment] = [Segment {
    srcline: "\n//line :1:1\n//line foo:42 extra text\ndummy",
    filename: "invalid line number: 42 extra text",
    line: 1,
    column: 12,
}, Segment { srcline: "\n//line :2:1\n//line foobar:\ndummy", filename: "invalid line number: ", line: 2, column: 15 }, Segment { srcline: "\n//line :5:1\n//line :0\ndummy", filename: "invalid line number: 0", line: 5, column: 9 }, Segment { srcline: "\n//line :10:1\n//line :1:0\ndummy", filename: "invalid column number: 0", line: 10, column: 11 }, Segment { srcline: "\n//line :1:1\n//line :foo:0\ndummy", filename: "invalid line number: 0", line: 1, column: 13 }]

// Verify that invalid line directives get the correct error message.
export function test_invalid_line_directives(mutable t: &testing::T) {
    let mutable src: string = ""
    for e in invalid_segments {
        src += e.srcline
    }
    let mutable s_1 = Scanner {}
    let s = Segment {}
    let file = fset.add_file(filepath::join("dir", "TestInvalidLineDirectives"), fset.base(), src.length())
    s_1.init(file, src as [byte], function(pos: token::Position, msg: string) {
        if msg != s.filename {
            t.common.errorf("got error %q; want %q", msg, s.filename)
        }
        if pos.line != s.line or pos.column != s.column {
            t.common.errorf("got position %d:%d; want %d:%d", pos.line, pos.column, s.line, s.column)
        }
    }, DONT_INSERT_SEMIS)
    for s in invalid_segments {
        s_1.scan()
    }
    if s_1.error_count != invalid_segments.length() {
        t.common.errorf("got %d errors; want %d", s_1.error_count, invalid_segments.length())
    }
}

// Verify that initializing the same scanner more than once works correctly.
export function test_init(mutable t: &testing::T) {
    let mutable s = Scanner {}
    let src1 = "if true { }"
    let mutable f1 = fset.add_file("src1", fset.base(), src1.length())
    s.init(f1, src1 as [byte], nil, DONT_INSERT_SEMIS)
    if f1.size() != src1.length() {
        t.common.errorf("bad file size: got %d, expected %d", f1.size(), src1.length())
    }
    s.scan()
    s.scan()
    let (_, mutable tok, _) = s.scan()
    if tok != token::LBRACE {
        t.common.errorf("bad token: got %s, expected %s", tok, token::LBRACE)
    }
    let src2 = "go true { ]"
    let mutable f2 = fset.add_file("src2", fset.base(), src2.length())
    s.init(f2, src2 as [byte], nil, DONT_INSERT_SEMIS)
    if f2.size() != src2.length() {
        t.common.errorf("bad file size: got %d, expected %d", f2.size(), src2.length())
    }
    (_, tok, _) = s.scan()
    if tok != token::GO {
        t.common.errorf("bad token: got %s, expected %s", tok, token::GO)
    }
    if s.error_count != 0 {
        t.common.errorf("found %d errors", s.error_count)
    }
}

export function test_std_error_handler(mutable t: &testing::T) {
    const SRC = "@\n" + "@ @\n" + "//line File2:20\n" + "@\n" + "//line File2:1\n" + "@ @\n" + "//line File1:1\n" + "@ @ @"
    let mutable list: ErrorList = nil
    let eh = function(pos: token::Position, msg: string) {
        list.add(pos, msg)
    }
    let mutable s = Scanner {}
    s.init(fset.add_file("File1", fset.base(), SRC.length()), SRC as [byte], eh, DONT_INSERT_SEMIS)
    loop {
        {
            let (_, tok, _) = s.scan()
            if tok == token::EOF {
                break
            }
        }
    }
    if list.length() != s.error_count {
        t.common.errorf("found %d errors, expected %d", list.length(), s.error_count)
    }
    if list.length() != 9 {
        t.common.errorf("found %d raw errors, expected 9", list.length())
        print_error(os::stderr, list)
    }
    list.sort()
    if list.length() != 9 {
        t.common.errorf("found %d sorted errors, expected 9", list.length())
        print_error(os::stderr, list)
    }
    list.remove_multiples()
    if list.length() != 4 {
        t.common.errorf("found %d one-per-line errors, expected 4", list.length())
        print_error(os::stderr, list)
    }
}

struct ErrorCollector {
    cnt: integer,
    msg: string,
    pos: token::Position,
}

function check_error(mutable t: &testing::T, src: string, tok: token::Token, pos: integer, lit: string, err: string) {
    let mutable s = Scanner {}
    let mutable h = ErrorCollector {}
    let eh = function(pos: token::Position, msg: string) {
        h.cnt += 1
        h.msg = msg
        h.pos = pos
    }
    s.init(fset.add_file("", fset.base(), src.length()), src as [byte], eh, SCAN_COMMENTS | DONT_INSERT_SEMIS)
    let (_, tok0, lit0) = s.scan()
    if tok0 != tok {
        t.common.errorf("%q: got %s, expected %s", src, tok0, tok)
    }
    if tok0 != token::ILLEGAL and lit0 != lit {
        t.common.errorf("%q: got literal %q, expected %q", src, lit0, lit)
    }
    let mutable cnt = 0
    if err != "" {
        cnt = 1
    }
    if h.cnt != cnt {
        t.common.errorf("%q: got cnt %d, expected %d", src, h.cnt, cnt)
    }
    if h.msg != err {
        t.common.errorf("%q: got msg %q, expected %q", src, h.msg, err)
    }
    if h.pos.offset != pos {
        t.common.errorf("%q: got offset %d, expected %d", src, h.pos.offset, pos)
    }
}

let errors: [struct { src: string, tok: token::Token, pos: integer, lit: string, err: string }] = [struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "\a",
    tok: token::ILLEGAL,
    pos: 0,
    lit: "",
    err: "illegal character U+0007",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "#",
    tok: token::ILLEGAL,
    pos: 0,
    lit: "",
    err: "illegal character U+0023 '#'",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "…",
    tok: token::ILLEGAL,
    pos: 0,
    lit: "",
    err: "illegal character U+2026 '…'",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "..",
    tok: token::PERIOD,
    pos: 0,
    lit: "",
    err: "",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "' '",
    tok: token::CHAR,
    pos: 0,
    lit: "' '",
    err: "",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "''",
    tok: token::CHAR,
    pos: 0,
    lit: "''",
    err: "illegal rune literal",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "'12'",
    tok: token::CHAR,
    pos: 0,
    lit: "'12'",
    err: "illegal rune literal",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "'123'",
    tok: token::CHAR,
    pos: 0,
    lit: "'123'",
    err: "illegal rune literal",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "'\\0'",
    tok: token::CHAR,
    pos: 3,
    lit: "'\\0'",
    err: "illegal character U+0027 ''' in escape sequence",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "'\\07'",
    tok: token::CHAR,
    pos: 4,
    lit: "'\\07'",
    err: "illegal character U+0027 ''' in escape sequence",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "'\\8'",
    tok: token::CHAR,
    pos: 2,
    lit: "'\\8'",
    err: "unknown escape sequence",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "'\\08'",
    tok: token::CHAR,
    pos: 3,
    lit: "'\\08'",
    err: "illegal character U+0038 '8' in escape sequence",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "'\\x'",
    tok: token::CHAR,
    pos: 3,
    lit: "'\\x'",
    err: "illegal character U+0027 ''' in escape sequence",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "'\\x0'",
    tok: token::CHAR,
    pos: 4,
    lit: "'\\x0'",
    err: "illegal character U+0027 ''' in escape sequence",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "'\\x0g'",
    tok: token::CHAR,
    pos: 4,
    lit: "'\\x0g'",
    err: "illegal character U+0067 'g' in escape sequence",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "'\\u'",
    tok: token::CHAR,
    pos: 3,
    lit: "'\\u'",
    err: "illegal character U+0027 ''' in escape sequence",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "'\\u0'",
    tok: token::CHAR,
    pos: 4,
    lit: "'\\u0'",
    err: "illegal character U+0027 ''' in escape sequence",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "'\\u00'",
    tok: token::CHAR,
    pos: 5,
    lit: "'\\u00'",
    err: "illegal character U+0027 ''' in escape sequence",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "'\\u000'",
    tok: token::CHAR,
    pos: 6,
    lit: "'\\u000'",
    err: "illegal character U+0027 ''' in escape sequence",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "'\\u000",
    tok: token::CHAR,
    pos: 6,
    lit: "'\\u000",
    err: "escape sequence not terminated",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "'\\u0000'",
    tok: token::CHAR,
    pos: 0,
    lit: "'\\u0000'",
    err: "",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "'\\U'",
    tok: token::CHAR,
    pos: 3,
    lit: "'\\U'",
    err: "illegal character U+0027 ''' in escape sequence",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "'\\U0'",
    tok: token::CHAR,
    pos: 4,
    lit: "'\\U0'",
    err: "illegal character U+0027 ''' in escape sequence",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "'\\U00'",
    tok: token::CHAR,
    pos: 5,
    lit: "'\\U00'",
    err: "illegal character U+0027 ''' in escape sequence",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "'\\U000'",
    tok: token::CHAR,
    pos: 6,
    lit: "'\\U000'",
    err: "illegal character U+0027 ''' in escape sequence",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "'\\U0000'",
    tok: token::CHAR,
    pos: 7,
    lit: "'\\U0000'",
    err: "illegal character U+0027 ''' in escape sequence",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "'\\U00000'",
    tok: token::CHAR,
    pos: 8,
    lit: "'\\U00000'",
    err: "illegal character U+0027 ''' in escape sequence",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "'\\U000000'",
    tok: token::CHAR,
    pos: 9,
    lit: "'\\U000000'",
    err: "illegal character U+0027 ''' in escape sequence",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "'\\U0000000'",
    tok: token::CHAR,
    pos: 10,
    lit: "'\\U0000000'",
    err: "illegal character U+0027 ''' in escape sequence",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "'\\U0000000",
    tok: token::CHAR,
    pos: 10,
    lit: "'\\U0000000",
    err: "escape sequence not terminated",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "'\\U00000000'",
    tok: token::CHAR,
    pos: 0,
    lit: "'\\U00000000'",
    err: "",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "'\\Uffffffff'",
    tok: token::CHAR,
    pos: 2,
    lit: "'\\Uffffffff'",
    err: "escape sequence is invalid Unicode code point",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "'",
    tok: token::CHAR,
    pos: 0,
    lit: "'",
    err: "rune literal not terminated",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "'\\",
    tok: token::CHAR,
    pos: 2,
    lit: "'\\",
    err: "escape sequence not terminated",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "'\n",
    tok: token::CHAR,
    pos: 0,
    lit: "'",
    err: "rune literal not terminated",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "'\n   ",
    tok: token::CHAR,
    pos: 0,
    lit: "'",
    err: "rune literal not terminated",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "\"\"",
    tok: token::STRING,
    pos: 0,
    lit: "\"\"",
    err: "",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "\"abc",
    tok: token::STRING,
    pos: 0,
    lit: "\"abc",
    err: "string literal not terminated",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "\"abc\n",
    tok: token::STRING,
    pos: 0,
    lit: "\"abc",
    err: "string literal not terminated",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "\"abc\n   ",
    tok: token::STRING,
    pos: 0,
    lit: "\"abc",
    err: "string literal not terminated",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "``",
    tok: token::STRING,
    pos: 0,
    lit: "``",
    err: "",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "`",
    tok: token::STRING,
    pos: 0,
    lit: "`",
    err: "raw string literal not terminated",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "/**/",
    tok: token::COMMENT,
    pos: 0,
    lit: "/**/",
    err: "",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "/*",
    tok: token::COMMENT,
    pos: 0,
    lit: "/*",
    err: "comment not terminated",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "077",
    tok: token::INT,
    pos: 0,
    lit: "077",
    err: "",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "078.",
    tok: token::FLOAT,
    pos: 0,
    lit: "078.",
    err: "",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "07801234567.",
    tok: token::FLOAT,
    pos: 0,
    lit: "07801234567.",
    err: "",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "078e0",
    tok: token::FLOAT,
    pos: 0,
    lit: "078e0",
    err: "",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "0E",
    tok: token::FLOAT,
    pos: 2,
    lit: "0E",
    err: "exponent has no digits",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "078",
    tok: token::INT,
    pos: 2,
    lit: "078",
    err: "invalid digit '8' in octal literal",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "07090000008",
    tok: token::INT,
    pos: 3,
    lit: "07090000008",
    err: "invalid digit '9' in octal literal",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "0x",
    tok: token::INT,
    pos: 2,
    lit: "0x",
    err: "hexadecimal literal has no digits",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "\"abc\x00def\"",
    tok: token::STRING,
    pos: 4,
    lit: "\"abc\x00def\"",
    err: "illegal character NUL",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "\"abc\x80def\"",
    tok: token::STRING,
    pos: 4,
    lit: "\"abc\x80def\"",
    err: "illegal UTF-8 encoding",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "\ufeff\ufeff",
    tok: token::ILLEGAL,
    pos: 3,
    lit: "\ufeff\ufeff",
    err: "illegal byte order mark",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "//\ufeff",
    tok: token::COMMENT,
    pos: 2,
    lit: "//\ufeff",
    err: "illegal byte order mark",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "'\ufeff" + "'",
    tok: token::CHAR,
    pos: 1,
    lit: "'\ufeff" + "'",
    err: "illegal byte order mark",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "\"" + "abc\ufeffdef" + "\"",
    tok: token::STRING,
    pos: 4,
    lit: "\"" + "abc\ufeffdef" + "\"",
    err: "illegal byte order mark",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "abc\x00def",
    tok: token::IDENT,
    pos: 3,
    lit: "abc",
    err: "illegal character NUL",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "abc\x00",
    tok: token::IDENT,
    pos: 3,
    lit: "abc",
    err: "illegal character NUL",
}, struct { src: string, tok: token::Token, pos: integer, lit: string, err: string } {
    src: "“abc”",
    tok: token::ILLEGAL,
    pos: 0,
    lit: "abc",
    err: "curly quotation mark '“' (use neutral '\"')",
}]

export function test_scan_errors(t: &testing::T) {
    for e in errors {
        check_error(t, e.src, e.tok, e.pos, e.lit, e.err)
    }
}

export function test_utf16(mutable t: &testing::T) {
    for src in ["\xfe\xff\x00p\x00a\x00c\x00k\x00a\x00g\x00e\x00 \x00p", "\xff\xfep\x00a\x00c\x00k\x00a\x00g\x00e\x00 \x00p\x00"] {
        let mutable got: [string] = nil
        let eh = function(posn: token::Position, msg: string) {
            got = got.appending(fmt::sprintf("#%d: %s", posn.offset, msg))
        }
        let mutable sc = Scanner {}
        sc.init(fset.add_file("", fset.base(), src.length()), src as [byte], eh, 0)
        sc.scan()
        let want = ["#0: illegal UTF-8 encoding (got UTF-16)", "#0: illegal character U+FFFD '�'"]
        if not slices::equal(got, want) {
            t.common.errorf("Scan(%q) returned errors %q, want %q", src, got, want)
        }
    }
}

// Verify that no comments show up as literal values when skipping comments.
export function test_issue10213(mutable t: &testing::T) {
    const SRC = "\n\t\tvar (\n\t\t\tA = 1 // foo\n\t\t)\n\n\t\tvar (\n\t\t\tB = 2\n\t\t\t// foo\n\t\t)\n\n\t\tvar C = 3 // foo\n\n\t\tvar D = 4\n\t\t// foo\n\n\t\tfunc anycode() {\n\t\t// foo\n\t\t}\n\t"
    let mutable s = Scanner {}
    s.init(fset.add_file("", fset.base(), SRC.length()), SRC as [byte], nil, 0)
    loop {
        let (pos, tok, lit) = s.scan()
        let class_val = tokenclass(tok)
        if lit != "" and class_val != KEYWORD and class_val != LITERAL and tok != token::SEMICOLON {
            t.common.errorf("%s: tok = %s, lit = %q", fset.position(pos), tok, lit)
        }
        if tok <= token::EOF {
            break
        }
    }
}

export function test_issue28112(mutable t: &testing::T) {
    const SRC = "... .. 0.. .."
    let tokens: [token::Token] = [
        token::ELLIPSIS, token::PERIOD, token::PERIOD, token::FLOAT, token::PERIOD, token::PERIOD,
        token::PERIOD, token::EOF
    ]
    let mutable s = Scanner {}
    s.init(fset.add_file("", fset.base(), SRC.length()), SRC as [byte], nil, 0)
    for want in tokens {
        let (pos, got, lit) = s.scan()
        if got != want {
            t.common.errorf("%s: got %s, want %s", fset.position(pos), got, want)
        }
        if tokenclass(got) == LITERAL and lit == "" {
            t.common.errorf("%s: for %s got empty literal string", fset.position(pos), got)
        }
    }
}

export function benchmark_scan(mutable b: &testing::B) {
    b.stop_timer()
    let mutable fset = token::new_file_set()
    let file = fset.add_file("", fset.base(), source.length())
    let mutable s = Scanner {}
    b.start_timer()
    {
        let mutable i = 0
        while i < b.n {
            s.init(file, source, nil, SCAN_COMMENTS)
            loop {
                let (_, tok, _) = s.scan()
                if tok == token::EOF {
                    break
                }
            }
            i += 1
        }
    }
}

export function benchmark_scan_files(mutable b: &testing::B) {
    for p in ["go/types/expr.go", "go/parser/parser.go", "net/http/server.go", "go/scanner/errors.go"] {
        b.run(p, function(mutable b: &testing::B) {
            b.stop_timer()
            let filename = filepath::join("..", "..", filepath::from_slash(p))
            let (src, err) = os::read_file(filename)
            if err != nil {
                b.common.fatal(err)
            }
            let mutable fset = token::new_file_set()
            let file = fset.add_file(filename, fset.base(), src.length())
            b.set_bytes(src.length() as int64)
            let mutable s = Scanner {}
            b.start_timer()
            {
                let mutable i = 0
                while i < b.n {
                    s.init(file, src, nil, SCAN_COMMENTS)
                    loop {
                        let (_, tok, _) = s.scan()
                        if tok == token::EOF {
                            break
                        }
                    }
                    i += 1
                }
            }
        })
    }
}

export function test_numbers(mutable t: &testing::T) {
    for test in [struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::INT,
        src: "0b0",
        tokens: "0b0",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::INT,
        src: "0b1010",
        tokens: "0b1010",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::INT,
        src: "0B1110",
        tokens: "0B1110",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::INT,
        src: "0b",
        tokens: "0b",
        err: "binary literal has no digits",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::INT,
        src: "0b0190",
        tokens: "0b0190",
        err: "invalid digit '9' in binary literal",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::INT,
        src: "0b01a0",
        tokens: "0b01 a0",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::FLOAT,
        src: "0b.",
        tokens: "0b.",
        err: "invalid radix point in binary literal",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::FLOAT,
        src: "0b.1",
        tokens: "0b.1",
        err: "invalid radix point in binary literal",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::FLOAT,
        src: "0b1.0",
        tokens: "0b1.0",
        err: "invalid radix point in binary literal",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::FLOAT,
        src: "0b1e10",
        tokens: "0b1e10",
        err: "'e' exponent requires decimal mantissa",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::FLOAT,
        src: "0b1P-1",
        tokens: "0b1P-1",
        err: "'P' exponent requires hexadecimal mantissa",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::IMAG,
        src: "0b10i",
        tokens: "0b10i",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::IMAG,
        src: "0b10.0i",
        tokens: "0b10.0i",
        err: "invalid radix point in binary literal",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::INT,
        src: "0o0",
        tokens: "0o0",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::INT,
        src: "0o1234",
        tokens: "0o1234",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::INT,
        src: "0O1234",
        tokens: "0O1234",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::INT,
        src: "0o",
        tokens: "0o",
        err: "octal literal has no digits",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::INT,
        src: "0o8123",
        tokens: "0o8123",
        err: "invalid digit '8' in octal literal",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::INT,
        src: "0o1293",
        tokens: "0o1293",
        err: "invalid digit '9' in octal literal",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::INT,
        src: "0o12a3",
        tokens: "0o12 a3",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::FLOAT,
        src: "0o.",
        tokens: "0o.",
        err: "invalid radix point in octal literal",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::FLOAT,
        src: "0o.2",
        tokens: "0o.2",
        err: "invalid radix point in octal literal",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::FLOAT,
        src: "0o1.2",
        tokens: "0o1.2",
        err: "invalid radix point in octal literal",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::FLOAT,
        src: "0o1E+2",
        tokens: "0o1E+2",
        err: "'E' exponent requires decimal mantissa",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::FLOAT,
        src: "0o1p10",
        tokens: "0o1p10",
        err: "'p' exponent requires hexadecimal mantissa",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::IMAG,
        src: "0o10i",
        tokens: "0o10i",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::IMAG,
        src: "0o10e0i",
        tokens: "0o10e0i",
        err: "'e' exponent requires decimal mantissa",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::INT,
        src: "0",
        tokens: "0",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::INT,
        src: "0123",
        tokens: "0123",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::INT,
        src: "08123",
        tokens: "08123",
        err: "invalid digit '8' in octal literal",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::INT,
        src: "01293",
        tokens: "01293",
        err: "invalid digit '9' in octal literal",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::INT,
        src: "0F.",
        tokens: "0 F .",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::INT,
        src: "0123F.",
        tokens: "0123 F .",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::INT,
        src: "0123456x",
        tokens: "0123456 x",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::INT,
        src: "1",
        tokens: "1",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::INT,
        src: "1234",
        tokens: "1234",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::INT,
        src: "1f",
        tokens: "1 f",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::IMAG,
        src: "0i",
        tokens: "0i",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::IMAG,
        src: "0678i",
        tokens: "0678i",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::FLOAT,
        src: "0.",
        tokens: "0.",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::FLOAT,
        src: "123.",
        tokens: "123.",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::FLOAT,
        src: "0123.",
        tokens: "0123.",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::FLOAT,
        src: ".0",
        tokens: ".0",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::FLOAT,
        src: ".123",
        tokens: ".123",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::FLOAT,
        src: ".0123",
        tokens: ".0123",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::FLOAT,
        src: "0.0",
        tokens: "0.0",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::FLOAT,
        src: "123.123",
        tokens: "123.123",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::FLOAT,
        src: "0123.0123",
        tokens: "0123.0123",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::FLOAT,
        src: "0e0",
        tokens: "0e0",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::FLOAT,
        src: "123e+0",
        tokens: "123e+0",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::FLOAT,
        src: "0123E-1",
        tokens: "0123E-1",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::FLOAT,
        src: "0.e+1",
        tokens: "0.e+1",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::FLOAT,
        src: "123.E-10",
        tokens: "123.E-10",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::FLOAT,
        src: "0123.e123",
        tokens: "0123.e123",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::FLOAT,
        src: ".0e-1",
        tokens: ".0e-1",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::FLOAT,
        src: ".123E+10",
        tokens: ".123E+10",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::FLOAT,
        src: ".0123E123",
        tokens: ".0123E123",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::FLOAT,
        src: "0.0e1",
        tokens: "0.0e1",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::FLOAT,
        src: "123.123E-10",
        tokens: "123.123E-10",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::FLOAT,
        src: "0123.0123e+456",
        tokens: "0123.0123e+456",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::FLOAT,
        src: "0e",
        tokens: "0e",
        err: "exponent has no digits",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::FLOAT,
        src: "0E+",
        tokens: "0E+",
        err: "exponent has no digits",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::FLOAT,
        src: "1e+f",
        tokens: "1e+ f",
        err: "exponent has no digits",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::FLOAT,
        src: "0p0",
        tokens: "0p0",
        err: "'p' exponent requires hexadecimal mantissa",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::FLOAT,
        src: "1.0P-1",
        tokens: "1.0P-1",
        err: "'P' exponent requires hexadecimal mantissa",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::IMAG,
        src: "0.i",
        tokens: "0.i",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::IMAG,
        src: ".123i",
        tokens: ".123i",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::IMAG,
        src: "123.123i",
        tokens: "123.123i",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::IMAG,
        src: "123e+0i",
        tokens: "123e+0i",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::IMAG,
        src: "123.E-10i",
        tokens: "123.E-10i",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::IMAG,
        src: ".123E+10i",
        tokens: ".123E+10i",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::INT,
        src: "0x0",
        tokens: "0x0",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::INT,
        src: "0x1234",
        tokens: "0x1234",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::INT,
        src: "0xcafef00d",
        tokens: "0xcafef00d",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::INT,
        src: "0XCAFEF00D",
        tokens: "0XCAFEF00D",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::INT,
        src: "0x",
        tokens: "0x",
        err: "hexadecimal literal has no digits",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::INT,
        src: "0x1g",
        tokens: "0x1 g",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::IMAG,
        src: "0xf00i",
        tokens: "0xf00i",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::FLOAT,
        src: "0x0p0",
        tokens: "0x0p0",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::FLOAT,
        src: "0x12efp-123",
        tokens: "0x12efp-123",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::FLOAT,
        src: "0xABCD.p+0",
        tokens: "0xABCD.p+0",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::FLOAT,
        src: "0x.0189P-0",
        tokens: "0x.0189P-0",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::FLOAT,
        src: "0x1.ffffp+1023",
        tokens: "0x1.ffffp+1023",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::FLOAT,
        src: "0x.",
        tokens: "0x.",
        err: "hexadecimal literal has no digits",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::FLOAT,
        src: "0x0.",
        tokens: "0x0.",
        err: "hexadecimal mantissa requires a 'p' exponent",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::FLOAT,
        src: "0x.0",
        tokens: "0x.0",
        err: "hexadecimal mantissa requires a 'p' exponent",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::FLOAT,
        src: "0x1.1",
        tokens: "0x1.1",
        err: "hexadecimal mantissa requires a 'p' exponent",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::FLOAT,
        src: "0x1.1e0",
        tokens: "0x1.1e0",
        err: "hexadecimal mantissa requires a 'p' exponent",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::FLOAT,
        src: "0x1.2gp1a",
        tokens: "0x1.2 gp1a",
        err: "hexadecimal mantissa requires a 'p' exponent",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::FLOAT,
        src: "0x0p",
        tokens: "0x0p",
        err: "exponent has no digits",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::FLOAT,
        src: "0xeP-",
        tokens: "0xeP-",
        err: "exponent has no digits",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::FLOAT,
        src: "0x1234PAB",
        tokens: "0x1234P AB",
        err: "exponent has no digits",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::FLOAT,
        src: "0x1.2p1a",
        tokens: "0x1.2p1 a",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::IMAG,
        src: "0xf00.bap+12i",
        tokens: "0xf00.bap+12i",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::INT,
        src: "0b_1000_0001",
        tokens: "0b_1000_0001",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::INT,
        src: "0o_600",
        tokens: "0o_600",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::INT,
        src: "0_466",
        tokens: "0_466",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::INT,
        src: "1_000",
        tokens: "1_000",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::FLOAT,
        src: "1_000.000_1",
        tokens: "1_000.000_1",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::IMAG,
        src: "10e+1_2_3i",
        tokens: "10e+1_2_3i",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::INT,
        src: "0x_f00d",
        tokens: "0x_f00d",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::FLOAT,
        src: "0x_f00d.0p1_2",
        tokens: "0x_f00d.0p1_2",
        err: "",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::INT,
        src: "0b__1000",
        tokens: "0b__1000",
        err: "'_' must separate successive digits",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::INT,
        src: "0o60___0",
        tokens: "0o60___0",
        err: "'_' must separate successive digits",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::INT,
        src: "0466_",
        tokens: "0466_",
        err: "'_' must separate successive digits",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::FLOAT,
        src: "1_.",
        tokens: "1_.",
        err: "'_' must separate successive digits",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::FLOAT,
        src: "0._1",
        tokens: "0._1",
        err: "'_' must separate successive digits",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::FLOAT,
        src: "2.7_e0",
        tokens: "2.7_e0",
        err: "'_' must separate successive digits",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::IMAG,
        src: "10e+12_i",
        tokens: "10e+12_i",
        err: "'_' must separate successive digits",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::INT,
        src: "0x___0",
        tokens: "0x___0",
        err: "'_' must separate successive digits",
    }, struct { tok: token::Token, src: string, tokens: string, err: string } {
        tok: token::FLOAT,
        src: "0x1.0_p0",
        tokens: "0x1.0_p0",
        err: "'_' must separate successive digits",
    }] {
        let mutable s = Scanner {}
        let mutable err: string = ""
        s.init(fset.add_file("", fset.base(), test.src.length()), test.src as [byte], function(_: token::Position, msg: string) {
            if err == "" {
                err = msg
            }
        }, 0)
        for (i, want) in strings::split(test.tokens, " ") {
            err = ""
            let (_, tok, mutable lit) = s.scan()
            when tok is {
                token::PERIOD => {
                    lit = "."
                }
                token::ADD => {
                    lit = "+"
                }
                token::SUB => {
                    lit = "-"
                }
            }
            if i == 0 {
                if tok != test.tok {
                    t.common.errorf("%q: got token %s; want %s", test.src, tok, test.tok)
                }
                if err != test.err {
                    t.common.errorf("%q: got error %q; want %q", test.src, err, test.err)
                }
            }
            if lit != want {
                t.common.errorf("%q: got literal %q (%s); want %s", test.src, lit, tok, want)
            }
        }
        let (_, mutable tok, _) = s.scan()
        if tok == token::SEMICOLON {
            (_, tok, _) = s.scan()
        }
        if tok != token::EOF {
            t.common.errorf("%q: got %s; want EOF", test.src, tok)
        }
    }
}

export function test_scan_reuse_semi_in_newline_comment(mutable t: &testing::T) {
    let mutable fset = token::new_file_set()
    const SRC = "identifier /*a\nb*/ + other"
    let mutable s = Scanner {}
    s.init(fset.add_file("test.go", -1, SRC.length()), SRC as [byte], function(pos: token::Position, msg: string) {
        t.common.fatal(msg)
    }, SCAN_COMMENTS)
    s.scan()
    let (_, mutable tok, _) = s.scan()
    if tok != token::COMMENT {
        t.common.fatalf("tok = %v; want = token.SEMICOLON", tok)
    }
    s.init(fset.add_file("test.go", -1, SRC.length()), SRC as [byte], function(pos: token::Position, msg: string) {
        t.common.fatal(msg)
    }, SCAN_COMMENTS)
    (_, tok, _) = s.scan()
    if tok != token::IDENT {
        t.common.fatalf("tok = %v; want = token.IDENT", tok)
    }
}

export function test_scanner_end(mutable t: &testing::T) {
    struct Tok {
        tok: token::Token,
        start: token::Pos,
        end: token::Pos,
    }
    let cases: [struct { name: string, src: string, end: [Tok] }] = [struct { name: string, src: string, end: [Tok] } { name: "operators", src: "+ - / >> == =", end: [
        Tok { tok: token::ADD, start: 1, end: 2 }, Tok { tok: token::SUB, start: 3, end: 4 },
        Tok { tok: token::QUO, start: 5, end: 6 }, Tok { tok: token::SHR, start: 7, end: 9 },
        Tok { tok: token::EQL, start: 10, end: 12 },
        Tok { tok: token::ASSIGN, start: 13, end: 14 }, Tok { tok: token::EOF, start: 14, end: 14 }
    ] }, struct { name: string, src: string, end: [Tok] } { name: "braces", src: "{([])}", end: [
        Tok { tok: token::LBRACE, start: 1, end: 2 }, Tok { tok: token::LPAREN, start: 2, end: 3 },
        Tok { tok: token::LBRACK, start: 3, end: 4 }, Tok { tok: token::RBRACK, start: 4, end: 5 },
        Tok { tok: token::RPAREN, start: 5, end: 6 }, Tok { tok: token::RBRACE, start: 6, end: 7 },
        Tok { tok: token::SEMICOLON, start: 7, end: 7 }, Tok { tok: token::EOF, start: 7, end: 7 }
    ] }, struct { name: string, src: string, end: [Tok] } { name: "literals", src: "\"foo\" 123 1.23 0b11", end: [
        Tok { tok: token::STRING, start: 1, end: 6 }, Tok { tok: token::INT, start: 7, end: 10 },
        Tok { tok: token::FLOAT, start: 11, end: 15 }, Tok { tok: token::INT, start: 16, end: 20 },
        Tok { tok: token::SEMICOLON, start: 20, end: 20 },
        Tok { tok: token::EOF, start: 20, end: 20 }
    ] }, struct { name: string, src: string, end: [Tok] } { name: "missing newline at the end of file", src: "foo", end: [Tok { tok: token::IDENT, start: 1, end: 4 }, Tok { tok: token::SEMICOLON, start: 4, end: 4 }, Tok { tok: token::EOF, start: 4, end: 4 }] }, struct { name: string, src: string, end: [Tok] } { name: "newline at the end of file", src: "foo\n", end: [Tok { tok: token::IDENT, start: 1, end: 4 }, Tok { tok: token::SEMICOLON, start: 4, end: 5 }, Tok { tok: token::EOF, start: 5, end: 5 }] }, struct { name: string, src: string, end: [Tok] } { name: "semicolon at the end of file", src: "foo;", end: [Tok { tok: token::IDENT, start: 1, end: 4 }, Tok { tok: token::SEMICOLON, start: 4, end: 5 }, Tok { tok: token::EOF, start: 5, end: 5 }] }, struct { name: string, src: string, end: [Tok] } { name: "semicolon and newline at the end of file", src: "foo;\n", end: [Tok { tok: token::IDENT, start: 1, end: 4 }, Tok { tok: token::SEMICOLON, start: 4, end: 5 }, Tok { tok: token::EOF, start: 6, end: 6 }] }, struct { name: string, src: string, end: [Tok] } { name: "newline in comment acting as semicolon", src: "foo /*\n*/ bar", end: [
        Tok { tok: token::IDENT, start: 1, end: 4 },
        Tok { tok: token::COMMENT, start: 5, end: 10 },
        Tok { tok: token::SEMICOLON, start: 7, end: 8 },
        Tok { tok: token::IDENT, start: 11, end: 14 },
        Tok { tok: token::SEMICOLON, start: 14, end: 14 },
        Tok { tok: token::EOF, start: 14, end: 14 }
    ] }, struct { name: string, src: string, end: [Tok] } { name: "BOM", src: "\uFEFFfoo", end: [Tok { tok: token::IDENT, start: 4, end: 7 }, Tok { tok: token::SEMICOLON, start: 7, end: 7 }, Tok { tok: token::EOF, start: 7, end: 7 }] }]
    for tt in cases {
        t.run(tt.name, function(mutable t: &testing::T) {
            let mutable fset = token::new_file_set()
            let mutable s = Scanner {}
            let error_handler = function(_: token::Position, msg: string) {
                t.common.fatal(msg)
            }
            s.init(fset.add_file("test.go", -1, tt.src.length()), tt.src as [byte], error_handler, SCAN_COMMENTS)
            {
                let end = s.end()
                if end != token::NO_POS {
                    t.common.errorf("after init: s.End() = %v; want token.NoPos", end)
                }
            }
            let mutable got: [Tok] = nil
            loop {
                let (pos, tok_typ, _) = s.scan()
                got = got.appending(Tok { tok: tok_typ, start: pos, end: s.end() })
                if tok_typ == token::EOF {
                    break
                }
            }
            if not slices::equal(got, tt.end) {
                t.common.fatalf("input %q: got = %v; want = %v", tt.src, got, tt.end)
            }
        })
    }
}

export function test_scanner_end_reuse(mutable t: &testing::T) {
    let mutable fset = token::new_file_set()
    const SRC = "identifier /*a\nb*/ + other"
    let mutable s = Scanner {}
    s.init(fset.add_file("test.go", -1, SRC.length()), SRC as [byte], function(pos: token::Position, msg: string) {
        t.common.fatal(msg)
    }, SCAN_COMMENTS)
    s.scan()
    s.scan()
    let (_, tok, _) = s.scan()
    if tok != token::SEMICOLON {
        t.common.fatalf("tok = %v; want = token.SEMICOLON", tok)
    }
    s.init(fset.add_file("test.go", -1, SRC.length()), SRC as [byte], function(pos: token::Position, msg: string) {
        t.common.fatal(msg)
    }, SCAN_COMMENTS)
    {
        let end = s.end()
        if end != token::NO_POS {
            t.common.errorf("s.End() = %v; want token.NoPos", end)
        }
    }
}
