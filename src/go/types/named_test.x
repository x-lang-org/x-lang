// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/types/named_test.go
module types_test

import go.ast
import go.token
import testing
import go.types as .

export function benchmark_named(mutable b: &testing::B) {
    const SRC = "\npackage p\n\ntype T struct {\n\tP int\n}\n\nfunc (T) M(int) {}\nfunc (T) N() (i int) { return }\n\ntype G[P any] struct {\n\tF P\n}\n\nfunc (G[P]) M(P) {}\nfunc (G[P]) N() (p P) { return }\n\ntype Inst = G[int]\n\t"
    let mutable pkg = must_typecheck(SRC, nil, nil)
    let t = pkg.scope().lookup("T").type()
    let g = pkg.scope().lookup("G").type()
    let src_inst = pkg.scope().lookup("Inst").type()
    let user_inst = must_instantiate(b, g, typ[INT])
    let tests: [struct { name: string, typ: Type }] = [struct { name: string, typ: types::Type } { name: "nongeneric", typ: t }, struct { name: string, typ: types::Type } { name: "generic", typ: g }, struct { name: string, typ: types::Type } { name: "src instance", typ: src_inst }, struct { name: string, typ: types::Type } { name: "user instance", typ: user_inst }]
    b.run("Underlying", function(mutable b: &testing::B) {
        for test in tests {
            b.run(test.name, function(mutable b: &testing::B) {
                _ = test.typ.underlying()
                b.reset_timer()
                {
                    let mutable i = 0
                    while i < b.n {
                        _ = test.typ.underlying()
                        i += 1
                    }
                }
            })
        }
    })
    b.run("NewMethodSet", function(mutable b: &testing::B) {
        for test in tests {
            b.run(test.name, function(mutable b: &testing::B) {
                _ = new_method_set(test.typ)
                b.reset_timer()
                {
                    let mutable i = 0
                    while i < b.n {
                        _ = new_method_set(test.typ)
                        i += 1
                    }
                }
            })
        }
    })
}

function must_instantiate(tb: testing::TB, orig: Type, targs: [Type]...) -> Type {
    let (inst, err) = instantiate(nil, orig, targs, true)
    if err != nil {
        tb.fatal(err)
    }
    return inst
}

// Test that types do not expand infinitely, as in go.dev/issue/52715.
export function test_finite_type_expansion(mutable t: &testing::T) {
    const SRC = "\npackage p\n\ntype Tree[T any] struct {\n\t*Node[T]\n}\n\nfunc (*Tree[R]) N(r R) R { return r }\n\ntype Node[T any] struct {\n\t*Tree[T]\n}\n\nfunc (Node[Q]) M(Q) {}\n\ntype Inst = *Tree[int]\n"
    let fset = token::new_file_set()
    let f = must_parse(fset, SRC)
    let mutable pkg = new_package("p", f.name.name)
    {
        let err = new_checker(nil, fset, pkg, nil).files([f])
        if err != nil {
            t.common.fatal(err)
        }
    }
    let first_field_type = function(mutable n: &Named) -> &Named {
        return assert_as<&Named>((assert_as<&Pointer>((assert_as<&Struct>(n.underlying())).field(0).object.type())).elem())
    }
    let inst = assert_as<&Named>((assert_as<&Pointer>(unalias(pkg.scope().lookup("Inst").type()))).elem())
    let node = first_field_type(inst)
    let tree = first_field_type(node)
    if not identical(inst, tree) {
        t.common.fatalf("Not a cycle: got %v, want %v", tree, inst)
    }
    if inst != tree {
        t.common.errorf("Duplicate instances in cycle: %s (%p) -> %s (%p) -> %s (%p)", inst, inst, node, node, tree, tree)
    }
}

// test_method_ordering is a simple test verifying that the indices of methods of
// a named type remain the same as long as the same source and AddMethod calls
// are presented to the type checker in the same order (go.dev/issue/61298).
export function test_method_ordering(mutable t: &testing::T) {
    const SRC = "\npackage p\n\ntype T struct{}\n\nfunc (T) a() {}\nfunc (T) c[X any](x X) {}\nfunc (T) b() {}\n"
    let mutable methods: [string] = nil
    {
        let mutable i = 0
        while i < 5 {
            let mutable pkg = must_typecheck(SRC, nil, nil)
            let mutable t_1 = assert_as<&Named>(pkg.scope().lookup("T").type())
            for name in ["foo", "bar", "bal"] {
                let m = new_func(nopos, pkg, name, nil)
                t_1.add_method(m)
            }
            if i == 0 {
                methods = ([string])::with_length(t_1.num_methods())
                for j in 0..<methods.length() {
                    methods[j] = t_1.method(j).object.name()
                }
            } else {
                {
                    let got = t_1.num_methods()
                    if got != methods.length() {
                        t.common.errorf("got %d methods, want %d", got, methods.length())
                        i += 1
                        continue
                    }
                }
                for (j, m) in methods {
                    {
                        let got = t_1.method(j).object.name()
                        if got != m {
                            t.common.errorf("got method %s, want %s", got, m)
                        }
                    }
                }
            }
            i += 1
        }
    }
}
