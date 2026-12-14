// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package lex implements lexical analysis for the assembler.

// Translated from go1.27.5 src/cmd/asm/internal/lex/lex.go
module lex

import fmt
import log
import os
import strings
import text.scanner
import cmd.internal.src

// A ScanToken represents an input item. It is a simple wrapping of character, as
// returned by text/scanner.Scanner, plus a couple of extra values.
export type ScanToken = character

// Asm defines some two-character lexemes. We make up
// a character/ScanToken value for them - ugly but simple.
export const LSH: ScanToken = -1000

export const RSH: ScanToken = -1001

export const ARR: ScanToken = -1002

export const ROT: ScanToken = -1003

export const INCLUDE: ScanToken = -1004

export const BUILD_COMMENT: ScanToken = -1005

const MACRO_NAME: ScanToken = -1006

// is_register_shift reports whether the token is one of the ARM register shift operators.
export function is_register_shift(r: ScanToken) -> boolean {
    return ROT <= r and r <= LSH
}

export function (t: ScanToken).string() -> string {
    when t is {
        scanner::EOF => {
            return "EOF"
        }
        scanner::IDENT => {
            return "identifier"
        }
        scanner::INT => {
            return "integer constant"
        }
        scanner::FLOAT => {
            return "float constant"
        }
        scanner::CHAR => {
            return "rune constant"
        }
        scanner::STRING => {
            return "string constant"
        }
        scanner::RAW_STRING => {
            return "raw string constant"
        }
        scanner::COMMENT => {
            return "comment"
        }
        _ => {
            return fmt::sprintf("%q", t as character)
        }
    }
}

// new_lexer returns a lexer for the named file and the given link context.
export function new_lexer(name: string) -> TokenReader {
    let mutable input = new_input(name)
    let (fd, err) = os::open(name)
    if err != nil {
        log::fatalf("%s\n", err)
    }
    input.push(new_tokenizer(name, fd, fd))
    return input
}

// A TokenReader is like a reader, but returns lex tokens of type Token. It also can tell you what
// the text of the most recently returned token is, and where it was found.
// The underlying scanner elides all spaces except newline, so the input looks like a stream of
// Tokens; original spacing is lost but we don't need it.
export interface TokenReader {
    function next() -> ScanToken
    function text() -> string
    function file() -> string
    function base() -> &src::PosBase
    function set_base(_: &src::PosBase)
    function line() -> integer
    function col() -> integer
    function close()
}

// A Token is a scan token plus its string value.
// A macro is stored as a sequence of Tokens with spaces stripped.
export struct Token {
    export scan_token: ScanToken,
    text: string,
}

// make returns a Token with the given character (ScanToken) and text representation.
export function make(token: ScanToken, mutable text: string) -> Token {
    text = strings::replace_all(text, "\u00B7", ".")
    text = strings::replace_all(text, "\u2215", "/")
    return Token { scan_token: token, text: text }
}

export function (l: Token).string() -> string {
    return l.text
}

// A Macro represents the definition of a #defined macro.
export struct Macro {
    name: string,
    args: [string],
    tokens: [Token],
}

// tokenize turns a string into a list of Tokens; used to parse the -D flag and in tests.
export function tokenize(str: string) -> [Token] {
    let mutable t = new_tokenizer("command line", strings::new_reader(str), nil)
    let mutable tokens: [Token] = nil
    loop {
        let tok = t.next()
        if tok == scanner::EOF {
            break
        }
        tokens = tokens.appending(make(tok, t.text()))
    }
    return tokens
}
