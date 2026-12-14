// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/types/hash_test.go
module types_test

import go.ast
import go.token
import go.types
import hash.maphash
import testing

export function test_hasher(mutable t: &testing::T) {
    const SRC = "\npackage p\n\n// Basic defined types.\ntype T1 int\ntype T2 int\n\n// Identical methods.\nfunc (T1) M(int) {}\nfunc (T2) M(int) {}\n\n// A constraint interface.\ntype C interface {\n\t~int | string\n}\n\ntype I interface {\n}\n\n// A generic type.\ntype G[P C] int\n\n// Generic functions with identical signature.\nfunc Fa1[P C](p P) {}\nfunc Fa2[Q C](q Q) {}\n\n// Fb1 and Fb2 are identical and should be mapped to the same entry, even if we\n// map their arguments first.\nfunc Fb1[P any](x *P) {\n\tvar y *P // Map this first.\n\t_ = y\n}\nfunc Fb2[Q any](x *Q) {\n}\n\n// G1 and G2 are mutally recursive, and have identical methods.\ntype G1[P any] struct{\n\tField *G2[P]\n}\nfunc (G1[P]) M(G1[P], G2[P]) {}\ntype G2[Q any] struct{\n\tField *G1[Q]\n}\nfunc (G2[P]) M(G1[P], G2[P]) {}\n\n// Method type expressions on different generic types are different.\nvar ME1 = G1[int].M\nvar ME2 = G2[int].M\n\n// ME1Type should have identical type as ME1.\nvar ME1Type func(G1[int], G1[int], G2[int])\n\n// Examples from issue #51314\ntype Constraint[T any] any\nfunc Foo[T Constraint[T]]() {}\nfunc Fn[T1 ~*T2, T2 ~*T1](t1 T1, t2 T2) {}\n\n// Bar and Baz are identical to Foo.\nfunc Bar[P Constraint[P]]() {}\nfunc Baz[Q any]() {} // The underlying type of Constraint[P] is any.\n// But Quux is not.\nfunc Quux[Q interface{ quux() }]() {}\n\ntype Issue56048_I interface{ m() interface { Issue56048_I } }\nvar Issue56048 = Issue56048_I.m\n\ntype Issue56048_Ib interface{ m() chan []*interface { Issue56048_Ib } }\nvar Issue56048b = Issue56048_Ib.m\n\n// Non-generic alias\ntype NonAlias int\ntype Alias1 = NonAlias\ntype Alias2 = NonAlias\n\ntype Tagged1 struct { F int \"tag1\" }\ntype Tagged2 struct { F int \"tag2\" }\n"
    let fset = token::new_file_set()
    let file = must_parse(fset, SRC)
    let mutable conf = types::Config {}
    let (mutable pkg, err) = conf.check("", fset, [file], nil)
    if err != nil {
        t.common.fatal(err)
    }
    let instantiate = function(origin: types::Type, targs: [types::Type]...) -> types::Type {
        let (inst, err) = types::instantiate(nil, origin, targs, true)
        if err != nil {
            t.common.fatal(err)
        }
        return inst
    }
    let mutable scope = pkg.scope()
    let t_int = types::typ[types::INT]
    let t_string = types::typ[types::STRING]
    let mutable t1 = assert_as<&types::Named>(scope.lookup("T1").type())
    let mutable t2 = assert_as<&types::Named>(scope.lookup("T2").type())
    let t1_m = t1.method(0).object.type()
    let t2_m = t2.method(0).object.type()
    let g = scope.lookup("G").type()
    let g_int1 = instantiate(g, t_int)
    let g_int2 = instantiate(g, t_int)
    let g_str = instantiate(g, t_string)
    let c = scope.lookup("C").type()
    let mutable ci = assert_as<&types::Interface>(c.underlying())
    let i_1 = scope.lookup("I").type()
    let ii = assert_as<&types::Interface>(i_1.underlying())
    let u = assert_as<&types::Union>(ci.embedded_type(0))
    let mutable fa1 = assert_as<&types::Signature>(scope.lookup("Fa1").type())
    let mutable fa2 = assert_as<&types::Signature>(scope.lookup("Fa2").type())
    let fa1_p = fa1.type_params().at(0)
    let fa2_q = fa2.type_params().at(0)
    let mutable fb1 = assert_as<&types::Signature>(scope.lookup("Fb1").type())
    let fb1x = fb1.params().at(0).object.type()
    let fb1y = (assert_as<&types::Func>(scope.lookup("Fb1"))).scope().lookup("y").type()
    let mutable fb2 = assert_as<&types::Signature>(scope.lookup("Fb2").type())
    let fb2x = fb2.params().at(0).object.type()
    let mutable g1 = assert_as<&types::Named>(scope.lookup("G1").type())
    let g1_m = g1.method(0).object.type()
    let g1_int_m1 = (assert_as<&types::Named>(instantiate(g1, t_int))).method(0).object.type()
    let g1_int_m2 = (assert_as<&types::Named>(instantiate(g1, t_int))).method(0).object.type()
    let g1_str_m = (assert_as<&types::Named>(instantiate(g1, t_string))).method(0).object.type()
    let g2 = scope.lookup("G2").type()
    let g2_int_m = (assert_as<&types::Named>(instantiate(g2, t_int))).method(0).object.type()
    let me1 = scope.lookup("ME1").type()
    let me1_type = scope.lookup("ME1Type").type()
    let me2 = scope.lookup("ME2").type()
    let constraint = scope.lookup("Constraint").type()
    let foo = scope.lookup("Foo").type()
    let fn = scope.lookup("Fn").type()
    let bar = scope.lookup("Bar").type()
    let baz = scope.lookup("Baz").type()
    let quux = scope.lookup("Quux").type()
    let issue56048 = scope.lookup("Issue56048").type()
    let issue56048b = scope.lookup("Issue56048b").type()
    let non_alias = scope.lookup("NonAlias").type()
    let alias1 = scope.lookup("Alias1").type()
    let alias2 = scope.lookup("Alias2").type()
    let tagged1 = assert_as<&types::Struct>(scope.lookup("Tagged1").type().underlying())
    let tagged2 = assert_as<&types::Struct>(scope.lookup("Tagged2").type().underlying())
    let eqclasses: [[types::Type]] = [
        [t1], [t2], [g], [c], [ci], [u], [i_1], [ii], [t1_m, t2_m], [g_int1, g_int2], [g_str],
        [fa1, fa2], [fa1_p], [fa2_q], [fb1y, fb1x], [fb2x], [fb1, fb2], [g1], [g1_m], [g2],
        [g1_int_m1, g1_int_m2, g2_int_m], [g1_str_m], [me1, me1_type], [me2], [constraint],
        [foo, bar], [baz], [fn], [quux], [issue56048], [issue56048b], [non_alias, alias1, alias2]
    ]
    let run = function(mutable t: &testing::T, hasher: maphash::Hasher<types::Type>, eq: (types::Type, types::Type) -> boolean, classes: [[types::Type]]) {
        let seed = maphash::make_seed()
        let hash = function(t: types::Type) -> uint64 {
            let mutable h = maphash::Hash {}
            h.set_seed(seed)
            hasher.hash(&h, t)
            return h.sum64()
        }
        for (xi, class_val) in classes {
            let tx = class_val[0]
            for yi in 0..<classes.length() {
                if xi == yi {
                    for (i, ty) in class_val {
                        let hx = hash(tx)
                        let hy = hash(ty)
                        if not eq(tx, ty) or hx != hy {
                            t.common.fatalf("class[%d][%d] (%v, hash %x) is not equivalent to class[%d][%d] (%v, hash %x)", xi, 0, tx, hx, yi, i, ty, hy)
                        }
                    }
                } else {
                    for (k, typ) in classes[yi] {
                        if eq(tx, typ) {
                            t.common.fatalf("class[%d][%d] (%v) is equivalent to class[%d][%d] (%v)", xi, 0, tx, yi, k, typ)
                        }
                    }
                }
            }
        }
    }
    t.run("Hasher", function(t: &testing::T) {
        run(t, types::Hasher {}, types::identical, eqclasses.appending_all([[tagged1], [tagged2]]))
    })
    t.run("HasherIgnoreTags", function(t: &testing::T) {
        run(t, types::HasherIgnoreTags {}, types::identical_ignore_tags, eqclasses.appending([tagged1, tagged2]))
    })
}
