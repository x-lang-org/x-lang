// compile
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Gccgo used to give an incorrect error
// bug495.go:16:2: error: missing statement after label

// X 0.0.1 — test/fixedbugs/bug495.x
module p

export function f(i: integer) {
    when i is {
        0 => {
            jump 'lab
            label 'lab:
        }
        1 => {
        }
    }
}
