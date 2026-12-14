// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/reflect/set_test.go
module reflect_test

import bytes
import go.ast
import go.token
import io
import reflect as .
import strings
import testing
import unsafe

//go:linkname test_implicit_map_conversion reflect.TestImplicitMapConversion
export function test_implicit_map_conversion(mutable t: &testing::T) {
    {
        let m = ({integer: integer})::new()
        let mv = value_of(m)
        mv.set_map_index(value_of(1), value_of(2))
        let (x, ok) = m[1]
        if x != 2 {
            t.errorf("#1 after SetMapIndex(1,2): %d, %t (map=%v)", x, ok, m)
        }
        {
            let n = assert_as<integer>(mv.map_index(value_of(1)).interface())
            if n != 2 {
                t.errorf("#1 MapIndex(1) = %d", n)
            }
        }
    }
    {
        let m = ({any: integer})::new()
        let mv = value_of(m)
        mv.set_map_index(value_of(1), value_of(2))
        let (x, ok) = m[1]
        if x != 2 {
            t.errorf("#2 after SetMapIndex(1,2): %d, %t (map=%v)", x, ok, m)
        }
        {
            let n = assert_as<integer>(mv.map_index(value_of(1)).interface())
            if n != 2 {
                t.errorf("#2 MapIndex(1) = %d", n)
            }
        }
    }
    {
        let m = ({integer: any})::new()
        let mv = value_of(m)
        mv.set_map_index(value_of(1), value_of(2))
        let (x, ok) = m[1]
        if x != 2 {
            t.errorf("#3 after SetMapIndex(1,2): %d, %t (map=%v)", x, ok, m)
        }
        {
            let n = assert_as<integer>(mv.map_index(value_of(1)).interface())
            if n != 2 {
                t.errorf("#3 MapIndex(1) = %d", n)
            }
        }
    }
    {
        let m = ({any: any})::new()
        let mv = value_of(m)
        mv.set_map_index(value_of(1), value_of(2))
        let (x, ok) = m[1]
        if x != 2 {
            t.errorf("#4 after SetMapIndex(1,2): %d, %t (map=%v)", x, ok, m)
        }
        {
            let n = assert_as<integer>(mv.map_index(value_of(1)).interface())
            if n != 2 {
                t.errorf("#4 MapIndex(1) = %d", n)
            }
        }
    }
    {
        let m = ({io::Reader: io::Writer})::new()
        let mv = value_of(m)
        let b1 = &bytes::Buffer {}
        let b2 = &bytes::Buffer {}
        mv.set_map_index(value_of(b1), value_of(b2))
        let (x, ok) = m[b1]
        if x != b2 {
            t.errorf("#5 after SetMapIndex(b1, b2): %p (!= %p), %t (map=%v)", x, b2, ok, m)
        }
        {
            let p = mv.map_index(value_of(b1)).elem().unsafe_pointer()
            if p != b2 as unsafe::Pointer {
                t.errorf("#5 MapIndex(b1) = %#x want %p", p, b2)
            }
        }
    }
    {
        let m = ({Channel<integer>: Channel<integer>})::new()
        let mv = value_of(m)
        let c1 = Channel<integer>::new()
        let c2 = Channel<integer>::new()
        mv.set_map_index(value_of(c1), value_of(c2))
        let (x, ok) = m[c1]
        if x != c2 {
            t.errorf("#6 after SetMapIndex(c1, c2): %p (!= %p), %t (map=%v)", x, c2, ok, m)
        }
        {
            let p = mv.map_index(value_of(c1)).unsafe_pointer()
            if p != value_of(c2).unsafe_pointer() {
                t.errorf("#6 MapIndex(c1) = %#x want %p", p, c2)
            }
        }
    }
    {
        // convert identical underlying types
        type MyBuffer = bytes::Buffer
        let m = ({&MyBuffer: &bytes::Buffer})::new()
        let mv = value_of(m)
        let b1 = &MyBuffer {}
        let b2 = &bytes::Buffer {}
        mv.set_map_index(value_of(b1), value_of(b2))
        let (x, ok) = m[b1]
        if x != b2 {
            t.errorf("#7 after SetMapIndex(b1, b2): %p (!= %p), %t (map=%v)", x, b2, ok, m)
        }
        {
            let p = mv.map_index(value_of(b1)).unsafe_pointer()
            if p != b2 as unsafe::Pointer {
                t.errorf("#7 MapIndex(b1) = %#x want %p", p, b2)
            }
        }
    }
}

