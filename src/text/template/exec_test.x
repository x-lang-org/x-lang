// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/text/template/exec_test.x
module template

import bytes
import errors
import flag
import fmt
import io
import iter
import reflect
import strings
import sync
import testing
import unsafe

let debug = flag::bool_val("debug", false, "show the errors produced by the tests")

// T has lots of interesting pieces to use to test execution.
export struct T {
    export true_val: boolean,
    export i: integer,
    export u16: uint16,
    export x: string,
    export s: string,
    export float_zero: float,
    export complex_zero: complex64,
    export u: &U,
    export v0: V,
    export v1: &V,
    export v2: &V,
    export w0: W,
    export w1: &W,
    export w2: &W,
    export si: [integer],
    export si_cap: [integer],
    export si_empty: [integer],
    export sb: [boolean],
    export ai: [integer; 3],
    export pai: &[integer; 3],
    export msi: {string: integer},
    export ms_ione: {string: integer},
    export msi_empty: {string: integer},
    export mxi: {any: integer},
    export mii: {integer: integer},
    export mi32_s: {int32: string},
    export mi64_s: {int64: string},
    export mui32_s: {uint32: string},
    export mui64_s: {uint64: string},
    export mi8_s: {int8: string},
    export mui8_s: {uint8: string},
    export smsi: [{string: integer}],
    export empty0: any,
    export empty1: any,
    export empty2: any,
    export empty3: any,
    export empty4: any,
    export non_empty_interface: I,
    export non_empty_interface_pt_s: &I,
    export non_empty_interface_nil: I,
    export non_empty_interface_typed_nil: I,
    export str: fmt::Stringer,
    export err: Error,
    export pi: &integer,
    export ps: &string,
    export psi: &[integer],
    export nil_val: &integer,
    export upi: unsafe::Pointer,
    export empty_upi: unsafe::Pointer,
    export binary_func: (string, string) -> string,
    export variadic_func: ([string]...) -> string,
    export variadic_func_int: (integer, [string]...) -> string,
    export nil_ok_func: (&integer) -> boolean,
    export err_func: () -> (string, Error),
    export panic_func: () -> string,
    export too_few_return_count_func: () -> unit,
    export too_many_return_count_func: () -> (string, Error, integer),
    export invalid_return_type_func: () -> (string, boolean),
    export tmpl: &Template,
    unexported: integer,
}

export type S = [string]

export function (S).method0() -> string {
    return "M0"
}

export struct U {
    export v: string,
}

export struct V {
    j: integer,
}

export function (v: &V).string() -> string {
    if v == nil {
        return "nilV"
    }
    return fmt::sprintf("<%d>", v.j)
}

export struct W {
    k: integer,
}

export function (w: &W).error() -> string {
    if w == nil {
        return "nilW"
    }
    return fmt::sprintf("[%d]", w.k)
}

let mutable si_val = S { "a", "b" } as I

let t_val = &T {
    true_val: true,
    i: 17,
    u16: 16,
    x: "x",
    s: "xyz",
    u: &U { v: "v" },
    v0: V { j: 6666 },
    v1: &V { j: 7777 },
    w0: W { k: 888 },
    w1: &W { k: 999 },
    si: [3, 4, 5],
    si_cap: ([integer])::with_length_and_capacity(5, 10),
    ai: ([integer; 3]) { 3, 4, 5 },
    pai: &([integer; 3]) { 3, 4, 5 },
    sb: [true, false],
    msi: { "one": 1, "two": 2, "three": 3 },
    ms_ione: { "one": 1 },
    mxi: { "one": 1 },
    mii: { 1: 1 },
    mi32_s: { 1: "one", 2: "two" },
    mi64_s: { 2: "i642", 3: "i643" },
    mui32_s: { 2: "u322", 3: "u323" },
    mui64_s: { 2: "ui642", 3: "ui643" },
    mi8_s: { 2: "i82", 3: "i83" },
    mui8_s: { 2: "u82", 3: "u83" },
    smsi: [{ "one": 1, "two": 2 }, { "eleven": 11, "twelve": 12 }],
    empty1: 3,
    empty2: "empty2",
    empty3: ([integer]) { 7, 8 },
    empty4: &U { v: "UinEmpty" },
    non_empty_interface: &T { x: "x" },
    non_empty_interface_pt_s: &si_val,
    non_empty_interface_typed_nil: nil as &T,
    str: bytes::new_buffer("foozle" as [byte]),
    err: errors::new("erroozle"),
    pi: new_int(23),
    ps: new_string("a string"),
    psi: new_int_slice(21, 22, 23),
    upi: new_unsafe_pointer(23),
    binary_func: function(a: string, b: string) -> string {
        return fmt::sprintf("[%s=%s]", a, b)
    },
    variadic_func: function(s: [string]...) -> string {
        return fmt::sprint("<", strings::join(s, "+"), ">")
    },
    variadic_func_int: function(a: integer, s: [string]...) -> string {
        return fmt::sprint(a, "=<", strings::join(s, "+"), ">")
    },
    nil_ok_func: function(s: &integer) -> boolean {
        return s == nil
    },
    err_func: function() -> (string, Error) {
        return ("bla", nil)
    },
    panic_func: function() -> string {
        panic("test panic")
    },
    too_few_return_count_func: function() {
    },
    too_many_return_count_func: function() -> (string, Error, integer) {
        return ("", nil, 0)
    },
    invalid_return_type_func: function() -> (string, boolean) {
        return ("", false)
    },
    tmpl: must(new("x").parse("test template")),
}

let t_slice_of_nil: [&T] = [nil]

// A non-empty interface.
export interface I {
    function method0() -> string
}

let mutable i_val: I = t_val

// Helpers for creation.
function new_int(mutable n: integer) -> &integer {
    return &n
}

function new_unsafe_pointer(mutable n: integer) -> unsafe::Pointer {
    return (&n) as unsafe::Pointer
}

function new_string(mutable s: string) -> &string {
    return &s
}

function new_int_slice(n: [integer]...) -> &[integer] {
    let mutable p = &([integer])::zero()
    *p = ([integer])::with_length(n.length())
    (*p).copy_from(n)
    return p
}

// Simple methods with and without arguments.
export function (t: &T).method0() -> string {
    return "M0"
}

export function (t: &T).method1(a: integer) -> integer {
    return a
}

export function (t: &T).method2(a: uint16, b: string) -> string {
    return fmt::sprintf("Method2: %d %s", a, b)
}

export function (t: &T).method3(v: any) -> string {
    return fmt::sprintf("Method3: %v", v)
}

export function (t: &T).copy() -> &T {
    let mutable n = &T {}
    *n = *t
    return n
}

export function (t: &T).m_add(a: integer, b: [integer]) -> [integer] {
    let mutable v = ([integer])::with_length(b.length())
    for (i, x) in b {
        v[i] = x + a
    }
    return v
}

let my_error = errors::new("my error")

// T.my_error returns a value and an error according to its argument.
export function (t: &T).my_error(error_val: boolean) -> (boolean, Error) {
    if error_val {
        return (true, my_error)
    }
    return (false, nil)
}

// A few methods to test chaining.
export function (t: &T).get_u() -> &U {
    return t.u
}

export function (u: &U).true_false(b: boolean) -> string {
    if b {
        return "true"
    }
    return ""
}

function type_of(arg: any) -> string {
    return fmt::sprintf("%T", arg)
}

struct ExecTest {
    name: string,
    input: string,
    output: string,
    data: any,
    ok: boolean,
}

let big_int = fmt::sprintf("0x%x", ((1 << ((reflect::type_for<integer>().bits() - 1) as uint)) - 1) as integer)

let big_uint = fmt::sprintf("0x%x", (1 << ((reflect::type_for<integer>().bits() - 1) as uint)) as uint)

