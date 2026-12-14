// run
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue18906.x
module main

//x:noinline
function f(x: integer) {
}

//x:noinline
function val() -> int8 {
    return -1
}

let array = ([integer; 257])::zero()

let slice = array[1..]

function init() {
    for i in 0..<array.length() {
        array[i] = i - 1
    }
}

function main() {
    let x = val()
    let y = x as uint8 as integer
    f(y)
    if slice[y] != 255 {
        panic("incorrect value")
    }
}
