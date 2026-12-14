// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test simple operations on arrays.

// X 0.0.1 — test/ken/simparray.x
module main

let mutable b: [float32; 10]

function main() {
    let mutable a: [float32; 10] = ([float32; 10])::zero()
    {
        let mutable i = 5 as int16
        while i < 10 {
            a[i] = i as float32
            i = i + 1
        }
    }
    let mutable s1 = 0 as float32
    {
        let mutable i = 5
        while i < 10 {
            s1 = s1 + a[i]
            i = i + 1
        }
    }
    if s1 != 35 {
        panic(s1)
    }
    {
        let mutable i = 5 as int16
        while i < 10 {
            b[i] = i as float32
            i = i + 1
        }
    }
    let mutable s2 = 0 as float32
    {
        let mutable i = 5
        while i < 10 {
            s2 = s2 + b[i]
            i = i + 1
        }
    }
    if s2 != 35 {
        panic(s2)
    }
    let mutable b_1 = &([integer; 100])::zero()
    {
        let mutable i = 0
        while i < 100 {
            b_1[i] = i
            i = i + 1
        }
    }
    let mutable s3 = 0
    {
        let mutable i = 0
        while i < 100 {
            s3 = s3 + b_1[i]
            i = i + 1
        }
    }
    if s3 != 4950 {
        panic(s3)
    }
}