let exec_tests: [ExecTest] = [ExecTest { name: "empty", input: "", output: "", data: nil, ok: true }, ExecTest { name: "text", input: "some text", output: "some text", data: nil, ok: true }, ExecTest { name: "nil action", input: "{{nil}}", output: "", data: nil, ok: false }, ExecTest { name: "ideal int", input: "{{typeOf 3}}", output: "int", data: 0, ok: true }, ExecTest { name: "ideal float", input: "{{typeOf 1.0}}", output: "float64", data: 0, ok: true }, ExecTest { name: "ideal exp float", input: "{{typeOf 1e1}}", output: "float64", data: 0, ok: true }, ExecTest { name: "ideal complex", input: "{{typeOf 1i}}", output: "complex128", data: 0, ok: true }, ExecTest { name: "ideal int", input: "{{typeOf " + big_int + "}}", output: "int", data: 0, ok: true }, ExecTest { name: "ideal too big", input: "{{typeOf " + big_uint + "}}", output: "", data: 0, ok: false }, ExecTest { name: "ideal nil without type", input: "{{nil}}", output: "", data: 0, ok: false }, ExecTest { name: ".x", input: "-{{.x}}-", output: "-x-", data: t_val, ok: true }, ExecTest { name: ".u.v", input: "-{{.u.v}}-", output: "-v-", data: t_val, ok: true }, ExecTest { name: ".unexported", input: "{{.unexported}}", output: "", data: t_val, ok: false }, ExecTest { name: "map .one", input: "{{.msi.one}}", output: "1", data: t_val, ok: true }, ExecTest { name: "map .two", input: "{{.msi.two}}", output: "2", data: t_val, ok: true }, ExecTest { name: "map .NO", input: "{{.msi.NO}}", output: "<no value>", data: t_val, ok: true }, ExecTest { name: "map .one interface", input: "{{.mxi.one}}", output: "1", data: t_val, ok: true }, ExecTest { name: "map .WRONG args", input: "{{.msi.one 1}}", output: "", data: t_val, ok: false }, ExecTest { name: "map .WRONG type", input: "{{.mii.one}}", output: "", data: t_val, ok: false }, ExecTest { name: "dot int", input: "<{{.}}>", output: "<13>", data: 13, ok: true }, ExecTest { name: "dot uint", input: "<{{.}}>", output: "<14>", data: 14 as uint, ok: true }, ExecTest { name: "dot float", input: "<{{.}}>", output: "<15.1>", data: 15.1, ok: true }, ExecTest { name: "dot bool", input: "<{{.}}>", output: "<true>", data: true, ok: true }, ExecTest { name: "dot complex", input: "<{{.}}>", output: "<(16.2-17i)>", data: 16.2 - 17i, ok: true }, ExecTest { name: "dot string", input: "<{{.}}>", output: "<hello>", data: "hello", ok: true }, ExecTest { name: "dot slice", input: "<{{.}}>", output: "<[-1 -2 -3]>", data: ([integer]) { -1, -2, -3 }, ok: true }, ExecTest {
    name: "dot map",
    input: "<{{.}}>",
    output: "<map[two:22]>",
    data: ({string: integer}) { "two": 22 },
    ok: true,
}, ExecTest {
    name: "dot struct",
    input: "<{{.}}>",
    output: "<{7 seven}>",
    data: struct { a: integer, b: string } { a: 7, b: "seven" },
    ok: true,
}, ExecTest { name: "$ int", input: "{{$}}", output: "123", data: 123, ok: true }, ExecTest { name: "$.i", input: "{{$.i}}", output: "17", data: t_val, ok: true }, ExecTest { name: "$.u.v", input: "{{$.u.v}}", output: "v", data: t_val, ok: true }, ExecTest { name: "declare in action", input: "{{$x := $.u.v}}{{$x}}", output: "v", data: t_val, ok: true }, ExecTest { name: "simple assignment", input: "{{$x := 2}}{{$x = 3}}{{$x}}", output: "3", data: t_val, ok: true }, ExecTest {
    name: "nested assignment",
    input: "{{$x := 2}}{{if true}}{{$x = 3}}{{end}}{{$x}}",
    output: "3",
    data: t_val,
    ok: true,
}, ExecTest {
    name: "nested assignment changes the last declaration",
    input: "{{$x := 1}}{{if true}}{{$x := 2}}{{if true}}{{$x = 3}}{{end}}{{end}}{{$x}}",
    output: "1",
    data: t_val,
    ok: true,
}, ExecTest { name: "V{6666}.string()", input: "-{{.v0}}-", output: "-<6666>-", data: t_val, ok: true }, ExecTest { name: "&V{7777}.string()", input: "-{{.v1}}-", output: "-<7777>-", data: t_val, ok: true }, ExecTest { name: "(*V)(nil).string()", input: "-{{.v2}}-", output: "-nilV-", data: t_val, ok: true }, ExecTest { name: "W{888}.error()", input: "-{{.w0}}-", output: "-[888]-", data: t_val, ok: true }, ExecTest { name: "&W{999}.error()", input: "-{{.w1}}-", output: "-[999]-", data: t_val, ok: true }, ExecTest { name: "(*W)(nil).error()", input: "-{{.w2}}-", output: "-nilW-", data: t_val, ok: true }, ExecTest { name: "*int", input: "{{.pi}}", output: "23", data: t_val, ok: true }, ExecTest { name: "*string", input: "{{.ps}}", output: "a string", data: t_val, ok: true }, ExecTest { name: "*[]int", input: "{{.psi}}", output: "[21 22 23]", data: t_val, ok: true }, ExecTest { name: "*[]int[1]", input: "{{index .psi 1}}", output: "22", data: t_val, ok: true }, ExecTest { name: "NIL", input: "{{.nil_val}}", output: "<nil>", data: t_val, ok: true }, ExecTest { name: "empty nil", input: "{{.empty0}}", output: "<no value>", data: t_val, ok: true }, ExecTest { name: "empty with int", input: "{{.empty1}}", output: "3", data: t_val, ok: true }, ExecTest { name: "empty with string", input: "{{.empty2}}", output: "empty2", data: t_val, ok: true }, ExecTest { name: "empty with slice", input: "{{.empty3}}", output: "[7 8]", data: t_val, ok: true }, ExecTest { name: "empty with struct", input: "{{.empty4}}", output: "{UinEmpty}", data: t_val, ok: true }, ExecTest { name: "empty with struct, field", input: "{{.empty4.v}}", output: "UinEmpty", data: t_val, ok: true }, ExecTest { name: "field on interface", input: "{{.foo}}", output: "<no value>", data: nil, ok: true }, ExecTest { name: "field on parenthesized interface", input: "{{(.).foo}}", output: "<no value>", data: nil, ok: true }, ExecTest { name: "unparenthesized non-function", input: "{{1 2}}", output: "", data: nil, ok: false }, ExecTest { name: "parenthesized non-function", input: "{{(1) 2}}", output: "", data: nil, ok: false }, ExecTest { name: "parenthesized non-function with no args", input: "{{(1)}}", output: "1", data: nil, ok: true }, ExecTest { name: ".method0", input: "-{{.method0}}-", output: "-M0-", data: t_val, ok: true }, ExecTest { name: ".method1(1234)", input: "-{{.method1 1234}}-", output: "-1234-", data: t_val, ok: true }, ExecTest { name: ".method1(.i)", input: "-{{.method1 .i}}-", output: "-17-", data: t_val, ok: true }, ExecTest { name: ".method2(3, .x)", input: "-{{.method2 3 .x}}-", output: "-Method2: 3 x-", data: t_val, ok: true }, ExecTest {
    name: ".method2(.u16, `str`)",
    input: "-{{.method2 .u16 `str`}}-",
    output: "-Method2: 16 str-",
    data: t_val,
    ok: true,
}, ExecTest {
    name: ".method2(.u16, $x)",
    input: "{{if $x := .x}}-{{.method2 .u16 $x}}{{end}}-",
    output: "-Method2: 16 x-",
    data: t_val,
    ok: true,
}, ExecTest {
    name: ".method3(nil constant)",
    input: "-{{.method3 nil}}-",
    output: "-Method3: <nil>-",
    data: t_val,
    ok: true,
}, ExecTest {
    name: ".method3(nil value)",
    input: "-{{.method3 .mxi.unset}}-",
    output: "-Method3: <nil>-",
    data: t_val,
    ok: true,
}, ExecTest {
    name: "method on var",
    input: "{{if $x := .}}-{{$x.method2 .u16 $x.x}}{{end}}-",
    output: "-Method2: 16 x-",
    data: t_val,
    ok: true,
}, ExecTest {
    name: "method on chained var",
    input: "{{range .ms_ione}}{{if $.u.true_false $.true_val}}{{$.u.true_false $.true_val}}{{else}}WRONG{{end}}{{end}}",
    output: "true",
    data: t_val,
    ok: true,
}, ExecTest {
    name: "chained method",
    input: "{{range .ms_ione}}{{if $.get_u.true_false $.true_val}}{{$.u.true_false $.true_val}}{{else}}WRONG{{end}}{{end}}",
    output: "true",
    data: t_val,
    ok: true,
}, ExecTest {
    name: "chained method on variable",
    input: "{{with $x := .}}{{with .si}}{{$.get_u.true_false $.true_val}}{{end}}{{end}}",
    output: "true",
    data: t_val,
    ok: true,
}, ExecTest { name: ".nil_ok_func not nil", input: "{{call .nil_ok_func .pi}}", output: "false", data: t_val, ok: true }, ExecTest { name: ".nil_ok_func nil", input: "{{call .nil_ok_func nil}}", output: "true", data: t_val, ok: true }, ExecTest {
    name: "method on nil value from slice",
    input: "-{{range .}}{{.method1 1234}}{{end}}-",
    output: "-1234-",
    data: t_slice_of_nil,
    ok: true,
}, ExecTest {
    name: "method on typed nil interface value",
    input: "{{.non_empty_interface_typed_nil.method0}}",
    output: "M0",
    data: t_val,
    ok: true,
}, ExecTest { name: ".binary_func", input: "{{call .binary_func `1` `2`}}", output: "[1=2]", data: t_val, ok: true }, ExecTest { name: ".VariadicFunc0", input: "{{call .variadic_func}}", output: "<>", data: t_val, ok: true }, ExecTest {
    name: ".VariadicFunc2",
    input: "{{call .variadic_func `he` `llo`}}",
    output: "<he+llo>",
    data: t_val,
    ok: true,
}, ExecTest {
    name: ".variadic_func_int",
    input: "{{call .variadic_func_int 33 `he` `llo`}}",
    output: "33=<he+llo>",
    data: t_val,
    ok: true,
}, ExecTest {
    name: "if .binary_func call",
    input: "{{ if .binary_func}}{{call .binary_func `1` `2`}}{{end}}",
    output: "[1=2]",
    data: t_val,
    ok: true,
}, ExecTest {
    name: "if not .binary_func call",
    input: "{{ if not .binary_func}}{{call .binary_func `1` `2`}}{{else}}No{{end}}",
    output: "No",
    data: t_val,
    ok: true,
}, ExecTest {
    name: "Interface Call",
    input: "{{stringer .s}}",
    output: "foozle",
    data: ({string: any}) { "s": bytes::new_buffer_string("foozle") },
    ok: true,
}, ExecTest { name: ".err_func", input: "{{call .err_func}}", output: "bla", data: t_val, ok: true }, ExecTest { name: "call nil", input: "{{call nil}}", output: "", data: t_val, ok: false }, ExecTest { name: "empty call", input: "{{call}}", output: "", data: t_val, ok: false }, ExecTest { name: "empty call after pipe valid", input: "{{.err_func | call}}", output: "bla", data: t_val, ok: true }, ExecTest { name: "empty call after pipe invalid", input: "{{1 | call}}", output: "", data: t_val, ok: false }, ExecTest { name: ".BinaryFuncTooFew", input: "{{call .binary_func `1`}}", output: "", data: t_val, ok: false }, ExecTest { name: ".BinaryFuncTooMany", input: "{{call .binary_func `1` `2` `3`}}", output: "", data: t_val, ok: false }, ExecTest { name: ".BinaryFuncBad0", input: "{{call .binary_func 1 3}}", output: "", data: t_val, ok: false }, ExecTest { name: ".BinaryFuncBad1", input: "{{call .binary_func `1` 3}}", output: "", data: t_val, ok: false }, ExecTest { name: ".VariadicFuncBad0", input: "{{call .variadic_func 3}}", output: "", data: t_val, ok: false }, ExecTest { name: ".VariadicFuncIntBad0", input: "{{call .variadic_func_int}}", output: "", data: t_val, ok: false }, ExecTest { name: ".VariadicFuncIntBad`", input: "{{call .variadic_func_int `x`}}", output: "", data: t_val, ok: false }, ExecTest { name: ".VariadicFuncNilBad", input: "{{call .variadic_func nil}}", output: "", data: t_val, ok: false }, ExecTest {
    name: "pipeline",
    input: "-{{.method0 | .method2 .u16}}-",
    output: "-Method2: 16 M0-",
    data: t_val,
    ok: true,
}, ExecTest {
    name: "pipeline func",
    input: "-{{call .variadic_func `llo` | call .variadic_func `he` }}-",
    output: "-<he+<llo>>-",
    data: t_val,
    ok: true,
}, ExecTest { name: "nil pipeline", input: "{{ .empty0 | call .nil_ok_func }}", output: "true", data: t_val, ok: true }, ExecTest { name: "nil call arg", input: "{{ call .nil_ok_func .empty0 }}", output: "true", data: t_val, ok: true }, ExecTest { name: "bad nil pipeline", input: "{{ .empty0 | .variadic_func }}", output: "", data: t_val, ok: false }, ExecTest {
    name: "parens in pipeline",
    input: "{{printf `%d %d %d` (1) (2 | add 3) (add 4 (add 5 6))}}",
    output: "1 5 15",
    data: t_val,
    ok: true,
}, ExecTest { name: "parens: $ in paren", input: "{{($).x}}", output: "x", data: t_val, ok: true }, ExecTest { name: "parens: $.get_u in paren", input: "{{($.get_u).v}}", output: "v", data: t_val, ok: true }, ExecTest { name: "parens: $ in paren in pipe", input: "{{($ | echo).x}}", output: "x", data: t_val, ok: true }, ExecTest {
    name: "parens: spaces and args",
    input: "{{(makemap \"up\" \"down\" \"left\" \"right\").left}}",
    output: "right",
    data: t_val,
    ok: true,
}, ExecTest { name: "if true", input: "{{if true}}TRUE{{end}}", output: "TRUE", data: t_val, ok: true }, ExecTest { name: "if false", input: "{{if false}}TRUE{{else}}FALSE{{end}}", output: "FALSE", data: t_val, ok: true }, ExecTest { name: "if nil", input: "{{if nil}}TRUE{{end}}", output: "", data: t_val, ok: false }, ExecTest {
    name: "if on typed nil interface value",
    input: "{{if .non_empty_interface_typed_nil}}TRUE{{ end }}",
    output: "",
    data: t_val,
    ok: true,
}, ExecTest { name: "if 1", input: "{{if 1}}NON-ZERO{{else}}ZERO{{end}}", output: "NON-ZERO", data: t_val, ok: true }, ExecTest { name: "if 0", input: "{{if 0}}NON-ZERO{{else}}ZERO{{end}}", output: "ZERO", data: t_val, ok: true }, ExecTest { name: "if 1.5", input: "{{if 1.5}}NON-ZERO{{else}}ZERO{{end}}", output: "NON-ZERO", data: t_val, ok: true }, ExecTest {
    name: "if 0.0",
    input: "{{if .float_zero}}NON-ZERO{{else}}ZERO{{end}}",
    output: "ZERO",
    data: t_val,
    ok: true,
}, ExecTest { name: "if 1.5i", input: "{{if 1.5i}}NON-ZERO{{else}}ZERO{{end}}", output: "NON-ZERO", data: t_val, ok: true }, ExecTest {
    name: "if 0.0i",
    input: "{{if .complex_zero}}NON-ZERO{{else}}ZERO{{end}}",
    output: "ZERO",
    data: t_val,
    ok: true,
}, ExecTest {
    name: "if nonNilPointer",
    input: "{{if .pi}}NON-ZERO{{else}}ZERO{{end}}",
    output: "NON-ZERO",
    data: t_val,
    ok: true,
}, ExecTest {
    name: "if nilPointer",
    input: "{{if .nil_val}}NON-ZERO{{else}}ZERO{{end}}",
    output: "ZERO",
    data: t_val,
    ok: true,
}, ExecTest { name: "if UPI", input: "{{if .upi}}NON-ZERO{{else}}ZERO{{end}}", output: "NON-ZERO", data: t_val, ok: true }, ExecTest {
    name: "if EmptyUPI",
    input: "{{if .empty_upi}}NON-ZERO{{else}}ZERO{{end}}",
    output: "ZERO",
    data: t_val,
    ok: true,
}, ExecTest {
    name: "if emptystring",
    input: "{{if ``}}NON-EMPTY{{else}}EMPTY{{end}}",
    output: "EMPTY",
    data: t_val,
    ok: true,
}, ExecTest {
    name: "if string",
    input: "{{if `notempty`}}NON-EMPTY{{else}}EMPTY{{end}}",
    output: "NON-EMPTY",
    data: t_val,
    ok: true,
}, ExecTest {
    name: "if emptyslice",
    input: "{{if .si_empty}}NON-EMPTY{{else}}EMPTY{{end}}",
    output: "EMPTY",
    data: t_val,
    ok: true,
}, ExecTest {
    name: "if slice",
    input: "{{if .si}}NON-EMPTY{{else}}EMPTY{{end}}",
    output: "NON-EMPTY",
    data: t_val,
    ok: true,
}, ExecTest {
    name: "if emptymap",
    input: "{{if .msi_empty}}NON-EMPTY{{else}}EMPTY{{end}}",
    output: "EMPTY",
    data: t_val,
    ok: true,
}, ExecTest {
    name: "if map",
    input: "{{if .msi}}NON-EMPTY{{else}}EMPTY{{end}}",
    output: "NON-EMPTY",
    data: t_val,
    ok: true,
}, ExecTest {
    name: "if map unset",
    input: "{{if .mxi.none}}NON-ZERO{{else}}ZERO{{end}}",
    output: "ZERO",
    data: t_val,
    ok: true,
}, ExecTest {
    name: "if map not unset",
    input: "{{if not .mxi.none}}ZERO{{else}}NON-ZERO{{end}}",
    output: "ZERO",
    data: t_val,
    ok: true,
}, ExecTest {
    name: "if $x with $y int",
    input: "{{if $x := true}}{{with $y := .i}}{{$x}},{{$y}}{{end}}{{end}}",
    output: "true,17",
    data: t_val,
    ok: true,
}, ExecTest {
    name: "if $x with $x int",
    input: "{{if $x := true}}{{with $x := .i}}{{$x}},{{end}}{{$x}}{{end}}",
    output: "17,true",
    data: t_val,
    ok: true,
}, ExecTest {
    name: "if else if",
    input: "{{if false}}FALSE{{else if true}}TRUE{{end}}",
    output: "TRUE",
    data: t_val,
    ok: true,
}, ExecTest {
    name: "if else chain",
    input: "{{if eq 1 3}}1{{else if eq 2 3}}2{{else if eq 3 3}}3{{end}}",
    output: "3",
    data: t_val,
    ok: true,
}, ExecTest { name: "print", input: "{{print \"hello, print\"}}", output: "hello, print", data: t_val, ok: true }, ExecTest { name: "print 123", input: "{{print 1 2 3}}", output: "1 2 3", data: t_val, ok: true }, ExecTest { name: "print nil", input: "{{print nil}}", output: "<nil>", data: t_val, ok: true }, ExecTest { name: "println", input: "{{println 1 2 3}}", output: "1 2 3\n", data: t_val, ok: true }, ExecTest { name: "printf int", input: "{{printf \"%04x\" 127}}", output: "007f", data: t_val, ok: true }, ExecTest { name: "printf float", input: "{{printf \"%g\" 3.5}}", output: "3.5", data: t_val, ok: true }, ExecTest { name: "printf complex", input: "{{printf \"%g\" 1+7i}}", output: "(1+7i)", data: t_val, ok: true }, ExecTest { name: "printf string", input: "{{printf \"%s\" \"hello\"}}", output: "hello", data: t_val, ok: true }, ExecTest { name: "printf function", input: "{{printf \"%#q\" zeroArgs}}", output: "`zeroArgs`", data: t_val, ok: true }, ExecTest { name: "printf field", input: "{{printf \"%s\" .u.v}}", output: "v", data: t_val, ok: true }, ExecTest { name: "printf method", input: "{{printf \"%s\" .method0}}", output: "M0", data: t_val, ok: true }, ExecTest { name: "printf dot", input: "{{with .i}}{{printf \"%d\" .}}{{end}}", output: "17", data: t_val, ok: true }, ExecTest {
    name: "printf var",
    input: "{{with $x := .i}}{{printf \"%d\" $x}}{{end}}",
    output: "17",
    data: t_val,
    ok: true,
}, ExecTest {
    name: "printf lots",
    input: "{{printf \"%d %s %g %s\" 127 \"hello\" 7-3i .method0}}",
    output: "127 hello (7-3i) M0",
    data: t_val,
    ok: true,
}, ExecTest {
    name: "html",
    input: "{{html \"<script>alert(\\\"XSS\\\");</script>\"}}",
    output: "&lt;script&gt;alert(&#34;XSS&#34;);&lt;/script&gt;",
    data: nil,
    ok: true,
}, ExecTest {
    name: "html pipeline",
    input: "{{printf \"<script>alert(\\\"XSS\\\");</script>\" | html}}",
    output: "&lt;script&gt;alert(&#34;XSS&#34;);&lt;/script&gt;",
    data: nil,
    ok: true,
}, ExecTest { name: "html", input: "{{html .ps}}", output: "a string", data: t_val, ok: true }, ExecTest { name: "html typed nil", input: "{{html .nil_val}}", output: "&lt;nil&gt;", data: t_val, ok: true }, ExecTest { name: "html untyped nil", input: "{{html .empty0}}", output: "&lt;no value&gt;", data: t_val, ok: true }, ExecTest { name: "js", input: "{{js .}}", output: "It\\'d be nice.", data: "It'd be nice.", ok: true }, ExecTest {
    name: "urlquery",
    input: "{{\"http://www.example.org/\"|urlquery}}",
    output: "http%3A%2F%2Fwww.example.org%2F",
    data: nil,
    ok: true,
}, ExecTest { name: "not", input: "{{not true}} {{not false}}", output: "false true", data: nil, ok: true }, ExecTest {
    name: "and",
    input: "{{and false 0}} {{and 1 0}} {{and 0 true}} {{and 1 1}}",
    output: "false 0 0 1",
    data: nil,
    ok: true,
}, ExecTest {
    name: "or",
    input: "{{or 0 0}} {{or 1 0}} {{or 0 true}} {{or 1 1}}",
    output: "0 1 true 1",
    data: nil,
    ok: true,
}, ExecTest { name: "or short-circuit", input: "{{or 0 1 (die)}}", output: "1", data: nil, ok: true }, ExecTest { name: "and short-circuit", input: "{{and 1 0 (die)}}", output: "0", data: nil, ok: true }, ExecTest { name: "or short-circuit2", input: "{{or 0 0 (die)}}", output: "", data: nil, ok: false }, ExecTest { name: "and short-circuit2", input: "{{and 1 1 (die)}}", output: "", data: nil, ok: false }, ExecTest { name: "and pipe-true", input: "{{1 | and 1}}", output: "1", data: nil, ok: true }, ExecTest { name: "and pipe-false", input: "{{0 | and 1}}", output: "0", data: nil, ok: true }, ExecTest { name: "or pipe-true", input: "{{1 | or 0}}", output: "1", data: nil, ok: true }, ExecTest { name: "or pipe-false", input: "{{0 | or 0}}", output: "0", data: nil, ok: true }, ExecTest { name: "and undef", input: "{{and 1 .Unknown}}", output: "<no value>", data: nil, ok: true }, ExecTest { name: "or undef", input: "{{or 0 .Unknown}}", output: "<no value>", data: nil, ok: true }, ExecTest {
    name: "boolean if",
    input: "{{if and true 1 `hi`}}TRUE{{else}}FALSE{{end}}",
    output: "TRUE",
    data: t_val,
    ok: true,
}, ExecTest {
    name: "boolean if not",
    input: "{{if and true 1 `hi` | not}}TRUE{{else}}FALSE{{end}}",
    output: "FALSE",
    data: nil,
    ok: true,
}, ExecTest {
    name: "boolean if pipe",
    input: "{{if true | not | and 1}}TRUE{{else}}FALSE{{end}}",
    output: "FALSE",
    data: nil,
    ok: true,
}, ExecTest { name: "slice[0]", input: "{{index .si 0}}", output: "3", data: t_val, ok: true }, ExecTest { name: "slice[1]", input: "{{index .si 1}}", output: "4", data: t_val, ok: true }, ExecTest { name: "slice[HUGE]", input: "{{index .si 10}}", output: "", data: t_val, ok: false }, ExecTest { name: "slice[WRONG]", input: "{{index .si `hello`}}", output: "", data: t_val, ok: false }, ExecTest { name: "slice[nil]", input: "{{index .si nil}}", output: "", data: t_val, ok: false }, ExecTest { name: "map[one]", input: "{{index .msi `one`}}", output: "1", data: t_val, ok: true }, ExecTest { name: "map[two]", input: "{{index .msi `two`}}", output: "2", data: t_val, ok: true }, ExecTest { name: "map[NO]", input: "{{index .msi `XXX`}}", output: "0", data: t_val, ok: true }, ExecTest { name: "map[nil]", input: "{{index .msi nil}}", output: "", data: t_val, ok: false }, ExecTest { name: "map[``]", input: "{{index .msi ``}}", output: "0", data: t_val, ok: true }, ExecTest { name: "map[WRONG]", input: "{{index .msi 10}}", output: "", data: t_val, ok: false }, ExecTest { name: "double index", input: "{{index .smsi 1 `eleven`}}", output: "11", data: t_val, ok: true }, ExecTest { name: "nil[1]", input: "{{index nil 1}}", output: "", data: t_val, ok: false }, ExecTest { name: "map MI64S", input: "{{index .mi64_s 2}}", output: "i642", data: t_val, ok: true }, ExecTest { name: "map MI32S", input: "{{index .mi32_s 2}}", output: "two", data: t_val, ok: true }, ExecTest { name: "map MUI64S", input: "{{index .mui64_s 3}}", output: "ui643", data: t_val, ok: true }, ExecTest { name: "map MI8S", input: "{{index .mi8_s 3}}", output: "i83", data: t_val, ok: true }, ExecTest { name: "map MUI8S", input: "{{index .mui8_s 2}}", output: "u82", data: t_val, ok: true }, ExecTest { name: "index of an interface field", input: "{{index .empty3 0}}", output: "7", data: t_val, ok: true }, ExecTest { name: "slice[:]", input: "{{slice .si}}", output: "[3 4 5]", data: t_val, ok: true }, ExecTest { name: "slice[1:]", input: "{{slice .si 1}}", output: "[4 5]", data: t_val, ok: true }, ExecTest { name: "slice[1:2]", input: "{{slice .si 1 2}}", output: "[4]", data: t_val, ok: true }, ExecTest { name: "slice[-1:]", input: "{{slice .si -1}}", output: "", data: t_val, ok: false }, ExecTest { name: "slice[1:-2]", input: "{{slice .si 1 -2}}", output: "", data: t_val, ok: false }, ExecTest { name: "slice[1:2:-1]", input: "{{slice .si 1 2 -1}}", output: "", data: t_val, ok: false }, ExecTest { name: "slice[2:1]", input: "{{slice .si 2 1}}", output: "", data: t_val, ok: false }, ExecTest { name: "slice[2:2:1]", input: "{{slice .si 2 2 1}}", output: "", data: t_val, ok: false }, ExecTest { name: "out of range", input: "{{slice .si 4 5}}", output: "", data: t_val, ok: false }, ExecTest { name: "out of range", input: "{{slice .si 2 2 5}}", output: "", data: t_val, ok: false }, ExecTest {
    name: "len(s) < indexes < cap(s)",
    input: "{{slice .si_cap 6 10}}",
    output: "[0 0 0 0]",
    data: t_val,
    ok: true,
}, ExecTest {
    name: "len(s) < indexes < cap(s)",
    input: "{{slice .si_cap 6 10 10}}",
    output: "[0 0 0 0]",
    data: t_val,
    ok: true,
}, ExecTest { name: "indexes > cap(s)", input: "{{slice .si_cap 10 11}}", output: "", data: t_val, ok: false }, ExecTest { name: "indexes > cap(s)", input: "{{slice .si_cap 6 10 11}}", output: "", data: t_val, ok: false }, ExecTest { name: "array[:]", input: "{{slice .ai}}", output: "[3 4 5]", data: t_val, ok: true }, ExecTest { name: "array[1:]", input: "{{slice .ai 1}}", output: "[4 5]", data: t_val, ok: true }, ExecTest { name: "array[1:2]", input: "{{slice .ai 1 2}}", output: "[4]", data: t_val, ok: true }, ExecTest { name: "pointer to array[:]", input: "{{slice .pai}}", output: "[3 4 5]", data: t_val, ok: true }, ExecTest { name: "pointer to array[1:]", input: "{{slice .pai 1}}", output: "[4 5]", data: t_val, ok: true }, ExecTest { name: "pointer to array[1:2]", input: "{{slice .pai 1 2}}", output: "[4]", data: t_val, ok: true }, ExecTest { name: "string[:]", input: "{{slice .s}}", output: "xyz", data: t_val, ok: true }, ExecTest { name: "string[0:1]", input: "{{slice .s 0 1}}", output: "x", data: t_val, ok: true }, ExecTest { name: "string[1:]", input: "{{slice .s 1}}", output: "yz", data: t_val, ok: true }, ExecTest { name: "string[1:2]", input: "{{slice .s 1 2}}", output: "y", data: t_val, ok: true }, ExecTest { name: "out of range", input: "{{slice .s 1 5}}", output: "", data: t_val, ok: false }, ExecTest { name: "3-index slice of string", input: "{{slice .s 1 2 2}}", output: "", data: t_val, ok: false }, ExecTest { name: "slice of an interface field", input: "{{slice .empty3 0 1}}", output: "[7]", data: t_val, ok: true }, ExecTest { name: "slice", input: "{{len .si}}", output: "3", data: t_val, ok: true }, ExecTest { name: "map", input: "{{len .msi }}", output: "3", data: t_val, ok: true }, ExecTest { name: "len of int", input: "{{len 3}}", output: "", data: t_val, ok: false }, ExecTest { name: "len of nothing", input: "{{len .empty0}}", output: "", data: t_val, ok: false }, ExecTest { name: "len of an interface field", input: "{{len .empty3}}", output: "2", data: t_val, ok: true }, ExecTest { name: "with true", input: "{{with true}}{{.}}{{end}}", output: "true", data: t_val, ok: true }, ExecTest {
    name: "with false",
    input: "{{with false}}{{.}}{{else}}FALSE{{end}}",
    output: "FALSE",
    data: t_val,
    ok: true,
}, ExecTest { name: "with 1", input: "{{with 1}}{{.}}{{else}}ZERO{{end}}", output: "1", data: t_val, ok: true }, ExecTest { name: "with 0", input: "{{with 0}}{{.}}{{else}}ZERO{{end}}", output: "ZERO", data: t_val, ok: true }, ExecTest { name: "with 1.5", input: "{{with 1.5}}{{.}}{{else}}ZERO{{end}}", output: "1.5", data: t_val, ok: true }, ExecTest {
    name: "with 0.0",
    input: "{{with .float_zero}}{{.}}{{else}}ZERO{{end}}",
    output: "ZERO",
    data: t_val,
    ok: true,
}, ExecTest {
    name: "with 1.5i",
    input: "{{with 1.5i}}{{.}}{{else}}ZERO{{end}}",
    output: "(0+1.5i)",
    data: t_val,
    ok: true,
}, ExecTest {
    name: "with 0.0i",
    input: "{{with .complex_zero}}{{.}}{{else}}ZERO{{end}}",
    output: "ZERO",
    data: t_val,
    ok: true,
}, ExecTest {
    name: "with emptystring",
    input: "{{with ``}}{{.}}{{else}}EMPTY{{end}}",
    output: "EMPTY",
    data: t_val,
    ok: true,
}, ExecTest {
    name: "with string",
    input: "{{with `notempty`}}{{.}}{{else}}EMPTY{{end}}",
    output: "notempty",
    data: t_val,
    ok: true,
}, ExecTest {
    name: "with emptyslice",
    input: "{{with .si_empty}}{{.}}{{else}}EMPTY{{end}}",
    output: "EMPTY",
    data: t_val,
    ok: true,
}, ExecTest {
    name: "with slice",
    input: "{{with .si}}{{.}}{{else}}EMPTY{{end}}",
    output: "[3 4 5]",
    data: t_val,
    ok: true,
}, ExecTest {
    name: "with emptymap",
    input: "{{with .msi_empty}}{{.}}{{else}}EMPTY{{end}}",
    output: "EMPTY",
    data: t_val,
    ok: true,
}, ExecTest {
    name: "with map",
    input: "{{with .ms_ione}}{{.}}{{else}}EMPTY{{end}}",
    output: "map[one:1]",
    data: t_val,
    ok: true,
}, ExecTest {
    name: "with empty interface, struct field",
    input: "{{with .empty4}}{{.v}}{{end}}",
    output: "UinEmpty",
    data: t_val,
    ok: true,
}, ExecTest { name: "with $x int", input: "{{with $x := .i}}{{$x}}{{end}}", output: "17", data: t_val, ok: true }, ExecTest { name: "with $x struct.u.v", input: "{{with $x := $}}{{$x.u.v}}{{end}}", output: "v", data: t_val, ok: true }, ExecTest {
    name: "with variable and action",
    input: "{{with $x := $}}{{$y := $.u.v}}{{$y}}{{end}}",
    output: "v",
    data: t_val,
    ok: true,
}, ExecTest {
    name: "with on typed nil interface value",
    input: "{{with .non_empty_interface_typed_nil}}TRUE{{ end }}",
    output: "",
    data: t_val,
    ok: true,
}, ExecTest {
    name: "with else with",
    input: "{{with 0}}{{.}}{{else with true}}{{.}}{{end}}",
    output: "true",
    data: t_val,
    ok: true,
}, ExecTest {
    name: "with else with chain",
    input: "{{with 0}}{{.}}{{else with false}}{{.}}{{else with `notempty`}}{{.}}{{end}}",
    output: "notempty",
    data: t_val,
    ok: true,
}, ExecTest { name: "range []int", input: "{{range .si}}-{{.}}-{{end}}", output: "-3--4--5-", data: t_val, ok: true }, ExecTest { name: "range empty no else", input: "{{range .si_empty}}-{{.}}-{{end}}", output: "", data: t_val, ok: true }, ExecTest {
    name: "range []int else",
    input: "{{range .si}}-{{.}}-{{else}}EMPTY{{end}}",
    output: "-3--4--5-",
    data: t_val,
    ok: true,
}, ExecTest {
    name: "range empty else",
    input: "{{range .si_empty}}-{{.}}-{{else}}EMPTY{{end}}",
    output: "EMPTY",
    data: t_val,
    ok: true,
}, ExecTest {
    name: "range []int break else",
    input: "{{range .si}}-{{.}}-{{break}}NOTREACHED{{else}}EMPTY{{end}}",
    output: "-3-",
    data: t_val,
    ok: true,
}, ExecTest {
    name: "range []int continue else",
    input: "{{range .si}}-{{.}}-{{continue}}NOTREACHED{{else}}EMPTY{{end}}",
    output: "-3--4--5-",
    data: t_val,
    ok: true,
}, ExecTest { name: "range []bool", input: "{{range .sb}}-{{.}}-{{end}}", output: "-true--false-", data: t_val, ok: true }, ExecTest {
    name: "range []int method",
    input: "{{range .si | .m_add .i}}-{{.}}-{{end}}",
    output: "-20--21--22-",
    data: t_val,
    ok: true,
}, ExecTest { name: "range map", input: "{{range .msi}}-{{.}}-{{end}}", output: "-1--3--2-", data: t_val, ok: true }, ExecTest {
    name: "range empty map no else",
    input: "{{range .msi_empty}}-{{.}}-{{end}}",
    output: "",
    data: t_val,
    ok: true,
}, ExecTest {
    name: "range map else",
    input: "{{range .msi}}-{{.}}-{{else}}EMPTY{{end}}",
    output: "-1--3--2-",
    data: t_val,
    ok: true,
}, ExecTest {
    name: "range empty map else",
    input: "{{range .msi_empty}}-{{.}}-{{else}}EMPTY{{end}}",
    output: "EMPTY",
    data: t_val,
    ok: true,
}, ExecTest {
    name: "range empty interface",
    input: "{{range .empty3}}-{{.}}-{{else}}EMPTY{{end}}",
    output: "-7--8-",
    data: t_val,
    ok: true,
}, ExecTest { name: "range empty nil", input: "{{range .empty0}}-{{.}}-{{end}}", output: "", data: t_val, ok: true }, ExecTest {
    name: "range $x SI",
    input: "{{range $x := .si}}<{{$x}}>{{end}}",
    output: "<3><4><5>",
    data: t_val,
    ok: true,
}, ExecTest {
    name: "range $x $y SI",
    input: "{{range $x, $y := .si}}<{{$x}}={{$y}}>{{end}}",
    output: "<0=3><1=4><2=5>",
    data: t_val,
    ok: true,
}, ExecTest {
    name: "range $x MSIone",
    input: "{{range $x := .ms_ione}}<{{$x}}>{{end}}",
    output: "<1>",
    data: t_val,
    ok: true,
}, ExecTest {
    name: "range $x $y MSIone",
    input: "{{range $x, $y := .ms_ione}}<{{$x}}={{$y}}>{{end}}",
    output: "<one=1>",
    data: t_val,
    ok: true,
}, ExecTest {
    name: "range $x PSI",
    input: "{{range $x := .psi}}<{{$x}}>{{end}}",
    output: "<21><22><23>",
    data: t_val,
    ok: true,
}, ExecTest {
    name: "declare in range",
    input: "{{range $x := .psi}}<{{$foo:=$x}}{{$x}}>{{end}}",
    output: "<21><22><23>",
    data: t_val,
    ok: true,
}, ExecTest {
    name: "range count",
    input: "{{range $i, $x := count 5}}[{{$i}}]{{$x}}{{end}}",
    output: "[0]a[1]b[2]c[3]d[4]e",
    data: t_val,
    ok: true,
}, ExecTest {
    name: "range nil count",
    input: "{{range $i, $x := count 0}}{{else}}empty{{end}}",
    output: "empty",
    data: t_val,
    ok: true,
}, ExecTest {
    name: "range iter.Seq[int]",
    input: "{{range $i := .}}{{$i}}{{end}}",
    output: "01",
    data: f_val1(2),
    ok: true,
}, ExecTest {
    name: "i = range iter.Seq[int]",
    input: "{{$i := 0}}{{range $i = .}}{{$i}}{{end}}",
    output: "01",
    data: f_val1(2),
    ok: true,
}, ExecTest {
    name: "range iter.Seq[int] over two var",
    input: "{{range $i, $c := .}}{{$c}}{{end}}",
    output: "",
    data: f_val1(2),
    ok: false,
}, ExecTest {
    name: "i, c := range iter.Seq2[int,int]",
    input: "{{range $i, $c := .}}{{$i}}{{$c}}{{end}}",
    output: "0112",
    data: f_val2(2),
    ok: true,
}, ExecTest {
    name: "i, c = range iter.Seq2[int,int]",
    input: "{{$i := 0}}{{$c := 0}}{{range $i, $c = .}}{{$i}}{{$c}}{{end}}",
    output: "0112",
    data: f_val2(2),
    ok: true,
}, ExecTest {
    name: "i = range iter.Seq2[int,int]",
    input: "{{$i := 0}}{{range $i = .}}{{$i}}{{end}}",
    output: "01",
    data: f_val2(2),
    ok: true,
}, ExecTest {
    name: "i := range iter.Seq2[int,int]",
    input: "{{range $i := .}}{{$i}}{{end}}",
    output: "01",
    data: f_val2(2),
    ok: true,
}, ExecTest {
    name: "i,c,x range iter.Seq2[int,int]",
    input: "{{$i := 0}}{{$c := 0}}{{$x := 0}}{{range $i, $c = .}}{{$i}}{{$c}}{{end}}",
    output: "0112",
    data: f_val2(2),
    ok: true,
}, ExecTest {
    name: "i,x range iter.Seq[int]",
    input: "{{$i := 0}}{{$x := 0}}{{range $i = .}}{{$i}}{{end}}",
    output: "01",
    data: f_val1(2),
    ok: true,
}, ExecTest {
    name: "range iter.Seq[int] else",
    input: "{{range $i := .}}{{$i}}{{else}}empty{{end}}",
    output: "empty",
    data: f_val1(0),
    ok: true,
}, ExecTest {
    name: "range iter.Seq2[int,int] else",
    input: "{{range $i := .}}{{$i}}{{else}}empty{{end}}",
    output: "empty",
    data: f_val2(0),
    ok: true,
}, ExecTest { name: "range int8", input: RANGE_TEST_INT, output: range_test_data<int8>(), data: 5 as int8, ok: true }, ExecTest { name: "range int16", input: RANGE_TEST_INT, output: range_test_data<int16>(), data: 5 as int16, ok: true }, ExecTest { name: "range int32", input: RANGE_TEST_INT, output: range_test_data<int32>(), data: 5 as int32, ok: true }, ExecTest { name: "range int64", input: RANGE_TEST_INT, output: range_test_data<int64>(), data: 5 as int64, ok: true }, ExecTest { name: "range int", input: RANGE_TEST_INT, output: range_test_data<integer>(), data: 5 as integer, ok: true }, ExecTest { name: "range uint8", input: RANGE_TEST_INT, output: range_test_data<uint8>(), data: 5 as uint8, ok: true }, ExecTest { name: "range uint16", input: RANGE_TEST_INT, output: range_test_data<uint16>(), data: 5 as uint16, ok: true }, ExecTest { name: "range uint32", input: RANGE_TEST_INT, output: range_test_data<uint32>(), data: 5 as uint32, ok: true }, ExecTest { name: "range uint64", input: RANGE_TEST_INT, output: range_test_data<uint64>(), data: 5 as uint64, ok: true }, ExecTest { name: "range uint", input: RANGE_TEST_INT, output: range_test_data<uint>(), data: 5 as uint, ok: true }, ExecTest {
    name: "range uintptr",
    input: RANGE_TEST_INT,
    output: range_test_data<uintptr>(),
    data: 5 as uintptr,
    ok: true,
}, ExecTest {
    name: "range uintptr(0)",
    input: "{{range $v := .}}{{print $v}}{{else}}empty{{end}}",
    output: "empty",
    data: 0 as uintptr,
    ok: true,
}, ExecTest {
    name: "range 5",
    input: "{{range $v := 5}}{{printf \"%T%d\" $v $v}}{{end}}",
    output: range_test_data<integer>(),
    data: nil,
    ok: true,
}, ExecTest { name: "or as if true", input: "{{or .si \"slice is empty\"}}", output: "[3 4 5]", data: t_val, ok: true }, ExecTest {
    name: "or as if false",
    input: "{{or .si_empty \"slice is empty\"}}",
    output: "slice is empty",
    data: t_val,
    ok: true,
}, ExecTest { name: "error method, error", input: "{{.my_error true}}", output: "", data: t_val, ok: false }, ExecTest { name: "error method, no error", input: "{{.my_error false}}", output: "false", data: t_val, ok: true }, ExecTest { name: "decimal", input: "{{print 1234}}", output: "1234", data: t_val, ok: true }, ExecTest { name: "decimal _", input: "{{print 12_34}}", output: "1234", data: t_val, ok: true }, ExecTest { name: "binary", input: "{{print 0b101}}", output: "5", data: t_val, ok: true }, ExecTest { name: "binary _", input: "{{print 0b_1_0_1}}", output: "5", data: t_val, ok: true }, ExecTest { name: "BINARY", input: "{{print 0B101}}", output: "5", data: t_val, ok: true }, ExecTest { name: "octal0", input: "{{print 0377}}", output: "255", data: t_val, ok: true }, ExecTest { name: "octal", input: "{{print 0o377}}", output: "255", data: t_val, ok: true }, ExecTest { name: "octal _", input: "{{print 0o_3_7_7}}", output: "255", data: t_val, ok: true }, ExecTest { name: "OCTAL", input: "{{print 0O377}}", output: "255", data: t_val, ok: true }, ExecTest { name: "hex", input: "{{print 0x123}}", output: "291", data: t_val, ok: true }, ExecTest { name: "hex _", input: "{{print 0x1_23}}", output: "291", data: t_val, ok: true }, ExecTest { name: "HEX", input: "{{print 0X123ABC}}", output: "1194684", data: t_val, ok: true }, ExecTest { name: "float", input: "{{print 123.4}}", output: "123.4", data: t_val, ok: true }, ExecTest { name: "float _", input: "{{print 0_0_1_2_3.4}}", output: "123.4", data: t_val, ok: true }, ExecTest { name: "hex float", input: "{{print +0x1.ep+2}}", output: "7.5", data: t_val, ok: true }, ExecTest { name: "hex float _", input: "{{print +0x_1.e_0p+0_2}}", output: "7.5", data: t_val, ok: true }, ExecTest { name: "HEX float", input: "{{print +0X1.EP+2}}", output: "7.5", data: t_val, ok: true }, ExecTest { name: "print multi", input: "{{print 1_2_3_4 7.5_00_00_00}}", output: "1234 7.5", data: t_val, ok: true }, ExecTest { name: "print multi2", input: "{{print 1234 0x0_1.e_0p+02}}", output: "1234 7.5", data: t_val, ok: true }, ExecTest {
    name: "bug0",
    input: "{{range .ms_ione}}{{if $.method1 .}}X{{end}}{{end}}",
    output: "X",
    data: t_val,
    ok: true,
}, ExecTest { name: "bug1", input: "{{.method0}}", output: "M0", data: &i_val, ok: true }, ExecTest { name: "bug2", input: "{{$.non_empty_interface.method0}}", output: "M0", data: t_val, ok: true }, ExecTest { name: "bug3", input: "{{with $}}{{.method0}}{{end}}", output: "M0", data: t_val, ok: true }, ExecTest { name: "bug4", input: "{{if .empty0}}non-nil{{else}}nil{{end}}", output: "nil", data: t_val, ok: true }, ExecTest { name: "bug5", input: "{{.str}}", output: "foozle", data: t_val, ok: true }, ExecTest { name: "bug5a", input: "{{.err}}", output: "erroozle", data: t_val, ok: true }, ExecTest { name: "bug6a", input: "{{vfunc .v0 .v1}}", output: "vfunc", data: t_val, ok: true }, ExecTest { name: "bug6b", input: "{{vfunc .v0 .v0}}", output: "vfunc", data: t_val, ok: true }, ExecTest { name: "bug6c", input: "{{vfunc .v1 .v0}}", output: "vfunc", data: t_val, ok: true }, ExecTest { name: "bug6d", input: "{{vfunc .v1 .v1}}", output: "vfunc", data: t_val, ok: true }, ExecTest { name: "bug7a", input: "{{3 2}}", output: "", data: t_val, ok: false }, ExecTest { name: "bug7b", input: "{{$x := 1}}{{$x 2}}", output: "", data: t_val, ok: false }, ExecTest { name: "bug7c", input: "{{$x := 1}}{{3 | $x}}", output: "", data: t_val, ok: false }, ExecTest { name: "bug8a", input: "{{3|oneArg}}", output: "", data: t_val, ok: false }, ExecTest { name: "bug8b", input: "{{4|dddArg 3}}", output: "", data: t_val, ok: false }, ExecTest {
    name: "bug9",
    input: "{{.cause}}",
    output: "neglect",
    data: ({string: string}) { "cause": "neglect" },
    ok: true,
}, ExecTest { name: "bug10", input: "{{mapOfThree.three}}-{{(mapOfThree).three}}", output: "3-3", data: 0, ok: true }, ExecTest { name: "bug11", input: "{{valueString .ps}}", output: "", data: T {}, ok: false }, ExecTest { name: "bug12xe", input: "{{printf `%T` 0xef}}", output: "int", data: T {}, ok: true }, ExecTest { name: "bug12xE", input: "{{printf `%T` 0xEE}}", output: "int", data: T {}, ok: true }, ExecTest { name: "bug12Xe", input: "{{printf `%T` 0Xef}}", output: "int", data: T {}, ok: true }, ExecTest { name: "bug12XE", input: "{{printf `%T` 0XEE}}", output: "int", data: T {}, ok: true }, ExecTest { name: "bug13", input: "{{print (.copy).i}}", output: "17", data: t_val, ok: true }, ExecTest { name: "bug14a", input: "{{(nil).true_val}}", output: "", data: t_val, ok: false }, ExecTest { name: "bug14b", input: "{{$x := nil}}{{$x.anything}}", output: "", data: t_val, ok: false }, ExecTest {
    name: "bug14c",
    input: "{{$x := (1.0)}}{{$y := (\"hello\")}}{{$x.anything}}{{$y.true}}",
    output: "",
    data: t_val,
    ok: false,
}, ExecTest { name: "bug15", input: "{{valueString returnInt}}", output: "", data: t_val, ok: false }, ExecTest { name: "bug16a", input: "{{true|printf}}", output: "", data: t_val, ok: false }, ExecTest { name: "bug16b", input: "{{1|printf}}", output: "", data: t_val, ok: false }, ExecTest { name: "bug16c", input: "{{1.1|printf}}", output: "", data: t_val, ok: false }, ExecTest { name: "bug16d", input: "{{'x'|printf}}", output: "", data: t_val, ok: false }, ExecTest { name: "bug16e", input: "{{0i|printf}}", output: "", data: t_val, ok: false }, ExecTest { name: "bug16f", input: "{{true|twoArgs \"xxx\"}}", output: "", data: t_val, ok: false }, ExecTest { name: "bug16g", input: "{{\"aaa\" |twoArgs \"bbb\"}}", output: "twoArgs=bbbaaa", data: t_val, ok: true }, ExecTest { name: "bug16h", input: "{{1|oneArg}}", output: "", data: t_val, ok: false }, ExecTest { name: "bug16i", input: "{{\"aaa\"|oneArg}}", output: "oneArg=aaa", data: t_val, ok: true }, ExecTest { name: "bug16j", input: "{{1+2i|printf \"%v\"}}", output: "(1+2i)", data: t_val, ok: true }, ExecTest { name: "bug16k", input: "{{\"aaa\"|printf }}", output: "aaa", data: t_val, ok: true }, ExecTest { name: "bug17a", input: "{{.non_empty_interface.x}}", output: "x", data: t_val, ok: true }, ExecTest { name: "bug17b", input: "-{{.non_empty_interface.method1 1234}}-", output: "-1234-", data: t_val, ok: true }, ExecTest { name: "bug17c", input: "{{len .non_empty_interface_pt_s}}", output: "2", data: t_val, ok: true }, ExecTest { name: "bug17d", input: "{{index .non_empty_interface_pt_s 0}}", output: "a", data: t_val, ok: true }, ExecTest {
    name: "bug17e",
    input: "{{range .non_empty_interface_pt_s}}-{{.}}-{{end}}",
    output: "-a--b-",
    data: t_val,
    ok: true,
}, ExecTest { name: "bug18a", input: "{{eq . '.'}}", output: "true", data: '.', ok: true }, ExecTest { name: "bug18b", input: "{{eq . 'e'}}", output: "true", data: 'e', ok: true }, ExecTest { name: "bug18c", input: "{{eq . 'P'}}", output: "true", data: 'P', ok: true }, ExecTest {
    name: "issue56490",
    input: "{{$i := 0}}{{$x := 0}}{{range $i = .ai}}{{end}}{{$i}}",
    output: "5",
    data: t_val,
    ok: true,
}, ExecTest {
    name: "issue60801",
    input: "{{$k := 0}}{{$v := 0}}{{range $k, $v = .ai}}{{$k}}={{$v}} {{end}}",
    output: "0=3 1=4 2=5 ",
    data: t_val,
    ok: true,
}]

