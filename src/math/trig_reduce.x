// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/math/trig_reduce.x
module math

import math.bits
import unsafe as _

// REDUCE_THRESHOLD_inner is the maximum value of x where the reduction using Pi/4
// in 3 float64 parts still gives accurate results. This threshold
// is set by y*C being representable as a float64 without error
// where y is given by y = floor(x * (4 / Pi)) and C is the leading partial
// terms of 4/Pi. Since the leading terms (PI4A and PI4B in sin.go) have 30
// and 32 trailing zero bits, y should have less than 30 significant bits.
// y < 1<<30  -> floor(x*4/Pi) < 1<<30 -> x < (1<<30 - 1) * Pi/4
// So, conservatively we can take x < 1<<29.
// Above this threshold Payne-Hanek range reduction must be used.
const REDUCE_THRESHOLD_inner = 1 << 29

//x:linkname trig_reduce_inner math.trigReduce
// trig_reduce_inner implements Payne-Hanek range reduction by Pi/4
// for x > 0. It returns the integer part mod 8 (j) and
// the fractional part (z) of x / (Pi/4).
// The implementation is based on:
// "ARGUMENT REDUCTION FOR HUGE ARGUMENTS: Good to the Last Bit"
// K. C. Ng et al, March 24, 1992
// The simulated multi-precision calculation of x*B uses 64-bit integer arithmetic.
function trig_reduce_inner(x: float) -> (uint64, float) {
    let mutable j: uint64 = 0
    let mutable z: float = 0.0
    const PI4 = PI / 4
    if x < PI4 {
        return (0, x)
    }
    let mutable ix = float64bits(x)
    let exp = (((ix >> SHIFT) & MASK) as integer) - BIAS - SHIFT
    ix &= ~((MASK << SHIFT) as uint64)
    ix |= 1 << SHIFT
    let digit = ((exp + 61) as uint) / 64
    let bitshift = ((exp + 61) as uint) % 64
    let z0 = (m_pi4[digit] << bitshift) | (m_pi4[digit + 1] >> (64 - bitshift))
    let z1 = (m_pi4[digit + 1] << bitshift) | (m_pi4[digit + 2] >> (64 - bitshift))
    let z2 = (m_pi4[digit + 2] << bitshift) | (m_pi4[digit + 3] >> (64 - bitshift))
    let (z2hi, _) = bits::mul64(z2, ix)
    let (z1hi, z1lo) = bits::mul64(z1, ix)
    let z0lo = z0 * ix
    let (lo, c) = bits::add64(z1lo, z2hi, 0)
    let (mutable hi, _) = bits::add64(z0lo, z1hi, c)
    j = hi >> 61
    hi = (hi << 3) | (lo >> 61)
    let lz = bits::leading_zeros64(hi) as uint
    let e = (BIAS - (lz + 1)) as uint64
    hi = (hi << (lz + 1)) | (lo >> (64 - (lz + 1)))
    hi >>= 64 - SHIFT
    hi |= e << SHIFT
    z = float64frombits(hi)
    if j & 1 == 1 {
        j += 1
        j &= 7
        z -= 1
    }
    return (j, z * PI4)
}

//x:linkname m_pi4 math.mPi4
// m_pi4 is the binary digits of 4/pi as a uint64 array,
// that is, 4/pi = Sum mPi4[i]*2^(-64*i)
// 19 64-bit digits and the leading one bit give 1217 bits
// of precision to handle the largest possible float64 exponent.
let m_pi4 = ([uint64; 20]) { 0x0000000000000001, 0x45f306dc9c882a53, 0xf84eafa3ea69bb81, 0xb6c52b3278872083, 0xfca2c757bd778ac3, 0x6e48dc74849ba5c0, 0x0c925dd413a32439, 0xfc3bd63962534e7d, 0xd1046bea5d768909, 0xd338e04d68befc82, 0x7323ac7306a673e9, 0x3908bf177bf25076, 0x3ff12fffbc0b301f, 0xde5e2316b414da3e, 0xda6cfd9e4f96136e, 0x9e8c7ecd3cbfd45a, 0xea4f758fd7cbe2f6, 0x7a0e73ef14a525d4, 0xd7f6bf623f1aba10, 0xac06608df8f6d757 }
