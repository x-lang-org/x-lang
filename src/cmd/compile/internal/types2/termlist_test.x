// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/types2/termlist_test.go
module types2

import strings
import testing

// maketl makes a term list from a string of the term list.
function maketl(mutable s: string) -> Termlist {
    s = strings::replace_all(s, " ", "")
    let names = strings::split(s, "|")
    let mutable r = Termlist::with_length(names.length())
    for (i, n) in names {
        r[i] = test_term(n)
    }
    return r
}

export function test_termlist_all(mutable t: &testing::T) {
    if not all_termlist.is_all() {
        t.common.errorf("allTermlist is not the set of all types")
    }
}

export function test_termlist_string(mutable t: &testing::T) {
    for want in [
        "∅", "𝓤", "int", "~int", "myInt", "∅ | ∅", "𝓤 | 𝓤", "∅ | 𝓤 | int",
        "∅ | 𝓤 | int | myInt"
    ] {
        {
            let got = maketl(want).string()
            if got != want {
                t.common.errorf("(%v).String() == %v", want, got)
            }
        }
    }
}

export function test_termlist_is_empty(mutable t: &testing::T) {
    for (test, want) in {
        "∅": true,
        "∅ | ∅": true,
        "∅ | ∅ | 𝓤": false,
        "∅ | ∅ | myInt": false,
        "𝓤": false,
        "𝓤 | int": false,
        "𝓤 | myInt | ∅": false,
    } {
        let xl = maketl(test)
        let got = xl.is_empty()
        if got != want {
            t.common.errorf("(%v).isEmpty() == %v; want %v", test, got, want)
        }
    }
}

export function test_termlist_is_all(mutable t: &testing::T) {
    for (test, want) in {
        "∅": false,
        "∅ | ∅": false,
        "int | ~string": false,
        "~int | myInt": false,
        "∅ | ∅ | 𝓤": true,
        "𝓤": true,
        "𝓤 | int": true,
        "myInt | 𝓤": true,
    } {
        let xl = maketl(test)
        let got = xl.is_all()
        if got != want {
            t.common.errorf("(%v).isAll() == %v; want %v", test, got, want)
        }
    }
}

export function test_termlist_norm(mutable t: &testing::T) {
    for test in [
        struct { xl: string, want: string } { xl: "∅", want: "∅" },
        struct { xl: string, want: string } { xl: "∅ | ∅", want: "∅" },
        struct { xl: string, want: string } { xl: "∅ | int", want: "int" },
        struct { xl: string, want: string } { xl: "∅ | myInt", want: "myInt" },
        struct { xl: string, want: string } { xl: "𝓤 | int", want: "𝓤" },
        struct { xl: string, want: string } { xl: "𝓤 | myInt", want: "𝓤" },
        struct { xl: string, want: string } { xl: "int | myInt", want: "int | myInt" },
        struct { xl: string, want: string } { xl: "~int | int", want: "~int" },
        struct { xl: string, want: string } { xl: "~int | myInt", want: "~int" },
        struct { xl: string, want: string } { xl: "int | ~string | int", want: "int | ~string" },
        struct { xl: string, want: string } { xl: "~int | string | 𝓤 | ~string | int", want: "𝓤" },
        struct { xl: string, want: string } { xl: "~int | string | myInt | ~string | int", want: "~int | ~string" }
    ] {
        let xl = maketl(test.xl)
        let got = maketl(test.xl).norm()
        if got.string() != test.want {
            t.common.errorf("(%v).norm() = %v; want %v", xl, got, test.want)
        }
    }
}

export function test_termlist_union(mutable t: &testing::T) {
    for test in [
        struct { xl: string, yl: string, want: string } { xl: "∅", yl: "∅", want: "∅" },
        struct { xl: string, yl: string, want: string } { xl: "∅", yl: "𝓤", want: "𝓤" },
        struct { xl: string, yl: string, want: string } { xl: "∅", yl: "int", want: "int" },
        struct { xl: string, yl: string, want: string } { xl: "𝓤", yl: "~int", want: "𝓤" },
        struct { xl: string, yl: string, want: string } { xl: "int", yl: "~int", want: "~int" },
        struct { xl: string, yl: string, want: string } { xl: "int", yl: "string", want: "int | string" },
        struct { xl: string, yl: string, want: string } { xl: "int", yl: "myInt", want: "int | myInt" },
        struct { xl: string, yl: string, want: string } { xl: "~int", yl: "myInt", want: "~int" },
        struct { xl: string, yl: string, want: string } { xl: "int | string", yl: "~string", want: "int | ~string" },
        struct { xl: string, yl: string, want: string } { xl: "~int | string", yl: "~string | int", want: "~int | ~string" },
        struct { xl: string, yl: string, want: string } { xl: "~int | string | ∅", yl: "~string | int", want: "~int | ~string" },
        struct { xl: string, yl: string, want: string } { xl: "~int | myInt | ∅", yl: "~string | int", want: "~int | ~string" },
        struct { xl: string, yl: string, want: string } { xl: "~int | string | 𝓤", yl: "~string | int", want: "𝓤" },
        struct { xl: string, yl: string, want: string } { xl: "~int | string | myInt", yl: "~string | int", want: "~int | ~string" }
    ] {
        let xl = maketl(test.xl)
        let yl = maketl(test.yl)
        let got = xl.union(yl).string()
        if got != test.want {
            t.common.errorf("(%v).union(%v) = %v; want %v", test.xl, test.yl, got, test.want)
        }
    }
}

