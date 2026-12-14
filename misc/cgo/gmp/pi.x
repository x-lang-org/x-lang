// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build ignore

// Translated from go1.27.5 misc/cgo/gmp/pi.go
module main

import "." as big
import fmt
import runtime

let tmp1 = big::new_int(0)

let tmp2 = big::new_int(0)

let numer = big::new_int(1)

let accum = big::new_int(0)

let denom = big::new_int(1)

let ten = big::new_int(10)

function extract_digit() -> int64 {
    if big::cmp_int(numer, accum) > 0 {
        return -1
    }
    tmp1.lsh(numer, 1).add(tmp1, numer).add(tmp1, accum)
    big::div_mod_int(tmp1, tmp2, tmp1, denom)
    tmp2.add(tmp2, numer)
    if big::cmp_int(tmp2, denom) >= 0 {
        return -1
    }
    return tmp1.int64()
}

function next_term(k: int64) {
    let y2 = k * 2 + 1
    accum.add(accum, tmp1.lsh(numer, 1))
    accum.mul(accum, tmp1.set_int64(y2))
    numer.mul(numer, tmp1.set_int64(k))
    denom.mul(denom, tmp1.set_int64(y2))
}

function eliminate_digit(d: int64) {
    accum.sub(accum, tmp1.mul(denom, tmp1.set_int64(d)))
    accum.mul(accum, ten)
    numer.mul(numer, ten)
}

function main() {
    let mutable i = 0
    let mutable k = 0 as int64
    loop {
        let mutable d = (-1) as int64
        while d < 0 {
            k += 1
            next_term(k)
            d = extract_digit()
        }
        eliminate_digit(d)
        fmt::printf("%c", d + '0')
        {
            i += 1
            if i % 50 == 0 {
                fmt::printf("\n")
                if i >= 1000 {
                    break
                }
            }
        }
    }
    fmt::printf("\n%d calls; bit sizes: %d %d %d\n", runtime::num_cgo_call(), numer.len(), accum.len(), denom.len())
}
