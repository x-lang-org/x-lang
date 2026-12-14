// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue51700.x
module main

function f<B>(b: B) {
    {
        let (b1, ok) = try_as<interface { private function m1() }>(b as any)
        if ok {
            panic(1)
            _ = assert_as<B>(b1)
        }
    }
    {
        let (b2, ok) = try_as<interface { private function m2() }>(b as any)
        if ok {
            panic(2)
            _ = assert_as<B>(b2)
        }
    }
}

export struct S {}

function (S).m3() {
}

function main() {
    f(S {})
}
