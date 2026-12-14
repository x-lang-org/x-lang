// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug102.x
module main

function main() {
    let b: [byte; 0] = ([byte; 0])::zero()
    let s = b[0..] as string
    if s != "" {
        panic("bad convert")
    }
    let b1 = ([byte; 5]) { 'h', 'e', 'l', 'l', 'o' }
    if b1[0..] as string != "hello" {
        panic("bad convert 1")
    }
    let mutable b2 = ([byte])::with_length(5)
    {
        let mutable i = 0
        while i < 5 {
            b2[i] = b1[i]
            i += 1
        }
    }
    if b2 as string != "hello" {
        panic("bad convert 2")
    }
}
