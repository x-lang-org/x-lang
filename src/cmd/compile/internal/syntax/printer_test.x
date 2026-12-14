// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/syntax/printer_test.go
module syntax

import fmt
import io
import os
import strings
import testing

export function test_print(mutable t: &testing::T) {
    if testing::short() {
        t.skip("skipping test in short mode")
    }
    let (ast, _) = parse_file(*src_, function(err: Error) {
        t.error(err)
    }, nil, 0)
    if ast != nil {
        fprint(test_out(), ast, LINE_FORM)
        fmt::println()
    }
}

struct ShortBuffer {
    buf: [byte],
}

export function (mutable w: &ShortBuffer).write(data: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    w.buf = w.buf.extend(data)
    n = data.length()
    if w.buf.length() > 10 {
        err = io::err_short_buffer
    }
    return (n, err)
}

export function test_print_error(mutable t: &testing::T) {
    const SRC = "package p; var x int"
    let (ast, mutable err) = parse(nil, strings::new_reader(SRC), nil, nil, 0)
    if err != nil {
        t.fatal(err)
    }
    let mutable buf = ShortBuffer {}
    (_, err) = fprint(&buf, ast, 0)
    if err == nil or err != io::err_short_buffer {
        t.errorf("got err = %s, want %s", err, io::err_short_buffer)
    }
}

let string_tests: [[string; 2]] = [
    dup("package p"),
    dup("package p; type _ int; type T1 = struct{}; type ( _ *struct{}; T2 = float32 )"),
    dup("package p; type _[T any] struct{}"),
    dup("package p; type _[A, B, C interface{m()}] struct{}"),
    dup("package p; type _[T any, A, B, C interface{m()}, X, Y, Z interface{~int}] struct{}"),
    dup("package p; type _[P *struct{}] struct{}"), dup("package p; type _[P *T,] struct{}"),
    dup("package p; type _[P *T, _ any] struct{}"),
    ([string; 2]) { "package p; type _[P (*T),] struct{}", "package p; type _[P *T,] struct{}" },
    ([string; 2]) { "package p; type _[P (*T), _ any] struct{}", "package p; type _[P *T, _ any] struct{}" },
    ([string; 2]) { "package p; type _[P (T),] struct{}", "package p; type _[P T] struct{}" },
    ([string; 2]) { "package p; type _[P (T), _ any] struct{}", "package p; type _[P T, _ any] struct{}" },
    ([string; 2]) { "package p; type _[P (*struct{})] struct{}", "package p; type _[P *struct{}] struct{}" },
    ([string; 2]) { "package p; type _[P ([]int)] struct{}", "package p; type _[P []int] struct{}" },
    ([string; 2]) { "package p; type _[P ([]int) | int] struct{}", "package p; type _[P []int | int] struct{}" },
    dup("package p; type _[P *[]int] struct{}"), dup("package p; type _[P T | T] struct{}"),
    dup("package p; type _[P T | T | T | T] struct{}"),
    dup("package p; type _[P *T | T, Q T] struct{}"),
    dup("package p; type _[P *[]T | T] struct{}"),
    dup("package p; type _[P *T | T | T | T | ~T] struct{}"),
    dup("package p; type _[P *T | T | T | ~T | T] struct{}"),
    dup("package p; type _[P *T | T | struct{} | T] struct{}"),
    dup("package p; type _[P <-chan int] struct{}"),
    dup("package p; type _[P *T | struct{} | T] struct{}"),
    dup("package p; type _[P *T,] struct{}"), dup("package p; type _[P *T | T,] struct{}"),
    dup("package p; type _[P *T | <-T | T,] struct{}"), dup("package p; type _ []byte"),
    dup("package p; type _ [n]byte"), dup("package p; type _ [P(T)]byte"),
    dup("package p; type _ [P((T))]byte"), dup("package p; type _ [P * *T]byte"),
    dup("package p; type _ [P * T]byte"), dup("package p; type _ [P(*T)]byte"),
    dup("package p; type _ [P(**T)]byte"), dup("package p; type _ [P * T - T]byte"),
    dup("package p; type _ [P * T - T]byte"), dup("package p; type _ [P * T | T]byte"),
    dup("package p; type _ [P * T | <-T | T]byte"), dup("package p; func _[T any]()"),
    dup("package p; func _[A, B, C interface{m()}]()"),
    dup("package p; func _[T any, A, B, C interface{m()}, X, Y, Z interface{~int}]()"),
    dup("package p; func _[P *T]() {}"), dup("package p; func _[P *T | T | T | T | ~T]() {}"),
    dup("package p; func _[P *T | T | struct{} | T]() {}"),
    dup("package p; func _[P ~int, Q int | string]() {}"),
    dup("package p; func _[P struct{f int}, Q *P]() {}"), dup("package p; func (R[T]) _()"),
    dup("package p; func (*R[A, B, C]) _()"), dup("package p; func (_ *R[A, B, C]) _()"),
    dup("package p; type _ chan chan int"), dup("package p; type _ chan (<-chan int)"),
    dup("package p; type _ chan chan<- int"), dup("package p; type _ <-chan chan int"),
    dup("package p; type _ <-chan <-chan int"), dup("package p; type _ <-chan chan<- int"),
    dup("package p; type _ chan<- chan int"), dup("package p; type _ chan<- <-chan int"),
    dup("package p; type _ chan<- chan<- int"), dup("package p; type _[P C] int"),
    ([string; 2]) { "package p; type _[P (C),] int", "package p; type _[P C] int" },
    ([string; 2]) { "package p; type _[P ((C)),] int", "package p; type _[P C] int" },
    ([string; 2]) { "package p; type _[P, Q ((C))] int", "package p; type _[P, Q C] int" }
]

