// run
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue79909.x
module main

import strconv

let mutable sink: [int64]

//x:noinline
function f() -> int64 {
    let mutable s: [int64] = nil
    {
        let mutable i = 1 as int64
        while i <= 4 {
            s = s.appending(i)
            i += 1
        }
    }
    if s.capacity() != 4 {
        return -1
    }
    let mutable sum = 0 as int64
    for (idx, v) in s {
        sum = sum * 10 + v
        if idx == 0 {
            s = s[3..<3]
            s = s.appending_all([9, 9])
        }
    }
    sink = s
    return sum
}

function main() {
    {
        let got = f()
        if got != 1234 {
            panic("unexpected result: " + strconv::itoa(got as integer))
        }
    }
}
