// run
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 4448: 64-bit indices that are statically known
// to be bounded make 5g and 8g generate a dangling branch.

// X 0.0.1 — test/fixedbugs/issue4448.x
module main

const B26: uint64 = 0x022fdd63cc95386d

let mutable bit_pos: [integer; 64]

function init() {
    {
        let mutable p = 0 as uint
        while p < 64 {
            bit_pos[(B26 << p) >> 58] = p as integer
            p += 1
        }
    }
}

export function min_pos(w: uint64) -> integer {
    if w == 0 {
        panic("bit: MinPos(0) undefined")
    }
    return bit_pos[((w & -w) * B26) >> 58]
}

function main() {
    const ONE = 1 as uint64
    {
        let mutable i = 0
        while i < 64 {
            if min_pos(1 << (i as uint)) != i {
                println("i =", i)
                panic("MinPos(1<<uint(i)) != i")
            }
            i += 1
        }
    }
}
