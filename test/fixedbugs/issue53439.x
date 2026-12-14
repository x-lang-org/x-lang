// compile
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue53439.x
module p

import unsafe

export function f<T: integer>(v: T) -> uintptr {
    return unsafe::offsetof(struct { f: T } { f: function(_: T) -> T {
        return v
    }(v) }.f)
}

function f_inner() {
    f(1)
}
