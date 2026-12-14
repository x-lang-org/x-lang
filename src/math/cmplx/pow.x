// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/cmplx/pow.go
module cmplx

import math

// pow returns x**y, the base-x exponential of y.
// For generalized compatibility with [math.Pow]:
// Pow(0, ±0) returns 1+0i
// Pow(0, c) for real(c)<0 returns Inf+0i if imag(c) is zero, otherwise Inf+Inf i.
export function pow(x: complex64, y: complex64) -> complex64 {
    if x == 0 {
        if is_nan(y) {
            return nan()
        }
        let r = y.real()
        let i = y.imag()
        when {
            r == 0 => {
                return 1
            }
            r < 0 => {
                if i == 0 {
                    return complex(math::inf(1), 0)
                }
                return inf()
            }
            r > 0 => {
                return 0
            }
        }
        panic("not reached")
    }
    let modulus = abs(x)
    if modulus == 0 {
        return complex(0, 0)
    }
    let mutable r = math::pow(modulus, y.real())
    let arg = phase(x)
    let mutable theta = y.real() * arg
    if y.imag() != 0 {
        r *= math::exp(-y.imag() * arg)
        theta += y.imag() * math::log(modulus)
    }
    let (s, c) = math::sincos(theta)
    return complex(r * c, r * s)
}
