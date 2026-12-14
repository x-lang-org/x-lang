// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/internal/gccgoimporter/parser_test.go
module gccgoimporter

import bytes
import go.types
import strings
import testing
import text.scanner

let type_parser_tests: [struct { id: string, typ: string, want: string, underlying: string, methods: string }] = [struct { id: string, typ: string, want: string, underlying: string, methods: string } { id: "foo", typ: "<type -1>", want: "int8" }, struct { id: string, typ: string, want: string, underlying: string, methods: string } { id: "foo", typ: "<type 1 *<type -19>>", want: "*error" }, struct { id: string, typ: string, want: string, underlying: string, methods: string } { id: "foo", typ: "<type 1 *any>", want: "unsafe.Pointer" }, struct { id: string, typ: string, want: string, underlying: string, methods: string } {
    id: "foo",
    typ: "<type 1 \"Bar\" <type 2 *<type 1>>>",
    want: "foo.Bar",
    underlying: "*foo.Bar",
}, struct { id: string, typ: string, want: string, underlying: string, methods: string } {
    id: "foo",
    typ: "<type 1 \"bar.Foo\" \"bar\" <type -1>\nfunc (? <type 1>) M ();\n>",
    want: "bar.Foo",
    underlying: "int8",
    methods: "func (bar.Foo).M()",
}, struct { id: string, typ: string, want: string, underlying: string, methods: string } {
    id: "foo",
    typ: "<type 1 \".bar.foo\" \"bar\" <type -1>>",
    want: "bar.foo",
    underlying: "int8",
}, struct { id: string, typ: string, want: string, underlying: string, methods: string } { id: "foo", typ: "<type 1 []<type -1>>", want: "[]int8" }, struct { id: string, typ: string, want: string, underlying: string, methods: string } { id: "foo", typ: "<type 1 [42]<type -1>>", want: "[42]int8" }, struct { id: string, typ: string, want: string, underlying: string, methods: string } { id: "foo", typ: "<type 1 map [<type -1>] <type -2>>", want: "map[int8]int16" }, struct { id: string, typ: string, want: string, underlying: string, methods: string } { id: "foo", typ: "<type 1 chan <type -1>>", want: "chan int8" }, struct { id: string, typ: string, want: string, underlying: string, methods: string } { id: "foo", typ: "<type 1 chan <- <type -1>>", want: "<-chan int8" }, struct { id: string, typ: string, want: string, underlying: string, methods: string } { id: "foo", typ: "<type 1 chan -< <type -1>>", want: "chan<- int8" }, struct { id: string, typ: string, want: string, underlying: string, methods: string } { id: "foo", typ: "<type 1 struct { I8 <type -1>; I16 <type -2> \"i16\"; }>", want: "struct{I8 int8; I16 int16 \"i16\"}" }, struct { id: string, typ: string, want: string, underlying: string, methods: string } { id: "foo", typ: "<type 1 interface { Foo (a <type -1>, b <type -2>) <type -1>; Bar (? <type -2>, ? ...<type -1>) (? <type -2>, ? <type -1>); Baz (); }>", want: "interface{Bar(int16, ...int8) (int16, int8); Baz(); Foo(a int8, b int16) int8}" }, struct { id: string, typ: string, want: string, underlying: string, methods: string } { id: "foo", typ: "<type 1 (? <type -1>) <type -2>>", want: "func(int8) int16" }]

export function test_type_parser(mutable t: &testing::T) {
    for test in type_parser_tests {
        let mutable p = Parser {}
        p.init("test.gox", strings::new_reader(test.typ), ({string: &types::Package})::new())
        p.version = "v2"
        p.pkgname = test.id
        p.pkgpath = test.id
        p.maybe_create_package()
        let typ = p.parse_type(p.pkg)
        if p.tok != scanner::EOF {
            t.common.errorf("expected full parse, stopped at %q", p.lit)
        }
        {
            let (mutable ityp, _) = try_as<&types::Interface>(typ)
            if ityp != nil {
                ityp.complete()
            }
        }
        let got = typ.string()
        if got != test.want {
            t.common.errorf("got type %q, expected %q", got, test.want)
        }
        if test.underlying != "" {
            let underlying = typ.underlying().string()
            if underlying != test.underlying {
                t.common.errorf("got underlying type %q, expected %q", underlying, test.underlying)
            }
        }
        if test.methods != "" {
            let mutable nt = assert_as<&types::Named>(typ)
            let mutable buf = bytes::Buffer {}
            {
                let mutable i = 0
                while i != nt.num_methods() {
                    buf.write_string(nt.method(i).string())
                    i += 1
                }
            }
            let methods = buf.string()
            if methods != test.methods {
                t.common.errorf("got methods %q, expected %q", methods, test.methods)
            }
        }
    }
}
