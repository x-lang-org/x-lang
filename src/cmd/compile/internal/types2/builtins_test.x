// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/types2/builtins_test.go
module types2_test

import cmd.compile.internal.syntax
import fmt
import testing
import cmd.compile.internal.types2 as .

let builtin_calls: [struct { name: string, src: string, sig: string }] = [
    struct { name: string, src: string, sig: string } { name: "append", src: "var s []int; _ = append(s)", sig: "func([]int, ...int) []int" },
    struct { name: string, src: string, sig: string } { name: "append", src: "var s []int; _ = append(s, 0)", sig: "func([]int, ...int) []int" },
    struct { name: string, src: string, sig: string } { name: "append", src: "var s []int; _ = (append)(s, 0)", sig: "func([]int, ...int) []int" },
    struct { name: string, src: string, sig: string } { name: "append", src: "var s []byte; _ = ((append))(s, 0)", sig: "func([]byte, ...byte) []byte" },
    struct { name: string, src: string, sig: string } { name: "append", src: "var s []byte; _ = append(s, \"foo\"...)", sig: "func([]byte, string...) []byte" },
    struct { name: string, src: string, sig: string } { name: "append", src: "type T []byte; var s T; var str string; _ = append(s, str...)", sig: "func(p.T, string...) p.T" },
    struct { name: string, src: string, sig: string } { name: "append", src: "type T []byte; type U string; var s T; var str U; _ = append(s, str...)", sig: "func(p.T, p.U...) p.T" },
    struct { name: string, src: string, sig: string } { name: "cap", src: "var s [10]int; _ = cap(s)", sig: "invalid type" },
    struct { name: string, src: string, sig: string } { name: "cap", src: "var s [10]int; _ = cap(&s)", sig: "invalid type" },
    struct { name: string, src: string, sig: string } { name: "cap", src: "var s []int64; _ = cap(s)", sig: "func([]int64) int" },
    struct { name: string, src: string, sig: string } { name: "cap", src: "var c chan<-bool; _ = cap(c)", sig: "func(chan<- bool) int" },
    struct { name: string, src: string, sig: string } { name: "cap", src: "type S []byte; var s S; _ = cap(s)", sig: "func(p.S) int" },
    struct { name: string, src: string, sig: string } { name: "cap", src: "var s P; _ = cap(s)", sig: "func(P) int" },
    struct { name: string, src: string, sig: string } { name: "len", src: "_ = len(\"foo\")", sig: "invalid type" },
    struct { name: string, src: string, sig: string } { name: "len", src: "var s string; _ = len(s)", sig: "func(string) int" },
    struct { name: string, src: string, sig: string } { name: "len", src: "var s [10]int; _ = len(s)", sig: "invalid type" },
    struct { name: string, src: string, sig: string } { name: "len", src: "var s [10]int; _ = len(&s)", sig: "invalid type" },
    struct { name: string, src: string, sig: string } { name: "len", src: "var s []int64; _ = len(s)", sig: "func([]int64) int" },
    struct { name: string, src: string, sig: string } { name: "len", src: "var c chan<-bool; _ = len(c)", sig: "func(chan<- bool) int" },
    struct { name: string, src: string, sig: string } { name: "len", src: "var m map[string]float32; _ = len(m)", sig: "func(map[string]float32) int" },
    struct { name: string, src: string, sig: string } { name: "len", src: "type S []byte; var s S; _ = len(s)", sig: "func(p.S) int" },
    struct { name: string, src: string, sig: string } { name: "len", src: "var s P; _ = len(s)", sig: "func(P) int" },
    struct { name: string, src: string, sig: string } { name: "clear", src: "var m map[float64]int; clear(m)", sig: "func(map[float64]int)" },
    struct { name: string, src: string, sig: string } { name: "clear", src: "var s []byte; clear(s)", sig: "func([]byte)" },
    struct { name: string, src: string, sig: string } { name: "close", src: "var c chan int; close(c)", sig: "func(chan int)" },
    struct { name: string, src: string, sig: string } { name: "close", src: "var c chan<- chan string; close(c)", sig: "func(chan<- chan string)" },
    struct { name: string, src: string, sig: string } { name: "complex", src: "_ = complex(1, 0)", sig: "invalid type" },
    struct { name: string, src: string, sig: string } { name: "complex", src: "var re float32; _ = complex(re, 1.0)", sig: "func(float32, float32) complex64" },
    struct { name: string, src: string, sig: string } { name: "complex", src: "var im float64; _ = complex(1, im)", sig: "func(float64, float64) complex128" },
    struct { name: string, src: string, sig: string } { name: "complex", src: "type F32 float32; var re, im F32; _ = complex(re, im)", sig: "func(p.F32, p.F32) complex64" },
    struct { name: string, src: string, sig: string } { name: "complex", src: "type F64 float64; var re, im F64; _ = complex(re, im)", sig: "func(p.F64, p.F64) complex128" },
    struct { name: string, src: string, sig: string } { name: "copy", src: "var src, dst []byte; copy(dst, src)", sig: "func([]byte, []byte) int" },
    struct { name: string, src: string, sig: string } { name: "copy", src: "type T [][]int; var src, dst T; _ = copy(dst, src)", sig: "func(p.T, p.T) int" },
    struct { name: string, src: string, sig: string } { name: "copy", src: "var src string; var dst []byte; copy(dst, src)", sig: "func([]byte, string) int" },
    struct { name: string, src: string, sig: string } { name: "copy", src: "type T string; type U []byte; var src T; var dst U; copy(dst, src)", sig: "func(p.U, p.T) int" },
    struct { name: string, src: string, sig: string } { name: "copy", src: "var dst []byte; copy(dst, \"hello\")", sig: "func([]byte, string) int" },
    struct { name: string, src: string, sig: string } { name: "delete", src: "var m map[string]bool; delete(m, \"foo\")", sig: "func(map[string]bool, string)" },
    struct { name: string, src: string, sig: string } { name: "delete", src: "type (K string; V int); var m map[K]V; delete(m, \"foo\")", sig: "func(map[p.K]p.V, p.K)" },
    struct { name: string, src: string, sig: string } { name: "imag", src: "_ = imag(1i)", sig: "invalid type" },
    struct { name: string, src: string, sig: string } { name: "imag", src: "var c complex64; _ = imag(c)", sig: "func(complex64) float32" },
    struct { name: string, src: string, sig: string } { name: "imag", src: "var c complex128; _ = imag(c)", sig: "func(complex128) float64" },
    struct { name: string, src: string, sig: string } { name: "imag", src: "type C64 complex64; var c C64; _ = imag(c)", sig: "func(p.C64) float32" },
    struct { name: string, src: string, sig: string } { name: "imag", src: "type C128 complex128; var c C128; _ = imag(c)", sig: "func(p.C128) float64" },
    struct { name: string, src: string, sig: string } { name: "real", src: "_ = real(1i)", sig: "invalid type" },
    struct { name: string, src: string, sig: string } { name: "real", src: "var c complex64; _ = real(c)", sig: "func(complex64) float32" },
    struct { name: string, src: string, sig: string } { name: "real", src: "var c complex128; _ = real(c)", sig: "func(complex128) float64" },
    struct { name: string, src: string, sig: string } { name: "real", src: "type C64 complex64; var c C64; _ = real(c)", sig: "func(p.C64) float32" },
    struct { name: string, src: string, sig: string } { name: "real", src: "type C128 complex128; var c C128; _ = real(c)", sig: "func(p.C128) float64" },
    struct { name: string, src: string, sig: string } { name: "make", src: "_ = make([]int, 10)", sig: "func([]int, int) []int" },
    struct { name: string, src: string, sig: string } { name: "make", src: "type T []byte; _ = make(T, 10, 20)", sig: "func(p.T, int, int) p.T" },
    struct { name: string, src: string, sig: string } { name: "make", src: "              _ = make([]int, 0   )", sig: "func([]int, int) []int" },
    struct { name: string, src: string, sig: string } { name: "make", src: "var l    int; _ = make([]int, l   )", sig: "func([]int, int) []int" },
    struct { name: string, src: string, sig: string } { name: "make", src: "              _ = make([]int, 0, 0)", sig: "func([]int, int, int) []int" },
    struct { name: string, src: string, sig: string } { name: "make", src: "var l    int; _ = make([]int, l, 0)", sig: "func([]int, int, int) []int" },
    struct { name: string, src: string, sig: string } { name: "make", src: "var    c int; _ = make([]int, 0, c)", sig: "func([]int, int, int) []int" },
    struct { name: string, src: string, sig: string } { name: "make", src: "var l, c int; _ = make([]int, l, c)", sig: "func([]int, int, int) []int" },
    struct { name: string, src: string, sig: string } { name: "make", src: "                _ = make([]int       , 0   )", sig: "func([]int, int) []int" },
    struct { name: string, src: string, sig: string } { name: "make", src: "var l    byte ; _ = make([]int8      , l   )", sig: "func([]int8, byte) []int8" },
    struct { name: string, src: string, sig: string } { name: "make", src: "                _ = make([]int16     , 0, 0)", sig: "func([]int16, int, int) []int16" },
    struct { name: string, src: string, sig: string } { name: "make", src: "var l    int16; _ = make([]string    , l, 0)", sig: "func([]string, int16, int) []string" },
    struct { name: string, src: string, sig: string } { name: "make", src: "var    c int32; _ = make([]float64   , 0, c)", sig: "func([]float64, int, int32) []float64" },
    struct { name: string, src: string, sig: string } { name: "make", src: "var l, c uint ; _ = make([]complex128, l, c)", sig: "func([]complex128, uint, uint) []complex128" },
    struct { name: string, src: string, sig: string } { name: "make", src: "const l uint = 1; _ = make([]int, l)", sig: "func([]int, uint) []int" },
    struct { name: string, src: string, sig: string } { name: "max", src: "               _ = max(0        )", sig: "invalid type" },
    struct { name: string, src: string, sig: string } { name: "max", src: "var x int    ; _ = max(x        )", sig: "func(int) int" },
    struct { name: string, src: string, sig: string } { name: "max", src: "var x int    ; _ = max(0, x     )", sig: "func(int, int) int" },
    struct { name: string, src: string, sig: string } { name: "max", src: "var x string ; _ = max(\"a\", x   )", sig: "func(string, string) string" },
    struct { name: string, src: string, sig: string } { name: "max", src: "var x float32; _ = max(0, 1.0, x)", sig: "func(float32, float32, float32) float32" },
    struct { name: string, src: string, sig: string } { name: "min", src: "               _ = min(0        )", sig: "invalid type" },
    struct { name: string, src: string, sig: string } { name: "min", src: "var x int    ; _ = min(x        )", sig: "func(int) int" },
    struct { name: string, src: string, sig: string } { name: "min", src: "var x int    ; _ = min(0, x     )", sig: "func(int, int) int" },
    struct { name: string, src: string, sig: string } { name: "min", src: "var x string ; _ = min(\"a\", x   )", sig: "func(string, string) string" },
    struct { name: string, src: string, sig: string } { name: "min", src: "var x float32; _ = min(0, 1.0, x)", sig: "func(float32, float32, float32) float32" },
    struct { name: string, src: string, sig: string } { name: "new", src: "_ = new(int)", sig: "func(int) *int" },
    struct { name: string, src: string, sig: string } { name: "new", src: "type T struct{}; _ = new(T)", sig: "func(p.T) *p.T" },
    struct { name: string, src: string, sig: string } { name: "panic", src: "panic(0)", sig: "func(interface{})" },
    struct { name: string, src: string, sig: string } { name: "panic", src: "panic(\"foo\")", sig: "func(interface{})" },
    struct { name: string, src: string, sig: string } { name: "print", src: "print()", sig: "func()" },
    struct { name: string, src: string, sig: string } { name: "print", src: "print(0)", sig: "func(int)" },
    struct { name: string, src: string, sig: string } { name: "print", src: "print(1, 2.0, \"foo\", true)", sig: "func(int, float64, string, bool)" },
    struct { name: string, src: string, sig: string } { name: "println", src: "println()", sig: "func()" },
    struct { name: string, src: string, sig: string } { name: "println", src: "println(0)", sig: "func(int)" },
    struct { name: string, src: string, sig: string } { name: "println", src: "println(1, 2.0, \"foo\", true)", sig: "func(int, float64, string, bool)" },
    struct { name: string, src: string, sig: string } { name: "recover", src: "recover()", sig: "func() interface{}" },
    struct { name: string, src: string, sig: string } { name: "recover", src: "_ = recover()", sig: "func() interface{}" },
    struct { name: string, src: string, sig: string } { name: "Add", src: "var p unsafe.Pointer; _ = unsafe.Add(p, -1.0)", sig: "func(unsafe.Pointer, int) unsafe.Pointer" },
    struct { name: string, src: string, sig: string } { name: "Add", src: "var p unsafe.Pointer; var n uintptr; _ = unsafe.Add(p, n)", sig: "func(unsafe.Pointer, uintptr) unsafe.Pointer" },
    struct { name: string, src: string, sig: string } { name: "Add", src: "_ = unsafe.Add(nil, 0)", sig: "func(unsafe.Pointer, int) unsafe.Pointer" },
    struct { name: string, src: string, sig: string } { name: "Alignof", src: "_ = unsafe.Alignof(0)", sig: "invalid type" },
    struct { name: string, src: string, sig: string } { name: "Alignof", src: "var x struct{}; _ = unsafe.Alignof(x)", sig: "invalid type" },
    struct { name: string, src: string, sig: string } { name: "Alignof", src: "var x P; _ = unsafe.Alignof(x)", sig: "func(P) uintptr" },
    struct { name: string, src: string, sig: string } { name: "Offsetof", src: "var x struct{f bool}; _ = unsafe.Offsetof(x.f)", sig: "invalid type" },
    struct { name: string, src: string, sig: string } { name: "Offsetof", src: "var x struct{_ int; f bool}; _ = unsafe.Offsetof((&x).f)", sig: "invalid type" },
    struct { name: string, src: string, sig: string } { name: "Offsetof", src: "var x struct{_ int; f P}; _ = unsafe.Offsetof((&x).f)", sig: "func(P) uintptr" },
    struct { name: string, src: string, sig: string } { name: "Sizeof", src: "_ = unsafe.Sizeof(0)", sig: "invalid type" },
    struct { name: string, src: string, sig: string } { name: "Sizeof", src: "var x struct{}; _ = unsafe.Sizeof(x)", sig: "invalid type" },
    struct { name: string, src: string, sig: string } { name: "Sizeof", src: "var x P; _ = unsafe.Sizeof(x)", sig: "func(P) uintptr" },
    struct { name: string, src: string, sig: string } { name: "Slice", src: "var p *int; _ = unsafe.Slice(p, 1)", sig: "func(*int, int) []int" },
    struct { name: string, src: string, sig: string } { name: "Slice", src: "var p *byte; var n uintptr; _ = unsafe.Slice(p, n)", sig: "func(*byte, uintptr) []byte" },
    struct { name: string, src: string, sig: string } { name: "Slice", src: "type B *byte; var b B; _ = unsafe.Slice(b, 0)", sig: "func(*byte, int) []byte" },
    struct { name: string, src: string, sig: string } { name: "SliceData", src: "var s []int; _ = unsafe.SliceData(s)", sig: "func([]int) *int" },
    struct { name: string, src: string, sig: string } { name: "SliceData", src: "type S []int; var s S; _ = unsafe.SliceData(s)", sig: "func([]int) *int" },
    struct { name: string, src: string, sig: string } { name: "String", src: "var p *byte; _ = unsafe.String(p, 1)", sig: "func(*byte, int) string" },
    struct { name: string, src: string, sig: string } { name: "String", src: "type B *byte; var b B; _ = unsafe.String(b, 0)", sig: "func(*byte, int) string" },
    struct { name: string, src: string, sig: string } { name: "StringData", src: "var s string; _ = unsafe.StringData(s)", sig: "func(string) *byte" },
    struct { name: string, src: string, sig: string } { name: "StringData", src: "_ = unsafe.StringData(\"foo\")", sig: "func(string) *byte" },
    struct { name: string, src: string, sig: string } { name: "assert", src: "assert(true)", sig: "invalid type" },
    struct { name: string, src: string, sig: string } { name: "assert", src: "type B bool; const pred B = 1 < 2; assert(pred)", sig: "invalid type" }
]

