// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue49016.dir/b.x
module b

type T = integer

function (T).m() {
}

export function f1() -> any {
    return Anon_b_0 {}
}

export function f2() -> any {
    return *(&struct { t: T } {})
}

export function f3() -> any {
    let x: [struct { t: T }; 1] = ([struct { t: T }; 1])::zero()
    return x[0]
}

struct Anon_b_0 {
    t: T,
}

function (self_recv: Anon_b_0).m() {
    self_recv.t.m()
}
