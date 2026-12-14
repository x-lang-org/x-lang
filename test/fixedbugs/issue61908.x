// compile
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue61908.x
module p

function f(p: [byte]) -> integer {
    when "" < p as string is {
        true => {
            return 0
        }
        _ => {
            return 1
        }
    }
}