//go:linkname test_implicit_set_conversion reflect.TestImplicitSetConversion
export function test_implicit_set_conversion(mutable t: &testing::T) {
    let mutable r: io::Reader = nil
    let b = &bytes::Buffer {}
    let rv = value_of(&r).elem()
    rv.set(value_of(b))
    if r != b {
        t.errorf("after Set: r=%T(%v)", r, r)
    }
}

//go:linkname test_implicit_send_conversion reflect.TestImplicitSendConversion
export function test_implicit_send_conversion(mutable t: &testing::T) {
    let c = Channel<io::Reader>::new(10)
    let b = &bytes::Buffer {}
    value_of(c).send(value_of(b))
    {
        let bb = c.receive()
        if bb != b {
            t.errorf("Received %p != %p", bb, b)
        }
    }
}

//go:linkname test_implicit_call_conversion reflect.TestImplicitCallConversion
export function test_implicit_call_conversion(mutable t: &testing::T) {
    let fv = value_of(io::write_string)
    let mutable b = &strings::Builder {}
    fv.call([value_of(b), value_of("hello world")])
    if b.string() != "hello world" {
        t.errorf("After call: string=%q want %q", b.string(), "hello world")
    }
}

//go:linkname test_implicit_append_conversion reflect.TestImplicitAppendConversion
export function test_implicit_append_conversion(mutable t: &testing::T) {
    let mutable s: [io::Reader] = []
    let sv = value_of(&s).elem()
    let b = &bytes::Buffer {}
    sv.set(append(sv, value_of(b)))
    if s.length() != 1 or s[0] != b {
        t.errorf("after append: s=%v want [%p]", s, b)
    }
}

//go:linkname implements_tests reflect.implementsTests
let implements_tests: [struct { x: any, t: any, b: boolean }] = [
    struct { x: any, t: any, b: boolean } { x: &(&bytes::Buffer)::zero(), t: &io::Reader::zero(), b: true },
    struct { x: any, t: any, b: boolean } { x: &bytes::Buffer {}, t: &io::Reader::zero(), b: false },
    struct { x: any, t: any, b: boolean } { x: &(&bytes::Buffer)::zero(), t: &io::ReaderAt::zero(), b: false },
    struct { x: any, t: any, b: boolean } { x: &(&ast::Ident)::zero(), t: &ast::Expr::zero(), b: true },
    struct { x: any, t: any, b: boolean } { x: &(&NotAnExpr)::zero(), t: &ast::Expr::zero(), b: false },
    struct { x: any, t: any, b: boolean } { x: &(&ast::Ident)::zero(), t: &NotASTExpr::zero(), b: false },
    struct { x: any, t: any, b: boolean } { x: &NotASTExpr::zero(), t: &ast::Expr::zero(), b: false },
    struct { x: any, t: any, b: boolean } { x: &ast::Expr::zero(), t: &NotASTExpr::zero(), b: false },
    struct { x: any, t: any, b: boolean } { x: &(&NotAnExpr)::zero(), t: &NotASTExpr::zero(), b: true }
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

//go:linkname test_implements reflect.TestImplements
export function test_implements(mutable t: &testing::T) {
    for tt in implements_tests {
        let xv = type_of(tt.x).elem()
        let xt = type_of(tt.t).elem()
        {
            let b = xv.implements(xt)
            if b != tt.b {
                t.errorf("(%s).Implements(%s) = %v, want %v", xv.string(), xt.string(), b, tt.b)
            }
        }
    }
}

//go:linkname assignable_tests reflect.assignableTests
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

//go:linkname test_assignable_to reflect.TestAssignableTo
export function test_assignable_to(mutable t: &testing::T) {
    for tt in assignable_tests.extend(implements_tests) {
        let xv = type_of(tt.x).elem()
        let xt = type_of(tt.t).elem()
        {
            let b = xv.assignable_to(xt)
            if b != tt.b {
                t.errorf("(%s).AssignableTo(%s) = %v, want %v", xv.string(), xt.string(), b, tt.b)
            }
        }
    }
}