function f_val1(i: integer) -> iter::Seq<integer> {
    return function(yield: (integer) -> boolean) {
        for v in 0..<i {
            if not yield(v) {
                break
            }
        }
    }
}

function f_val2(i: integer) -> iter::Seq2<integer, integer> {
    return function(yield: (integer, integer) -> boolean) {
        for v in 0..<i {
            if not yield(v, v + 1) {
                break
            }
        }
    }
}

const RANGE_TEST_INT = "{{range $v := .}}{{printf \"%T%d\" $v $v}}{{end}}"

function range_test_data<T: integer | int8 | int16 | int32 | int64 | uint | uint8 | uint16 | uint32 | uint64 | uintptr>() -> string {
    let i_1 = 5 as T
    let mutable buf = strings::Builder {}
    {
        let mutable i = 0 as T
        while i < i_1 {
            fmt::fprintf(&buf, "%T%d", i, i)
            i += 1
        }
    }
    return buf.string()
}

function zero_args() -> string {
    return "zeroArgs"
}

function one_arg(a: string) -> string {
    return "oneArg=" + a
}

function two_args(a: string, b: string) -> string {
    return "twoArgs=" + a + b
}

function ddd_arg(a: integer, b: [string]...) -> string {
    return fmt::sprintln(a, b)
}

