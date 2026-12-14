// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/types2/errorcalls_test.go
module types2_test

import cmd.compile.internal.syntax
import strconv
import testing

const ERRORF_MIN_ARG_COUNT = 4

const ERRORF_FORMAT_INDEX = 2

// test_error_calls makes sure that check.errorf calls have at least
// errorfMinArgCount arguments (otherwise we should use check.error)
// and use balanced parentheses/brackets.
export function test_error_calls(mutable t: &testing::T) {
    let (files, err) = pkg_files(".")
    if err != nil {
        t.common.fatal(err)
    }
    for file in files {
        syntax::inspect(file, function(n: syntax::Node) -> boolean {
            let (mutable call, _) = try_as<&syntax::CallExpr>(n)
            if call == nil {
                return true
            }
            let (selx, _) = try_as<&syntax::SelectorExpr>(call.fun)
            if selx == nil {
                return true
            }
            if not (is_name(selx.x, "check") and is_name(selx.sel, "errorf")) {
                return true
            }
            {
                let n = call.arg_list.length()
                if n < ERRORF_MIN_ARG_COUNT {
                    t.common.errorf("%s: got %d arguments, want at least %d", call.expr.node.pos(), n, ERRORF_MIN_ARG_COUNT)
                    return false
                }
            }
            let format = call.arg_list[ERRORF_FORMAT_INDEX]
            syntax::inspect(format, function(n: syntax::Node) -> boolean {
                {
                    let (mutable lit, _) = try_as<&syntax::BasicLit>(n)
                    if lit != nil and lit.kind == syntax::STRING_LIT {
                        {
                            let (s, err) = strconv::unquote(lit.value)
                            if err == nil {
                                if not balanced_parentheses(s) {
                                    t.common.errorf("%s: unbalanced parentheses/brackets", lit.expr.node.pos())
                                }
                            }
                        }
                        return false
                    }
                }
                return true
            })
            return false
        })
    }
}

function is_name(n: syntax::Node, name: string) -> boolean {
    {
        let (n, ok) = try_as<&syntax::Name>(n)
        if ok {
            return n.value == name
        }
    }
    return false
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
