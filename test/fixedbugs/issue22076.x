// compile
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 22076: Couldn't use ":=" to declare names that refer to
// dot-imported symbols.

// X 0.0.1 — test/fixedbugs/issue22076.x
module p

import bytes as .

function f1() {
    let buffer = 0
    _ = buffer
}

function f2() {
    for buffer in 0..<(nil as [integer]).length() {
        _ = buffer
    }
}
