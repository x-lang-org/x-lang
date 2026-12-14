// compile
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue45706.x
module p

let mutable i: integer

let mutable arr: [&integer]

let mutable f: () -> integer

function g() {
    for (_range_k, _range_v) in nil as [integer] {
        i = _range_k
        *arr[f()] = _range_v
    }
}

function h() {
    let x: integer = 0
    let f: () -> integer = nil
    let mutable arr: [integer] = nil
    let mutable arr2: [[character; 0]] = nil
    for (_range_k, _range_v) in "" {
        arr[x] = _range_k
        arr2[arr[f()]][x] = _range_v
    }
}
