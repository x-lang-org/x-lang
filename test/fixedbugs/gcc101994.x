// compile
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// https://gcc.gnu.org/PR101994
// gccgo compiler crash with zero-sized result.

// X 0.0.1 — test/fixedbugs/gcc101994.x
module p

export struct Empty {}

export function f() -> (integer, Empty) {
    return (0, Empty {})
}
