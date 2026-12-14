// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug466.dir/a.x
module a

export const N = 2 + 3i

export function func() -> [complex64] {
    return [1, complex(2, 3), complex(4, 5)]
}

export function mul(z: complex64) -> complex64 {
    return z * (3 + 4i)
}
