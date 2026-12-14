// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/tan.go
module math

import unsafe as _

//go:linkname tan_p math._tanP
// tan coefficients
let tan_p = ([float; 3]) { -1.30936939181383777646e4, 1.15351664838587416140e6, -1.79565251976484877988e7 }

//go:linkname tan_q math._tanQ
let tan_q = ([float; 5]) { 1.00000000000000000000e0, 1.36812963470692954678e4, -1.32089234440210967447e6, 2.50083801823357915839e7, -5.38695755929454629881e7 }

//go:linkname tan math.Tan
// tan returns the tangent of the radian argument x.
// Special cases are:
// Tan(±0) = ±0
// Tan(±Inf) = NaN
// Tan(NaN) = NaN
export function tan(x: float) -> float {
    if HAVE_ARCH_TAN {
        return arch_tan(x)
    }
    return tan_inner(x)
}

//go:linkname tan_inner math.tan
function tan_inner(mutable x: float) -> float {
    const PI4_A = 7.85398125648498535156e-1
    const PI4_B = 3.77489470793079817668e-8
    const PI4_C = 2.69515142907905952645e-15
    when {
        x == 0 or is_nan(x) => {
            return x
        }
        is_inf(x, 0) => {
            return nan()
        }
    }
    let mutable sign = false
    if x < 0 {
        x = -x
        sign = true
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
        z = x - y * PI4_A - y * PI4_B - y * PI4_C
    }
    let zz = z * z
    if zz > 1e-14 {
        y = z + z * zz * ((tan_p[0] * zz + tan_p[1]) * zz + tan_p[2]) / ((((zz + tan_q[1]) * zz + tan_q[2]) * zz + tan_q[3]) * zz + tan_q[4])
    } else {
        y = z
    }
    if j & 2 == 2 {
        y = -1 / y
    }
    if sign {
        y = -y
    }
    return y
}
