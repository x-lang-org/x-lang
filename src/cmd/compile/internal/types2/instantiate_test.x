// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/cmd/compile/internal/types2/instantiate_test.x
module types2_test

import cmd.compile.internal.types2 as .
import strings
import testing
import cmd.compile.internal.types2 as types2_pkg

export function test_instantiate_equality(mutable t: &testing::T) {
    let empty_signature = new_signature_type(nil, nil, nil, nil, nil, false)
    let tests: [struct { src: string, name1: string, targs1: [Type], name2: string, targs2: [Type], want_equal: boolean }] = [struct { src: string, name1: string, targs1: [types2_pkg::Type], name2: string, targs2: [types2_pkg::Type], want_equal: boolean } {
        src: "package basictype; type T[P any] int",
        name1: "T",
        targs1: [typ[INT]],
        name2: "T",
        targs2: [typ[INT]],
        want_equal: true,
    }, struct { src: string, name1: string, targs1: [types2_pkg::Type], name2: string, targs2: [types2_pkg::Type], want_equal: boolean } {
        src: "package differenttypeargs; type T[P any] int",
        name1: "T",
        targs1: [typ[INT]],
        name2: "T",
        targs2: [typ[STRING]],
        want_equal: false,
    }, struct { src: string, name1: string, targs1: [types2_pkg::Type], name2: string, targs2: [types2_pkg::Type], want_equal: boolean } {
        src: "package typeslice; type T[P any] int",
        name1: "T",
        targs1: [new_slice(typ[INT])],
        name2: "T",
        targs2: [new_slice(typ[INT])],
        want_equal: true,
    }, struct { src: string, name1: string, targs1: [types2_pkg::Type], name2: string, targs2: [types2_pkg::Type], want_equal: boolean } {
        src: "package equivalentinterfaces; type T[P any] int",
        name1: "T",
        targs1: [new_interface_type([new_func(nopos, nil, "M", empty_signature)], nil)],
        name2: "T",
        targs2: [new_interface_type(nil, [new_interface_type([new_func(nopos, nil, "M", empty_signature)], nil)])],
        want_equal: true,
    }, struct { src: string, name1: string, targs1: [types2_pkg::Type], name2: string, targs2: [types2_pkg::Type], want_equal: boolean } {
        src: "package equivalenttypesets; type T[P any] int",
        name1: "T",
        targs1: [new_interface_type(nil, [new_union([new_term(false, typ[INT]), new_term(false, typ[STRING])])])],
        name2: "T",
        targs2: [new_interface_type(nil, [new_union([new_term(false, typ[STRING]), new_term(false, typ[INT])])])],
        want_equal: true,
    }, struct { src: string, name1: string, targs1: [types2_pkg::Type], name2: string, targs2: [types2_pkg::Type], want_equal: boolean } {
        src: "package basicfunc; func F[P any]() {}",
        name1: "F",
        targs1: [typ[INT]],
        name2: "F",
        targs2: [typ[INT]],
        want_equal: true,
    }, struct { src: string, name1: string, targs1: [types2_pkg::Type], name2: string, targs2: [types2_pkg::Type], want_equal: boolean } {
        src: "package funcslice; func F[P any]() {}",
        name1: "F",
        targs1: [new_slice(typ[INT])],
        name2: "F",
        targs2: [new_slice(typ[INT])],
        want_equal: true,
    }, struct { src: string, name1: string, targs1: [types2_pkg::Type], name2: string, targs2: [types2_pkg::Type], want_equal: boolean } {
        src: "package funcwithparams; func F[P any](x string) float64 { return 0 }",
        name1: "F",
        targs1: [typ[INT]],
        name2: "F",
        targs2: [typ[INT]],
        want_equal: true,
    }, struct { src: string, name1: string, targs1: [types2_pkg::Type], name2: string, targs2: [types2_pkg::Type], want_equal: boolean } {
        src: "package differentfuncargs; func F[P any](x string) float64 { return 0 }",
        name1: "F",
        targs1: [typ[INT]],
        name2: "F",
        targs2: [typ[STRING]],
        want_equal: false,
    }, struct { src: string, name1: string, targs1: [types2_pkg::Type], name2: string, targs2: [types2_pkg::Type], want_equal: boolean } {
        src: "package funcequality; func F1[P any](x int) {}; func F2[Q any](x int) {}",
        name1: "F1",
        targs1: [typ[INT]],
        name2: "F2",
        targs2: [typ[INT]],
        want_equal: false,
    }, struct { src: string, name1: string, targs1: [types2_pkg::Type], name2: string, targs2: [types2_pkg::Type], want_equal: boolean } {
        src: "package funcsymmetry; func F1[P any](x P) {}; func F2[Q any](x Q) {}",
        name1: "F1",
        targs1: [typ[INT]],
        name2: "F2",
        targs2: [typ[INT]],
        want_equal: false,
    }]
    for test in tests {
        let mutable pkg = must_typecheck(test.src, nil, nil)
        t.run(pkg.name(), function(mutable t: &testing::T) {
            let ctxt = new_context()
            let t1 = pkg.scope().lookup(test.name1).type()
            let (res1, mutable err) = instantiate(ctxt, t1, test.targs1, false)
            if err != nil {
                t.fatal(err)
            }
            let t2 = pkg.scope().lookup(test.name2).type()
            let (res2, _re_0_1) = instantiate(ctxt, t2, test.targs2, false)
            err = _re_0_1
            if err != nil {
                t.fatal(err)
            }
            {
                let got_equal = res1 == res2
                if got_equal != test.want_equal {
                    t.errorf("%s == %s: %t, want %t", res1, res2, got_equal, test.want_equal)
                }
            }
        })
    }
}

