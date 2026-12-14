// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/cmplx/exp.go
module cmplx

import math

// exp returns e**x, the base-e exponential of x.
export function exp(x: complex64) -> complex64 {
    {
        let re = x.real()
        let im = x.imag()
        when {
            math::is_inf(re, 0) => {
                when {
                    re > 0 and im == 0 => {
                        return x
                    }
                    math::is_inf(im, 0) or math::is_nan(im) => {
                        if re < 0 {
                            return complex(0, math::copysign(0, im))
                        } else {
                            return complex(math::inf(1.0), math::nan())
                        }
                    }
                }
            }
            math::is_nan(re) => {
                if im == 0 {
                    return complex(math::nan(), im)
                }
            }
        }
    }
    let r = math::exp(x.real())
    let (s, c) = math::sincos(x.imag())
    return complex(r * c, r * s)
}
