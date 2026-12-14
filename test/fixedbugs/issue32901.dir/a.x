// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue32901.dir/a.x
module a

export struct T {
    x: integer,
}

export function f() -> any {
    return ([T; 2])::zero()
}

export function p() -> any {
    return &([T; 2])::zero()
}
