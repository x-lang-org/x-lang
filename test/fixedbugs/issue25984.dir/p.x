// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue25984.dir/p.x
module p

struct M {
    link: &M,
}

let mutable head: &M

export function f(m: &integer) -> boolean {
    return head != nil
}
