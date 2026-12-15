// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module b

let slice = ([integer]) { 1, 2, 4, 8, 16, 32, 64, 128, 256, 512, 1024 }

export function f() -> ([&integer], [&integer]) {
    return g()
}

function g() -> ([&integer], [&integer]) {
    let mutable s: [&integer] = nil
    let mutable t: [&integer] = nil
    for (i, j) in slice {
        s = s.appending(&i)
        t = t.appending(&j)
    }
    return (s[..<s.length() - 1], t)
}
