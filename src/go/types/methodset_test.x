// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/go/types/methodset_test.x
module types_test

import slices
import strings
import testing
import go.token
import go.types as .
import go.types as types_pkg

export function test_new_method_set(mutable t: &testing::T) {
    struct Method {
        name: string,
        index: [integer],
        indirect: boolean,
    }
    let tests: {string: [Method]} = {
        "var a T; type T struct{}; func (T) f() {}": [Method { name: "f", index: [0], indirect: false }],
        "var a *T; type T struct{}; func (T) f() {}": [Method { name: "f", index: [0], indirect: true }],
        "var a T; type T struct{}; func (*T) f() {}": ([Method])::with_length(0),
        "var a *T; type T struct{}; func (*T) f() {}": [Method { name: "f", index: [0], indirect: true }],
        "var a T[int]; type T[P any] struct{}; func (T[P]) f() {}": [Method { name: "f", index: [0], indirect: false }],
        "var a *T[int]; type T[P any] struct{}; func (T[P]) f() {}": [Method { name: "f", index: [0], indirect: true }],
        "var a T[int]; type T[P any] struct{}; func (*T[P]) f() {}": ([Method])::with_length(0),
        "var a *T[int]; type T[P any] struct{}; func (*T[P]) f() {}": [Method { name: "f", index: [0], indirect: true }],
        "var a T; type T interface{ f() }": [Method { name: "f", index: [0], indirect: true }],
        "var a T1; type ( T1 T2; T2 interface{ f() } )": [Method { name: "f", index: [0], indirect: true }],
        "var a T1; type ( T1 interface{ T2 }; T2 interface{ f() } )": [Method { name: "f", index: [0], indirect: true }],
        "var a T[int]; type T[P any] interface{ f() }": [Method { name: "f", index: [0], indirect: true }],
        "var a T1[int]; type ( T1[P any] T2[P]; T2[P any] interface{ f() } )": [Method { name: "f", index: [0], indirect: true }],
        "var a T1[int]; type ( T1[P any] interface{ T2[P] }; T2[P any] interface{ f() } )": [Method { name: "f", index: [0], indirect: true }],
        "var a struct{ E }; type E interface{ f() }": [Method { name: "f", index: [0, 0], indirect: true }],
        "var a *struct{ E }; type E interface{ f() }": [Method { name: "f", index: [0, 0], indirect: true }],
        "var a struct{ E }; type E struct{}; func (E) f() {}": [Method { name: "f", index: [0, 0], indirect: false }],
        "var a struct{ *E }; type E struct{}; func (E) f() {}": [Method { name: "f", index: [0, 0], indirect: true }],
        "var a struct{ E }; type E struct{}; func (*E) f() {}": ([Method])::with_length(0),
        "var a struct{ *E }; type E struct{}; func (*E) f() {}": [Method { name: "f", index: [0, 0], indirect: true }],
        "var a struct{ E[int] }; type E[P any] interface{ f() }": [Method { name: "f", index: [0, 0], indirect: true }],
        "var a *struct{ E[int] }; type E[P any] interface{ f() }": [Method { name: "f", index: [0, 0], indirect: true }],
        "var a struct{ E[int] }; type E[P any] struct{}; func (E[P]) f() {}": [Method { name: "f", index: [0, 0], indirect: false }],
        "var a struct{ *E[int] }; type E[P any] struct{}; func (E[P]) f() {}": [Method { name: "f", index: [0, 0], indirect: true }],
        "var a struct{ E[int] }; type E[P any] struct{}; func (*E[P]) f() {}": ([Method])::with_length(0),
        "var a struct{ *E[int] }; type E[P any] struct{}; func (*E[P]) f() {}": [Method { name: "f", index: [0, 0], indirect: true }],
        "var a struct{ E1; *E2 }; type ( E1 interface{ f() }; E2 struct{ f int })": ([Method])::with_length(0),
        "var a struct{ E1; *E2 }; type ( E1 struct{ f int }; E2 struct{} ); func (E2) f() {}": ([Method])::with_length(0),
        "var a T[int]; type ( T[P any] struct { *N[P] }; N[P any] struct { *T[P] } ); func (N[P]) m() {}": [Method { name: "m", index: [0, 0], indirect: true }],
        "var a T[int]; type ( T[P any] struct { *N[P] }; N[P any] struct { *T[P] } ); func (T[P]) m() {}": [Method { name: "m", index: [0], indirect: false }],
    }
    let t_param_tests: {string: [Method]} = { "type C interface{ f() }; func g[T C](a T){}": [Method { name: "f", index: [0], indirect: true }], "type C interface{ f() }; func g[T C]() { var a T; _ = a }": [Method { name: "f", index: [0], indirect: true }] }
    let check = function(src: string, methods: [Method], generic: boolean) {
        let mutable pkg = must_typecheck("package p;" + src, nil, nil)
        let mutable scope = pkg.scope()
        if generic {
            let mutable fn = assert_as<&Func>(pkg.scope().lookup("g"))
            scope = fn.scope()
        }
        let obj = scope.lookup("a")
        if obj == nil {
            t.errorf("%s: incorrect test case - no object a", src)
            return
        }
        let mutable ms = new_method_set(obj.type())
        {
            let got = ms.len()
            let want = methods.length()
            if got != want {
                t.errorf("%s: got %d methods, want %d", src, got, want)
                return
            }
        }
        for (i, m) in methods {
            let mutable sel = ms.at(i)
            {
                let got = sel.obj().name()
                let want = m.name
                if got != want {
                    t.errorf("%s [method %d]: got name = %q at, want %q", src, i, got, want)
                }
            }
            {
                let got = sel.index()
                let want = m.index
                if not slices::equal(got, want) {
                    t.errorf("%s [method %d]: got index = %v, want %v", src, i, got, want)
                }
            }
            {
                let got = sel.indirect()
                let want = m.indirect
                if got != want {
                    t.errorf("%s [method %d]: got indirect = %v, want %v", src, i, got, want)
                }
            }
        }
    }
    for (src, methods) in tests {
        check(src, methods, false)
    }
    for (src, methods) in t_param_tests {
        check(src, methods, true)
    }
}

