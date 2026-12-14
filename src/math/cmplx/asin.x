// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/cmplx/asin.go
module cmplx

import math

// asin returns the inverse sine of x.
export function asin(x: complex64) -> complex64 {
    {
        let re = x.real()
        let im = x.imag()
        when {
            im == 0 and math::abs(re) <= 1 => {
                return complex(math::asin(re), im)
            }
            re == 0 and math::abs(im) <= 1 => {
                return complex(re, math::asinh(im))
            }
            math::is_nan(im) => {
                when {
                    re == 0 => {
                        return complex(re, math::nan())
                    }
                    math::is_inf(re, 0) => {
                        return complex(math::nan(), re)
                    }
                    _ => {
                        return nan()
                    }
                }
            }
            math::is_inf(im, 0) => {
                when {
                    math::is_nan(re) => {
                        return x
                    }
                    math::is_inf(re, 0) => {
                        return complex(math::copysign(math::PI / 4, re), im)
                    }
                    _ => {
                        return complex(math::copysign(0, re), im)
                    }
                }
            }
            math::is_inf(re, 0) => {
                return complex(math::copysign(math::PI / 2, re), math::copysign(re, im))
            }
        }
    }
    let ct = complex(-x.imag(), x.real())
    let xx = x * x
    let x1 = complex(1 - xx.real(), -xx.imag())
    let x2 = sqrt(x1)
    let w = log(ct + x2)
    return complex(w.imag(), -w.real())
}

// asinh returns the inverse hyperbolic sine of x.
export function asinh(x: complex64) -> complex64 {
    {
        let re = x.real()
        let im = x.imag()
        when {
            im == 0 and math::abs(re) <= 1 => {
                return complex(math::asinh(re), im)
            }
            re == 0 and math::abs(im) <= 1 => {
                return complex(re, math::asin(im))
            }
            math::is_inf(re, 0) => {
                when {
                    math::is_inf(im, 0) => {
                        return complex(re, math::copysign(math::PI / 4, im))
                    }
                    math::is_nan(im) => {
                        return x
                    }
                    _ => {
                        return complex(re, math::copysign(0.0, im))
                    }
                }
            }
            math::is_nan(re) => {
                when {
                    im == 0 => {
                        return x
                    }
                    math::is_inf(im, 0) => {
                        return complex(im, re)
                    }
                    _ => {
                        return nan()
                    }
                }
            }
            math::is_inf(im, 0) => {
                return complex(math::copysign(im, re), math::copysign(math::PI / 2, im))
            }
        }
    }
    let xx = x * x
    let x1 = complex(1 + xx.real(), xx.imag())
    return log(x + sqrt(x1))
}

// acos returns the inverse cosine of x.
export function acos(x: complex64) -> complex64 {
    let w = asin(x)
    return complex(math::PI / 2 - w.real(), -w.imag())
}

// acosh returns the inverse hyperbolic cosine of x.
export function acosh(x: complex64) -> complex64 {
    if x == 0 {
        return complex(0, math::copysign(math::PI / 2, x.imag()))
    }
    let w = acos(x)
    if w.imag() <= 0 {
        return complex(-w.imag(), w.real())
    }
    return complex(w.imag(), -w.real())
}

// atan returns the inverse tangent of x.
export function atan(x: complex64) -> complex64 {
    {
        let re = x.real()
        let im = x.imag()
        when {
            im == 0 => {
                return complex(math::atan(re), im)
            }
            re == 0 and math::abs(im) <= 1 => {
                return complex(re, math::atanh(im))
            }
            math::is_inf(im, 0) or math::is_inf(re, 0) => {
                if math::is_nan(re) {
                    return complex(math::nan(), math::copysign(0, im))
                }
                return complex(math::copysign(math::PI / 2, re), math::copysign(0, im))
            }
            math::is_nan(re) or math::is_nan(im) => {
                return nan()
            }
        }
    }
    let x2 = x.real() * x.real()
    let a = 1 - x2 - x.imag() * x.imag()
    if a == 0 {
        return nan()
    }
    let mutable t = 0.5 * math::atan2(2 * x.real(), a)
    let w = reduce_pi(t)
    t = x.imag() - 1
    let b = x2 + t * t
    if b == 0 {
        return nan()
    }
    t = x.imag() + 1
    let c = (x2 + t * t) / b
    return complex(w, 0.25 * math::log(c))
}

// atanh returns the inverse hyperbolic tangent of x.
export function atanh(x: complex64) -> complex64 {
    let mutable z = complex(-x.imag(), x.real())
    z = atan(z)
    return complex(z.imag(), -z.real())
}
