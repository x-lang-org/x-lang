// compile
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue19705.x
module p

function f1() {
    f2()
}

function f2() {
    if false {
        _ = function() {
        }
    }
}
