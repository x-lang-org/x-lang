// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Software IEEE754 64-bit floating point.
// Only referred to (and thus linked in) by softfloat targets
// and by tests in this directory.

// X 0.0.2 — src/runtime/softfloat64.x
module runtime

import unsafe as _

const MANTBITS64: uint = 52

const EXPBITS64: uint = 11

const BIAS64 = (-1 << (EXPBITS64 - 1)) + 1

const NAN64: uint64 = (((1 << EXPBITS64) - 1) << MANTBITS64) + (1 << (MANTBITS64 - 1))

const INF64: uint64 = ((1 << EXPBITS64) - 1) << MANTBITS64

const NEG64: uint64 = 1 << (EXPBITS64 + MANTBITS64)

const MANTBITS32: uint = 23

const EXPBITS32: uint = 8

const BIAS32 = (-1 << (EXPBITS32 - 1)) + 1

const NAN32: uint32 = (((1 << EXPBITS32) - 1) << MANTBITS32) + (1 << (MANTBITS32 - 1))

const INF32: uint32 = ((1 << EXPBITS32) - 1) << MANTBITS32

const NEG32: uint32 = 1 << (EXPBITS32 + MANTBITS32)

function funpack64(f: uint64) -> (uint64, uint64, integer, boolean, boolean) {
    let mutable sign: uint64 = 0
    let mutable mant: uint64 = 0
    let mutable exp: integer = 0
    let mutable inf: boolean = false
    let mutable nan: boolean = false
    sign = f & (1 << (MANTBITS64 + EXPBITS64))
    mant = f & ((1 << MANTBITS64) - 1)
    exp = ((f >> MANTBITS64) as integer) & ((1 << EXPBITS64) - 1)
    when exp is {
        (1 << EXPBITS64) - 1 => {
            if mant != 0 {
                nan = true
                return (sign, mant, exp, inf, nan)
            }
            inf = true
            return (sign, mant, exp, inf, nan)
        }
        0 => {
            if mant != 0 {
                exp += BIAS64 + 1
                while mant < 1 << MANTBITS64 {
                    mant <<= 1
                    exp -= 1
                }
            }
        }
        _ => {
            mant |= 1 << MANTBITS64
            exp += BIAS64
        }
    }
    return (sign, mant, exp, inf, nan)
}

function funpack32(f: uint32) -> (uint32, uint32, integer, boolean, boolean) {
    let mutable sign: uint32 = 0
    let mutable mant: uint32 = 0
    let mutable exp: integer = 0
    let mutable inf: boolean = false
    let mutable nan: boolean = false
    sign = f & (1 << (MANTBITS32 + EXPBITS32))
    mant = f & ((1 << MANTBITS32) - 1)
    exp = ((f >> MANTBITS32) as integer) & ((1 << EXPBITS32) - 1)
    when exp is {
        (1 << EXPBITS32) - 1 => {
            if mant != 0 {
                nan = true
                return (sign, mant, exp, inf, nan)
            }
            inf = true
            return (sign, mant, exp, inf, nan)
        }
        0 => {
            if mant != 0 {
                exp += BIAS32 + 1
                while mant < 1 << MANTBITS32 {
                    mant <<= 1
                    exp -= 1
                }
            }
        }
        _ => {
            mant |= 1 << MANTBITS32
            exp += BIAS32
        }
    }
    return (sign, mant, exp, inf, nan)
}

function fpack64(sign: uint64, mutable mant: uint64, mutable exp: integer, mutable trunc: uint64) -> uint64 {
    if mant == 0 {
        return sign
    }
    while mant < 1 << MANTBITS64 {
        mant <<= 1
        exp -= 1
    }
    let mant0 = mant
    let exp0 = exp
    let trunc0 = trunc
    while mant >= 4 << MANTBITS64 {
        trunc |= mant & 1
        mant >>= 1
        exp += 1
    }
    if mant >= 2 << MANTBITS64 {
        if mant & 1 != 0 and (trunc != 0 or mant & 2 != 0) {
            mant += 1
            if mant >= 4 << MANTBITS64 {
                mant >>= 1
                exp += 1
            }
        }
        mant >>= 1
        exp += 1
    }
    if exp >= (1 << EXPBITS64) - 1 + BIAS64 {
        return sign ^ INF64
    }
    if exp < BIAS64 + 1 {
        if exp < BIAS64 - (MANTBITS64 as integer) {
            return sign | 0
        }
        (mant, exp, trunc) = (mant0, exp0, trunc0)
        while exp < BIAS64 {
            trunc |= mant & 1
            mant >>= 1
            exp += 1
        }
        if mant & 1 != 0 and (trunc != 0 or mant & 2 != 0) {
            mant += 1
        }
        mant >>= 1
        exp += 1
        if mant < 1 << MANTBITS64 {
            return sign | mant
        }
    }
    return sign | (((exp - BIAS64) as uint64) << MANTBITS64) | (mant & ((1 << MANTBITS64) - 1))
}