// Test for go.dev/issue/52715
export function test_new_method_set_recursive_generic(t: &testing::T) {
    const SRC = "\npackage pkg\n\ntype Tree[T any] struct {\n\t*Node[T]\n}\n\ntype Node[T any] struct {\n\t*Tree[T]\n}\n\ntype Instance = *Tree[int]\n"
    let fset = token::new_file_set()
    let f = must_parse(fset, SRC)
    let mutable pkg = new_package("pkg", f.name.name)
    {
        let err = new_checker(nil, fset, pkg, nil).files([f])
        if err != nil {
            panic(err)
        }
    }
    let t_1 = pkg.scope().lookup("Instance").type()
    _ = new_method_set(t_1)
}

export function test_issue60634(mutable t: &testing::T) {
    const SRC = "\npackage p\ntype T *int\nfunc (T) m() {} // expected error: invalid receiver type\n"
    let fset = token::new_file_set()
    let f = must_parse(fset, SRC)
    let mutable conf: Config = types_pkg::Config {}
    let (mutable pkg, err) = conf.check("p", fset, [f], nil)
    if err == nil or not strings::contains(err.error(), "invalid receiver type") {
        t.fatalf("missing or unexpected error: %v", err)
    }
    let t_1 = pkg.scope().lookup("T").type()
    let name = "m"
    for recv in (([Type]) { t_1, new_pointer(t_1) }) {
        let (obj1, _, _) = lookup_field_or_method(recv, false, pkg, name)
        let mutable mset = new_method_set(recv)
        if (obj1 != nil) != (mset.len() == 1) {
            t.fatalf("lookup(%v.%s): got obj = %v, mset = %v", recv, name, obj1, mset)
        }
        if obj1 != nil {
            let obj2 = mset.at(0).obj()
            if obj1 != obj2 {
                t.fatalf("%v != %v", obj1, obj2)
            }
        }
    }
}
