// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/types/exprstring_test.go
module types_test

import go.parser
import testing
import go.types as .

let test_exprs: [TestEntry] = [
    dup("x"), dup("true"), dup("42"), dup("3.1415"), dup("2.71828i"), dup("'a'"),
    dup("\"foo\""), dup("`bar`"), dup("any"),
    TestEntry { src: "func(){}", str: "(func() literal)" },
    TestEntry { src: "func(x int) complex128 {}", str: "(func(x int) complex128 literal)" },
    TestEntry { src: "[]int{1, 2, 3}", str: "[]int{…}" }, dup("[1 << 10]byte"), dup("[]int"),
    dup("*int"), dup("struct{x int}"), dup("func()"), dup("func(int, float32) string"),
    dup("interface{m()}"), dup("interface{m() string; n(x int)}"), dup("interface{~int}"),
    dup("map[string]int"), dup("chan E"), dup("<-chan E"), dup("chan<- E"),
    dup("interface{int}"), dup("interface{~int}"),
    dup("interface{~a | ~b | ~c; ~int | ~string; float64; m()}"),
    dup("interface{int | string}"), dup("interface{~int | ~string; float64; m()}"),
    dup("interface{~T[int, string] | string}"), dup("x[T]"), dup("x[N | A | S]"),
    dup("x[N, A]"), dup("(x)"), dup("x.f"), dup("a[i]"), dup("s[:]"), dup("s[i:]"),
    dup("s[:j]"), dup("s[i:j]"), dup("s[:j:k]"), dup("s[i:j:k]"), dup("x.(T)"),
    dup("x.([10]int)"), dup("x.([...]int)"), dup("x.(struct{})"),
    dup("x.(struct{x int; y, z float32; E})"), dup("x.(func())"), dup("x.(func(x int))"),
    dup("x.(func() int)"), dup("x.(func(x, y int, z float32) (r int))"),
    dup("x.(func(a, b, c int))"), dup("x.(func(x ...T))"), dup("x.(interface{})"),
    dup("x.(interface{m(); n(x int); E})"), dup("x.(interface{m(); n(x int) T; E; F})"),
    dup("x.(map[K]V)"), dup("x.(chan E)"), dup("x.(<-chan E)"), dup("x.(chan<- chan int)"),
    dup("x.(chan<- <-chan int)"), dup("x.(<-chan chan int)"), dup("x.(chan (<-chan int))"),
    dup("f()"), dup("f(x)"), dup("int(x)"), dup("f(x, x + y)"), dup("f(s...)"),
    dup("f(a, s...)"), dup("f[T]()"), dup("f[T](T)"), dup("f[T, T1]()"),
    dup("f[T, T1](T, T1)"), dup("*x"), dup("&x"), dup("x + y"), dup("x + y << (2 * s)")
]

export function test_expr_string(mutable t: &testing::T) {
    for test in test_exprs {
        let (x, err) = parser::parse_expr(test.src)
        if err != nil {
            t.common.errorf("%s: %s", test.src, err)
            continue
        }
        {
            let got = expr_string(x)
            if got != test.str {
                t.common.errorf("%s: got %s, want %s", test.src, got, test.str)
            }
        }
    }
}
