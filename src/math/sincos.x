// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/sincos.go
module math

import unsafe as _

//go:linkname sincos math.Sincos
// sincos returns Sin(x), Cos(x).
// Special cases are:
// Sincos(±0) = ±0, 1
// Sincos(±Inf) = NaN, NaN
// Sincos(NaN) = NaN, NaN
export function sincos(mutable x: float) -> (float, float) {
    let mutable sin: float = 0.0
    let mutable cos: float = 0.0
    const PI4_A = 7.85398125648498535156e-1
    const PI4_B = 3.77489470793079817668e-8
    const PI4_C = 2.69515142907905952645e-15
    when {
        x == 0 => {
            return (x, 1)
        }
        is_nan(x) or is_inf(x, 0) => {
            return (nan(), nan())
        }
    }
    let mutable sin_sign = false
    let mutable cos_sign = false
    if x < 0 {
        x = -x
        sin_sign = true
    }
    let mutable j: uint64 = 0
    let mutable y: float = 0.0
    let mutable z: float = 0.0
    if x >= REDUCE_THRESHOLD {
        (j, z) = trig_reduce(x)
    } else {
        j = (x * 4 / PI) as uint64
        y = j as float
        if j & 1 == 1 {
            j += 1
            y += 1
        }
        j &= 7
        z = x - y * PI4_A - y * PI4_B - y * PI4_C
    }
    if j > 3 {
        j -= 4
        (sin_sign, cos_sign) = (not sin_sign, not cos_sign)
    }
    if j > 1 {
        cos_sign = not cos_sign
    }
    let zz = z * z
    cos = 1.0 - 0.5 * zz + zz * zz * (((((cos_inner[0] * zz + cos_inner[1]) * zz + cos_inner[2]) * zz + cos_inner[3]) * zz + cos_inner[4]) * zz + cos_inner[5])
    sin = z + z * zz * (((((sin_inner[0] * zz + sin_inner[1]) * zz + sin_inner[2]) * zz + sin_inner[3]) * zz + sin_inner[4]) * zz + sin_inner[5])
    if j == 1 or j == 2 {
        (sin, cos) = (cos, sin)
    }
    if cos_sign {
        cos = -cos
    }
    if sin_sign {
        sin = -sin
    }
    return (sin, cos)
}