function fpack32(sign: uint32, mutable mant: uint32, mutable exp: integer, mutable trunc: uint32) -> uint32 {
    if mant == 0 {
        return sign
    }
    while mant < 1 << MANTBITS32 {
        mant <<= 1
        exp -= 1
    }
    let mant0 = mant
    let exp0 = exp
    let trunc0 = trunc
    while mant >= 4 << MANTBITS32 {
        trunc |= mant & 1
        mant >>= 1
        exp += 1
    }
    if mant >= 2 << MANTBITS32 {
        if mant & 1 != 0 and (trunc != 0 or mant & 2 != 0) {
            mant += 1
            if mant >= 4 << MANTBITS32 {
                mant >>= 1
                exp += 1
            }
        }
        mant >>= 1
        exp += 1
    }
    if exp >= (1 << EXPBITS32) - 1 + BIAS32 {
        return sign ^ INF32
    }
    if exp < BIAS32 + 1 {
        if exp < BIAS32 - (MANTBITS32 as integer) {
            return sign | 0
        }
        (mant, exp, trunc) = (mant0, exp0, trunc0)
        while exp < BIAS32 {
            trunc |= mant & 1
            mant >>= 1
            exp += 1
        }
        if mant & 1 != 0 and (trunc != 0 or mant & 2 != 0) {
            mant += 1
        }
        mant >>= 1
        exp += 1
        if mant < 1 << MANTBITS32 {
            return sign | mant
        }
    }
    return sign | (((exp - BIAS32) as uint32) << MANTBITS32) | (mant & ((1 << MANTBITS32) - 1))
}

//x:linkname fadd64_inner runtime.fadd64
function fadd64_inner(mutable f: uint64, mutable g: uint64) -> uint64 {
    let (mutable fs, mutable fm, mutable fe, fi, fn) = funpack64(f)
    let (mutable gs, mutable gm, mutable ge, gi, gn) = funpack64(g)
    when {
        fn or gn => {
            return NAN64
        }
        fi and gi and fs != gs => {
            return NAN64
        }
        fi => {
            return f
        }
        gi => {
            return g
        }
        fm == 0 and gm == 0 and fs != 0 and gs != 0 => {
            return f
        }
        fm == 0 => {
            if gm == 0 {
                g ^= gs
            }
            return g
        }
        gm == 0 => {
            return f
        }
    }
    if fe < ge or (fe == ge and fm < gm) {
        (f, g, fs, fm, fe, gs, gm, ge) = (g, f, gs, gm, ge, fs, fm, fe)
    }
    let shift = (fe - ge) as uint
    fm <<= 2
    gm <<= 2
    let trunc = gm & ((1 << shift) - 1)
    gm >>= shift
    if fs == gs {
        fm += gm
    } else {
        fm -= gm
        if trunc != 0 {
            fm -= 1
        }
    }
    if fm == 0 {
        fs = 0
    }
    return fpack64(fs, fm, fe - 2, trunc)
}

//x:linkname fsub64_inner runtime.fsub64
function fsub64_inner(f: uint64, g: uint64) -> uint64 {
    return fadd64_inner(f, fneg64(g))
}

function fneg64(f: uint64) -> uint64 {
    return f ^ (1 << (MANTBITS64 + EXPBITS64))
}

//x:linkname fmul64_inner runtime.fmul64
function fmul64_inner(f: uint64, g: uint64) -> uint64 {
    let (fs, fm, fe, fi, fn) = funpack64(f)
    let (gs, gm, ge, gi, gn) = funpack64(g)
    when {
        fn or gn => {
            return NAN64
        }
        fi and gi => {
            return f ^ gs
        }
        fi and gm == 0 | fm == 0 and gi => {
            return NAN64
        }
        fm == 0 => {
            return f ^ gs
        }
        gm == 0 => {
            return g ^ fs
        }
    }
    let (lo, hi) = mullu(fm, gm)
    let shift = MANTBITS64 - 1
    let trunc = lo & ((1 << shift) - 1)
    let mant = (hi << (64 - shift)) | (lo >> shift)
    return fpack64(fs ^ gs, mant, fe + ge - 1, trunc)
}

