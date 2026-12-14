// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue52128.dir/b.x
module b

import "./a"

export struct S {}

export function (s: &S).m1() -> a::I {
    return a::new_with_f(s.m2)
}

export function (s: &S).m2() {
}
