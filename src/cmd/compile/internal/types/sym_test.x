// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/types/sym_test.go
module types_test

import cmd.compile.internal.types
import reflect
import slices
import testing

export function test_sym_compare(mutable t: &testing::T) {
    let mutable local = types::new_pkg("", "")
    let mutable abc = types::new_pkg("abc", "")
    let mutable uvw = types::new_pkg("uvw", "")
    let mutable xyz = types::new_pkg("xyz", "")
    let mutable gr = types::new_pkg("gr", "")
    let data: [&types::Sym] = [
        abc.lookup("b"), local.lookup("B"), local.lookup("C"), uvw.lookup("c"), local.lookup("C"),
        gr.lookup("φ"), local.lookup("Φ"), xyz.lookup("b"), abc.lookup("a"), local.lookup("B")
    ]
    let want: [&types::Sym] = [
        local.lookup("B"), local.lookup("B"), local.lookup("C"), local.lookup("C"),
        local.lookup("Φ"), abc.lookup("a"), abc.lookup("b"), xyz.lookup("b"), uvw.lookup("c"),
        gr.lookup("φ")
    ]
    if data.length() != want.length() {
        t.common.fatal("want and data must match")
    }
    if reflect::deep_equal(data, want) {
        t.common.fatal("data must be shuffled")
    }
    slices::sort_func(data, types::compare_syms)
    if not reflect::deep_equal(data, want) {
        t.common.logf("want: %#v", want)
        t.common.logf("data: %#v", data)
        t.common.errorf("sorting failed")
    }
}
