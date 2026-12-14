// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build ignore
// This program computes the value of rngCooked in rng.go,
// which is used for seeding all instances of rand.Source.
// a 64bit and a 63bit version of the array is printed to
// the standard output.

// Translated from go1.27.5 src/math/rand/gen_cooked.go
module main

import fmt

const LENGTH = 607

const TAP = 273

const MASK = (1 << 63) - 1

const A = 48271

const M = (1 << 31) - 1

const Q = 44488

const R = 3399

let mutable rng_vec: [int64; 607] = ([int64; 607])::zero()

let mutable rng_tap: integer = 0

let mutable rng_feed: integer = 0

function seedrand(mutable x: int32) -> int32 {
    let hi = x / Q
    let lo = x % Q
    x = A * lo - R * hi
    if x < 0 {
        x += M
    }
    return x
}

function srand(mutable seed: int32) {
    rng_tap = 0
    rng_feed = LENGTH - TAP
    seed %= M
    if seed < 0 {
        seed += M
    } else if seed == 0 {
        seed = 89482311
    }
    let mutable x = seed
    {
        let mutable i = -20
        while i < LENGTH {
            x = seedrand(x)
            if i >= 0 {
                let mutable u: int64 = 0
                u = (x as int64) << 20
                x = seedrand(x)
                u ^= (x as int64) << 10
                x = seedrand(x)
                u ^= x as int64
                rng_vec[i] = u
            }
            i += 1
        }
    }
}

function vrand() -> int64 {
    rng_tap -= 1
    if rng_tap < 0 {
        rng_tap += LENGTH
    }
    rng_feed -= 1
    if rng_feed < 0 {
        rng_feed += LENGTH
    }
    let x = rng_vec[rng_feed] + rng_vec[rng_tap]
    rng_vec[rng_feed] = x
    return x
}

function main() {
    srand(1)
    {
        let mutable i = 0 as uint64
        while i < 7.8e12 {
            vrand()
            i += 1
        }
    }
    fmt::printf("rngVec after 7.8e12 calls to vrand:\n%#v\n", rng_vec)
    for i in 0..<rng_vec.length() {
        rng_vec[i] &= MASK
    }
    fmt::printf("lower 63bit of rngVec after 7.8e12 calls to vrand:\n%#v\n", rng_vec)
}
