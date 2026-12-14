// errorcheck
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that misplaced directives are diagnosed.
// ok
//x:build !ignore

// X 0.0.1 — test/directive2.x
module main

export type T2 = integer

export type T2b = integer

export type T2c = integer

export type T3 = integer

//x:noinline // ERROR "misplaced compiler directive"
export type T4 = integer

export type T5 = integer

function g() {
}

//x:noinline
function f() {
    let x = 1
    {
        _ = x
    }
    let y: integer = 0
    _ = y
    const C = 1
    _ = function() {
    }
}
