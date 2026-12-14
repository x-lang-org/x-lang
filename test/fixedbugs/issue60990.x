// compile
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue60990.x
module p

export struct T {
    _pad0: [integer],
    _pad1: [integer],
}

export function f<_: integer>() {
    let mutable f0: float = 0.0
    let mutable f1: float = 0.0
    let mutable b: boolean = false
    _ = function(_: T, _: float) -> boolean {
        b = deep_equal(0, 1)
        return function() -> boolean {
            f1 = min(f0, 0)
            return b
        }()
    }(T { _pad0: nil, _pad1: nil }, min(0, f1))
    f0 = min(0, 1)
}

//x:noinline
function deep_equal(x: any, y: any) -> boolean {
    return x == y
}

function init() {
    f<integer>()
}
