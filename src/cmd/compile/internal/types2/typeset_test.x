// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/cmd/compile/internal/types2/typeset_test.x
module types2

import cmd.compile.internal.syntax
import strings
import testing

export function test_invalid_type_set(mutable t: &testing::T) {
    if not invalid_type_set.is_empty() {
        t.error("invalidTypeSet is not empty")
    }
}

export function test_type_set_string(mutable t: &testing::T) {
    for (body, want) in (({string: string}) {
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
    }) {
        let errh = function(_: Error) {
        }
        let src = "package p; type T interface" + body
        let (file, mutable err) = syntax::parse(nil, strings::new_reader(src), errh, nil, 0)
        if err != nil {
            t.fatalf("%s: %v (invalid test case)", body, err)
        }
        let mutable conf = Config {}
        let (mutable pkg, _re_0_1) = conf.check(file.pkg_name.value, [file], nil)
        err = _re_0_1
        if err != nil {
            t.fatalf("%s: %v (invalid test case)", body, err)
        }
        let obj = pkg.scope_field.lookup("T")
        if obj == nil {
            t.fatalf("%s: T not found (invalid test case)", body)
        }
        let (mutable t_1, ok) = try_as<&Interface>(obj.type().underlying())
        if not ok {
            t.fatalf("%s: %v is not an interface (invalid test case)", body, obj)
        }
        let got = t_1.type_set().string()
        if got != want {
            t.errorf("%s: got %s; want %s", body, got, want)
        }
    }
}
