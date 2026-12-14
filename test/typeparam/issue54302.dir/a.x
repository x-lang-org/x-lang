// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue54302.dir/a.x
module a

export function a() {
    b<integer>(&G<integer> {})
}

export function b<T>(iface: interface { function m(_: T) }) {
    let (x, ok) = try_as<&G<T>>(iface)
    if not ok or iface != x {
        panic("FAIL")
    }
}

export struct G<T> {}

export function (&G<T>).m(_: T) {
}
