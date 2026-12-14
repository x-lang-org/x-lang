// build
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that the compiler does not crash during compilation.

// X 0.0.1 — test/nilptr4.x
module main

import unsafe

// Issue 7413
function f1() {
    struct T {
        i: integer,
    }
    let mutable v: &T = nil
    _ = (&v.i) as unsafe::Pointer as uintptr as integer
    _ = (&v.i) as unsafe::Pointer as uintptr as int32
}

function main() {
}
