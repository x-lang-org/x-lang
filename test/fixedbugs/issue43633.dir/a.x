// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue43633.dir/a.x
module a

export function f() -> boolean {
    {
        let x = false
        _ = x
    }
    if false {
        _ = function(x: boolean) {
        }
    }
    let x = true
    return x
}

export function g() -> () -> boolean {
    let x = true
    return function() -> boolean {
        {
            let x = false
            _ = x
        }
        return x
    }
}
