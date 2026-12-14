// Inferno's libkern/vlrt-arm.c
// https://bitbucket.org/inferno-os/inferno-os/src/master/libkern/vlrt-arm.c
//
//         Copyright © 1994-1999 Lucent Technologies Inc. All rights reserved.
//         Revisions Copyright © 2000-2007 Vita Nuova Holdings Limited (www.vitanuova.com).  All rights reserved.
//         Portions Copyright 2009 The Go Authors. All rights reserved.
//
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in
// all copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT.  IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
// THE SOFTWARE.
//go:build arm || 386 || mips || mipsle

// Translated from go1.27.5 src/runtime/vlrt.go
module runtime

import unsafe

const SIGN32 = 1 << (32 - 1)

const SIGN64 = 1 << (64 - 1)

function float64toint64(d: float) -> uint64 {
    let mutable y: uint64 = 0
    d2v(&y, d)
    return y
}

function float64touint64(d: float) -> uint64 {
    let mutable y: uint64 = 0
    d2v(&y, d)
    return y
}

function int64tofloat64(y: int64) -> float {
    if y < 0 {
        return -uint64tofloat64(-(y as uint64))
    }
    return uint64tofloat64(y as uint64)
}

function uint64tofloat64(y: uint64) -> float {
    let hi = (y >> 32) as uint32 as float
    let lo = y as uint32 as float
    let d = hi * (1 << 32) + lo
    return d
}

function int64tofloat32(y: int64) -> float32 {
    if y < 0 {
        return -uint64tofloat32(-(y as uint64))
    }
    return uint64tofloat32(y as uint64)
}

function uint64tofloat32(y: uint64) -> float32 {
    let top = (y >> 46) as uint32
    let mutable mid = ((y >> 23) & ((1 << 23) - 1)) as uint32
    let bot = (y & ((1 << 23) - 1)) as uint32
    if top == 0 {
        return (mid as float32) * (1 << 23) + (bot as float32)
    }
    if bot != 0 {
        mid |= 1
    }
    return (top as float32) * (1 << 46) + (mid as float32) * (1 << 23)
}

//go:linkname d2v runtime._d2v
function d2v(mutable y: &uint64, mutable d: float) {
    let x = *((&d) as unsafe::Pointer as &uint64)
    let xhi = (((x >> 32) as uint32) & 0xfffff) | 0x100000
    let xlo = x as uint32
    let sh = 1075 - ((((x >> 52) as uint32) & 0x7ff) as int32)
    let mutable ylo: uint32 = 0
    let mutable yhi: uint32 = 0
    if sh >= 0 {
        let sh = sh as uint32
        if sh < 32 {
            if sh == 0 {
                ylo = xlo
                yhi = xhi
            } else {
                ylo = (xlo >> sh) | (xhi << (32 - sh))
                yhi = xhi >> sh
            }
        } else {
            if sh == 32 {
                ylo = xhi
            } else if sh < 64 {
                ylo = xhi >> (sh - 32)
            }
        }
    } else {
        let sh = (-sh) as uint32
        if sh <= 11 {
            ylo = xlo << sh
            yhi = (xhi << sh) | (xlo >> (32 - sh))
        } else {
            yhi = d as uint32
        }
    }
    if x & SIGN64 != 0 {
        if ylo != 0 {
            ylo = -ylo
            yhi = ~yhi
        } else {
            yhi = -yhi
        }
    }
    *y = ((yhi as uint64) << 32) | (ylo as uint64)
}

function uint64div(n: uint64, d: uint64) -> uint64 {
    if (n >> 32) as uint32 == 0 and (d >> 32) as uint32 == 0 {
        if d as uint32 == 0 {
            panicdivide()
        }
        return ((n as uint32) / (d as uint32)) as uint64
    }
    let (q, _) = dodiv(n, d)
    return q
}

