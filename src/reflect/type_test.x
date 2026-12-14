// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/reflect/type_test.go
module reflect_test

import reflect
import testing
import unsafe as _

//go:linkname test_type_for reflect.TestTypeFor
export function test_type_for(mutable t: &testing::T) {
    type Mystring = string
    type Myiface = any
    let testcases: [struct { want_from: any, got: reflect::Type }] = [
        struct { want_from: any, got: reflect::Type } { want_from: &integer::zero(), got: reflect::type_for<integer>() },
        struct { want_from: any, got: reflect::Type } { want_from: &int64::zero(), got: reflect::type_for<int64>() },
        struct { want_from: any, got: reflect::Type } { want_from: &string::zero(), got: reflect::type_for<string>() },
        struct { want_from: any, got: reflect::Type } { want_from: &Mystring::zero(), got: reflect::type_for<Mystring>() },
        struct { want_from: any, got: reflect::Type } { want_from: &any::zero(), got: reflect::type_for<any>() },
        struct { want_from: any, got: reflect::Type } { want_from: &Myiface::zero(), got: reflect::type_for<Myiface>() }
    ]
    for tc in testcases {
        let want = reflect::value_of(tc.want_from).elem().type()
        if want != tc.got {
            t.errorf("unexpected reflect.Type: got %v; want %v", tc.got, want)
        }
    }
}

//go:linkname test_struct_of_embedded_iface_method_call reflect.TestStructOfEmbeddedIfaceMethodCall
export function test_struct_of_embedded_iface_method_call(t: &testing::T) {
    interface Named {
        function name() -> string
    }
    let typ = reflect::struct_of([reflect::StructField { anonymous: true, name: "Named", type: reflect::type_for<Named>() }])
    let v = reflect::new(typ).elem()
    v.field(0).set(reflect::value_of(reflect::type_for<string>()))
    let x = assert_as<Named>(v.interface())
    should_panic("StructOf does not support methods of embedded interfaces", function() {
        _ = x.name()
    })
}

//go:linkname test_is_regular_memory reflect.TestIsRegularMemory
export function test_is_regular_memory(mutable t: &testing::T) {
    struct Args {
        t: reflect::Type,
    }
    struct S {
        int: integer,
    }
    let tests: [struct { name: string, args: Args, want: boolean }] = [
        struct { name: string, args: Args, want: boolean } { name: "struct{i int}", args: Args { t: reflect::type_of(struct { i: integer } {}) }, want: true },
        struct { name: string, args: Args, want: boolean } { name: "struct{}", args: Args { t: reflect::type_of(struct {}) }, want: true },
        struct { name: string, args: Args, want: boolean } { name: "struct{i int; s S}", args: Args { t: reflect::type_of(struct { i: integer, s: S } {}) }, want: true },
        struct { name: string, args: Args, want: boolean } { name: "map[int][int]", args: Args { t: reflect::type_of(({integer: integer})::new()) }, want: false },
        struct { name: string, args: Args, want: boolean } { name: "[4]chan int", args: Args { t: reflect::type_of(([Channel<integer>; 4])::zero()) }, want: true },
        struct { name: string, args: Args, want: boolean } { name: "[0]struct{_ S}", args: Args { t: reflect::type_of(([struct { _s: S }; 0])::zero()) }, want: true },
        struct { name: string, args: Args, want: boolean } { name: "struct{i int; _ S}", args: Args { t: reflect::type_of(struct { i: integer, _s: S } {}) }, want: false },
        struct { name: string, args: Args, want: boolean } { name: "struct{a int16; b int32}", args: Args { t: reflect::type_of(struct { a: int16, b: int32 } {}) }, want: false },
        struct { name: string, args: Args, want: boolean } { name: "struct {x int32; y int16}", args: Args { t: reflect::type_of(struct { x: int32, y: int16 } {}) }, want: false },
        struct { name: string, args: Args, want: boolean } { name: "struct {_ int32 }", args: Args { t: reflect::type_of(struct { _int32: int32 } {}) }, want: false }
    ]
    for tt in tests {
        t.run(tt.name, function(mutable t: &testing::T) {
            {
                let got = reflect::is_regular_memory(tt.args.t)
                if got != tt.want {
                    t.errorf("isRegularMemory() = %v, want %v", got, tt.want)
                }
            }
        })
    }
}

//go:linkname sink_type reflect.sinkType
let mutable sink_type: reflect::Type

//go:linkname benchmark_type_for_string reflect.BenchmarkTypeForString
export function benchmark_type_for_string(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            sink_type = reflect::type_for<string>()
            i += 1
        }
    }
}

