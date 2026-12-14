// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/factimp.dir/a.x
module a

export function fact<T>(n: T) -> T {
    if n == 1 {
        return 1
    }
    return n * fact(n - 1)
}
