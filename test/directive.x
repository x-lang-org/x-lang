// errorcheck
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that misplaced directives are diagnosed.
//x:noinline // ERROR "misplaced compiler directive"
//x:noinline // ERROR "misplaced compiler directive"

// X 0.0.1 — test/directive.x
module main

//x:nosplit
function f1() {
}

//x:nosplit
//x:noinline
function f2() {
}

//x:noinline // ERROR "misplaced compiler directive"
let mutable x: integer

//x:noinline // ERROR "misplaced compiler directive"
const C = 1

//x:noinline // ERROR "misplaced compiler directive"
export type T = integer

//x:noinline // ERROR "misplaced compiler directive"
export type T2 = integer

//x:noinline // ERROR "misplaced compiler directive"
export type T3 = integer

//x:noinline
function f() {
    let x = 1
    {
        _ = x
    }
    let y: integer = 0
    _ = y
    //x:noinline // ERROR "misplaced compiler directive"
    const C = 1
    _ = function() {
    }
    //x:noinline // ERROR "misplaced compiler directive"
    type T = integer
}
