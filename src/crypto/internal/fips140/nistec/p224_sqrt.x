// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/nistec/p224_sqrt.go
module nistec

import crypto.internal.fips140.nistec.fiat
import sync
import unsafe as _

//go:linkname p224_gg crypto/internal/fips140/nistec.p224GG
let mutable p224_gg: &[fiat::P224Element; 96]

//go:linkname p224_gg_once crypto/internal/fips140/nistec.p224GGOnce
let mutable p224_gg_once: sync::Once

//go:linkname p224_sqrt_candidate crypto/internal/fips140/nistec.p224SqrtCandidate
// p224_sqrt_candidate sets r to a square root candidate for x. r and x must not overlap.
function p224_sqrt_candidate(mutable r: &fiat::P224Element, x: &fiat::P224Element) {
    p224_gg_once.do(function() {
        p224_gg = &([fiat::P224Element; 96])::zero()
        for i in 0..<p224_gg.length() {
            if i == 0 {
                p224_gg[i].set_bytes([
                    0x6a, 0x0f, 0xec, 0x67, 0x85, 0x98, 0xa7, 0x92, 0x0c, 0x55, 0xb2, 0xd4, 0x0b, 0x2d, 0x6f,
                    0xfb, 0xbe, 0xa3, 0xd8, 0xce, 0xf3, 0xfb, 0x36, 0x32, 0xdc, 0x69, 0x1b, 0x74
                ])
            } else {
                p224_gg[i].square(&p224_gg[i - 1])
            }
        }
    })
    let mutable t0 = &fiat::P224Element {}
    let mutable t1 = &fiat::P224Element {}
    r.square(x)
    r.mul(x, r)
    r.square(r)
    r.mul(x, r)
    t0.square(r)
    {
        let mutable s = 1
        while s < 3 {
            t0.square(t0)
            s += 1
        }
    }
    t0.mul(r, t0)
    t1.square(t0)
    r.mul(x, t1)
    {
        let mutable s = 0
        while s < 5 {
            t1.square(t1)
            s += 1
        }
    }
    t0.mul(t0, t1)
    t1.square(t0)
    {
        let mutable s = 1
        while s < 12 {
            t1.square(t1)
            s += 1
        }
    }
    t0.mul(t0, t1)
    t1.square(t0)
    {
        let mutable s = 1
        while s < 7 {
            t1.square(t1)
            s += 1
        }
    }
    r.mul(r, t1)
    {
        let mutable s = 0
        while s < 17 {
            t1.square(t1)
            s += 1
        }
    }
    t0.mul(t0, t1)
    t1.square(t0)
    {
        let mutable s = 1
        while s < 48 {
            t1.square(t1)
            s += 1
        }
    }
    t0.mul(t0, t1)
    {
        let mutable s = 0
        while s < 31 {
            t0.square(t0)
            s += 1
        }
    }
    r.mul(r, t0)
    let mutable v = (&fiat::P224Element {}).square(r)
    v.mul(v, x)
    r.mul(r, x)
    let p224_minus_one = (&fiat::P224Element {}).sub(&fiat::P224Element {}, (&fiat::P224Element {}).one())
    {
        let mutable i = 96 - 1
        while i >= 1 {
            let mutable w = (&fiat::P224Element {}).set(v)
            {
                let mutable j = 0
                while j < i - 1 {
                    w.square(w)
                    j += 1
                }
            }
            let cond = w.equal(p224_minus_one)
            v.select(t0.mul(v, &p224_gg[96 - i]), v, cond)
            r.select(t0.mul(r, &p224_gg[96 - i - 1]), r, cond)
            i -= 1
        }
    }
}