//x:linkname fdiv64_inner runtime.fdiv64
function fdiv64_inner(f: uint64, g: uint64) -> uint64 {
    let (fs, fm, fe, fi, fn) = funpack64(f)
    let (gs, gm, ge, gi, gn) = funpack64(g)
    when {
        fn or gn => {
            return NAN64
        }
        fi and gi => {
            return NAN64
        }
        not fi and not gi and fm == 0 and gm == 0 => {
            return NAN64
        }
        fi | not gi and gm == 0 => {
            return fs ^ gs ^ INF64
        }
        gi | fm == 0 => {
            return fs ^ gs ^ 0
        }
    }
    (_, _, _, _) = (fi, fn, gi, gn)
    let shift = MANTBITS64 + 2
    let (q, r) = divlu(fm >> (64 - shift), fm << shift, gm)
    return fpack64(fs ^ gs, q, fe - ge - 2, r)
}

//x:linkname f64to32_inner runtime.f64to32
function f64to32_inner(f: uint64) -> uint32 {
    let (fs, fm, fe, fi, fn) = funpack64(f)
    if fn {
        return NAN32
    }
    let fs32 = (fs >> 32) as uint32
    if fi {
        return fs32 ^ INF32
    }
    const D = MANTBITS64 - MANTBITS32 - 1
    return fpack32(fs32, (fm >> D) as uint32, fe - 1, (fm & ((1 << D) - 1)) as uint32)
}

//x:linkname f32to64_inner runtime.f32to64
function f32to64_inner(f: uint32) -> uint64 {
    const D = MANTBITS64 - MANTBITS32
    let (fs, fm, fe, fi, fn) = funpack32(f)
    if fn {
        return NAN64
    }
    let fs64 = (fs as uint64) << 32
    if fi {
        return fs64 ^ INF64
    }
    return fpack64(fs64, (fm as uint64) << D, fe, 0)
}

//x:linkname fcmp64_inner runtime.fcmp64
function fcmp64_inner(f: uint64, g: uint64) -> (int32, boolean) {
    let (fs, fm, _, fi, fn) = funpack64(f)
    let (gs, gm, _, gi, gn) = funpack64(g)
    when {
        fn | gn => {
            return (0, true)
        }
        not fi and not gi and fm == 0 and gm == 0 => {
            return (0, false)
        }
        fs > gs => {
            return (-1, false)
        }
        fs < gs => {
            return (+1, false)
        }
        fs == 0 and f < g | fs != 0 and f > g => {
            return (-1, false)
        }
        fs == 0 and f > g | fs != 0 and f < g => {
            return (+1, false)
        }
    }
    return (0, false)
}

//x:linkname f64toint_inner runtime.f64toint
function f64toint_inner(f: uint64) -> (int64, boolean) {
    let mutable val: int64 = 0
    let (fs, mutable fm, mutable fe, fi, fn) = funpack64(f)
    when {
        fi | fn => {
            return (0, false)
        }
        fe < -1 => {
            return (0, false)
        }
        fe > 63 => {
            if fs != 0 and fm == 0 {
                return (-1 << 63, true)
            }
            if fs != 0 {
                return (0, false)
            }
            return (0, false)
        }
    }
    while fe > MANTBITS64 as integer {
        fe -= 1
        fm <<= 1
    }
    while fe < MANTBITS64 as integer {
        fe += 1
        fm >>= 1
    }
    val = fm as int64
    if fs != 0 {
        val = -val
    }
    return (val, true)
}

//x:linkname fintto64_inner runtime.fintto64
function fintto64_inner(val: int64) -> uint64 {
    let fs = (val as uint64) & (1 << 63)
    let mutable mant = val as uint64
    if fs != 0 {
        mant = -mant
    }
    return fpack64(fs, mant, MANTBITS64 as integer, 0)
}

function fintto32(val: int64) -> uint32 {
    let fs = (val as uint64) & (1 << 63)
    let mutable mant = val as uint64
    if fs != 0 {
        mant = -mant
    }
    let mutable exp = MANTBITS32 as integer
    let mutable trunc: uint32 = 0
    while mant >= 1 << 32 {
        trunc |= (mant as uint32) & 1
        mant >>= 1
        exp += 1
    }
    return fpack32((fs >> 32) as uint32, mant as uint32, exp, trunc)
}

// 64x64 -> 128 multiply.
// adapted from hacker's delight.
function mullu(u: uint64, v: uint64) -> (uint64, uint64) {
    const S = 32
    const MASK = (1 << S) - 1
    let u0 = u & MASK
    let u1 = u >> S
    let v0 = v & MASK
    let v1 = v >> S
    let w0 = u0 * v0
    let t = u1 * v0 + (w0 >> S)
    let mutable w1 = t & MASK
    let w2 = t >> S
    w1 += u0 * v1
    return (u * v, u1 * v1 + w2 + (w1 >> S))
}

