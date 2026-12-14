// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue21120.dir/b.x
module b

import reflect

export type X = integer

export function f1() -> string {
    type X = X
    let s = struct { x: &X } { x: nil }
    let v = reflect::type_of(s)
    return v.field(0).pkg_path
}

export function f2() -> string {
    type Y = X
    let s = struct { y: &Y } { y: nil }
    let v = reflect::type_of(s)
    return v.field(0).pkg_path
}
