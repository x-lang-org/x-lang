// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue23179.dir/a.x
module a

export struct Large {
    x: [integer; 256],
}

export function f(x: integer, _: integer, _: boolean, _: Large) -> integer {
    return x
}
