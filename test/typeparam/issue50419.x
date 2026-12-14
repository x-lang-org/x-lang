// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that type substitution works correctly even for a method of a generic type
// that has multiple blank type params.

// X 0.0.1 — test/typeparam/issue50419.x
module main

import fmt

function main() {
    let foo = &Foo<string, integer> { value_a: "i am a string", value_b: 123 }
    {
        let got = fmt::sprintln(foo)
        let want = "i am a string 123\n"
        if got != want {
            panic(fmt::sprintf("got %s, want %s", got, want))
        }
    }
}

export struct Foo<T1, T2> {
    value_a: T1,
    value_b: T2,
}

export function (f: &Foo<_, _>).string() -> string {
    return fmt::sprintf("%v %v", f.value_a, f.value_b)
}