export function test_termlist_intersect(mutable t: &testing::T) {
    for test in [
        struct { xl: string, yl: string, want: string } { xl: "∅", yl: "∅", want: "∅" },
        struct { xl: string, yl: string, want: string } { xl: "∅", yl: "𝓤", want: "∅" },
        struct { xl: string, yl: string, want: string } { xl: "∅", yl: "int", want: "∅" },
        struct { xl: string, yl: string, want: string } { xl: "∅", yl: "myInt", want: "∅" },
        struct { xl: string, yl: string, want: string } { xl: "𝓤", yl: "~int", want: "~int" },
        struct { xl: string, yl: string, want: string } { xl: "𝓤", yl: "myInt", want: "myInt" },
        struct { xl: string, yl: string, want: string } { xl: "int", yl: "~int", want: "int" },
        struct { xl: string, yl: string, want: string } { xl: "int", yl: "string", want: "∅" },
        struct { xl: string, yl: string, want: string } { xl: "int", yl: "myInt", want: "∅" },
        struct { xl: string, yl: string, want: string } { xl: "~int", yl: "myInt", want: "myInt" },
        struct { xl: string, yl: string, want: string } { xl: "int | string", yl: "~string", want: "string" },
        struct { xl: string, yl: string, want: string } { xl: "~int | string", yl: "~string | int", want: "int | string" },
        struct { xl: string, yl: string, want: string } { xl: "~int | string | ∅", yl: "~string | int", want: "int | string" },
        struct { xl: string, yl: string, want: string } { xl: "~int | myInt | ∅", yl: "~string | int", want: "int" },
        struct { xl: string, yl: string, want: string } { xl: "~int | string | 𝓤", yl: "~string | int", want: "int | ~string" },
        struct { xl: string, yl: string, want: string } { xl: "~int | string | myInt", yl: "~string | int", want: "int | string" }
    ] {
        let xl = maketl(test.xl)
        let yl = maketl(test.yl)
        let got = xl.intersect(yl).string()
        if got != test.want {
            t.common.errorf("(%v).intersect(%v) = %v; want %v", test.xl, test.yl, got, test.want)
        }
    }
}

export function test_termlist_equal(mutable t: &testing::T) {
    for test in [
        struct { xl: string, yl: string, want: boolean } { xl: "∅", yl: "∅", want: true },
        struct { xl: string, yl: string, want: boolean } { xl: "∅", yl: "𝓤", want: false },
        struct { xl: string, yl: string, want: boolean } { xl: "𝓤", yl: "𝓤", want: true },
        struct { xl: string, yl: string, want: boolean } { xl: "𝓤 | int", yl: "𝓤", want: true },
        struct { xl: string, yl: string, want: boolean } { xl: "𝓤 | int", yl: "string | 𝓤", want: true },
        struct { xl: string, yl: string, want: boolean } { xl: "𝓤 | myInt", yl: "string | 𝓤", want: true },
        struct { xl: string, yl: string, want: boolean } { xl: "int | ~string", yl: "string | int", want: false },
        struct { xl: string, yl: string, want: boolean } { xl: "~int | string", yl: "string | myInt", want: false },
        struct { xl: string, yl: string, want: boolean } { xl: "int | ~string | ∅", yl: "string | int | ~string", want: true }
    ] {
        let xl = maketl(test.xl)
        let yl = maketl(test.yl)
        let got = xl.equal(yl)
        if got != test.want {
            t.common.errorf("(%v).equal(%v) = %v; want %v", test.xl, test.yl, got, test.want)
        }
    }
}

export function test_termlist_includes(mutable t: &testing::T) {
    for test in [
        struct { xl: string, typ: string, want: boolean } { xl: "∅", typ: "int", want: false },
        struct { xl: string, typ: string, want: boolean } { xl: "𝓤", typ: "int", want: true },
        struct { xl: string, typ: string, want: boolean } { xl: "~int", typ: "int", want: true },
        struct { xl: string, typ: string, want: boolean } { xl: "int", typ: "string", want: false },
        struct { xl: string, typ: string, want: boolean } { xl: "~int", typ: "string", want: false },
        struct { xl: string, typ: string, want: boolean } { xl: "~int", typ: "myInt", want: true },
        struct { xl: string, typ: string, want: boolean } { xl: "int | string", typ: "string", want: true },
        struct { xl: string, typ: string, want: boolean } { xl: "~int | string", typ: "int", want: true },
        struct { xl: string, typ: string, want: boolean } { xl: "~int | string", typ: "myInt", want: true },
        struct { xl: string, typ: string, want: boolean } { xl: "~int | myInt | ∅", typ: "myInt", want: true },
        struct { xl: string, typ: string, want: boolean } { xl: "myInt | ∅ | 𝓤", typ: "int", want: true }
    ] {
        let xl = maketl(test.xl)
        let yl = test_term(test.typ).typ
        let got = xl.includes(yl)
        if got != test.want {
            t.common.errorf("(%v).includes(%v) = %v; want %v", test.xl, yl, got, test.want)
        }
    }
}

