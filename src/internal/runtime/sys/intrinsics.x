// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/runtime/sys/intrinsics.go
module sys

import unsafe as _

//go:linkname de_bruijn32tab internal/runtime/sys.deBruijn32tab
let de_bruijn32tab = ([byte; 32]) { 0, 1, 28, 2, 29, 14, 24, 3, 30, 22, 20, 15, 25, 17, 4, 8, 31, 27, 13, 23, 21, 19, 16, 7, 26, 12, 18, 6, 11, 5, 10, 9 }

const DE_BRUIJN32 = 0x077CB531

//go:linkname de_bruijn64tab internal/runtime/sys.deBruijn64tab
let de_bruijn64tab = ([byte; 64]) { 0, 1, 56, 2, 57, 49, 28, 3, 61, 58, 42, 50, 38, 29, 17, 4, 62, 47, 59, 36, 45, 43, 51, 22, 53, 39, 33, 30, 24, 18, 12, 5, 63, 55, 48, 27, 60, 41, 37, 16, 46, 35, 44, 21, 52, 32, 23, 11, 54, 26, 40, 15, 34, 20, 31, 10, 25, 14, 19, 9, 13, 8, 7, 6 }

const DE_BRUIJN64 = 0x03f79d71b4ca8b09

const NTZ8TAB = "" + "\x08\x00\x01\x00\x02\x00\x01\x00\x03\x00\x01\x00\x02\x00\x01\x00" + "\x04\x00\x01\x00\x02\x00\x01\x00\x03\x00\x01\x00\x02\x00\x01\x00" + "\x05\x00\x01\x00\x02\x00\x01\x00\x03\x00\x01\x00\x02\x00\x01\x00" + "\x04\x00\x01\x00\x02\x00\x01\x00\x03\x00\x01\x00\x02\x00\x01\x00" + "\x06\x00\x01\x00\x02\x00\x01\x00\x03\x00\x01\x00\x02\x00\x01\x00" + "\x04\x00\x01\x00\x02\x00\x01\x00\x03\x00\x01\x00\x02\x00\x01\x00" + "\x05\x00\x01\x00\x02\x00\x01\x00\x03\x00\x01\x00\x02\x00\x01\x00" + "\x04\x00\x01\x00\x02\x00\x01\x00\x03\x00\x01\x00\x02\x00\x01\x00" + "\x07\x00\x01\x00\x02\x00\x01\x00\x03\x00\x01\x00\x02\x00\x01\x00" + "\x04\x00\x01\x00\x02\x00\x01\x00\x03\x00\x01\x00\x02\x00\x01\x00" + "\x05\x00\x01\x00\x02\x00\x01\x00\x03\x00\x01\x00\x02\x00\x01\x00" + "\x04\x00\x01\x00\x02\x00\x01\x00\x03\x00\x01\x00\x02\x00\x01\x00" + "\x06\x00\x01\x00\x02\x00\x01\x00\x03\x00\x01\x00\x02\x00\x01\x00" + "\x04\x00\x01\x00\x02\x00\x01\x00\x03\x00\x01\x00\x02\x00\x01\x00" + "\x05\x00\x01\x00\x02\x00\x01\x00\x03\x00\x01\x00\x02\x00\x01\x00" + "\x04\x00\x01\x00\x02\x00\x01\x00\x03\x00\x01\x00\x02\x00\x01\x00"

//go:linkname trailing_zeros32 internal/runtime/sys.TrailingZeros32
// trailing_zeros32 returns the number of trailing zero bits in x; the result is 32 for x == 0.
export function trailing_zeros32(x: uint32) -> integer {
    if x == 0 {
        return 32
    }
    return de_bruijn32tab[((x & -x) * DE_BRUIJN32) >> (32 - 5)] as integer
}

//go:linkname trailing_zeros64 internal/runtime/sys.TrailingZeros64
// trailing_zeros64 returns the number of trailing zero bits in x; the result is 64 for x == 0.
export function trailing_zeros64(x: uint64) -> integer {
    if x == 0 {
        return 64
    }
    return de_bruijn64tab[((x & -x) * DE_BRUIJN64) >> (64 - 6)] as integer
}

