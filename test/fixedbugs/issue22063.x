// errorcheck
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 22063: panic on interface switch case with invalid name

// X 0.0.1 — test/fixedbugs/issue22063.x
module p

export const X = wrong(0)

function _() {
    when nil as any is {
        X => {
        }
    }
}