export function test_builtin_signatures(mutable t: &testing::T) {
    def_predeclared_test_funcs()
    let mutable seen = { "trace": true }
    for call in builtin_calls {
        test_builtin_signature(t, call.name, call.src, call.sig)
        seen[call.name] = true
    }
    for name in universe.names() {
        {
            let (_, ok) = try_as<&Builtin>(universe.lookup(name))
            if ok and not seen[name] {
                t.common.errorf("missing test for %s", name)
            }
        }
    }
    for name in unsafe.scope().names() {
        {
            let (_, ok) = try_as<&Builtin>(unsafe.scope().lookup(name))
            if ok and not seen[name] {
                t.common.errorf("missing test for unsafe.%s", name)
            }
        }
    }
}

function test_builtin_signature(mutable t: &testing::T, name: string, src0: string, want: string) {
    let src = fmt::sprintf("package p; import \"unsafe\"; type _ unsafe.Pointer /* use unsafe */; func _[P ~[]byte]() { %s }", src0)
    let uses = ({&syntax::Name: Object})::new()
    let types = ({syntax::Expr: TypeAndValue})::new()
    must_typecheck(src, nil, &Info { uses: uses, types: types })
    let mutable n = 0
    let mutable fun: syntax::Expr = nil
    for x in types.keys() {
        {
            let (call, _) = try_as<&syntax::CallExpr>(x)
            if call != nil {
                fun = call.fun
                n += 1
            }
        }
    }
    if n != 1 {
        t.common.errorf("%s: got %d CallExprs; want 1", src0, n)
        return
    }
    loop {
        let typ = types[fun].type
        if typ == nil {
            t.common.errorf("%s: no type recorded for %s", src0, expr_string(fun))
            return
        }
        {
            let got = typ.string()
            if got != want {
                t.common.errorf("%s: got type %s; want %s", src0, got, want)
                return
            }
        }
        when fun is {
            &syntax::Name as p => {
                let obj = uses[p]
                if obj == nil {
                    t.common.errorf("%s: no object found for %s", src0, p.value)
                    return
                }
                let (mutable bin, _) = try_as<&Builtin>(obj)
                if bin == nil {
                    t.common.errorf("%s: %s does not denote a built-in", src0, p.value)
                    return
                }
                if bin.object.name() != name {
                    t.common.errorf("%s: got built-in %s; want %s", src0, bin.object.name(), name)
                    return
                }
                return
            }
            &syntax::ParenExpr as p => {
                fun = p.x
            }
            &syntax::SelectorExpr => {
                return
            }
            _ => {
                t.common.errorf("%s: invalid function call", src0)
                return
            }
        }
    }
}
