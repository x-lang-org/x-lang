// run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// gccgo mishandled passing a struct with an empty field through
// reflect.Value.Call.

// X 0.0.1 — test/fixedbugs/issue26335.x
module main

import reflect

export struct Empty {
    f1: &byte,
    f2: &byte,
    empty: struct {},
}

export function f(e: Empty, s: [string]) {
    if s.length() != 1 or s[0] != "hi" {
        panic("bad slice")
    }
}

function main() {
    reflect::value_of(f).call([reflect::value_of(Empty {}), reflect::value_of(([string]) { "hi" })])
}
