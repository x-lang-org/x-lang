// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test simple arithmetic conversion.

// X 0.0.1 — test/ken/simpconv.x
module main

type Vlong = int64

type Short = int16

function main() {
    let mutable s1 = 0 as Vlong
    {
        let mutable i = 0 as Short
        while i < 10 {
            s1 = s1 + (i as Vlong)
            i = i + 1
        }
    }
    if s1 != 45 {
        panic(s1)
    }
    let mutable s2 = 0 as float
    {
        let mutable i = 0
        while i < 10 {
            s2 = s2 + (i as float)
            i = i + 1
        }
    }
    if s2 != 45 {
        panic(s2)
    }
}
