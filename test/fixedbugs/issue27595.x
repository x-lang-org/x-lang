// errorcheck
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue27595.x
module main

let a = two_results()

let mutable b

let mutable c

let mutable d

let mutable e

let mutable f

function two_results() -> (integer, integer) {
    return (1, 2)
}

function one_result() -> integer {
    return 1
}
