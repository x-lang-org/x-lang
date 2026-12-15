// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/cmd/compile/internal/types2/typestring_test.x
module types2_test

import internal.testenv
import testing
import cmd.compile.internal.types2 as .
import cmd.compile.internal.types2 as types2_pkg

const FILENAME = "<src>"

struct TestEntry {
    src: string,
    str: string,
}

// dup returns a testEntry where both src and str are the same.
function dup(s: string) -> TestEntry {
    return TestEntry { src: s, str: s }
}

// types that don't depend on any other type declarations
let independent_test_types: [TestEntry] = [
    dup("int"), dup("float32"), dup("string"), dup("[10]int"), dup("[]int"), dup("[][]int"),
    dup("struct{}"), dup("struct{x int}"),
    TestEntry { src: "struct {\n\t\tx, y int\n\t\tz float32 \"foo\"\n\t}", str: "struct{x int; y int; z float32 \"foo\"}" },
    TestEntry { src: "struct {\n\t\tstring\n\t\telems []complex128\n\t}", str: "struct{string; elems []complex128}" },
    dup("*int"), dup("***struct{}"), dup("*struct{a int; b float32}"), dup("func()"),
    dup("func(x int)"), TestEntry { src: "func(x, y int)", str: "func(x int, y int)" },
    TestEntry { src: "func(x, y int, z string)", str: "func(x int, y int, z string)" },
    dup("func(int)"),
    TestEntry { src: "func(int, string, byte)", str: "func(int, string, byte)" },
    dup("func() int"), TestEntry { src: "func() (string)", str: "func() string" },
    dup("func() (u int)"),
    TestEntry { src: "func() (u, v int, w string)", str: "func() (u int, v int, w string)" },
    dup("func(int) string"), dup("func(x int) string"), dup("func(x int) (u string)"),
    TestEntry { src: "func(x, y int) (u string)", str: "func(x int, y int) (u string)" },
    dup("func(...int) string"), dup("func(x ...int) string"), dup("func(x ...int) (u string)"),
    TestEntry { src: "func(x int, y ...int) (u string)", str: "func(x int, y ...int) (u string)" },
    dup("interface{}"), dup("interface{m()}"),
    dup("interface{String() string; m(int) float32}"),
    dup("interface{int | float32 | complex128}"),
    dup("interface{int | ~float32 | ~complex128}"), dup("interface{comparable}"),
    TestEntry { src: "error", str: "interface{Error() string}" },
    TestEntry { src: "any", str: "interface{}" },
    TestEntry { src: "comparable", str: "interface{comparable}" }, dup("map[string]int"),
    TestEntry { src: "map[struct{x, y int}][]byte", str: "map[struct{x int; y int}][]byte" },
    dup("chan<- chan int"), dup("chan<- <-chan int"), dup("<-chan <-chan int"),
    dup("chan (<-chan int)"), dup("chan<- func()"), dup("<-chan []func() int")
]

// types that depend on other type declarations (src in TestTypes)
let dependent_test_types: [TestEntry] = [dup("interface{io.Reader; io.Writer}"), dup("interface{m() int; io.Writer}"), TestEntry { src: "interface{m() interface{T}}", str: "interface{m() interface{generic_p.T}}" }]

export function test_type_string(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    let mutable tests: [TestEntry] = nil
    tests = tests.extend(independent_test_types)
    tests = tests.extend(dependent_test_types)
    for test in tests {
        let src = "package generic_p; import \"io\"; type _ io.Writer; type T " + test.src
        let (mutable pkg, err) = typecheck(src, nil, nil)
        if err != nil {
            t.errorf("%s: %s", src, err)
            continue
        }
        let obj = pkg.scope().lookup("T")
        if obj == nil {
            t.errorf("%s: T not found", test.src)
            continue
        }
        let typ = obj.type().underlying()
        {
            let got = typ.string()
            if got != test.str {
                t.errorf("%s: got %s, want %s", test.src, got, test.str)
            }
        }
    }
}

export function test_qualified_type_string(mutable t: &testing::T) {
    let mutable p = must_typecheck("package p; type T int", nil, nil)
    let q = must_typecheck("package q", nil, nil)
    let p_t = p.scope().lookup("T").type()
    for test in (([struct { typ: Type, this: &Package, want: string }]) { struct { typ: types2_pkg::Type, this: &types2_pkg::Package, want: string } { typ: nil, this: nil, want: "<nil>" }, struct { typ: types2_pkg::Type, this: &types2_pkg::Package, want: string } { typ: p_t, this: nil, want: "p.T" }, struct { typ: types2_pkg::Type, this: &types2_pkg::Package, want: string } { typ: p_t, this: p, want: "T" }, struct { typ: types2_pkg::Type, this: &types2_pkg::Package, want: string } { typ: p_t, this: q, want: "p.T" }, struct { typ: types2_pkg::Type, this: &types2_pkg::Package, want: string } { typ: new_pointer(p_t), this: p, want: "*T" }, struct { typ: types2_pkg::Type, this: &types2_pkg::Package, want: string } { typ: new_pointer(p_t), this: q, want: "*p.T" } }) {
        let qualifier = function(mutable pkg: &Package) -> string {
            if pkg != test.this {
                return pkg.name()
            }
            return ""
        }
        {
            let got = type_string(test.typ, qualifier)
            if got != test.want {
                t.errorf("TypeString(%s, %s) = %s, want %s", test.this, test.typ, got, test.want)
            }
        }
    }
}
