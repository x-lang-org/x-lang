// compile
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue24120.x
module p

export let mutable f: (integer) -> unit

export function g() {
    {
        f(function() -> integer {
            return 1
        }())
        if false {
        }
    }
}