// count returns a channel that will deliver n sequential 1-letter strings starting at "a"
function count(n: integer) -> Channel<string> {
    if n == 0 {
        return nil
    }
    let c = Channel<string>::new()
    concurrently { function() {
        {
            let mutable i = 0
            while i < n {
                c.send("abcdefghijklmnop"[i..<i + 1])
                i += 1
            }
        }
        c.close()
    }() }
    return c
}

// vfunc takes a *V and a V
function vfunc(_: V, _: &V) -> string {
    return "vfunc"
}

// value_string takes a string, not a pointer.
function value_string(v: string) -> string {
    return "value is ignored"
}

// return_int returns an int
function return_int() -> integer {
    return 7
}

function add(args: [integer]...) -> integer {
    let mutable sum = 0
    for x in args {
        sum += x
    }
    return sum
}

function echo(arg: any) -> any {
    return arg
}

function makemap(arg: [string]...) -> {string: string} {
    if arg.length() % 2 != 0 {
        panic("bad makemap")
    }
    let mutable m = ({string: string})::new()
    {
        let mutable i = 0
        while i < arg.length() {
            m[arg[i]] = arg[i + 1]
            i += 2
        }
    }
    return m
}

function stringer(s: fmt::Stringer) -> string {
    return s.string()
}

function map_of_three() -> any {
    return ({string: integer}) { "three": 3 }
}

