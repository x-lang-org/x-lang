// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/types2/typeterm_test.go
module types2

import strings
import testing

let my_int = function() -> Type {
    let tname = new_type_name(nopos, nil, "myInt", nil)
    return new_named(tname, typ[INT], nil)
}()

let test_terms = {
    "∅": nil,
    "𝓤": &Term_inner {},
    "int": &Term_inner { tilde_field: false, typ: typ[INT] },
    "~int": &Term_inner { tilde_field: true, typ: typ[INT] },
    "string": &Term_inner { tilde_field: false, typ: typ[STRING] },
    "~string": &Term_inner { tilde_field: true, typ: typ[STRING] },
    "myInt": &Term_inner { tilde_field: false, typ: my_int },
}

export function test_term_string(mutable t: &testing::T) {
    for (want, x) in test_terms {
        {
            let got = x.string()
            if got != want {
                t.errorf("%v.String() == %v; want %v", x, got, want)
            }
        }
    }
}

function split(s: string, n: integer) -> [string] {
    let r = strings::split(s, " ")
    if r.length() != n {
        panic("invalid test case: " + s)
    }
    return r
}

function test_term(name: string) -> &Term_inner {
    let (r, ok) = test_terms[name]
    if not ok {
        panic("invalid test argument: " + name)
    }
    return r
}

export function test_term_equal(mutable t: &testing::T) {
    for test in [
        "∅ ∅ T", "𝓤 𝓤 T", "int int T", "~int ~int T", "myInt myInt T", "∅ 𝓤 F",
        "∅ int F", "∅ ~int F", "𝓤 int F", "𝓤 ~int F", "𝓤 myInt F", "int ~int F",
        "int myInt F", "~int myInt F"
    ] {
        let args = split(test, 3)
        let mutable x = test_term(args[0])
        let mutable y = test_term(args[1])
        let want = args[2] == "T"
        {
            let got = x.equal(y)
            if got != want {
                t.errorf("%v.equal(%v) = %v; want %v", x, y, got, want)
            }
        }
        (x, y) = (y, x)
        {
            let got = x.equal(y)
            if got != want {
                t.errorf("%v.equal(%v) = %v; want %v", x, y, got, want)
            }
        }
    }
}

export function test_term_union(mutable t: &testing::T) {
    for test in [
        "∅ ∅ ∅ ∅", "∅ 𝓤 𝓤 ∅", "∅ int int ∅", "∅ ~int ~int ∅",
        "∅ myInt myInt ∅", "𝓤 𝓤 𝓤 ∅", "𝓤 int 𝓤 ∅", "𝓤 ~int 𝓤 ∅",
        "𝓤 myInt 𝓤 ∅", "int int int ∅", "int ~int ~int ∅", "int string int string",
        "int ~string int ~string", "int myInt int myInt", "~int ~string ~int ~string",
        "~int myInt ~int ∅", "𝓤 ∅ 𝓤 ∅", "int ∅ int ∅", "~int ∅ ~int ∅",
        "myInt ∅ myInt ∅", "int 𝓤 𝓤 ∅", "~int 𝓤 𝓤 ∅", "myInt 𝓤 𝓤 ∅",
        "~int int ~int ∅", "string int string int", "~string int ~string int",
        "myInt int myInt int", "~string ~int ~string ~int", "myInt ~int ~int ∅"
    ] {
        let args = split(test, 4)
        let mutable x = test_term(args[0])
        let y = test_term(args[1])
        let want1 = test_term(args[2])
        let want2 = test_term(args[3])
        {
            let (mutable got1, mutable got2) = x.union(y)
            if not got1.equal(want1) or not got2.equal(want2) {
                t.errorf("%v.union(%v) = %v, %v; want %v, %v", x, y, got1, got2, want1, want2)
            }
        }
    }
}

export function test_term_intersection(mutable t: &testing::T) {
    for test in [
        "∅ ∅ ∅", "∅ 𝓤 ∅", "∅ int ∅", "∅ ~int ∅", "∅ myInt ∅",
        "𝓤 𝓤 𝓤", "𝓤 int int", "𝓤 ~int ~int", "𝓤 myInt myInt", "int int int",
        "int ~int int", "int string ∅", "int ~string ∅", "int string ∅", "~int ~string ∅",
        "~int myInt myInt"
    ] {
        let args = split(test, 3)
        let mutable x = test_term(args[0])
        let mutable y = test_term(args[1])
        let want = test_term(args[2])
        {
            let mutable got = x.intersect(y)
            if not got.equal(want) {
                t.errorf("%v.intersect(%v) = %v; want %v", x, y, got, want)
            }
        }
        (x, y) = (y, x)
        {
            let mutable got = x.intersect(y)
            if not got.equal(want) {
                t.errorf("%v.intersect(%v) = %v; want %v", x, y, got, want)
            }
        }
    }
}

export function test_term_includes(mutable t: &testing::T) {
    for test in [
        "∅ int F", "𝓤 int T", "int int T", "~int int T", "~int myInt T", "string int F",
        "~string int F", "myInt int F"
    ] {
        let args = split(test, 3)
        let mutable x = test_term(args[0])
        let y = test_term(args[1]).typ
        let want = args[2] == "T"
        {
            let got = x.includes(y)
            if got != want {
                t.errorf("%v.includes(%v) = %v; want %v", x, y, got, want)
            }
        }
    }
}

export function test_term_subset_of(mutable t: &testing::T) {
    for test in [
        "∅ ∅ T", "𝓤 𝓤 T", "int int T", "~int ~int T", "myInt myInt T", "∅ 𝓤 T",
        "∅ int T", "∅ ~int T", "∅ myInt T", "𝓤 int F", "𝓤 ~int F", "𝓤 myInt F",
        "int ~int T", "int myInt F", "~int myInt F", "myInt int F", "myInt ~int T"
    ] {
        let args = split(test, 3)
        let mutable x = test_term(args[0])
        let y = test_term(args[1])
        let want = args[2] == "T"
        {
            let got = x.subset_of(y)
            if got != want {
                t.errorf("%v.subsetOf(%v) = %v; want %v", x, y, got, want)
            }
        }
    }
}

export function test_term_disjoint(mutable t: &testing::T) {
    for test in [
        "int int F", "~int ~int F", "int ~int F", "int string T", "int ~string T", "int myInt T",
        "~int ~string T", "~int myInt F", "string myInt T", "~string myInt T"
    ] {
        let args = split(test, 3)
        let mutable x = test_term(args[0])
        let mutable y = test_term(args[1])
        let want = args[2] == "T"
        {
            let got = x.disjoint(y)
            if got != want {
                t.errorf("%v.disjoint(%v) = %v; want %v", x, y, got, want)
            }
        }
        (x, y) = (y, x)
        {
            let got = x.disjoint(y)
            if got != want {
                t.errorf("%v.disjoint(%v) = %v; want %v", x, y, got, want)
            }
        }
    }
}
