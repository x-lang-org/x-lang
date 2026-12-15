// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/go/types/errorcalls_test.x
module types_test

import go.scanner
import go.token
import os
import strconv
import strings
import testing

const ERRORF_MIN_ARG_COUNT = 4

const ERRORF_FORMAT_INDEX = 2

// test_error_calls makes sure that check.errorf calls have at least
// errorfMinArgCount arguments (otherwise we should use check.error)
// and use balanced parentheses/brackets.
// X source files cannot be parsed by go/parser, so scan them lexically.
export function test_error_calls(mutable t: &testing::T) {
    let fset = token::new_file_set()
    let (filenames, err) = pkg_filenames(".", true)
    if err != nil {
        t.fatal(err)
    }
    for filename in filenames {
        if not strings::has_suffix(filename, ".x") {
            continue
        }
        scan_error_calls(t, fset, filename)
    }
}

function scan_error_calls(mutable t: &testing::T, fset: &token::FileSet, filename: string) {
    let (src, err) = os::read_file(filename)
    if err != nil {
        t.fatal(err)
    }
    let file = fset.add_file(filename, fset.base(), src.length())
    let mutable s = scanner::Scanner {}
    s.init(file, src, nil, 0)
    let mutable t0: token::Token = token::ILLEGAL
    let mutable t1: token::Token = token::ILLEGAL
    let mutable t2: token::Token = token::ILLEGAL
    let mutable l0 = ""
    let mutable l2 = ""
    let mutable done = false
    while not done {
        let (pos, tok, lit) = s.scan()
        if tok == token::EOF {
            break
        }
        if tok == token::LPAREN and t0 == token::IDENT and l0 == "errorf" and t1 == token::PERIOD and t2 == token::IDENT and l2 == "check" {
            check_errorf_call(t, fset, &s, pos)
            t0 = token::RPAREN
            t1 = token::ILLEGAL
            t2 = token::ILLEGAL
            l0 = ""
            l2 = ""
            continue
        }
        t2 = t1
        t1 = t0
        t0 = tok
        l2 = l0
        l0 = lit
    }
}

function check_errorf_call(mutable t: &testing::T, fset: &token::FileSet, mutable s: &scanner::Scanner, lparen_pos: token::Pos) {
    let mutable depth = 1
    let mutable arg_index = 0
    let mutable arg_count = 1
    let mutable eof = false
    while depth > 0 and not eof {
        let (pos, tok, lit) = s.scan()
        when tok is {
            token::EOF => {
                eof = true
            }
            token::COMMA => {
                if depth == 1 {
                    arg_count += 1
                    arg_index += 1
                }
            }
            token::STRING => {
                if arg_index == ERRORF_FORMAT_INDEX {
                    let (str, err) = strconv::unquote(lit)
                    if err == nil and not balanced_parentheses(str) {
                        t.errorf("%s: unbalanced parentheses/brackets", fset.position(pos))
                    }
                }
            }
            token::LPAREN | token::LBRACK | token::LBRACE => {
                depth += 1
            }
            token::RPAREN | token::RBRACK | token::RBRACE => {
                depth -= 1
            }
            _ => {
            }
        }
    }
    if arg_count < ERRORF_MIN_ARG_COUNT {
        t.errorf("%s: got %d arguments, want at least %d", fset.position(lparen_pos), arg_count, ERRORF_MIN_ARG_COUNT)
    }
}

function balanced_parentheses(s: string) -> boolean {
    let mutable stack: [byte] = nil
    for ch in s {
        let mutable open: byte = 0
        when ch is {
            '(' | '[' | '{' => {
                stack = stack.appending(ch as byte)
                continue
            }
            ')' => {
                open = '('
            }
            ']' => {
                open = '['
            }
            '}' => {
                open = '{'
            }
            _ => {
                continue
            }
        }
        let top = stack.length() - 1
        if top < 0 or stack[top] != open {
            return false
        }
        stack = stack[..<top]
    }
    return stack.length() == 0
}