function test_execute_inner(exec_tests: [ExecTest], mutable template: &Template, mutable t: &testing::T) {
    let mutable b = &strings::Builder {}
    let funcs: FuncMap = {
        "add": add,
        "count": count,
        "dddArg": ddd_arg,
        "die": function() -> boolean {
            panic("die")
        },
        "echo": echo,
        "makemap": makemap,
        "mapOfThree": map_of_three,
        "oneArg": one_arg,
        "returnInt": return_int,
        "stringer": stringer,
        "twoArgs": two_args,
        "typeOf": type_of,
        "valueString": value_string,
        "vfunc": vfunc,
        "zeroArgs": zero_args,
    }
    for test in exec_tests {
        let mutable tmpl: &Template = nil
        let mutable err: Error = nil
        if template == nil {
            (tmpl, err) = new(test.name).funcs(funcs).parse(test.input)
        } else {
            (tmpl, err) = template.new(test.name).funcs(funcs).parse(test.input)
        }
        if err != nil {
            t.errorf("%s: parse error: %s", test.name, err)
            continue
        }
        b.reset()
        err = tmpl.execute(b, test.data)
        when {
            not test.ok and err == nil => {
                t.errorf("%s: expected error; got none", test.name)
                continue
            }
            test.ok and err != nil => {
                t.errorf("%s: unexpected execute error: %s", test.name, err)
                continue
            }
            not test.ok and err != nil => {
                if *debug {
                    fmt::printf("%s: %s\n\t%s\n", test.name, test.input, err)
                }
            }
        }
        let result = b.string()
        if result != test.output {
            t.errorf("%s: expected\n\t%q\ngot\n\t%q", test.name, test.output, result)
        }
    }
}

export function test_execute(t: &testing::T) {
    test_execute_inner(exec_tests, nil, t)
}

let delim_pairs = ["", "", "{{", "}}", "<<", ">>", "|", "|", "(日)", "(本)"]

export function test_delims(mutable t: &testing::T) {
    const HELLO = "Hello, world"
    let value = struct { export str: string } { str: HELLO }
    {
        let mutable i = 0
        while i < delim_pairs.length() {
            let left = delim_pairs[i + 0]
            let mutable true_left = left
            let right = delim_pairs[i + 1]
            let mutable true_right = right
            if left == "" {
                true_left = "{{"
            }
            if right == "" {
                true_right = "}}"
            }
            let action = true_left + ".str" + true_right
            let comment = true_left + "/*comment*/" + true_right
            let str_action = true_left + "\"" + true_left + "\"" + true_right
            let text = action + comment + str_action
            let (mutable tmpl, mutable err) = new("delims").delims(left, right).parse(text)
            if err != nil {
                t.fatalf("delim %q text %q parse err %s", left, text, err)
            }
            {
                let got = tmpl.tree.root.string()
                let want = action + str_action
                if got != want {
                    t.errorf("delim %q: String() = %q, want %q", left, got, want)
                }
            }
            let mutable b = &strings::Builder {}
            err = tmpl.execute(b, value)
            if err != nil {
                t.fatalf("delim %q exec err %s", left, err)
            }
            if b.string() != HELLO + true_left {
                t.errorf("expected %q got %q", HELLO + true_left, b.string())
            }
            i += 2
        }
    }
}

// Check that an error from a method flows back to the top.
export function test_execute_error(mutable t: &testing::T) {
    let b = &bytes::Buffer {}
    let mutable tmpl = new("error")
    let (_, mutable err) = tmpl.parse("{{.my_error true}}")
    if err != nil {
        t.fatalf("parse error: %s", err)
    }
    err = tmpl.execute(b, t_val)
    if err == nil {
        t.errorf("expected error; got none")
    } else if not strings::contains(err.error(), my_error.error()) {
        if *debug {
            fmt::printf("test execute error: %s\n", err)
        }
        t.errorf("expected myError; got %s", err)
    }
}

