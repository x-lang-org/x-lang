// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// WARNING: Please avoid updating this file. If this file needs to be updated,
// then a new inline_hot.pprof file should be generated:
//
//  $ cd $GOROOT/src/cmd/compile/internal/test/testdata/pgo/inline/
//  $ go test -bench=. -cpuprofile ./inline_hot.pprof

module main

import time

export struct BS {
    length: uint,
    s_field: [uint64],
}

const W_SIZE = (64 as uint)

const LW_SIZE = (6 as uint)

export function d(mutable i: uint) -> integer {
    return (((i + (W_SIZE - 1)) >> LW_SIZE) as integer)
}

export function n(mutable length: uint) -> &BS {
    let mutable bs: &BS = nil
    bs = &BS { length: length, s_field: ([uint64])::with_length(d(length)) }
    return bs
}

export function (mutable b: &BS).s(mutable i: uint) -> &BS {
    b.s_field[i >> LW_SIZE] |= 1 << (i & (W_SIZE - 1))
    return b
}

let jn = ([byte; 64]) { 0, 1, 56, 2, 57, 49, 28, 3, 61, 58, 42, 50, 38, 29, 17, 4, 62, 47, 59, 36, 45, 43, 51, 22, 53, 39, 33, 30, 24, 18, 12, 5, 63, 55, 48, 27, 60, 41, 37, 16, 46, 35, 44, 21, 52, 32, 23, 11, 54, 26, 40, 15, 34, 20, 31, 10, 25, 14, 19, 9, 13, 8, 7, 6 }

export function t(mutable v: uint64) -> uint {
    return (jn[((v & -v) * 0x03f79d71b4ca8b09) >> 58] as uint)
}

export function (mutable b: &BS).ns(mutable i: uint) -> (uint, boolean) {
    let mutable x = ((i >> LW_SIZE) as integer)
    if x >= b.s_field.length() {
        return (0, false)
    }
    let mutable w = b.s_field[x]
    w = w >> (i & (W_SIZE - 1))
    if w != 0 {
        return (i + t(w), true)
    }
    x = x + 1
    while x < b.s_field.length() {
        if b.s_field[x] != 0 {
            return (((x as uint) * W_SIZE) + t(b.s_field[x]), true)
        }
        x = x + 1
    }
    return (0, false)
}

export function a() {
    let mutable s = n(100000)
    {
        let mutable i = 0
        while i < 1000 {
            s.s((i as uint))
            i += 30
        }
    }
    {
        let mutable j = 0
        while j < 1000 {
            let mutable c = (0 as uint)
            {
                let (mutable i_1, mutable e) = s.ns(0)
                while e {
                    c += 1
                    (i_1, e) = s.ns(i_1 + 1)
                }
            }
            j += 1
        }
    }
}

function main() {
    time::sleep(time::SECOND)
    a()
}
