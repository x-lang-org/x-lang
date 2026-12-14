// errorcheck -0 -m
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue52193.x
module p

function f() {
    let i: interface { private function m() } = 0 as T
    i.m()
}

export type T = integer

function (T).m() {
    if never_val {
        f()
    }
}

let mutable never_val: boolean