// 128/64 -> 64 quotient, 64 remainder.
// adapted from hacker's delight
function divlu(u1: uint64, u0: uint64, mutable v: uint64) -> (uint64, uint64) {
    const B = 1 << 32
    if u1 >= v {
        return ((1 << 64) - 1, (1 << 64) - 1)
    }
    let mutable s = 0 as uint
    while v & (1 << 63) == 0 {
        s += 1
        v <<= 1
    }
    let vn1 = v >> 32
    let vn0 = v & ((1 << 32) - 1)
    let un32 = (u1 << s) | (u0 >> (64 - s))
    let un10 = u0 << s
    let un1 = un10 >> 32
    let un0 = un10 & ((1 << 32) - 1)
    let mutable q1 = un32 / vn1
    let mutable rhat = un32 - q1 * vn1
    label 'again1:
    if q1 >= B or q1 * vn0 > B * rhat + un1 {
        q1 -= 1
        rhat += vn1
        if rhat < B {
            jump 'again1
        }
    }
    let un21 = un32 * B + un1 - q1 * v
    let mutable q0 = un21 / vn1
    rhat = un21 - q0 * vn1
    label 'again2:
    if q0 >= B or q0 * vn0 > B * rhat + un0 {
        q0 -= 1
        rhat += vn1
        if rhat < B {
            jump 'again2
        }
    }
    return (q1 * B + q0, (un21 * B + un0 - q0 * v) >> s)
}

function fadd32(x: uint32, y: uint32) -> uint32 {
    return f64to32_inner(fadd64_inner(f32to64_inner(x), f32to64_inner(y)))
}

function fmul32(x: uint32, y: uint32) -> uint32 {
    return f64to32_inner(fmul64_inner(f32to64_inner(x), f32to64_inner(y)))
}

function fdiv32(x: uint32, y: uint32) -> uint32 {
    return f64to32_inner(fdiv64_inner(f32to64_inner(x), f32to64_inner(y)))
}

function feq32(x: uint32, y: uint32) -> boolean {
    let (cmp, nan) = fcmp64_inner(f32to64_inner(x), f32to64_inner(y))
    return cmp == 0 and not nan
}

function fgt32(x: uint32, y: uint32) -> boolean {
    let (cmp, nan) = fcmp64_inner(f32to64_inner(x), f32to64_inner(y))
    return cmp >= 1 and not nan
}

function fge32(x: uint32, y: uint32) -> boolean {
    let (cmp, nan) = fcmp64_inner(f32to64_inner(x), f32to64_inner(y))
    return cmp >= 0 and not nan
}

function feq64(x: uint64, y: uint64) -> boolean {
    let (cmp, nan) = fcmp64_inner(x, y)
    return cmp == 0 and not nan
}

function fgt64(x: uint64, y: uint64) -> boolean {
    let (cmp, nan) = fcmp64_inner(x, y)
    return cmp >= 1 and not nan
}

function fge64(x: uint64, y: uint64) -> boolean {
    let (cmp, nan) = fcmp64_inner(x, y)
    return cmp >= 0 and not nan
}

function fint32to32(x: int32) -> uint32 {
    return fintto32(x as int64)
}

function fint32to64(x: int32) -> uint64 {
    return fintto64_inner(x as int64)
}

function fint64to32(x: int64) -> uint32 {
    return fintto32(x)
}

function fint64to64(x: int64) -> uint64 {
    return fintto64_inner(x)
}

function f32toint32(x: uint32) -> int32 {
    let (val, _) = f64toint_inner(f32to64_inner(x))
    return val as int32
}

function f32toint64(x: uint32) -> int64 {
    let (val, _) = f64toint_inner(f32to64_inner(x))
    return val
}

function f64toint32(x: uint64) -> int32 {
    let (val, _) = f64toint_inner(x)
    return val as int32
}

function f64toint64(x: uint64) -> int64 {
    let (val, _) = f64toint_inner(x)
    return val
}

function f64touint64(x: uint64) -> uint64 {
    let m: uint64 = 0x43e0000000000000
    if fgt64(m, x) {
        return f64toint64(x) as uint64
    }
    let y = fadd64_inner(x, -m)
    let z = f64toint64(y) as uint64
    return z | (1 << 63)
}

function f32touint64(x: uint32) -> uint64 {
    let m: uint32 = 0x5f000000
    if fgt32(m, x) {
        return f32toint64(x) as uint64
    }
    let y = fadd32(x, -m)
    let z = f32toint64(y) as uint64
    return z | (1 << 63)
}

function fuint64to64(x: uint64) -> uint64 {
    if x as int64 >= 0 {
        return fint64to64(x as int64)
    }
    let y = x & 1
    let mutable z = x >> 1
    z = z | y
    let r = fint64to64(z as int64)
    return fadd64_inner(r, r)
}

function fuint64to32(x: uint64) -> uint32 {
    if x as int64 >= 0 {
        return fint64to32(x as int64)
    }
    let y = x & 1
    let mutable z = x >> 1
    z = z | y
    let r = fint64to32(z as int64)
    return fadd32(r, r)
}
