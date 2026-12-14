// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/types/typeset_test.go
module types

import go.ast
import go.parser
import go.token
import testing

export function test_invalid_type_set(mutable t: &testing::T) {
    if not invalid_type_set.is_empty() {
        t.common.error("invalidTypeSet is not empty")
    }
}

export function test_type_set_string(mutable t: &testing::T) {
    for (body, want) in {
        "{}": "𝓤",
        "{int}": "{int}",
        "{~int}": "{~int}",
        "{int|string}": "{int | string}",
        "{int; string}": "∅",
        "{comparable}": "{comparable}",
        "{comparable; int}": "{int}",
        "{~int; comparable}": "{~int}",
        "{int|string; comparable}": "{int | string}",
        "{comparable; int; string}": "∅",
        "{m()}": "{func (p.T).m()}",
        "{m1(); m2() int }": "{func (p.T).m1(); func (p.T).m2() int}",
        "{error}": "{func (error).Error() string}",
        "{m(); comparable}": "{comparable; func (p.T).m()}",
        "{m1(); comparable; m2() int }": "{comparable; func (p.T).m1(); func (p.T).m2() int}",
        "{comparable; error}": "{comparable; func (error).Error() string}",
        "{m(); comparable; int|float32|string}": "{func (p.T).m(); int | float32 | string}",
        "{m1(); int; m2(); comparable }": "{func (p.T).m1(); func (p.T).m2(); int}",
        "{E}; type E interface{}": "𝓤",
        "{E}; type E interface{int;string}": "∅",
        "{E}; type E interface{comparable}": "{comparable}",
    } {
        let src = "package p; type T interface" + body
        let fset = token::new_file_set()
        let (file, mutable err) = parser::parse_file(fset, "p.go", src, parser::ALL_ERRORS | parser::SKIP_OBJECT_RESOLUTION)
        if file == nil {
            t.common.fatalf("%s: %v (invalid test case)", body, err)
        }
        let mutable conf = Config {}
        let mutable pkg: &Package = nil
        (pkg, err) = conf.check(file.name.name, fset, [file], nil)
        if err != nil {
            t.common.fatalf("%s: %v (invalid test case)", body, err)
        }
        let obj = pkg.scope_field.lookup("T")
        if obj == nil {
            t.common.fatalf("%s: T not found (invalid test case)", body)
        }
        let (mutable t_1, ok) = try_as<&Interface>(obj.type().underlying())
        if not ok {
            t.common.fatalf("%s: %v is not an interface (invalid test case)", body, obj)
        }
        let got = t_1.type_set().string()
        if got != want {
            t.common.errorf("%s: got %s; want %s", body, got, want)
        }
    }
}