export function test_termlist_superset_of(mutable t: &testing::T) {
    for test in [
        struct { xl: string, typ: string, want: boolean } { xl: "∅", typ: "∅", want: true },
        struct { xl: string, typ: string, want: boolean } { xl: "∅", typ: "𝓤", want: false },
        struct { xl: string, typ: string, want: boolean } { xl: "∅", typ: "int", want: false },
        struct { xl: string, typ: string, want: boolean } { xl: "𝓤", typ: "∅", want: true },
        struct { xl: string, typ: string, want: boolean } { xl: "𝓤", typ: "𝓤", want: true },
        struct { xl: string, typ: string, want: boolean } { xl: "𝓤", typ: "int", want: true },
        struct { xl: string, typ: string, want: boolean } { xl: "𝓤", typ: "~int", want: true },
        struct { xl: string, typ: string, want: boolean } { xl: "𝓤", typ: "myInt", want: true },
        struct { xl: string, typ: string, want: boolean } { xl: "~int", typ: "int", want: true },
        struct { xl: string, typ: string, want: boolean } { xl: "~int", typ: "~int", want: true },
        struct { xl: string, typ: string, want: boolean } { xl: "~int", typ: "myInt", want: true },
        struct { xl: string, typ: string, want: boolean } { xl: "int", typ: "~int", want: false },
        struct { xl: string, typ: string, want: boolean } { xl: "myInt", typ: "~int", want: false },
        struct { xl: string, typ: string, want: boolean } { xl: "int", typ: "string", want: false },
        struct { xl: string, typ: string, want: boolean } { xl: "~int", typ: "string", want: false },
        struct { xl: string, typ: string, want: boolean } { xl: "int | string", typ: "string", want: true },
        struct { xl: string, typ: string, want: boolean } { xl: "int | string", typ: "~string", want: false },
        struct { xl: string, typ: string, want: boolean } { xl: "~int | string", typ: "int", want: true },
        struct { xl: string, typ: string, want: boolean } { xl: "~int | string", typ: "myInt", want: true },
        struct { xl: string, typ: string, want: boolean } { xl: "~int | string | ∅", typ: "string", want: true },
        struct { xl: string, typ: string, want: boolean } { xl: "~string | ∅ | 𝓤", typ: "myInt", want: true }
    ] {
        let xl = maketl(test.xl)
        let y = test_term(test.typ)
        let got = xl.superset_of(y)
        if got != test.want {
            t.common.errorf("(%v).supersetOf(%v) = %v; want %v", test.xl, y, got, test.want)
        }
    }
}

export function test_termlist_subset_of(mutable t: &testing::T) {
    for test in [
        struct { xl: string, yl: string, want: boolean } { xl: "∅", yl: "∅", want: true },
        struct { xl: string, yl: string, want: boolean } { xl: "∅", yl: "𝓤", want: true },
        struct { xl: string, yl: string, want: boolean } { xl: "𝓤", yl: "∅", want: false },
        struct { xl: string, yl: string, want: boolean } { xl: "𝓤", yl: "𝓤", want: true },
        struct { xl: string, yl: string, want: boolean } { xl: "int", yl: "int | string", want: true },
        struct { xl: string, yl: string, want: boolean } { xl: "~int", yl: "int | string", want: false },
        struct { xl: string, yl: string, want: boolean } { xl: "~int", yl: "myInt | string", want: false },
        struct { xl: string, yl: string, want: boolean } { xl: "myInt", yl: "~int | string", want: true },
        struct { xl: string, yl: string, want: boolean } { xl: "~int", yl: "string | string | int | ~int", want: true },
        struct { xl: string, yl: string, want: boolean } { xl: "myInt", yl: "string | string | ~int", want: true },
        struct { xl: string, yl: string, want: boolean } { xl: "int | string", yl: "string", want: false },
        struct { xl: string, yl: string, want: boolean } { xl: "int | string", yl: "string | int", want: true },
        struct { xl: string, yl: string, want: boolean } { xl: "int | ~string", yl: "string | int", want: false },
        struct { xl: string, yl: string, want: boolean } { xl: "myInt | ~string", yl: "string | int | 𝓤", want: true },
        struct { xl: string, yl: string, want: boolean } { xl: "int | ~string", yl: "string | int | ∅ | string", want: false },
        struct { xl: string, yl: string, want: boolean } { xl: "int | myInt", yl: "string | ~int | ∅ | string", want: true }
    ] {
        let xl = maketl(test.xl)
        let yl = maketl(test.yl)
        let got = xl.subset_of(yl)
        if got != test.want {
            t.common.errorf("(%v).subsetOf(%v) = %v; want %v", test.xl, test.yl, got, test.want)
        }
    }
}
