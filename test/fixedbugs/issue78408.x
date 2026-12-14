// compile
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue78408.x
module p

export function f() {
    label 'a:
    for _ in nil as (() -> boolean) -> unit {
        _ = function() {
            label 'a:
            jump 'a
        }
        jump 'a
    }
}
