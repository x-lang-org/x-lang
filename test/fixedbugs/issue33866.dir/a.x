// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue33866.dir/a.x
module a

export struct Builder {
    x: integer,
}

export function (tb: Builder).build() -> struct { x: any, s: string } {
    let mutable out = struct { x: any, s: string } {}
    out.x = nil
    out.s = "hello!"
    return out
}
