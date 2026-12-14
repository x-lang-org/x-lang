// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/atan2.go
module math

import unsafe as _

//go:linkname atan2 math.Atan2
// atan2 returns the arc tangent of y/x, using
// the signs of the two to determine the quadrant
// of the return value.
// Special cases are (in order):
// Atan2(y, NaN) = NaN
// Atan2(NaN, x) = NaN
// Atan2(+0, x>=0) = +0
// Atan2(-0, x>=0) = -0
// Atan2(+0, x<=-0) = +Pi
// Atan2(-0, x<=-0) = -Pi
// Atan2(y>0, 0) = +Pi/2
// Atan2(y<0, 0) = -Pi/2
// Atan2(+Inf, +Inf) = +Pi/4
// Atan2(-Inf, +Inf) = -Pi/4
// Atan2(+Inf, -Inf) = 3Pi/4
// Atan2(-Inf, -Inf) = -3Pi/4
// Atan2(y, +Inf) = 0
// Atan2(y>0, -Inf) = +Pi
// Atan2(y<0, -Inf) = -Pi
// Atan2(+Inf, x) = +Pi/2
// Atan2(-Inf, x) = -Pi/2
export function atan2(y: float, x: float) -> float {
    if HAVE_ARCH_ATAN2 {
        return arch_atan2(y, x)
    }
    return atan2_inner(y, x)
}

//go:linkname atan2_inner math.atan2
function atan2_inner(y: float, x: float) -> float {
    when {
        is_nan(y) or is_nan(x) => {
            return nan()
        }
        y == 0 => {
            if x >= 0 and not signbit(x) {
                return copysign(0, y)
            }
            return copysign(PI, y)
        }
        x == 0 => {
            return copysign(PI / 2, y)
        }
        is_inf(x, 0) => {
            if is_inf(x, 1) {
                when {
                    is_inf(y, 0) => {
                        return copysign(PI / 4, y)
                    }
                    _ => {
                        return copysign(0, y)
                    }
                }
            }
            when {
                is_inf(y, 0) => {
                    return copysign(3 * PI / 4, y)
                }
                _ => {
                    return copysign(PI, y)
                }
            }
        }
        is_inf(y, 0) => {
            return copysign(PI / 2, y)
        }
    }
    let q = atan(y / x)
    if x < 0 {
        if q <= 0 {
            return q + PI
        }
        return q - PI
    }
    return q
}
