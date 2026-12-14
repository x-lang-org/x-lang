// run
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 5607: generation of init() function incorrectly
// uses initializers of blank variables inside closures.

// X 0.0.1 — test/fixedbugs/issue5607.x
module main

export let test = function() {
    let mymap = { "a": "b" }
    let inner_test = function() {
        let (_, x) = mymap["a"]
        println(x)
    }
    inner_test()
}

export let test2 = function() {
    let (_, x) = panic()
    _ = x
}

export function panic() -> (integer, integer) {
    panic("omg")
    return (1, 2)
}

function main() {
}
