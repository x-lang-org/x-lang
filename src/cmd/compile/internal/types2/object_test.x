// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/types2/object_test.go
module types2_test

import fmt
import internal.testenv
import strings
import testing
import cmd.compile.internal.types2 as .

export function test_is_alias(mutable t: &testing::T) {
    let check = function(mutable obj: &TypeName, want: boolean) {
        {
            let got = obj.is_alias()
            if got != want {
                t.common.errorf("%v: got IsAlias = %v; want %v", obj, got, want)
            }
        }
    }
    check(assert_as<&TypeName>(unsafe.scope().lookup("Pointer")), false)
    for name in universe.names() {
        {
            let (obj, _) = try_as<&TypeName>(universe.lookup(name))
            if obj != nil {
                check(obj, name == "any" or name == "byte" or name == "rune")
            }
        }
    }
    let pkg = new_package("p", "p")
    let t1 = new_type_name(nopos, pkg, "t1", nil)
    let n1 = new_named(t1, &Struct {}, nil)
    let t5 = new_type_name(nopos, pkg, "t5", nil)
    new_type_param(t5, nil)
    for test in [
        struct { name: &types2::TypeName, alias: boolean } { name: new_type_name(nopos, nil, "t0", nil), alias: false },
        struct { name: &types2::TypeName, alias: boolean } { name: new_type_name(nopos, pkg, "t0", nil), alias: false },
        struct { name: &types2::TypeName, alias: boolean } { name: t1, alias: false },
        struct { name: &types2::TypeName, alias: boolean } { name: new_type_name(nopos, nil, "t2", new_interface_type(nil, nil)), alias: true },
        struct { name: &types2::TypeName, alias: boolean } { name: new_type_name(nopos, pkg, "t3", n1), alias: true },
        struct { name: &types2::TypeName, alias: boolean } { name: new_type_name(nopos, nil, "t4", typ[INT32]), alias: true },
        struct { name: &types2::TypeName, alias: boolean } { name: new_type_name(nopos, nil, "int32", typ[INT32]), alias: false },
        struct { name: &types2::TypeName, alias: boolean } { name: new_type_name(nopos, pkg, "int32", typ[INT32]), alias: true },
        struct { name: &types2::TypeName, alias: boolean } { name: new_type_name(nopos, nil, "rune", typ[RUNE]), alias: true },
        struct { name: &types2::TypeName, alias: boolean } { name: t5, alias: false }
    ] {
        check(test.name, test.alias)
    }
}

// test_embedded_method checks that an embedded method is represented by
// the same Func Object as the original method. See also go.dev/issue/34421.
export function test_embedded_method(mutable t: &testing::T) {
    const SRC = "package p; type I interface { error }"
    let mutable pkg = must_typecheck(SRC, nil, nil)
    let eface = universe.lookup("error")
    let (orig, _, _) = lookup_field_or_method(eface.type(), false, nil, "Error")
    if orig == nil {
        t.common.fatalf("original error.Error not found")
    }
    let iface = pkg.scope().lookup("I")
    let (embed, _, _) = lookup_field_or_method(iface.type(), false, nil, "Error")
    if embed == nil {
        t.common.fatalf("embedded error.Error not found")
    }
    if orig != embed {
        t.common.fatalf("%s (%p) != %s (%p)", orig, orig, embed, embed)
    }
}

let test_objects: [struct { src: string, obj: string, want: string }] = [
    struct { src: string, obj: string, want: string } { src: "import \"io\"; var r io.Reader", obj: "r", want: "var p.r io.Reader" },
    struct { src: string, obj: string, want: string } { src: "const c = 1.2", obj: "c", want: "const p.c untyped float" },
    struct { src: string, obj: string, want: string } { src: "const c float64 = 3.14", obj: "c", want: "const p.c float64" },
    struct { src: string, obj: string, want: string } { src: "type t struct{f int}", obj: "t", want: "type p.t struct{f int}" },
    struct { src: string, obj: string, want: string } { src: "type t func(int)", obj: "t", want: "type p.t func(int)" },
    struct { src: string, obj: string, want: string } { src: "type t[P any] struct{f P}", obj: "t", want: "type p.t[P any] struct{f P}" },
    struct { src: string, obj: string, want: string } { src: "type t[P any] struct{f P}", obj: "t.P", want: "type parameter P any" },
    struct { src: string, obj: string, want: string } { src: "type C interface{m()}; type t[P C] struct{}", obj: "t.P", want: "type parameter P p.C" },
    struct { src: string, obj: string, want: string } { src: "type t = struct{f int}", obj: "t", want: "type p.t = struct{f int}" },
    struct { src: string, obj: string, want: string } { src: "type t = func(int)", obj: "t", want: "type p.t = func(int)" },
    struct { src: string, obj: string, want: string } { src: "type A = B; type B = int", obj: "A", want: "type p.A = p.B" },
    struct { src: string, obj: string, want: string } { src: "type A[P ~int] = struct{}", obj: "A", want: "type p.A[P ~int] = struct{}" },
    struct { src: string, obj: string, want: string } { src: "var v int", obj: "v", want: "var p.v int" },
    struct { src: string, obj: string, want: string } { src: "func f(int) string", obj: "f", want: "func p.f(int) string" },
    struct { src: string, obj: string, want: string } { src: "func g[P any](x P){}", obj: "g", want: "func p.g[P any](x P)" },
    struct { src: string, obj: string, want: string } { src: "func g[P interface{~int}](x P){}", obj: "g.P", want: "type parameter P interface{~int}" },
    struct { src: string, obj: string, want: string } { src: "", obj: "any", want: "type any = interface{}" }
]

export function test_object_string(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    for (i, test) in test_objects {
        t.run(fmt::sprint(i), function(mutable t: &testing::T) {
            let src = "package p; " + test.src
            let (mutable pkg, err) = typecheck(src, nil, nil)
            if err != nil {
                t.common.fatalf("%s: %s", src, err)
            }
            let names = strings::split(test.obj, ".")
            if names.length() != 1 and names.length() != 2 {
                t.common.fatalf("%s: invalid object path %s", test.src, test.obj)
            }
            let mutable obj: Object = nil
            {
                let mutable s = pkg.scope()
                while s != nil and obj == nil {
                    obj = s.lookup(names[0])
                    s = s.parent()
                }
            }
            if obj == nil {
                t.common.fatalf("%s: %s not found", test.src, names[0])
            }
            if names.length() == 2 {
                {
                    let (typ, ok) = try_as<interface { function type_params() -> &TypeParamList }>(obj.type())
                    if ok {
                        obj = lookup_type_param_obj(typ.type_params(), names[1])
                        if obj == nil {
                            t.common.fatalf("%s: %s not found", test.src, test.obj)
                        }
                    } else {
                        t.common.fatalf("%s: %s has no type parameters", test.src, names[0])
                    }
                }
            }
            {
                let got = obj.string()
                if got != test.want {
                    t.common.errorf("%s: got %s, want %s", test.src, got, test.want)
                }
            }
        })
    }
}

function lookup_type_param_obj(mutable list: &TypeParamList, name: string) -> Object {
    {
        let mutable i = 0
        while i < list.len() {
            let mutable tpar = list.at(i)
            if tpar.obj().object.name() == name {
                return tpar.obj()
            }
            i += 1
        }
    }
    return nil
}