export function test_instantiate_non_equality(mutable t: &testing::T) {
    const SRC = "package p; type T[P any] int"
    let mutable pkg1 = must_typecheck(SRC, nil, nil)
    let mutable pkg2 = must_typecheck(SRC, nil, nil)
    let t1 = assert_as<&Named>(pkg1.scope().lookup("T").type())
    let t2 = assert_as<&Named>(pkg2.scope().lookup("T").type())
    let ctxt = new_context()
    let (res1, mutable err) = instantiate(ctxt, t1, [typ[INT]], false)
    if err != nil {
        t.fatal(err)
    }
    let (res2, _re_1_1) = instantiate(ctxt, t2, [typ[INT]], false)
    err = _re_1_1
    if err != nil {
        t.fatal(err)
    }
    if res1 == res2 {
        t.errorf("instance from pkg1 (%s) is pointer-equivalent to instance from pkg2 (%s)", res1, res2)
    }
    if identical(res1, res2) {
        t.errorf("instance from pkg1 (%s) is identical to instance from pkg2 (%s)", res1, res2)
    }
}

export function test_method_instantiation(mutable t: &testing::T) {
    const PREFIX = "package p\n\ntype T[P any] struct{}\n\nvar X T[int]\n\n"
    let tests: [struct { decl: string, want: string }] = [
        struct { decl: string, want: string } { decl: "func (r T[P]) m() P", want: "func (T[int]).m() int" },
        struct { decl: string, want: string } { decl: "func (r T[P]) m(P)", want: "func (T[int]).m(int)" },
        struct { decl: string, want: string } { decl: "func (r *T[P]) m(P)", want: "func (*T[int]).m(int)" },
        struct { decl: string, want: string } { decl: "func (r T[P]) m() T[P]", want: "func (T[int]).m() T[int]" },
        struct { decl: string, want: string } { decl: "func (r T[P]) m(T[P])", want: "func (T[int]).m(T[int])" },
        struct { decl: string, want: string } { decl: "func (r T[P]) m(T[P], P, string)", want: "func (T[int]).m(T[int], int, string)" },
        struct { decl: string, want: string } { decl: "func (r T[P]) m(T[P], T[string], T[int])", want: "func (T[int]).m(T[int], T[string], T[int])" }
    ]
    for test in tests {
        let src = PREFIX + test.decl
        let mutable pkg = must_typecheck(src, nil, nil)
        let typ = new_pointer(pkg.scope().lookup("X").type())
        let (mutable sel, ok) = lookup_selection(typ, false, pkg, "m")
        if not ok {
            t.fatalf("LookupSelection(%s, \"m\") failed, want func m", typ)
        }
        {
            let got = object_string(sel.obj(), relative_to(pkg))
            if got != test.want {
                t.errorf("instantiated %q, want %q", got, test.want)
            }
        }
    }
}

export function test_immutable_signatures(mutable t: &testing::T) {
    const SRC = "package p\n\ntype T[P any] struct{}\n\nfunc (T[P]) m() {}\n\nvar _ T[int]\n"
    let mutable pkg = must_typecheck(SRC, nil, nil)
    let typ = assert_as<&Named>(pkg.scope().lookup("T").type())
    let (mutable sel, ok) = lookup_selection(typ, false, pkg, "m")
    if not ok {
        t.fatalf("LookupSelection(%s, \"m\") failed, want func m", typ)
    }
    let want = "func (T[P]).m()"
    {
        let got = strip_annotations(object_string(sel.obj(), relative_to(pkg)))
        if got != want {
            t.errorf("instantiated %q, want %q", got, want)
        }
    }
}

// Copied from errors.go.
function strip_annotations(s: string) -> string {
    let mutable buf = strings::Builder {}
    for r in s {
        if r < '₀' or '₀' + 10 <= r {
            buf.write_rune(r)
        }
    }
    if buf.len() < s.length() {
        return buf.string()
    }
    return s
}