//go:linkname benchmark_type_for_error reflect.BenchmarkTypeForError
export function benchmark_type_for_error(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            sink_type = reflect::type_for<Error>()
            i += 1
        }
    }
}

//go:linkname test_type_can_seq reflect.TestType_CanSeq
export function test_type_can_seq(mutable t: &testing::T) {
    let tests: [struct { name: string, tr: reflect::Type, want: boolean }] = [struct { name: string, tr: reflect::Type, want: boolean } { name: "func(func(int) bool)", tr: reflect::type_of(function(_: (integer) -> boolean) {
    }), want: true }, struct { name: string, tr: reflect::Type, want: boolean } { name: "func(func(int))", tr: reflect::type_of(function(_: (integer) -> unit) {
    }), want: false }, struct { name: string, tr: reflect::Type, want: boolean } { name: "methodIter.Seq", tr: reflect::value_of(MethodIter {}).method_by_name("Seq").type(), want: true }, struct { name: string, tr: reflect::Type, want: boolean } { name: "methodIter.NonSeq", tr: reflect::value_of(MethodIter {}).method_by_name("NonSeq").type(), want: false }, struct { name: string, tr: reflect::Type, want: boolean } { name: "int64", tr: reflect::type_of(1 as int64), want: true }, struct { name: string, tr: reflect::Type, want: boolean } { name: "uint64", tr: reflect::type_of(1 as uint64), want: true }, struct { name: string, tr: reflect::Type, want: boolean } { name: "*[4]int", tr: reflect::type_of(&([integer; 4])::zero()), want: true }, struct { name: string, tr: reflect::Type, want: boolean } { name: "chan int64", tr: reflect::type_of(Channel<int64>::new()), want: true }, struct { name: string, tr: reflect::Type, want: boolean } { name: "map[int]int", tr: reflect::type_of(({integer: integer})::new()), want: true }, struct { name: string, tr: reflect::Type, want: boolean } { name: "string", tr: reflect::type_of(""), want: true }, struct { name: string, tr: reflect::Type, want: boolean } { name: "[]int", tr: reflect::type_of(nil as [integer]), want: true }]
    for tt in tests {
        t.run(tt.name, function(mutable t: &testing::T) {
            {
                let got = tt.tr.can_seq()
                if got != tt.want {
                    t.errorf("Type.CanSeq() = %v, want %v", got, tt.want)
                }
            }
        })
    }
}

//go:linkname test_type_can_seq2 reflect.TestType_CanSeq2
export function test_type_can_seq2(mutable t: &testing::T) {
    let tests: [struct { name: string, tr: reflect::Type, want: boolean }] = [struct { name: string, tr: reflect::Type, want: boolean } { name: "func(func(int, int) bool)", tr: reflect::type_of(function(_: (integer, integer) -> boolean) {
    }), want: true }, struct { name: string, tr: reflect::Type, want: boolean } { name: "func(func(int, int))", tr: reflect::type_of(function(_: (integer, integer) -> unit) {
    }), want: false }, struct { name: string, tr: reflect::Type, want: boolean } { name: "methodIter2.Seq2", tr: reflect::value_of(MethodIter2 {}).method_by_name("Seq2").type(), want: true }, struct { name: string, tr: reflect::Type, want: boolean } { name: "methodIter2.NonSeq2", tr: reflect::value_of(MethodIter2 {}).method_by_name("NonSeq2").type(), want: false }, struct { name: string, tr: reflect::Type, want: boolean } { name: "int64", tr: reflect::type_of(1 as int64), want: false }, struct { name: string, tr: reflect::Type, want: boolean } { name: "uint64", tr: reflect::type_of(1 as uint64), want: false }, struct { name: string, tr: reflect::Type, want: boolean } { name: "*[4]int", tr: reflect::type_of(&([integer; 4])::zero()), want: true }, struct { name: string, tr: reflect::Type, want: boolean } { name: "chan int64", tr: reflect::type_of(Channel<int64>::new()), want: false }, struct { name: string, tr: reflect::Type, want: boolean } { name: "map[int]int", tr: reflect::type_of(({integer: integer})::new()), want: true }, struct { name: string, tr: reflect::Type, want: boolean } { name: "string", tr: reflect::type_of(""), want: true }, struct { name: string, tr: reflect::Type, want: boolean } { name: "[]int", tr: reflect::type_of(nil as [integer]), want: true }]
    for tt in tests {
        t.run(tt.name, function(mutable t: &testing::T) {
            {
                let got = tt.tr.can_seq2()
                if got != tt.want {
                    t.errorf("Type.CanSeq2() = %v, want %v", got, tt.want)
                }
            }
        })
    }
}
