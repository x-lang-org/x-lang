// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/reflectlite/set_test.go
module reflectlite_test

import bytes
import go.ast
import go.token
import internal.reflectlite as .
import io
import testing
import unsafe as _

//go:linkname test_implicit_set_conversion internal/reflectlite.TestImplicitSetConversion
export function test_implicit_set_conversion(mutable t: &testing::T) {
    let mutable r: io::Reader = nil
    let b = &bytes::Buffer {}
    let rv = value_of(&r).elem()
    rv.set(value_of(b))
    if r != b {
        t.errorf("after Set: r=%T(%v)", r, r)
    }
}

//go:linkname implements_tests internal/reflectlite.implementsTests
let implements_tests: [struct { x: any, t: any, b: boolean }] = [
    struct { x: any, t: any, b: boolean } { x: &(&bytes::Buffer)::zero(), t: &io::Reader::zero(), b: true },
    struct { x: any, t: any, b: boolean } { x: &bytes::Buffer {}, t: &io::Reader::zero(), b: false },
    struct { x: any, t: any, b: boolean } { x: &(&bytes::Buffer)::zero(), t: &io::ReaderAt::zero(), b: false },
    struct { x: any, t: any, b: boolean } { x: &(&ast::Ident)::zero(), t: &ast::Expr::zero(), b: true },
    struct { x: any, t: any, b: boolean } { x: &(&NotAnExpr)::zero(), t: &ast::Expr::zero(), b: false },
    struct { x: any, t: any, b: boolean } { x: &(&ast::Ident)::zero(), t: &NotASTExpr::zero(), b: false },
    struct { x: any, t: any, b: boolean } { x: &NotASTExpr::zero(), t: &ast::Expr::zero(), b: false },
    struct { x: any, t: any, b: boolean } { x: &ast::Expr::zero(), t: &NotASTExpr::zero(), b: false },
    struct { x: any, t: any, b: boolean } { x: &(&NotAnExpr)::zero(), t: &NotASTExpr::zero(), b: true },
    struct { x: any, t: any, b: boolean } { x: &MapError::zero(), t: &Error::zero(), b: true },
    struct { x: any, t: any, b: boolean } { x: &(&MapError)::zero(), t: &Error::zero(), b: true }
]

struct NotAnExpr {}

export function (NotAnExpr).pos() -> token::Pos {
    return token::NO_POS
}

export function (NotAnExpr).end() -> token::Pos {
    return token::NO_POS
}

function (NotAnExpr).expr_node() {
}

interface NotASTExpr {
    function pos() -> token::Pos
    function end() -> token::Pos
    private function expr_node()
}

type MapError = {string: string}

export function (MapError).error() -> string {
    return "mapError"
}

//go:linkname test_implements internal/reflectlite.TestImplements
export function test_implements(mutable t: &testing::T) {
    for tt in implements_tests {
        let xv = type_of(tt.x).elem()
        let xt = type_of(tt.t).elem()
        {
            let b = xv.implements(xt)
            if b != tt.b {
                t.errorf("(%s).Implements(%s) = %v, want %v", type_string(xv), type_string(xt), b, tt.b)
            }
        }
    }
}

//go:linkname assignable_tests internal/reflectlite.assignableTests
let assignable_tests: [struct { x: any, t: any, b: boolean }] = [
    struct { x: any, t: any, b: boolean } { x: &Channel<integer>::zero(), t: &Channel<integer>::zero(), b: true },
    struct { x: any, t: any, b: boolean } { x: &Channel<integer>::zero(), t: &Channel<integer>::zero(), b: false },
    struct { x: any, t: any, b: boolean } { x: &(&integer)::zero(), t: &IntPtr::zero(), b: true },
    struct { x: any, t: any, b: boolean } { x: &IntPtr::zero(), t: &(&integer)::zero(), b: true },
    struct { x: any, t: any, b: boolean } { x: &IntPtr::zero(), t: &IntPtr1::zero(), b: false },
    struct { x: any, t: any, b: boolean } { x: &Ch::zero(), t: &Channel<any>::zero(), b: true }
]

export type IntPtr = &integer

export type IntPtr1 = &integer

export type Ch = Channel<any>

//go:linkname test_assignable_to internal/reflectlite.TestAssignableTo
export function test_assignable_to(mutable t: &testing::T) {
    for (i, tt) in assignable_tests.extend(implements_tests) {
        let xv = type_of(tt.x).elem()
        let xt = type_of(tt.t).elem()
        {
            let b = xv.assignable_to(xt)
            if b != tt.b {
                t.errorf("%d:AssignableTo: got %v, want %v", i, b, tt.b)
            }
        }
    }
}
