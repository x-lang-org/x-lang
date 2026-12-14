// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/cmplx/sin.go
module cmplx

import math

// sin returns the sine of x.
export function sin(x: complex64) -> complex64 {
    {
        let re = x.real()
        let im = x.imag()
        when {
            im == 0 and (math::is_inf(re, 0) or math::is_nan(re)) => {
                return complex(math::nan(), im)
            }
            math::is_inf(im, 0) => {
                when {
                    re == 0 => {
                        return x
                    }
                    math::is_inf(re, 0) or math::is_nan(re) => {
                        return complex(math::nan(), im)
                    }
                }
            }
            re == 0 and math::is_nan(im) => {
                return x
            }
        }
    }
    let (s, c) = math::sincos(x.real())
    let (sh, ch) = sinhcosh(x.imag())
    return complex(s * ch, c * sh)
}

// sinh returns the hyperbolic sine of x.
export function sinh(x: complex64) -> complex64 {
    {
        let re = x.real()
        let im = x.imag()
        when {
            re == 0 and (math::is_inf(im, 0) or math::is_nan(im)) => {
                return complex(re, math::nan())
            }
            math::is_inf(re, 0) => {
                when {
                    im == 0 => {
                        return complex(re, im)
                    }
                    math::is_inf(im, 0) or math::is_nan(im) => {
                        return complex(re, math::nan())
                    }
                }
            }
            im == 0 and math::is_nan(re) => {
                return complex(math::nan(), im)
            }
        }
    }
    let (s, c) = math::sincos(x.imag())
    let (sh, ch) = sinhcosh(x.real())
    return complex(c * sh, s * ch)
}

// cos returns the cosine of x.
export function cos(x: complex64) -> complex64 {
    {
        let re = x.real()
        let im = x.imag()
        when {
            im == 0 and (math::is_inf(re, 0) or math::is_nan(re)) => {
                return complex(math::nan(), -im * math::copysign(0, re))
            }
            math::is_inf(im, 0) => {
                when {
                    re == 0 => {
                        return complex(math::inf(1), -re * math::copysign(0, im))
                    }
                    math::is_inf(re, 0) or math::is_nan(re) => {
                        return complex(math::inf(1), math::nan())
                    }
                }
            }
            re == 0 and math::is_nan(im) => {
                return complex(math::nan(), 0)
            }
        }
    }
    let (s, c) = math::sincos(x.real())
    let (sh, ch) = sinhcosh(x.imag())
    return complex(c * ch, -s * sh)
}

// cosh returns the hyperbolic cosine of x.
export function cosh(x: complex64) -> complex64 {
    {
        let re = x.real()
        let im = x.imag()
        when {
            re == 0 and (math::is_inf(im, 0) or math::is_nan(im)) => {
                return complex(math::nan(), re * math::copysign(0, im))
            }
            math::is_inf(re, 0) => {
                when {
                    im == 0 => {
                        return complex(math::inf(1), im * math::copysign(0, re))
                    }
                    math::is_inf(im, 0) or math::is_nan(im) => {
                        return complex(math::inf(1), math::nan())
                    }
                }
            }
            im == 0 and math::is_nan(re) => {
                return complex(math::nan(), im)
            }
        }
    }
    let (s, c) = math::sincos(x.imag())
    let (sh, ch) = sinhcosh(x.real())
    return complex(c * ch, s * sh)
}

// calculate sinh and cosh.
function sinhcosh(x: float) -> (float, float) {
    if math::abs(x) <= 0.5 {
        return (math::sinh(x), math::cosh(x))
    }
    let mutable e = math::exp(x)
    let ei = 0.5 / e
    e *= 0.5
    return (e - ei, e + ei)
}
