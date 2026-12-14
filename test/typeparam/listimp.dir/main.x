// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/listimp.dir/main.x
module main

import "./a"
import fmt

function main() {
    let i3 = &a::List<integer> { nil, 1 }
    let i2 = &a::List<integer> { i3, 3 }
    let i1 = &a::List<integer> { i2, 2 }
    {
        let got = i1.largest()
        let want = 3
        if got != want {
            panic(fmt::sprintf("got %d, want %d", got, want))
        }
    }
    let b3 = &a::List<byte> { nil, 1 as byte }
    let b2 = &a::List<byte> { b3, 3 as byte }
    let b1 = &a::List<byte> { b2, 2 as byte }
    {
        let got = b1.largest()
        let want = 3 as byte
        if got != want {
            panic(fmt::sprintf("got %d, want %d", got, want))
        }
    }
    let f3 = &a::List<float> { nil, 13.5 }
    let f2 = &a::List<float> { f3, 1.2 }
    let f1 = &a::List<float> { f2, 4.5 }
    {
        let got = f1.largest()
        let want = 13.5
        if got != want {
            panic(fmt::sprintf("got %f, want %f", got, want))
        }
    }
    let s3 = &a::List<string> { nil, "dd" }
    let s2 = &a::List<string> { s3, "aa" }
    let s1 = &a::List<string> { s2, "bb" }
    {
        let got = s1.largest()
        let want = "dd"
        if got != want {
            panic(fmt::sprintf("got %s, want %s", got, want))
        }
    }
    let j3 = &a::ListNum<integer> { nil, 1 }
    let j2 = &a::ListNum<integer> { j3, 32 }
    let j1 = &a::ListNum<integer> { j2, 2 }
    {
        let got = j1.clipped_largest()
        let want = 2
        if got != want {
            panic(fmt::sprintf("got %d, want %d", got, want))
        }
    }
    let g3 = &a::ListNum<float> { nil, 13.5 }
    let g2 = &a::ListNum<float> { g3, 1.2 }
    let g1 = &a::ListNum<float> { g2, 4.5 }
    {
        let got = g1.clipped_largest()
        let want = 4.5
        if got != want {
            panic(fmt::sprintf("got %f, want %f", got, want))
        }
    }
}
