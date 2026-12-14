// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/mapimp.dir/a.x
module a

// Map calls the function f on every element of the slice s,
// returning a new slice of the results.
export function mapper<F, T>(s: [F], f: (F) -> T) -> [T] {
    let mutable r = ([T])::with_length(s.length())
    for (i, v) in s {
        r[i] = f(v)
    }
    return r
}
