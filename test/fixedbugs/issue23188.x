// run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test order of evaluation of index operations.

// X 0.0.1 — test/fixedbugs/issue23188.x
module main

function main() {
    let mutable arr = [1, 2]
    (arr, arr[arr.length() - 1]) = (arr[..<arr.length() - 1], 3)
    if arr.length() != 1 or arr[0] != 1 or arr[..<2][1] != 3 {
        panic(arr)
    }
}
