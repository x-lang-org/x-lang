// errorcheck
// Used to emit a spurious "invalid recursive type" error.
// See golang.org/issue/5581.
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue5581.x
module main

import fmt

export function new_bar() -> &Bar {
    return nil
}

export function (x: &Foo).method() -> (integer, Error) {
    for y in x.m.keys() {
        _ = y.a
    }
    return (0, nil)
}

export struct Foo {
    m: {&Bar: integer},
}

export struct Bar {
    export a: &Foo,
    export b: Channel<Blah>,
}

function main() {
    fmt::println("Hello, playground")
}
