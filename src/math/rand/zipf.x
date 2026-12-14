// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// W.Hormann, G.Derflinger:
// "Rejection-Inversion to Generate Variates
// from Monotone Discrete Distributions"
// http://eeyore.wu-wien.ac.at/papers/96-04-04.wh-der.ps.gz

// Translated from go1.27.5 src/math/rand/zipf.go
module rand

import math

// A Zipf generates Zipf distributed variates.
export struct Zipf {
    r: &Rand,
    imax: float,
    v: float,
    q: float,
    s: float,
    oneminus_q: float,
    oneminus_qinv: float,
    hxm: float,
    hx0minus_hxm: float,
}

function (z: &Zipf).h(x: float) -> float {
    return math::exp(z.oneminus_q * math::log(z.v + x)) * z.oneminus_qinv
}

function (z: &Zipf).hinv(x: float) -> float {
    return math::exp(z.oneminus_qinv * math::log(z.oneminus_q * x)) - z.v
}

// new_zipf returns a `Zipf` variate generator.
// The generator generates values k ∈ [0, imax]
// such that P(k) is proportional to (v + k) ** (-s).
// Requirements: s > 1 and v >= 1.
export function new_zipf(r: &Rand, s: float, v: float, imax: uint64) -> &Zipf {
    let mutable z = &Zipf {}
    if s <= 1.0 or v < 1 {
        return nil
    }
    z.r = r
    z.imax = imax as float
    z.v = v
    z.q = s
    z.oneminus_q = 1.0 - z.q
    z.oneminus_qinv = 1.0 / z.oneminus_q
    z.hxm = z.h(z.imax + 0.5)
    z.hx0minus_hxm = z.h(0.5) - math::exp(math::log(z.v) * -z.q) - z.hxm
    z.s = 1 - z.hinv(z.h(1.5) - math::exp(-z.q * math::log(z.v + 1.0)))
    return z
}

// Zipf.uint64 returns a value drawn from the `Zipf` distribution described
// by the `Zipf` object.
export function (mutable z: &Zipf).uint64() -> uint64 {
    if z == nil {
        panic("rand: nil Zipf")
    }
    let mutable k = 0.0
    loop {
        let r = z.r.float64()
        let ur = z.hxm + r * z.hx0minus_hxm
        let x = z.hinv(ur)
        k = math::floor(x + 0.5)
        if k - x <= z.s {
            break
        }
        if ur >= z.h(k + 0.5) - math::exp(-math::log(k + z.v) * z.q) {
            break
        }
    }
    return k as uint64
}
