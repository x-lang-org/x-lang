// run
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue40367.x
module main

function case1() {
    let rates: [int32] = [1, 2, 3, 4, 5, 6]
    let mutable sink: [integer; 6] = ([integer; 6])::zero()
    let mutable j = sink.length()
    for star in 0..<rates.length() {
        if star + 1 < 1 {
            panic("")
        }
        j -= 1
        sink[j] = j
    }
}

function case2() {
    let mutable i = 0
    let mutable sink: [integer; 3] = ([integer; 3])::zero()
    let mutable j = sink.length()
    label 'top:
    j -= 1
    sink[j] = j
    if i < 2 {
        i += 1
        if i < 1 {
            return
        }
        jump 'top
    }
}

function main() {
    case1()
    case2()
}
