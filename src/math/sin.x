// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/math/sin.x
module math

import unsafe as _

//x:linkname sin_inner math._sin
// sin coefficients
let sin_inner = ([float; 6]) { 1.58962301576546568060e-10, -2.50507477628578072866e-8, 2.75573136213857245213e-6, -1.98412698295895385996e-4, 8.33333333332211858878e-3, -1.66666666666666307295e-1 }

//x:linkname cos_inner math._cos
// cos coefficients
let cos_inner = ([float; 6]) { -1.13585365213876817300e-11, 2.08757008419747316778e-9, -2.75573141792967388112e-7, 2.48015872888517045348e-5, -1.38888888888730564116e-3, 4.16666666666665929218e-2 }

//x:linkname cos math.Cos
// cos returns the cosine of the radian argument x.
// Special cases are:
// Cos(±Inf) = NaN
// Cos(NaN) = NaN
export function cos(x: float) -> float {
    if HAVE_ARCH_COS {
        return arch_cos(x)
    }
    return cos_inner_2(x)
}

//x:linkname cos_inner_2 math.cos
function cos_inner_2(mutable x: float) -> float {
    const PI4_A = 7.85398125648498535156e-1
    const PI4_B = 3.77489470793079817668e-8
    const PI4_C = 2.69515142907905952645e-15
    when {
        is_nan(x) or is_inf(x, 0) => {
            return nan()
        }
    }
    let mutable sign = false
    x = abs(x)
    let mutable j: uint64 = 0
    let mutable y: float = 0.0
    let mutable z: float = 0.0
    if x >= REDUCE_THRESHOLD_inner {
        (j, z) = trig_reduce_inner(x)
    } else {
        j = (x * (4 / PI)) as uint64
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
        sign = not sign
    }
    if j > 1 {
        sign = not sign
    }
    let zz = z * z
    if j == 1 or j == 2 {
        y = z + z * zz * (((((sin_inner[0] * zz + sin_inner[1]) * zz + sin_inner[2]) * zz + sin_inner[3]) * zz + sin_inner[4]) * zz + sin_inner[5])
    } else {
        y = 1.0 - 0.5 * zz + zz * zz * (((((cos_inner[0] * zz + cos_inner[1]) * zz + cos_inner[2]) * zz + cos_inner[3]) * zz + cos_inner[4]) * zz + cos_inner[5])
    }
    if sign {
        y = -y
    }
    return y
}

//x:linkname sin math.Sin
// sin returns the sine of the radian argument x.
// Special cases are:
// Sin(±0) = ±0
// Sin(±Inf) = NaN
// Sin(NaN) = NaN
export function sin(x: float) -> float {
    if HAVE_ARCH_SIN {
        return arch_sin(x)
    }
    return sin_inner_2(x)
}

//x:linkname sin_inner_2 math.sin
function sin_inner_2(mutable x: float) -> float {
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
    if x >= REDUCE_THRESHOLD_inner {
        (j, z) = trig_reduce_inner(x)
    } else {
        j = (x * (4 / PI)) as uint64
        y = j as float
        if j & 1 == 1 {
            j += 1
            y += 1
        }
        j &= 7
        z = x - y * PI4_A - y * PI4_B - y * PI4_C
    }
    if j > 3 {
        sign = not sign
        j -= 4
    }
    let zz = z * z
    if j == 1 or j == 2 {
        y = 1.0 - 0.5 * zz + zz * zz * (((((cos_inner[0] * zz + cos_inner[1]) * zz + cos_inner[2]) * zz + cos_inner[3]) * zz + cos_inner[4]) * zz + cos_inner[5])
    } else {
        y = z + z * zz * (((((sin_inner[0] * zz + sin_inner[1]) * zz + sin_inner[2]) * zz + sin_inner[3]) * zz + sin_inner[4]) * zz + sin_inner[5])
    }
    if sign {
        y = -y
    }
    return y
}
