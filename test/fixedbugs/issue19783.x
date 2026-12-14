// compile
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue19783.x
module p

export function spin() {
    label 'l1:
    loop {
        jump 'l1
        label 'l2:
        if true {
            jump 'l2
        }
    }
}