const EXEC_ERROR_TEXT = "line 1\nline 2\nline 3\n{{template \"one\" .}}\n{{define \"one\"}}{{template \"two\" .}}{{end}}\n{{define \"two\"}}{{template \"three\" .}}{{end}}\n{{define \"three\"}}{{index \"hi\" $}}{{end}}"

// Check that an error from a nested template contains all the relevant information.
export function test_exec_error(mutable t: &testing::T) {
    let (mutable tmpl, mutable err) = new("top").parse(EXEC_ERROR_TEXT)
    if err != nil {
        t.fatal("parse error:", err)
    }
    let mutable b = bytes::Buffer {}
    err = tmpl.execute(&b, 5)
    if err == nil {
        t.fatal("expected error")
    }
    const WANT = "template: top:7:20: executing \"three\" at <index \"hi\" $>: error calling index: index out of range: 5"
    let got = err.error()
    if got != WANT {
        t.errorf("expected\n%q\ngot\n%q", WANT, got)
    }
}

export struct CustomError {}

export function (&CustomError).error() -> string {
    return "heyo !"
}

// Check that a custom error can be returned.
export function test_exec_error_custom_error(mutable t: &testing::T) {
    let failing_func = function() -> (string, Error) {
        return ("", &CustomError {})
    }
    let mutable tmpl = must(new("top").funcs({ "err": failing_func }).parse("{{ err }}"))
    let mutable b = bytes::Buffer {}
    let err = tmpl.execute(&b, nil)
    {
        let (_, ok) = errors::as_type<&CustomError>(err)
        if not ok {
            t.fatalf("expected custom error; got %s", err)
        }
    }
}

export function test_js_escaping(mutable t: &testing::T) {
    let test_cases: [struct { in: string, exp: string }] = [
        struct { in: string, exp: string } { in: "a", exp: "a" },
        struct { in: string, exp: string } { in: "'foo", exp: "\\'foo" },
        struct { in: string, exp: string } { in: "Go \"jump\" \\", exp: "Go \\\"jump\\\" \\\\" },
        struct { in: string, exp: string } { in: "Yukihiro says \"今日は世界\"", exp: "Yukihiro says \\\"今日は世界\\\"" },
        struct { in: string, exp: string } { in: "unprintable \uFFFE", exp: "unprintable \\uFFFE" },
        struct { in: string, exp: string } { in: "<html>", exp: "\\u003Chtml\\u003E" },
        struct { in: string, exp: string } { in: "no = in attributes", exp: "no \\u003D in attributes" },
        struct { in: string, exp: string } { in: "&#x27; does not become HTML entity", exp: "\\u0026#x27; does not become HTML entity" }
    ]
    for tc in test_cases {
        let s = js_escape_string(tc.in)
        if s != tc.exp {
            t.errorf("JS escaping [%s] got [%s] want [%s]", tc.in, s, tc.exp)
        }
    }
}

export struct Tree {
    export val: integer,
    export left: &Tree,
    export right: &Tree,
}

// Use different delimiters to test Set.Delims.
// Also test the trimming of leading and trailing spaces.
const TREE_TEMPLATE = "\n\t(- define \"tree\" -)\n\t[\n\t\t(- .val -)\n\t\t(- with .left -)\n\t\t\t(template \"tree\" . -)\n\t\t(- end -)\n\t\t(- with .right -)\n\t\t\t(- template \"tree\" . -)\n\t\t(- end -)\n\t]\n\t(- end -)\n"

export function test_tree(mutable t: &testing::T) {
    let tree = &Tree { val: 1, left: &Tree { val: 2, left: &Tree { val: 3, left: &Tree { val: 4, left: nil, right: nil }, right: nil }, right: &Tree { val: 5, left: &Tree { val: 6, left: nil, right: nil }, right: nil } }, right: &Tree { val: 7, left: &Tree { val: 8, left: &Tree { val: 9, left: nil, right: nil }, right: nil }, right: &Tree { val: 10, left: &Tree { val: 11, left: nil, right: nil }, right: nil } } }
    let (mutable tmpl, mutable err) = new("root").delims("(", ")").parse(TREE_TEMPLATE)
    if err != nil {
        t.fatal("parse error:", err)
    }
    let mutable b = strings::Builder {}
    const EXPECT = "[1[2[3[4]][5[6]]][7[8[9]][10[11]]]]"
    err = tmpl.lookup("tree").execute(&b, tree)
    if err != nil {
        t.fatal("exec error:", err)
    }
    let mutable result = b.string()
    if result != EXPECT {
        t.errorf("expected %q got %q", EXPECT, result)
    }
    b.reset()
    err = tmpl.execute_template(&b, "tree", tree)
    if err != nil {
        t.fatal("exec error:", err)
    }
    result = b.string()
    if result != EXPECT {
        t.errorf("expected %q got %q", EXPECT, result)
    }
}

export function test_execute_on_new_template(t: &testing::T) {
    new("Name").templates()
    (&Template {}).templates()
    (&Template {}).parse("")
    (&Template {}).new("abc").parse("")
    (&Template {}).execute(nil, nil)
    (&Template {}).execute_template(nil, "XXX", nil)
}

const TEST_TEMPLATES = "{{define \"one\"}}one{{end}}{{define \"two\"}}two{{end}}"

export function test_message_for_execute_empty(mutable t: &testing::T) {
    let mutable tmpl = new("empty")
    let mutable b = bytes::Buffer {}
    let mutable err = tmpl.execute(&b, 0)
    if err == nil {
        t.fatal("expected initial error")
    }
    let mutable got = err.error()
    let mutable want = "template: empty: \"empty\" is an incomplete or empty template"
    if got != want {
        t.errorf("expected error %s got %s", want, got)
    }
    let (tests, _re_0_1) = new("").parse(TEST_TEMPLATES)
    err = _re_0_1
    if err != nil {
        t.fatal(err)
    }
    tmpl.add_parse_tree("secondary", tests.tree)
    err = tmpl.execute(&b, 0)
    if err == nil {
        t.fatal("expected second error")
    }
    got = err.error()
    want = "template: empty: \"empty\" is an incomplete or empty template"
    if got != want {
        t.errorf("expected error %s got %s", want, got)
    }
    err = tmpl.execute_template(&b, "secondary", 0)
    if err != nil {
        t.fatal(err)
    }
}

export function test_final_for_printf(mutable t: &testing::T) {
    let (mutable tmpl, mutable err) = new("").parse("{{\"x\" | printf}}")
    if err != nil {
        t.fatal(err)
    }
    let mutable b = bytes::Buffer {}
    err = tmpl.execute(&b, 0)
    if err != nil {
        t.fatal(err)
    }
}

struct CmpTest {
    expr: string,
    truth: string,
    ok: boolean,
}

let cmp_tests: [CmpTest] = [
    CmpTest { expr: "eq true true", truth: "true", ok: true },
    CmpTest { expr: "eq true false", truth: "false", ok: true },
    CmpTest { expr: "eq 1+2i 1+2i", truth: "true", ok: true },
    CmpTest { expr: "eq 1+2i 1+3i", truth: "false", ok: true },
    CmpTest { expr: "eq 1.5 1.5", truth: "true", ok: true },
    CmpTest { expr: "eq 1.5 2.5", truth: "false", ok: true },
    CmpTest { expr: "eq 1 1", truth: "true", ok: true },
    CmpTest { expr: "eq 1 2", truth: "false", ok: true },
    CmpTest { expr: "eq `xy` `xy`", truth: "true", ok: true },
    CmpTest { expr: "eq `xy` `xyz`", truth: "false", ok: true },
    CmpTest { expr: "eq .uthree .uthree", truth: "true", ok: true },
    CmpTest { expr: "eq .uthree .ufour", truth: "false", ok: true },
    CmpTest { expr: "eq 3 4 5 6 3", truth: "true", ok: true },
    CmpTest { expr: "eq 3 4 5 6 7", truth: "false", ok: true },
    CmpTest { expr: "ne true true", truth: "false", ok: true },
    CmpTest { expr: "ne true false", truth: "true", ok: true },
    CmpTest { expr: "ne 1+2i 1+2i", truth: "false", ok: true },
    CmpTest { expr: "ne 1+2i 1+3i", truth: "true", ok: true },
    CmpTest { expr: "ne 1.5 1.5", truth: "false", ok: true },
    CmpTest { expr: "ne 1.5 2.5", truth: "true", ok: true },
    CmpTest { expr: "ne 1 1", truth: "false", ok: true },
    CmpTest { expr: "ne 1 2", truth: "true", ok: true },
    CmpTest { expr: "ne `xy` `xy`", truth: "false", ok: true },
    CmpTest { expr: "ne `xy` `xyz`", truth: "true", ok: true },
    CmpTest { expr: "ne .uthree .uthree", truth: "false", ok: true },
    CmpTest { expr: "ne .uthree .ufour", truth: "true", ok: true },
    CmpTest { expr: "lt 1.5 1.5", truth: "false", ok: true },
    CmpTest { expr: "lt 1.5 2.5", truth: "true", ok: true },
    CmpTest { expr: "lt 1 1", truth: "false", ok: true },
    CmpTest { expr: "lt 1 2", truth: "true", ok: true },
    CmpTest { expr: "lt `xy` `xy`", truth: "false", ok: true },
    CmpTest { expr: "lt `xy` `xyz`", truth: "true", ok: true },
    CmpTest { expr: "lt .uthree .uthree", truth: "false", ok: true },
    CmpTest { expr: "lt .uthree .ufour", truth: "true", ok: true },
    CmpTest { expr: "le 1.5 1.5", truth: "true", ok: true },
    CmpTest { expr: "le 1.5 2.5", truth: "true", ok: true },
    CmpTest { expr: "le 2.5 1.5", truth: "false", ok: true },
    CmpTest { expr: "le 1 1", truth: "true", ok: true },
    CmpTest { expr: "le 1 2", truth: "true", ok: true },
    CmpTest { expr: "le 2 1", truth: "false", ok: true },
    CmpTest { expr: "le `xy` `xy`", truth: "true", ok: true },
    CmpTest { expr: "le `xy` `xyz`", truth: "true", ok: true },
    CmpTest { expr: "le `xyz` `xy`", truth: "false", ok: true },
    CmpTest { expr: "le .uthree .uthree", truth: "true", ok: true },
    CmpTest { expr: "le .uthree .ufour", truth: "true", ok: true },
    CmpTest { expr: "le .ufour .uthree", truth: "false", ok: true },
    CmpTest { expr: "gt 1.5 1.5", truth: "false", ok: true },
    CmpTest { expr: "gt 1.5 2.5", truth: "false", ok: true },
    CmpTest { expr: "gt 1 1", truth: "false", ok: true },
    CmpTest { expr: "gt 2 1", truth: "true", ok: true },
    CmpTest { expr: "gt 1 2", truth: "false", ok: true },
    CmpTest { expr: "gt `xy` `xy`", truth: "false", ok: true },
    CmpTest { expr: "gt `xy` `xyz`", truth: "false", ok: true },
    CmpTest { expr: "gt .uthree .uthree", truth: "false", ok: true },
    CmpTest { expr: "gt .uthree .ufour", truth: "false", ok: true },
    CmpTest { expr: "gt .ufour .uthree", truth: "true", ok: true },
    CmpTest { expr: "ge 1.5 1.5", truth: "true", ok: true },
    CmpTest { expr: "ge 1.5 2.5", truth: "false", ok: true },
    CmpTest { expr: "ge 2.5 1.5", truth: "true", ok: true },
    CmpTest { expr: "ge 1 1", truth: "true", ok: true },
    CmpTest { expr: "ge 1 2", truth: "false", ok: true },
    CmpTest { expr: "ge 2 1", truth: "true", ok: true },
    CmpTest { expr: "ge `xy` `xy`", truth: "true", ok: true },
    CmpTest { expr: "ge `xy` `xyz`", truth: "false", ok: true },
    CmpTest { expr: "ge `xyz` `xy`", truth: "true", ok: true },
    CmpTest { expr: "ge .uthree .uthree", truth: "true", ok: true },
    CmpTest { expr: "ge .uthree .ufour", truth: "false", ok: true },
    CmpTest { expr: "ge .ufour .uthree", truth: "true", ok: true },
    CmpTest { expr: "eq .uthree .three", truth: "true", ok: true },
    CmpTest { expr: "eq .three .uthree", truth: "true", ok: true },
    CmpTest { expr: "le .uthree .three", truth: "true", ok: true },
    CmpTest { expr: "le .three .uthree", truth: "true", ok: true },
    CmpTest { expr: "ge .uthree .three", truth: "true", ok: true },
    CmpTest { expr: "ge .three .uthree", truth: "true", ok: true },
    CmpTest { expr: "lt .uthree .three", truth: "false", ok: true },
    CmpTest { expr: "lt .three .uthree", truth: "false", ok: true },
    CmpTest { expr: "gt .uthree .three", truth: "false", ok: true },
    CmpTest { expr: "gt .three .uthree", truth: "false", ok: true },
    CmpTest { expr: "eq .ufour .three", truth: "false", ok: true },
    CmpTest { expr: "lt .ufour .three", truth: "false", ok: true },
    CmpTest { expr: "gt .ufour .three", truth: "true", ok: true },
    CmpTest { expr: "eq .neg_one .uthree", truth: "false", ok: true },
    CmpTest { expr: "eq .uthree .neg_one", truth: "false", ok: true },
    CmpTest { expr: "ne .neg_one .uthree", truth: "true", ok: true },
    CmpTest { expr: "ne .uthree .neg_one", truth: "true", ok: true },
    CmpTest { expr: "lt .neg_one .uthree", truth: "true", ok: true },
    CmpTest { expr: "lt .uthree .neg_one", truth: "false", ok: true },
    CmpTest { expr: "le .neg_one .uthree", truth: "true", ok: true },
    CmpTest { expr: "le .uthree .neg_one", truth: "false", ok: true },
    CmpTest { expr: "gt .neg_one .uthree", truth: "false", ok: true },
    CmpTest { expr: "gt .uthree .neg_one", truth: "true", ok: true },
    CmpTest { expr: "ge .neg_one .uthree", truth: "false", ok: true },
    CmpTest { expr: "ge .uthree .neg_one", truth: "true", ok: true },
    CmpTest { expr: "eq (index `x` 0) 'x'", truth: "true", ok: true },
    CmpTest { expr: "eq (index `x` 0) 'y'", truth: "false", ok: true },
    CmpTest { expr: "eq .v1 .v2", truth: "true", ok: true },
    CmpTest { expr: "eq .ptr .ptr", truth: "true", ok: true },
    CmpTest { expr: "eq .ptr .nil_ptr", truth: "false", ok: true },
    CmpTest { expr: "eq .nil_ptr .nil_ptr", truth: "true", ok: true },
    CmpTest { expr: "eq .iface1 .iface1", truth: "true", ok: true },
    CmpTest { expr: "eq .iface1 .nil_iface", truth: "false", ok: true },
    CmpTest { expr: "eq .nil_iface .nil_iface", truth: "true", ok: true },
    CmpTest { expr: "eq .nil_iface .iface1", truth: "false", ok: true },
    CmpTest { expr: "eq .nil_iface 0", truth: "false", ok: true },
    CmpTest { expr: "eq 0 .nil_iface", truth: "false", ok: true },
    CmpTest { expr: "eq .map .map", truth: "true", ok: true },
    CmpTest { expr: "eq .map nil", truth: "true", ok: true },
    CmpTest { expr: "eq nil .map", truth: "true", ok: true },
    CmpTest { expr: "eq .map .non_nil_map", truth: "false", ok: true },
    CmpTest { expr: "eq `xy` 1", truth: "", ok: false },
    CmpTest { expr: "eq 2 2.0", truth: "", ok: false },
    CmpTest { expr: "lt true true", truth: "", ok: false },
    CmpTest { expr: "lt 1+0i 1+0i", truth: "", ok: false },
    CmpTest { expr: "eq .ptr 1", truth: "", ok: false },
    CmpTest { expr: "eq .ptr .neg_one", truth: "", ok: false },
    CmpTest { expr: "eq .map .v1", truth: "", ok: false },
    CmpTest { expr: "eq .non_nil_map .non_nil_map", truth: "", ok: false }
]

