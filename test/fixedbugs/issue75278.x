// errorcheck -0 -m=2
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue75278.x
module p

let mutable a: [integer]

let mutable b: [integer]

export function no_indices() {
    b = a[..]
}

export function low_index() {
    b = a[0..]
}

export function high_index() {
    b = a[..<a.length()]
}

export function both_indices() {
    b = a[0..<a.length()]
}
