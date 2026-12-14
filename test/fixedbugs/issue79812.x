// run
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue79812.x
module main

export interface Foo = float

function bar<T: Foo>(x: T, y: (T) -> T) -> T {
    return y(0)
}

function f<T: Foo>(x: T) -> T {
    return (0 + 0i) as T
}

function g<T: Foo>(x: T) -> T {
    return bar(0, f<T>)
}

function main() {
    {
        let got = g(0.0)
        if got != 0 {
            println("unexpected result:", got)
            panic("FAILED")
        }
    }
}
