// compile
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue80096.x
module p

export let mutable m: {float: string}

function f() -> integer {
    when m[0.1] != "a" is {
        true => {
            return 1
        }
        _ => {
            return 0
        }
    }
}