export function test_comparison(mutable t: &testing::T) {
    let mutable b = &strings::Builder {}
    let mutable cmp_struct = struct { export uthree: uint, export ufour: uint, export neg_one: integer, export three: integer, export ptr: &integer, export nil_ptr: &integer, export non_nil_map: {integer: integer}, export map: {integer: integer}, export v1: V, export v2: V, export iface1: fmt::Stringer, export nil_iface: fmt::Stringer } {
        uthree: 3,
        ufour: 4,
        neg_one: -1,
        three: 3,
        ptr: &integer::zero(),
        non_nil_map: ({integer: integer})::new(),
        iface1: b,
    }
    for test in cmp_tests {
        let text = fmt::sprintf("{{if %s}}true{{else}}false{{end}}", test.expr)
        let (mutable tmpl, mutable err) = new("empty").parse(text)
        if err != nil {
            t.fatalf("%q: %s", test.expr, err)
        }
        b.reset()
        err = tmpl.execute(b, &cmp_struct)
        if test.ok and err != nil {
            t.errorf("%s errored incorrectly: %s", test.expr, err)
            continue
        }
        if not test.ok and err == nil {
            t.errorf("%s did not error", test.expr)
            continue
        }
        if b.string() != test.truth {
            t.errorf("%s: want %s; got %s", test.expr, test.truth, b.string())
        }
    }
}

export function test_missing_map_key(mutable t: &testing::T) {
    let data: {string: integer} = { "x": 99 }
    let (mutable tmpl, mutable err) = new("t1").parse("{{.x}} {{.y}}")
    if err != nil {
        t.fatal(err)
    }
    let mutable b = strings::Builder {}
    err = tmpl.execute(&b, data)
    if err != nil {
        t.fatal(err)
    }
    let mutable want = "99 <no value>"
    let mutable got = b.string()
    if got != want {
        t.errorf("got %q; expected %q", got, want)
    }
    tmpl.option("missingkey=default")
    b.reset()
    err = tmpl.execute(&b, data)
    if err != nil {
        t.fatal("default:", err)
    }
    want = "99 <no value>"
    got = b.string()
    if got != want {
        t.errorf("got %q; expected %q", got, want)
    }
    tmpl.option("missingkey=zero")
    b.reset()
    err = tmpl.execute(&b, data)
    if err != nil {
        t.fatal("zero:", err)
    }
    want = "99 0"
    got = b.string()
    if got != want {
        t.errorf("got %q; expected %q", got, want)
    }
    tmpl.option("missingkey=error")
    err = tmpl.execute(&b, data)
    if err == nil {
        t.errorf("expected error; got none")
    }
    err = tmpl.execute(&b, nil)
    t.log(err)
    if err == nil {
        t.errorf("expected error for nil-interface; got none")
    }
}

// Test that the error message for multiline unterminated string
// refers to the line number of the opening quote.
export function test_unterminated_string_error(mutable t: &testing::T) {
    let (_, err) = new("X").parse("hello\n\n{{`unterminated\n\n\n\n}}\n some more\n\n")
    if err == nil {
        t.fatal("expected error")
    }
    let str = err.error()
    if not strings::contains(str, "X:3: unterminated raw quoted string") {
        t.fatalf("unexpected error: %s", str)
    }
}

const ALWAYS_ERROR_TEXT = "always be failing"

let always_error = errors::new(ALWAYS_ERROR_TEXT)

export type ErrorWriter = integer

export function (e: ErrorWriter).write(p: [byte]) -> (integer, Error) {
    return (0, always_error)
}

export function test_execute_gives_exec_error(mutable t: &testing::T) {
    let (mutable tmpl, mutable err) = new("X").parse("hello")
    if err != nil {
        t.fatal(err)
    }
    err = tmpl.execute(0 as ErrorWriter, 0)
    if err == nil {
        t.fatal("expected error; got none")
    }
    if err.error() != ALWAYS_ERROR_TEXT {
        t.errorf("expected %q error; got %q", ALWAYS_ERROR_TEXT, err)
    }
    (tmpl, err) = new("X").parse("hello, {{.x.y}}")
    if err != nil {
        t.fatal(err)
    }
    err = tmpl.execute(io::discard, 0)
    if err == nil {
        t.fatal("expected error; got none")
    }
    let (eerr, ok) = try_as<ExecError>(err)
    if not ok {
        t.fatalf("did not expect ExecError %s", eerr)
    }
    let expect = "field x in type int"
    if not strings::contains(err.error(), expect) {
        t.errorf("expected %q; got %q", expect, err)
    }
}

function func_name_test_func() -> integer {
    return 0
}

export function test_good_func_names(mutable t: &testing::T) {
    let names = ["_", "a", "a1", "a1", "Ӵ"]
    for name in names {
        let tmpl = new("X").funcs({ name: func_name_test_func })
        if tmpl == nil {
            t.fatalf("nil result for %q", name)
        }
    }
}

export function test_bad_func_names(t: &testing::T) {
    let names = ["", "2", "a-b"]
    for name in names {
        test_bad_func_name(name, t)
    }
}

export function test_is_true(mutable t: &testing::T) {
    let nil_ptr: &integer = nil
    let nil_chan: Channel<integer> = nil
    let tests: [struct { v: any, want: boolean }] = [
        struct { v: any, want: boolean } { v: 1, want: true },
        struct { v: any, want: boolean } { v: 0, want: false },
        struct { v: any, want: boolean } { v: 1 as uint8, want: true },
        struct { v: any, want: boolean } { v: 0 as uint8, want: false },
        struct { v: any, want: boolean } { v: 1.0 as float, want: true },
        struct { v: any, want: boolean } { v: 0.0 as float, want: false },
        struct { v: any, want: boolean } { v: 1.0 as complex32, want: true },
        struct { v: any, want: boolean } { v: 0.0 as complex32, want: false },
        struct { v: any, want: boolean } { v: true, want: true },
        struct { v: any, want: boolean } { v: false, want: false },
        struct { v: any, want: boolean } { v: ([integer; 2]) { 1, 2 }, want: true },
        struct { v: any, want: boolean } { v: ([integer; 0])::zero(), want: false },
        struct { v: any, want: boolean } { v: "abc" as [byte], want: true },
        struct { v: any, want: boolean } { v: "" as [byte], want: false },
        struct { v: any, want: boolean } { v: ({string: integer}) { "a": 1, "b": 2 }, want: true },
        struct { v: any, want: boolean } { v: ({string: integer})::new(), want: false },
        struct { v: any, want: boolean } { v: Channel<integer>::new(), want: true },
        struct { v: any, want: boolean } { v: nil_chan, want: false },
        struct { v: any, want: boolean } { v: &integer::zero(), want: true },
        struct { v: any, want: boolean } { v: nil_ptr, want: false },
        struct { v: any, want: boolean } { v: (&integer::zero()) as unsafe::Pointer, want: true },
        struct { v: any, want: boolean } { v: nil_ptr as unsafe::Pointer, want: false }
    ]
    for test_case in tests {
        let (got, _) = is_true(test_case.v)
        if got != test_case.want {
            t.fatalf("expect result %v, got %v", test_case.want, got)
        }
    }
}

function test_bad_func_name(name: string, mutable t: &testing::T) {
    t.helper()
    defer function() {
        recover()
    }()
    new("X").funcs({ name: func_name_test_func })
    t.errorf("%q succeeded incorrectly as function name", name)
}

export function test_block(mutable t: &testing::T) {
    const INPUT = "a({{block \"inner\" .}}bar({{.}})baz{{end}})b"
    const WANT = "a(bar(hello)baz)b"
    const OVERLAY = "{{define \"inner\"}}foo({{.}})bar{{end}}"
    const WANT2 = "a(foo(goodbye)bar)b"
    let (mutable tmpl, mutable err) = new("outer").parse(INPUT)
    if err != nil {
        t.fatal(err)
    }
    let (mutable tmpl2, _re_1_1) = must(tmpl.clone()).parse(OVERLAY)
    err = _re_1_1
    if err != nil {
        t.fatal(err)
    }
    let mutable buf = strings::Builder {}
    {
        let err = tmpl.execute(&buf, "hello")
        if err != nil {
            t.fatal(err)
        }
    }
    {
        let got = buf.string()
        if got != WANT {
            t.errorf("got %q, want %q", got, WANT)
        }
    }
    buf.reset()
    {
        let err = tmpl2.execute(&buf, "goodbye")
        if err != nil {
            t.fatal(err)
        }
    }
    {
        let got = buf.string()
        if got != WANT2 {
            t.errorf("got %q, want %q", got, WANT2)
        }
    }
}

export function test_eval_field_errors(mutable t: &testing::T) {
    let tests: [struct { name: string, src: string, value: any, want: string }] = [struct { name: string, src: string, value: any, want: string } {
        name: "MissingFieldOnNil",
        src: "{{.MissingField}}",
        value: nil as &T,
        want: "can't evaluate field MissingField in type *template.T",
    }, struct { name: string, src: string, value: any, want: string } {
        name: "MissingFieldOnNonNil",
        src: "{{.MissingField}}",
        value: &T {},
        want: "can't evaluate field MissingField in type *template.T",
    }, struct { name: string, src: string, value: any, want: string } {
        name: "ExistingFieldOnNil",
        src: "{{.x}}",
        value: nil as &T,
        want: "nil pointer evaluating *template.T.x",
    }, struct { name: string, src: string, value: any, want: string } {
        name: "MissingKeyOnNilMap",
        src: "{{.MissingKey}}",
        value: nil as &{string: string},
        want: "nil pointer evaluating *map[string]string.MissingKey",
    }, struct { name: string, src: string, value: any, want: string } {
        name: "MissingKeyOnNilMapPtr",
        src: "{{.MissingKey}}",
        value: nil as &{string: string},
        want: "nil pointer evaluating *map[string]string.MissingKey",
    }, struct { name: string, src: string, value: any, want: string } {
        name: "MissingKeyOnMapPtrToNil",
        src: "{{.MissingKey}}",
        value: &({string: string}) {},
        want: "<nil>",
    }]
    for tc in tests {
        t.run(tc.name, function(mutable t: &testing::T) {
            let mutable tmpl = must(new("tmpl").parse(tc.src))
            let err = tmpl.execute(io::discard, tc.value)
            let mutable got = "<nil>"
            if err != nil {
                got = err.error()
            }
            if not strings::has_suffix(got, tc.want) {
                t.fatalf("got error %q, want %q", got, tc.want)
            }
        })
    }
}

