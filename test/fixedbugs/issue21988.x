// errorcheck
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 21988: panic on switch case with invalid value

// X 0.0.1 — test/fixedbugs/issue21988.x
module p

export const X = wrong(0)

function _() {
    when 0 is {
        X => {
        }
    }
}
