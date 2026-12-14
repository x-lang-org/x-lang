// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue56778.dir/a.x
module a

export struct A {
    export new: () -> any,
}

export function new_a(i: integer) -> &A {
    return &A { new: function() -> any {
        _ = i
        return nil
    } }
}
