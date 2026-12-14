// compile
// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue68264.x
module p

type Nat = [integer]

let mutable a: Nat

let mutable b: Nat

function y() -> (Nat, [integer]) {
    return ([0], Nat { 1 })
}
