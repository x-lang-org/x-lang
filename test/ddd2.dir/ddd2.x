// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file is compiled and then imported by ddd3.go.

// X 0.0.1 — test/ddd2.dir/ddd2.x
module ddd

export function sum(args: [integer]...) -> integer {
    let mutable s = 0
    for v in args {
        s += v
    }
    return s
}
