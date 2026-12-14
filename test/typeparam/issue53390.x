// compile
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue53390.x
module p

import unsafe

export function f<T>(v: T) -> uintptr {
    return unsafe::alignof(function() -> T {
        function(_: any) {
        }(struct { _t: T } {})
        return v
    }())
}

function f_inner() {
    f(0)
}