function uint64mod(n: uint64, d: uint64) -> uint64 {
    if (n >> 32) as uint32 == 0 and (d >> 32) as uint32 == 0 {
        if d as uint32 == 0 {
            panicdivide()
        }
        return ((n as uint32) % (d as uint32)) as uint64
    }
    let (_, r) = dodiv(n, d)
    return r
}

function int64div(mutable n: int64, mutable d: int64) -> int64 {
    if n as int32 as int64 == n and d as int32 as int64 == d {
        if n as int32 == -0x80000000 and d as int32 == -1 {
            return 0x80000000
        }
        if d as int32 == 0 {
            panicdivide()
        }
        return ((n as int32) / (d as int32)) as int64
    }
    let nneg = n < 0
    let dneg = d < 0
    if nneg {
        n = -n
    }
    if dneg {
        d = -d
    }
    let (uq, _) = dodiv(n as uint64, d as uint64)
    let mutable q = uq as int64
    if nneg != dneg {
        q = -q
    }
    return q
}

//go:nosplit
function int64mod(mutable n: int64, mutable d: int64) -> int64 {
    if n as int32 as int64 == n and d as int32 as int64 == d {
        if d as int32 == 0 {
            panicdivide()
        }
        return ((n as int32) % (d as int32)) as int64
    }
    let nneg = n < 0
    if nneg {
        n = -n
    }
    if d < 0 {
        d = -d
    }
    let (_, ur) = dodiv(n as uint64, d as uint64)
    let mutable r = ur as int64
    if nneg {
        r = -r
    }
    return r
}

//go:linkname mul64by32 runtime._mul64by32
//go:noescape
extern function mul64by32(lo64: &uint64, a: uint64, b: uint32) -> uint32

//go:linkname div64by32 runtime._div64by32
//go:noescape
extern function div64by32(a: uint64, b: uint32, r: &uint32) -> uint32

//go:nosplit
function dodiv(mutable n: uint64, d: uint64) -> (uint64, uint64) {
    if GOARCH == "arm" {
        return slowdodiv(n, d)
    }
    if GOARCH == "mips" or GOARCH == "mipsle" {
        return slowdodiv(n, d)
    }
    if d > n {
        return (0, n)
    }
    if (d >> 32) as uint32 != 0 {
        let t = ((n >> 32) as uint32) / ((d >> 32) as uint32)
        let mutable lo64: uint64 = 0
        let hi32 = mul64by32(&lo64, d, t)
        if hi32 != 0 or lo64 > n {
            return slowdodiv(n, d)
        }
        return (t as uint64, n - lo64)
    }
    let mutable qhi: uint32 = 0
    if (n >> 32) as uint32 >= d as uint32 {
        if d as uint32 == 0 {
            panicdivide()
        }
        qhi = ((n >> 32) as uint32) / (d as uint32)
        n -= (((d as uint32) * qhi) as uint64) << 32
    } else {
        qhi = 0
    }
    let mutable rlo: uint32 = 0
    let qlo = div64by32(n, d as uint32, &rlo)
    return (((qhi as uint64) << 32) + (qlo as uint64), rlo as uint64)
}

//go:nosplit
function slowdodiv(mutable n: uint64, mutable d: uint64) -> (uint64, uint64) {
    let mutable q: uint64 = 0
    if d == 0 {
        panicdivide()
    }
    let mutable capn = n
    if n >= SIGN64 {
        capn = SIGN64
    }
    let mutable i = 0
    while d < capn {
        d <<= 1
        i += 1
    }
    while i >= 0 {
        q <<= 1
        if n >= d {
            n -= d
            q |= 1
        }
        d >>= 1
        i -= 1
    }
    return (q, n)
}

//go:linkname control_word64 runtime.controlWord64
let control_word64: uint16 = 0x3f + (2 << 8) + (0 << 10)

//go:linkname control_word64trunc runtime.controlWord64trunc
let control_word64trunc: uint16 = 0x3f + (2 << 8) + (3 << 10)
