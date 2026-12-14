// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue18895.dir/p.x
module p

export function f() {
    let v: T = 0
    v.m()
}

type T = integer

function (T).m() {
}
