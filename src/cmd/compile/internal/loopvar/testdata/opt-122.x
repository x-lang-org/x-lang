// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build go1.22

module main

import fmt
import os

let mutable is_: [() -> integer]

function inline(mutable j: integer, mutable k: integer) -> [&integer] {
    let mutable a: [&integer] = nil
    {
        let mutable private__1 = j
        while private__1 < k {
            a = a.appending(&private__1)
            private__1 += 1
        }
    }
    return a
}

//x:noinline
function notinline(mutable j: integer, mutable k: integer) -> ([&integer], &integer) {
    {
        let mutable shared_1 = j
        while shared_1 < k {
            if shared_1 == (k / 2) {
                return (inline(j, k), &shared_1)
            }
            shared_1 += 1
        }
    }
    return (nil, &j)
}

function main() {
    let (mutable a, mutable p) = notinline(2, 9)
    fmt::printf("a[0]=%d,*p=%d\n", *a[0], *p)
    if *a[0] != 2 {
        os::exit(1)
    }
}