//go:linkname trailing_zeros8 internal/runtime/sys.TrailingZeros8
// trailing_zeros8 returns the number of trailing zero bits in x; the result is 8 for x == 0.
export function trailing_zeros8(x: uint8) -> integer {
    return NTZ8TAB[x] as integer
}

const LEN8TAB = "" + "\x00\x01\x02\x02\x03\x03\x03\x03\x04\x04\x04\x04\x04\x04\x04\x04" + "\x05\x05\x05\x05\x05\x05\x05\x05\x05\x05\x05\x05\x05\x05\x05\x05" + "\x06\x06\x06\x06\x06\x06\x06\x06\x06\x06\x06\x06\x06\x06\x06\x06" + "\x06\x06\x06\x06\x06\x06\x06\x06\x06\x06\x06\x06\x06\x06\x06\x06" + "\x07\x07\x07\x07\x07\x07\x07\x07\x07\x07\x07\x07\x07\x07\x07\x07" + "\x07\x07\x07\x07\x07\x07\x07\x07\x07\x07\x07\x07\x07\x07\x07\x07" + "\x07\x07\x07\x07\x07\x07\x07\x07\x07\x07\x07\x07\x07\x07\x07\x07" + "\x07\x07\x07\x07\x07\x07\x07\x07\x07\x07\x07\x07\x07\x07\x07\x07" + "\x08\x08\x08\x08\x08\x08\x08\x08\x08\x08\x08\x08\x08\x08\x08\x08" + "\x08\x08\x08\x08\x08\x08\x08\x08\x08\x08\x08\x08\x08\x08\x08\x08" + "\x08\x08\x08\x08\x08\x08\x08\x08\x08\x08\x08\x08\x08\x08\x08\x08" + "\x08\x08\x08\x08\x08\x08\x08\x08\x08\x08\x08\x08\x08\x08\x08\x08" + "\x08\x08\x08\x08\x08\x08\x08\x08\x08\x08\x08\x08\x08\x08\x08\x08" + "\x08\x08\x08\x08\x08\x08\x08\x08\x08\x08\x08\x08\x08\x08\x08\x08" + "\x08\x08\x08\x08\x08\x08\x08\x08\x08\x08\x08\x08\x08\x08\x08\x08" + "\x08\x08\x08\x08\x08\x08\x08\x08\x08\x08\x08\x08\x08\x08\x08\x08"

//go:linkname len64 internal/runtime/sys.Len64
// len64 returns the minimum number of bits required to represent x; the result is 0 for x == 0.
// nosplit because this is used in src/runtime/histogram.go, which make run in sensitive contexts.
//go:nosplit
export function len64(mutable x: uint64) -> integer {
    let mutable n: integer = 0
    if x >= 1 << 32 {
        x >>= 32
        n = 32
    }
    if x >= 1 << 16 {
        x >>= 16
        n += 16
    }
    if x >= 1 << 8 {
        x >>= 8
        n += 8
    }
    return n + (LEN8TAB[x as uint8] as integer)
}

const M0 = 0x5555555555555555

const M1 = 0x3333333333333333

const M2 = 0x0f0f0f0f0f0f0f0f

//go:linkname ones_count64 internal/runtime/sys.OnesCount64
// ones_count64 returns the number of one bits ("population count") in x.
export function ones_count64(mutable x: uint64) -> integer {
    // Implementation: Parallel summing of adjacent bits.
    // See "Hacker's Delight", Chap. 5: Counting Bits.
    // The following pattern shows the general approach:
    // x = x>>1&(m0&m) + x&(m0&m)
    // x = x>>2&(m1&m) + x&(m1&m)
    // x = x>>4&(m2&m) + x&(m2&m)
    // x = x>>8&(m3&m) + x&(m3&m)
    // x = x>>16&(m4&m) + x&(m4&m)
    // x = x>>32&(m5&m) + x&(m5&m)
    // return int(x)
    // Masking (& operations) can be left away when there's no
    // danger that a field's sum will carry over into the next
    // field: Since the result cannot be > 64, 8 bits is enough
    // and we can ignore the masks for the shifts by 8 and up.
    // Per "Hacker's Delight", the first line can be simplified
    // more, but it saves at best one instruction, so we leave
    // it alone for clarity.
    const M = (1 << 64) - 1
    x = ((x >> 1) & (M0 & M)) + (x & (M0 & M))
    x = ((x >> 2) & (M1 & M)) + (x & (M1 & M))
    x = ((x >> 4) + x) & (M2 & M)
    x += x >> 8
    x += x >> 16
    x += x >> 32
    return (x as integer) & ((1 << 7) - 1)
}

