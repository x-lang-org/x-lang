// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/aliasimp.dir/main.x
module main

import "./a"

export struct R<T> {
    export f: T,
}

export alias Sint = R<integer>

// type SimpString Simp[string] // disallowed for now
export type SimpString = a::Rimp<string>

function main() {
    let s = R<integer> {}
    if s.f != 0 {
        panic(s.f)
    }
    let s2 = Sint {}
    if s2.f != 0 {
        panic(s2.f)
    }
    let s3: a::Rimp<string> = any::zero()
    if s3.f != "" {
        panic(s3.f)
    }
    let s4: SimpString = SimpString::zero()
    if s4.f != "" {
        panic(s4.f)
    }
}
