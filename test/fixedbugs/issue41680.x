// compile
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue41680.x
module p

export function f(s: string) -> boolean {
    const M = 16
    const N = 1e5
    _ = ([integer])::with_length(N)
    return s.length() < N * M
}

export function g() {
    const N = 1e5
    _ = ([integer])::with_length(N)
    let f = N
    f
}
