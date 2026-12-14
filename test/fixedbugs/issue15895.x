// compile
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// func bad used to fail to compile.

// X 0.0.1 — test/fixedbugs/issue15895.x
module p

export type A = [integer; 1]

function bad(x: A) {
    when x is {
        ([integer; 1]) { 1 } as A => {
        }
        ([integer; 1]) { 1 } as A => {
        }
    }
}

function good(x: A) {
    let y = ([integer; 1]) { 1 } as A
    let z = ([integer; 1]) { 1 } as A
    when x is {
        y => {
        }
        z => {
        }
    }
}
