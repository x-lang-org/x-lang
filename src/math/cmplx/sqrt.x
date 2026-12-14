// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/cmplx/sqrt.go
module cmplx

import math

// sqrt returns the square root of x.
// The result r is chosen so that real(r) ≥ 0 and imag(r) has the same sign as imag(x).
export function sqrt(x: complex64) -> complex64 {
    if x.imag() == 0 {
        if x.real() == 0 {
            return complex(0, x.imag())
        }
        if x.real() < 0 {
            return complex(0, math::copysign(math::sqrt(-x.real()), x.imag()))
        }
        return complex(math::sqrt(x.real()), x.imag())
    } else if math::is_inf(x.imag(), 0) {
        return complex(math::inf(1.0), x.imag())
    }
    if x.real() == 0 {
        if x.imag() < 0 {
            let r = math::sqrt(-0.5 * x.imag())
            return complex(r, -r)
        }
        let r = math::sqrt(0.5 * x.imag())
        return complex(r, r)
    }
    let mutable a = x.real()
    let mutable b = x.imag()
    let mutable scale: float = 0.0
    if math::abs(a) > 4 or math::abs(b) > 4 {
        a *= 0.25
        b *= 0.25
        scale = 2
    } else {
        a *= 1.8014398509481984e16
        b *= 1.8014398509481984e16
        scale = 7.450580596923828125e-9
    }
    let mutable r = math::hypot(a, b)
    let mutable t: float = 0.0
    if a > 0 {
        t = math::sqrt(0.5 * r + 0.5 * a)
        r = scale * math::abs(0.5 * b / t)
        t *= scale
    } else {
        r = math::sqrt(0.5 * r - 0.5 * a)
        t = scale * math::abs(0.5 * b / r)
        r *= scale
    }
    if b < 0 {
        return complex(t, -r)
    }
    return complex(t, r)
}
