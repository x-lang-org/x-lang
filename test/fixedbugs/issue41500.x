// errorcheck
// Copyright 2020 The Go Authors. All rights reserved.  Use of this
// source code is governed by a BSD-style license that can be found in
// the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue41500.x
module p

struct S {
    slice: [integer],
}

function f() {
    let x: &S = nil
    _ = x == nil or x.slice.length()
    _ = x.slice.length() or x == nil
    _ = x == nil and x.slice.length()
    _ = x.slice.length() and x == nil
}
