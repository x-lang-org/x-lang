// compile
// Copyright 2020 The Go Authors. All rights reserved.  Use of this
// source code is governed by a BSD-style license that can be found in
// the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue42587.x
module p

function f() {
    let mutable i: integer = 0
    let mutable j: integer = 0
    _ = function() {
        i = 32
        j = (j >> i) | (nil as [integer]).length()
    }
}