export function test_print_string(mutable t: &testing::T) {
    for test in string_tests {
        let (ast, err) = parse(nil, strings::new_reader(test[0]), nil, nil, 0)
        if err != nil {
            t.error(err)
            continue
        }
        {
            let got = string_val(ast)
            if got != test[1] {
                t.errorf("%q: got %q", test[1], got)
            }
        }
    }
}

function test_out() -> io::Writer {
    if testing::verbose() {
        return os::stdout
    }
    return io::discard
}

function dup(s: string) -> [string; 2] {
    return ([string; 2]) { s, s }
}

let expr_tests: [[string; 2]] = [
    dup("x"), dup("true"), dup("42"), dup("3.1415"), dup("2.71828i"), dup("'a'"),
    dup("\"foo\""), dup("`bar`"), dup("any"), dup("func() {}"), dup("[]int{}"),
    ([string; 2]) { "func(x int) complex128 { return 0 }", "func(x int) complex128 {…}" },
    ([string; 2]) { "[]int{1, 2, 3}", "[]int{…}" }, dup("[1 << 10]byte"), dup("[]int"),
    dup("*int"), dup("struct{x int}"), dup("func()"), dup("func(int, float32) string"),
    dup("interface{m()}"), dup("interface{m() string; n(x int)}"), dup("interface{~int}"),
    dup("interface{~int | ~float64 | ~string}"), dup("interface{~int; m()}"),
    dup("interface{~int | ~float64 | ~string; m() string; n(x int)}"), dup("map[string]int"),
    dup("chan E"), dup("<-chan E"), dup("chan<- E"), dup("interface{int}"),
    dup("interface{~int}"), dup("interface{~a | ~b | ~c; ~int | ~string; float64; m()}"),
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

export function test_short_string(mutable t: &testing::T) {
    for test in expr_tests {
        let src = "package p; var _ = " + test[0]
        let (ast, err) = parse(nil, strings::new_reader(src), nil, nil, 0)
        if err != nil {
            t.errorf("%s: %s", test[0], err)
            continue
        }
        let x = (assert_as<&VarDecl>(ast.decl_list[0])).values
        {
            let got = string_val(x)
            if got != test[1] {
                t.errorf("%s: got %s, want %s", test[0], got, test[1])
            }
        }
    }
}
