// errorcheck
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue28085.x
module p

function _() {
    when 0 as any is {
        0 => {
        }
        0 => {
        }
    }
    when 0 as any is {
        0 as any => {
        }
        0 as any => {
        }
    }
}