//go:linkname leading_zeros64 internal/runtime/sys.LeadingZeros64
// leading_zeros64 returns the number of leading zero bits in x; the result is 64 for x == 0.
export function leading_zeros64(x: uint64) -> integer {
    return 64 - len64(x)
}

//go:linkname leading_zeros8 internal/runtime/sys.LeadingZeros8
// leading_zeros8 returns the number of leading zero bits in x; the result is 8 for x == 0.
export function leading_zeros8(x: uint8) -> integer {
    return 8 - len8(x)
}

//go:linkname len8 internal/runtime/sys.Len8
// len8 returns the minimum number of bits required to represent x; the result is 0 for x == 0.
export function len8(x: uint8) -> integer {
    return LEN8TAB[x] as integer
}

//go:linkname bswap64 internal/runtime/sys.Bswap64
// bswap64 returns its input with byte order reversed
// 0x0102030405060708 -> 0x0807060504030201
export function bswap64(mutable x: uint64) -> uint64 {
    let c8 = 0x00ff00ff00ff00ff as uint64
    let mutable a = (x >> 8) & c8
    let mutable b = (x & c8) << 8
    x = a | b
    let c16 = 0x0000ffff0000ffff as uint64
    a = (x >> 16) & c16
    b = (x & c16) << 16
    x = a | b
    let c32 = 0x00000000ffffffff as uint64
    a = (x >> 32) & c32
    b = (x & c32) << 32
    x = a | b
    return x
}

//go:linkname bswap32 internal/runtime/sys.Bswap32
// bswap32 returns its input with byte order reversed
// 0x01020304 -> 0x04030201
export function bswap32(mutable x: uint32) -> uint32 {
    let c8 = 0x00ff00ff as uint32
    let mutable a = (x >> 8) & c8
    let mutable b = (x & c8) << 8
    x = a | b
    let c16 = 0x0000ffff as uint32
    a = (x >> 16) & c16
    b = (x & c16) << 16
    x = a | b
    return x
}

//go:linkname prefetch internal/runtime/sys.Prefetch
// prefetch prefetches data from memory addr to cache
// AMD64: Produce PREFETCHT0 instruction
// ARM64: Produce PRFM instruction with PLDL1KEEP option
export function prefetch(addr: uintptr) {
}

//go:linkname prefetch_streamed internal/runtime/sys.PrefetchStreamed
// prefetch_streamed prefetches data from memory addr, with a hint that this data is being streamed.
// That is, it is likely to be accessed very soon, but only once. If possible, this will avoid polluting the cache.
// AMD64: Produce PREFETCHNTA instruction
// ARM64: Produce PRFM instruction with PLDL1STRM option
export function prefetch_streamed(addr: uintptr) {
}

//go:linkname get_caller_pc internal/runtime/sys.GetCallerPC
export extern function get_caller_pc() -> uintptr

//go:linkname get_caller_sp internal/runtime/sys.GetCallerSP
export extern function get_caller_sp() -> uintptr

//go:linkname get_closure_ptr internal/runtime/sys.GetClosurePtr
// get_closure_ptr returns the pointer to the current closure.
// GetClosurePtr can only be used in an assignment statement
// at the entry of a function. Moreover, go:nosplit directive
// must be specified at the declaration of caller function,
// so that the function prolog does not clobber the closure register.
// for example:
// //go:nosplit
// func f(arg1, arg2, arg3 int) {
// dx := GetClosurePtr()
// }
// The compiler rewrites calls to this function into instructions that fetch the
// pointer from a well-known register (DX on x86 architecture, etc.) directly.
// WARNING: PGO-based devirtualization cannot detect that caller of
// GetClosurePtr requires closure context, and thus must maintain a list of
// these functions, which is in
// cmd/compile/internal/devirtualize/pgo.maybeDevirtualizeFunctionCall.
export extern function get_closure_ptr() -> uintptr
