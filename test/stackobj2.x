// run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/stackobj2.x
module main

import fmt
import runtime

export struct T {
    data: &int64,
    next: &T,
    next2: &T,
}

function main() {
    makelist(nil, 10000)
}

function makelist(mutable x: &T, n: int64) {
    if n % 2 != 0 {
        panic("must be multiple of 2")
    }
    if n == 0 {
        runtime::gc()
        let mutable i = 1 as int64
        while x != nil {
            {
                let got = *x.data
                if got != i {
                    panic(fmt::sprintf("bad data want %d, got %d", i, got))
                }
            }
            (x, i) = (x.next, i + 1)
        }
        return
    }
    let mutable a = T {}
    let mutable b = T {}
    if n % 3 == 0 {
        a.data = new_int(n)
        a.next = x
        a.next2 = x
        b.data = new_int(n - 1)
        b.next = &a
        b.next2 = &a
        x = &b
    } else {
        b.data = new_int(n)
        b.next = x
        b.next2 = x
        a.data = new_int(n - 1)
        a.next = &b
        a.next2 = &b
        x = &a
    }
    makelist(x, n - 2)
}

// big enough and pointer-y enough to not be tinyalloc'd
export struct NotTiny {
    n: int64,
    p: &byte,
}

// new_int allocates n on the heap and returns a pointer to it.
function new_int(n: int64) -> &int64 {
    let mutable h = &NotTiny { n: n }
    let p = &h.n
    escape = p
    return p
}

let mutable escape: &int64
