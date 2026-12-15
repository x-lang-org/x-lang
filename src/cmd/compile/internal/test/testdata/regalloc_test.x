// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Tests phi implementation

module main

import testing

function phi_overwrite_ssa() -> integer {
    let mutable n: integer = 0
    {
        let mutable i = 0
        while i < 10 {
            if i == 6 {
                break
            }
            n = i
            i += 1
        }
    }
    return n
}

function phi_overwrite(mutable t: &testing::T) {
    let mutable want = 5
    let mutable got = phi_overwrite_ssa()
    if got != want {
        t.errorf("phiOverwrite_ssa()= %d, got %d", want, got)
    }
}

function phi_overwrite_big_ssa() -> integer {
    let mutable a_1: integer = 0
    let mutable b_1: integer = 0
    let mutable c: integer = 0
    let mutable d: integer = 0
    let mutable e: integer = 0
    let mutable f: integer = 0
    let mutable g_1: integer = 0
    let mutable h_1: integer = 0
    let mutable i: integer = 0
    let mutable j: integer = 0
    let mutable k: integer = 0
    let mutable l: integer = 0
    let mutable m: integer = 0
    let mutable n: integer = 0
    let mutable o: integer = 0
    let mutable p: integer = 0
    let mutable q: integer = 0
    let mutable r: integer = 0
    let mutable s_1: integer = 0
    let mutable t: integer = 0
    let mutable u_1: integer = 0
    let mutable v: integer = 0
    let mutable w: integer = 0
    let mutable x: integer = 0
    let mutable y: integer = 0
    let mutable z: integer = 0
    a_1 = 1
    {
        let mutable idx = 0
        while idx < 26 {
            (a_1, b_1, c, d, e, f, g_1, h_1, i, j, k, l, m, n, o, p, q, r, s_1, t, u_1, v, w, x, y, z) = (b_1, c, d, e, f, g_1, h_1, i, j, k, l, m, n, o, p, q, r, s_1, t, u_1, v, w, x, y, z, a_1)
            idx += 1
        }
    }
    return (((((((((((((((((((((((((a_1 * 1) + (b_1 * 2)) + (c * 3)) + (d * 4)) + (e * 5)) + (f * 6)) + (g_1 * 7)) + (h_1 * 8)) + (i * 9)) + (j * 10)) + (k * 11)) + (l * 12)) + (m * 13)) + (n * 14)) + (o * 15)) + (p * 16)) + (q * 17)) + (r * 18)) + (s_1 * 19)) + (t * 20)) + (u_1 * 21)) + (v * 22)) + (w * 23)) + (x * 24)) + (y * 25)) + (z * 26)
}

function phi_overwrite_big(mutable t: &testing::T) {
    let mutable want = 1
    let mutable got = phi_overwrite_big_ssa()
    if got != want {
        t.errorf("phiOverwriteBig_ssa()= %d, got %d", want, got)
    }
}

export function test_regalloc(mutable t: &testing::T) {
    phi_overwrite(t)
    phi_overwrite_big(t)
}