export function test_max_exec_depth(mutable t: &testing::T) {
    if testing::short() {
        t.skip("skipping in -short mode")
    }
    let mutable tmpl = must(new("tmpl").parse("{{template \"tmpl\" .}}"))
    let err = tmpl.execute(io::discard, nil)
    let mutable got = "<nil>"
    if err != nil {
        got = err.error()
    }
    const WANT = "exceeded maximum template depth"
    if not strings::contains(got, WANT) {
        t.errorf("got error %q; want %q", got, WANT)
    }
}

export function test_addr_of_index(mutable t: &testing::T) {
    let texts = ["{{range .}}{{.string}}{{end}}", "{{with index . 0}}{{.string}}{{end}}"]
    for text in texts {
        let mutable tmpl = must(new("tmpl").parse(text))
        let mutable buf = strings::Builder {}
        let err = tmpl.execute(&buf, reflect::value_of(([V]) { V { j: 1 } }))
        if err != nil {
            t.fatalf("%s: Execute: %v", text, err)
        }
        if buf.string() != "<1>" {
            t.fatalf("%s: template output = %q, want %q", text, &buf, "<1>")
        }
    }
}

export function test_interface_values(mutable t: &testing::T) {
    let tests: [struct { text: string, out: string }] = [
        struct { text: string, out: string } { text: "{{index .Nil 1}}", out: "ERROR: index of untyped nil" },
        struct { text: string, out: string } { text: "{{index .Slice 2}}", out: "2" },
        struct { text: string, out: string } { text: "{{index .Slice .Two}}", out: "2" },
        struct { text: string, out: string } { text: "{{call .Nil 1}}", out: "ERROR: call of nil" },
        struct { text: string, out: string } { text: "{{call .PlusOne 1}}", out: "2" },
        struct { text: string, out: string } { text: "{{call .PlusOne .One}}", out: "2" },
        struct { text: string, out: string } { text: "{{and (index .Slice 0) true}}", out: "0" },
        struct { text: string, out: string } { text: "{{and .Zero true}}", out: "0" },
        struct { text: string, out: string } { text: "{{and (index .Slice 1) false}}", out: "false" },
        struct { text: string, out: string } { text: "{{and .One false}}", out: "false" },
        struct { text: string, out: string } { text: "{{or (index .Slice 0) false}}", out: "false" },
        struct { text: string, out: string } { text: "{{or .Zero false}}", out: "false" },
        struct { text: string, out: string } { text: "{{or (index .Slice 1) true}}", out: "1" },
        struct { text: string, out: string } { text: "{{or .One true}}", out: "1" },
        struct { text: string, out: string } { text: "{{not (index .Slice 0)}}", out: "true" },
        struct { text: string, out: string } { text: "{{not .Zero}}", out: "true" },
        struct { text: string, out: string } { text: "{{not (index .Slice 1)}}", out: "false" },
        struct { text: string, out: string } { text: "{{not .One}}", out: "false" },
        struct { text: string, out: string } { text: "{{eq (index .Slice 0) .Zero}}", out: "true" },
        struct { text: string, out: string } { text: "{{eq (index .Slice 1) .One}}", out: "true" },
        struct { text: string, out: string } { text: "{{ne (index .Slice 0) .Zero}}", out: "false" },
        struct { text: string, out: string } { text: "{{ne (index .Slice 1) .One}}", out: "false" },
        struct { text: string, out: string } { text: "{{ge (index .Slice 0) .One}}", out: "false" },
        struct { text: string, out: string } { text: "{{ge (index .Slice 1) .Zero}}", out: "true" },
        struct { text: string, out: string } { text: "{{gt (index .Slice 0) .One}}", out: "false" },
        struct { text: string, out: string } { text: "{{gt (index .Slice 1) .Zero}}", out: "true" },
        struct { text: string, out: string } { text: "{{le (index .Slice 0) .One}}", out: "true" },
        struct { text: string, out: string } { text: "{{le (index .Slice 1) .Zero}}", out: "false" },
        struct { text: string, out: string } { text: "{{lt (index .Slice 0) .One}}", out: "true" },
        struct { text: string, out: string } { text: "{{lt (index .Slice 1) .Zero}}", out: "false" }
    ]
    for tt in tests {
        let mutable tmpl = must(new("tmpl").parse(tt.text))
        let mutable buf = strings::Builder {}
        let err = tmpl.execute(&buf, ({string: any}) {
            "PlusOne": function(n: integer) -> integer {
                return n + 1
            },
            "Slice": ([integer]) { 0, 1, 2, 3 },
            "One": 1,
            "Two": 2,
            "Nil": nil,
            "Zero": 0,
        })
        if strings::has_prefix(tt.out, "ERROR:") {
            let e = strings::trim_space(strings::trim_prefix(tt.out, "ERROR:"))
            if err == nil or not strings::contains(err.error(), e) {
                t.errorf("%s: Execute: %v, want error %q", tt.text, err, e)
            }
            continue
        }
        if err != nil {
            t.errorf("%s: Execute: %v", tt.text, err)
            continue
        }
        if buf.string() != tt.out {
            t.errorf("%s: template output = %q, want %q", tt.text, &buf, tt.out)
        }
    }
}

// Check that panics during calls are recovered and returned as errors.
export function test_execute_panic_during_call(mutable t: &testing::T) {
    let funcs: {string: any} = { "doPanic": function() -> string {
        panic("custom panic string")
    } }
    let tests: [struct { name: string, input: string, data: any, want_err: string }] = [struct { name: string, input: string, data: any, want_err: string } {
        name: "direct func call panics",
        input: "{{doPanic}}",
        data: nil as &T,
        want_err: "template: t:1:2: executing \"t\" at <doPanic>: error calling doPanic: custom panic string",
    }, struct { name: string, input: string, data: any, want_err: string } {
        name: "indirect func call panics",
        input: "{{call doPanic}}",
        data: nil as &T,
        want_err: "template: t:1:7: executing \"t\" at <doPanic>: error calling doPanic: custom panic string",
    }, struct { name: string, input: string, data: any, want_err: string } {
        name: "direct method call panics",
        input: "{{.get_u}}",
        data: nil as &T,
        want_err: "template: t:1:2: executing \"t\" at <.get_u>: error calling get_u: runtime error: invalid memory address or nil pointer dereference",
    }, struct { name: string, input: string, data: any, want_err: string } {
        name: "indirect method call panics",
        input: "{{call .get_u}}",
        data: nil as &T,
        want_err: "template: t:1:7: executing \"t\" at <.get_u>: error calling get_u: runtime error: invalid memory address or nil pointer dereference",
    }, struct { name: string, input: string, data: any, want_err: string } {
        name: "func field call panics",
        input: "{{call .panic_func}}",
        data: t_val,
        want_err: "template: t:1:2: executing \"t\" at <call .panic_func>: error calling call: test panic",
    }, struct { name: string, input: string, data: any, want_err: string } {
        name: "method call on nil interface",
        input: "{{.non_empty_interface_nil.method0}}",
        data: t_val,
        want_err: "template: t:1:26: executing \"t\" at <.non_empty_interface_nil.method0>: nil pointer evaluating template.I.method0",
    }]
    for tc in tests {
        let b = &bytes::Buffer {}
        let (mutable tmpl, mutable err) = new("t").funcs(funcs).parse(tc.input)
        if err != nil {
            t.fatalf("parse error: %s", err)
        }
        err = tmpl.execute(b, tc.data)
        if err == nil {
            t.errorf("%s: expected error; got none", tc.name)
        } else if not strings::contains(err.error(), tc.want_err) {
            if *debug {
                fmt::printf("%s: test execute error: %s\n", tc.name, err)
            }
            t.errorf("%s: expected error:\n%s\ngot:\n%s", tc.name, tc.want_err, err)
        }
    }
}

export function test_function_check_during_call(mutable t: &testing::T) {
    let tests: [struct { name: string, input: string, data: any, want_err: string }] = [struct { name: string, input: string, data: any, want_err: string } {
        name: "call nothing",
        input: "{{call}}",
        data: t_val,
        want_err: "wrong number of args for call: want at least 1 got 0",
    }, struct { name: string, input: string, data: any, want_err: string } {
        name: "call non-function",
        input: "{{call .true_val}}",
        data: t_val,
        want_err: "error calling call: non-function .true_val of type bool",
    }, struct { name: string, input: string, data: any, want_err: string } {
        name: "call func with wrong argument",
        input: "{{call .binary_func 1}}",
        data: t_val,
        want_err: "error calling call: wrong number of args for .binary_func: got 1 want 2",
    }, struct { name: string, input: string, data: any, want_err: string } {
        name: "call variadic func with wrong argument",
        input: "{{call .variadic_func_int}}",
        data: t_val,
        want_err: "error calling call: wrong number of args for .variadic_func_int: got 0 want at least 1",
    }, struct { name: string, input: string, data: any, want_err: string } {
        name: "call too few return number func",
        input: "{{call .too_few_return_count_func}}",
        data: t_val,
        want_err: "error calling call: function .too_few_return_count_func has 0 return values; should be 1 or 2",
    }, struct { name: string, input: string, data: any, want_err: string } {
        name: "call too many return number func",
        input: "{{call .too_many_return_count_func}}",
        data: t_val,
        want_err: "error calling call: function .too_many_return_count_func has 3 return values; should be 1 or 2",
    }, struct { name: string, input: string, data: any, want_err: string } {
        name: "call invalid return type func",
        input: "{{call .invalid_return_type_func}}",
        data: t_val,
        want_err: "error calling call: invalid function signature for .invalid_return_type_func: second return value should be error; is bool",
    }, struct { name: string, input: string, data: any, want_err: string } {
        name: "call pipeline",
        input: "{{call (len \"test\")}}",
        data: nil,
        want_err: "error calling call: non-function len \"test\" of type int",
    }]
    for tc in tests {
        let b = &bytes::Buffer {}
        let (mutable tmpl, mutable err) = new("t").parse(tc.input)
        if err != nil {
            t.fatalf("parse error: %s", err)
        }
        err = tmpl.execute(b, tc.data)
        if err == nil {
            t.errorf("%s: expected error; got none", tc.name)
        } else if tc.want_err == "" or not strings::contains(err.error(), tc.want_err) {
            if *debug {
                fmt::printf("%s: test execute error: %s\n", tc.name, err)
            }
            t.errorf("%s: expected error:\n%s\ngot:\n%s", tc.name, tc.want_err, err)
        }
    }
}

// Issue 31810. Check that a parenthesized first argument behaves properly.
export function test_issue31810(mutable t: &testing::T) {
    let mutable b = strings::Builder {}
    const TEXT = "{{ (.)  }}"
    let (mutable tmpl, mutable err) = new("").parse(TEXT)
    if err != nil {
        t.error(err)
    }
    err = tmpl.execute(&b, "result")
    if err != nil {
        t.error(err)
    }
    if b.string() != "result" {
        t.errorf("%s got %q, expected %q", TEXT, b.string(), "result")
    }
    let f = function() -> string {
        return "result"
    }
    b.reset()
    err = tmpl.execute(&b, f)
    if err == nil {
        t.error("expected error with no call, got none")
    }
    // Works if the function is explicitly called.
    const TEXT_CALL = "{{ (call .)  }}"
    (tmpl, err) = new("").parse(TEXT_CALL)
    b.reset()
    err = tmpl.execute(&b, f)
    if err != nil {
        t.error(err)
    }
    if b.string() != "result" {
        t.errorf("%s got %q, expected %q", TEXT_CALL, b.string(), "result")
    }
}

// Issue 43065, range over send only channel
export function test_issue43065(mutable t: &testing::T) {
    let mutable b = bytes::Buffer {}
    let mutable tmp = must(new("").parse("{{range .}}{{end}}"))
    let ch = Channel<in integer>::new()
    let err = tmp.execute(&b, ch)
    if err == nil {
        t.error("expected err got nil")
    } else if not strings::contains(err.error(), "range over send-only channel") {
        t.errorf("%s", err)
    }
}

// Issue 39807: data race in html/template & text/template
export function test_issue39807(mutable t: &testing::T) {
    let mutable wg = sync::WaitGroup {}
    let (mutable tpl_foo, mutable err) = new("foo").parse("{{ template \"bar\" . }}")
    if err != nil {
        t.error(err)
    }
    let (mutable tpl_bar, _re_2_1) = new("bar").parse("bar")
    err = _re_2_1
    if err != nil {
        t.error(err)
    }
    let gofuncs = 10
    let num_templates = 10
    {
        let mutable i = 1
        while i <= gofuncs {
            wg.add(1)
            concurrently { function() {
                defer wg.done()
                {
                    let mutable j = 0
                    while j < num_templates {
                        let (_, mutable err) = tpl_foo.add_parse_tree(tpl_bar.name(), tpl_bar.tree)
                        if err != nil {
                            t.error(err)
                        }
                        err = tpl_foo.execute(io::discard, nil)
                        if err != nil {
                            t.error(err)
                        }
                        j += 1
                    }
                }
            }() }
            i += 1
        }
    }
    wg.wait()
}

// Issue 48215: embedded nil pointer causes panic.
// Fixed by adding FieldByIndexErr to the reflect package.
export function test_issue48215(mutable t: &testing::T) {
    struct A {
        export s: string,
    }
    struct B {
        export &A,
    }
    let (mutable tmpl, mutable err) = new("").parse("{{ .s }}")
    if err != nil {
        t.fatal(err)
    }
    err = tmpl.execute(io::discard, B {})
    if err == nil {
        t.fatal("did not get error for nil embedded struct")
    }
    if not strings::contains(err.error(), "reflect: indirection through nil pointer to embedded struct field A") {
        t.fatal(err)
    }
}
