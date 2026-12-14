// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug404.dir/one.x
module one

export type T1 = integer

export type T2 = [T1]

export type T3 = T2

export function f1(_: T2) {
}

export function (p: &T1).m1() -> T3 {
    return nil
}

export function (p: T3).m2() {
}
