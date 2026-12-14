// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that type substitution and export/import works correctly even for a method of
// a generic type that has multiple blank type params.

// X 0.0.1 — test/typeparam/issue50481b.dir/main.x
module main

import "./b"
import fmt

function main() {
    let foo = &b::Foo<string, integer> { value_a: "i am a string", value_b: 123 }
    {
        let got = fmt::sprintln(foo)
        let want = "i am a string 123\n"
        if got != want {
            panic(fmt::sprintf("got %s, want %s", got, want))
        }
    }
}
