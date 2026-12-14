// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/tanh.go
module math

import unsafe as _

//go:linkname tanh_p math.tanhP
let tanh_p = ([float; 3]) { -9.64399179425052238628e-1, -9.92877231001918586564e1, -1.61468768441708447952e3 }

//go:linkname tanh_q math.tanhQ
let tanh_q = ([float; 3]) { 1.12811678491632931402e2, 2.23548839060100448583e3, 4.84406305325125486048e3 }

//go:linkname tanh math.Tanh
// tanh returns the hyperbolic tangent of x.
// Special cases are:
// Tanh(±0) = ±0
// Tanh(±Inf) = ±1
// Tanh(NaN) = NaN
export function tanh(x: float) -> float {
    if HAVE_ARCH_TANH {
        return arch_tanh(x)
    }
    return tanh_inner(x)
}

//go:linkname tanh_inner math.tanh
function tanh_inner(x: float) -> float {
    const MAXLOG = 8.8029691931113054295988e+01
    let mutable z = abs(x)
    when {
        z > 0.5 * MAXLOG => {
            if x < 0 {
                return -1
            }
            return 1
        }
        z >= 0.625 => {
            let s = exp(2 * z)
            z = 1 - 2 / (s + 1)
            if x < 0 {
                z = -z
            }
        }
        _ => {
            if x == 0 {
                return x
            }
            let s = x * x
            z = x + x * s * ((tanh_p[0] * s + tanh_p[1]) * s + tanh_p[2]) / (((s + tanh_q[0]) * s + tanh_q[1]) * s + tanh_q[2])
        }
    }
    return z
}
