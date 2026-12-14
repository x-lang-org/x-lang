// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/cmplx/tan.go
module cmplx

import math
import math.bits

// tan returns the tangent of x.
export function tan(x: complex64) -> complex64 {
    {
        let re = x.real()
        let im = x.imag()
        when {
            math::is_inf(im, 0) => {
                when {
                    math::is_inf(re, 0) or math::is_nan(re) => {
                        return complex(math::copysign(0, re), math::copysign(1, im))
                    }
                }
                return complex(math::copysign(0, math::sin(2 * re)), math::copysign(1, im))
            }
            re == 0 and math::is_nan(im) => {
                return x
            }
        }
    }
    let mutable d = math::cos(2 * x.real()) + math::cosh(2 * x.imag())
    if math::abs(d) < 0.25 {
        d = tan_series(x)
    }
    if d == 0 {
        return inf()
    }
    return complex(math::sin(2 * x.real()) / d, math::sinh(2 * x.imag()) / d)
}

// tanh returns the hyperbolic tangent of x.
export function tanh(x: complex64) -> complex64 {
    {
        let re = x.real()
        let im = x.imag()
        when {
            math::is_inf(re, 0) => {
                when {
                    math::is_inf(im, 0) or math::is_nan(im) => {
                        return complex(math::copysign(1, re), math::copysign(0, im))
                    }
                }
                return complex(math::copysign(1, re), math::copysign(0, math::sin(2 * im)))
            }
            im == 0 and math::is_nan(re) => {
                return x
            }
        }
    }
    let d = math::cosh(2 * x.real()) + math::cos(2 * x.imag())
    if d == 0 {
        return inf()
    }
    return complex(math::sinh(2 * x.real()) / d, math::sin(2 * x.imag()) / d)
}

// reduce_pi reduces the input argument x to the range (-Pi/2, Pi/2].
// x must be greater than or equal to 0. For small arguments it
// uses Cody-Waite reduction in 3 float64 parts based on:
// "Elementary Function Evaluation:  Algorithms and Implementation"
// Jean-Michel Muller, 1997.
// For very large arguments it uses Payne-Hanek range reduction based on:
// "ARGUMENT REDUCTION FOR HUGE ARGUMENTS: Good to the Last Bit"
// K. C. Ng et al, March 24, 1992.
function reduce_pi(mutable x: float) -> float {
    // REDUCE_THRESHOLD is the maximum value of x where the reduction using
    // Cody-Waite reduction still gives accurate results. This threshold
    // is set by t*PIn being representable as a float64 without error
    // where t is given by t = floor(x * (1 / Pi)) and PIn are the leading partial
    // terms of Pi. Since the leading terms, PI1 and PI2 below, have 30 and 32
    // trailing zero bits respectively, t should have less than 30 significant bits.
    // t < 1<<30  -> floor(x*(1/Pi)+0.5) < 1<<30 -> x < (1<<30-1) * Pi - 0.5
    // So, conservatively we can take x < 1<<30.
    const REDUCE_THRESHOLD: float = 1 << 30
    if math::abs(x) < REDUCE_THRESHOLD {
        // PI1, PI2 and PI3 comprise an extended precision value of PI
        // such that PI ~= PI1 + PI2 + PI3. The parts are chosen so
        // that PI1 and PI2 have an approximately equal number of trailing
        // zero bits. This ensures that t*PI1 and t*PI2 are exact for
        // large integer values of t. The full precision PI3 ensures the
        // approximation of PI is accurate to 102 bits to handle cancellation
        // during subtraction.
        const PI1 = 3.141592502593994
        const PI2 = 1.5099578831723193e-07
        const PI3 = 1.0780605716316238e-14
        let mutable t = x / math::PI
        t += 0.5
        t = t as int64 as float
        return x - t * PI1 - t * PI2 - t * PI3
    }
    const MASK = 0x7FF
    const SHIFT = 64 - 11 - 1
    const BIAS = 1023
    const FRAC_MASK = (1 << SHIFT) - 1
    let mutable ix = math::float64bits(x)
    let exp = (((ix >> SHIFT) & MASK) as integer) - BIAS - SHIFT
    ix &= FRAC_MASK
    ix |= 1 << SHIFT
    let m_pi: [uint64; 20] = [
        0x0000000000000000, 0x517cc1b727220a94, 0xfe13abe8fa9a6ee0, 0x6db14acc9e21c820,
        0xff28b1d5ef5de2b0, 0xdb92371d2126e970, 0x0324977504e8c90e, 0x7f0ef58e5894d39f,
        0x74411afa975da242, 0x74ce38135a2fbf20, 0x9cc8eb1cc1a99cfa, 0x4e422fc5defc941d,
        0x8ffc4bffef02cc07, 0xf79788c5ad05368f, 0xb69b3f6793e584db, 0xa7a31fb34f2ff516,
        0xba93dd63f5f2f8bd, 0x9e839cfbc5294975, 0x35fdafd88fc6ae84, 0x2b0198237e3db5d5
    ]
    let digit = ((exp + 64) as uint) / 64
    let bitshift = ((exp + 64) as uint) % 64
    let z0 = (m_pi[digit] << bitshift) | (m_pi[digit + 1] >> (64 - bitshift))
    let z1 = (m_pi[digit + 1] << bitshift) | (m_pi[digit + 2] >> (64 - bitshift))
    let z2 = (m_pi[digit + 2] << bitshift) | (m_pi[digit + 3] >> (64 - bitshift))
    let (z2hi, _) = bits::mul64(z2, ix)
    let (z1hi, z1lo) = bits::mul64(z1, ix)
    let z0lo = z0 * ix
    let (lo, c) = bits::add64(z1lo, z2hi, 0)
    let (mutable hi, _) = bits::add64(z0lo, z1hi, c)
    let lz = bits::leading_zeros64(hi) as uint
    let e = (BIAS - (lz + 1)) as uint64
    hi = (hi << (lz + 1)) | (lo >> (64 - (lz + 1)))
    hi >>= 64 - SHIFT
    hi |= e << SHIFT
    x = math::float64frombits(hi)
    if x > 0.5 {
        x -= 1
    }
    return math::PI * x
}

// Taylor series expansion for cosh(2y) - cos(2x)
function tan_series(z: complex64) -> float {
    const MACHEP = 1.0 / (1 << 53)
    let mutable x = math::abs(2 * z.real())
    let mutable y = math::abs(2 * z.imag())
    x = reduce_pi(x)
    x = x * x
    y = y * y
    let mutable x2 = 1.0
    let mutable y2 = 1.0
    let mutable f = 1.0
    let mutable rn = 0.0
    let mutable d = 0.0
    loop {
        rn += 1
        f *= rn
        rn += 1
        f *= rn
        x2 *= x
        y2 *= y
        let mutable t = y2 + x2
        t /= f
        d += t
        rn += 1
        f *= rn
        rn += 1
        f *= rn
        x2 *= x
        y2 *= y
        t = y2 - x2
        t /= f
        d += t
        if not (math::abs(t / d) > MACHEP) {
            break
        }
    }
    return d
}

// cot returns the cotangent of x.
export function cot(x: complex64) -> complex64 {
    let mutable d = math::cosh(2 * x.imag()) - math::cos(2 * x.real())
    if math::abs(d) < 0.25 {
        d = tan_series(x)
    }
    if d == 0 {
        return inf()
    }
    return complex(math::sin(2 * x.real()) / d, -math::sinh(2 * x.imag()) / d)
}
