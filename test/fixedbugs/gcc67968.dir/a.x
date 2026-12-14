// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/gcc67968.dir/a.x
module a

export type T = integer

export function (a: &T).foo() -> [string; 1] {
    let r: [string; 1] = ([string; 1])::zero()
    return r
}
