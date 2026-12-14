// run
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue59572.x
module main

function foo() {
    println("foo")
}

function main() {
    let mutable fn = foo
    for _range_v in list {
        fn = _range_v
        fn()
    }
}

let list: [() -> unit] = [function() {
    println("1")
}, function() {
    println("2")
}, function() {
    println("3")
}]
