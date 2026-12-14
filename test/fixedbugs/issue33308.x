// errorcheck
// Copyright 2020 The Go Authors. All rights reserved.  Use of this
// source code is governed by a BSD-style license that can be found in
// the LICENSE file.
// Test that the compiler does not crash on a []byte conversion of an
// untyped expression.

// X 0.0.1 — test/fixedbugs/issue33308.x
module p

let mutable v: uint

let x = ((1 << v) + 1) as [byte]
