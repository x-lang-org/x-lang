// run
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue76709.x
module main

import fmt

//x:noinline
function bug1(a: [integer], i: integer) -> integer {
    if i < 0 or i > 20 - a.length() {
        return 0
    }
    let diff = a.length() - i
    if diff < 10 {
        return 1
    }
    return 2
}

//x:noinline
function bug2(s: [integer], i: integer) -> integer {
    if i < 0 {
        return 0
    }
    if i <= 10 - s.length() {
        let x = s.length() - i
        return x / 2
    }
    return 0
}

function main() {
    {
        let got = bug1(([integer])::with_length(5), 15)
        if got != 1 {
            panic(fmt::sprintf("bug1: got %d, want 1", got))
        }
    }
    {
        let got = bug2(([integer])::with_length(3), 7)
        if got != -2 {
            panic(fmt::sprintf("bug2: got %d, want -2", got))
        }
    }
}
