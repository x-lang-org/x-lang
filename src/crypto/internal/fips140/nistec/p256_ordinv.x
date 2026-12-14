// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/nistec/p256_ordinv.go
module nistec

import math.bits
import unsafe as _

//go:linkname p256_ord_inverse crypto/internal/fips140/nistec.P256OrdInverse
// p256_ord_inverse sets k to the inverse of k modulo ord(G). k is encoded as four
// uint64 limbs in little-endian order, and must be reduced. If k is zero, the
// result is zero.
export function p256_ord_inverse(k: &[uint64; 4]) {
    let _1 = &P256OrdMontElement::zero()
    let _11 = &P256OrdMontElement::zero()
    let _101 = &P256OrdMontElement::zero()
    let _111 = &P256OrdMontElement::zero()
    let _1111 = &P256OrdMontElement::zero()
    let _10101 = &P256OrdMontElement::zero()
    let _101111 = &P256OrdMontElement::zero()
    let x = &P256OrdMontElement::zero()
    let t = &P256OrdMontElement::zero()
    let j = k as &P256OrdElement
    p256_ord_to_montgomery(_1, j)
    p256_ord_sqr(x, _1, 1)
    p256_ord_mul(_11, x, _1)
    p256_ord_mul(_101, x, _11)
    p256_ord_mul(_111, x, _101)
    p256_ord_sqr(x, _101, 1)
    p256_ord_mul(_1111, _101, x)
    p256_ord_sqr(t, x, 1)
    p256_ord_mul(_10101, t, _1)
    p256_ord_sqr(x, _10101, 1)
    p256_ord_mul(_101111, _101, x)
    p256_ord_mul(x, _10101, x)
    p256_ord_sqr(t, x, 2)
    p256_ord_mul(t, t, _11)
    p256_ord_sqr(x, t, 8)
    p256_ord_mul(x, x, t)
    p256_ord_sqr(t, x, 16)
    p256_ord_mul(t, t, x)
    p256_ord_sqr(x, t, 64)
    p256_ord_mul(x, x, t)
    p256_ord_sqr(x, x, 32)
    p256_ord_mul(x, x, t)
    let sqrs = [6, 5, 4, 5, 5, 4, 3, 3, 5, 9, 6, 2, 5, 6, 5, 4, 5, 5, 3, 10, 2, 5, 5, 3, 7, 6]
    let muls: [&P256OrdMontElement] = [
        _101111, _111, _11, _1111, _10101, _101, _101, _101, _111, _101111, _1111, _1, _1, _1111,
        _111, _111, _111, _101, _11, _101111, _11, _11, _11, _1, _10101, _1111
    ]
    for (i, s) in sqrs {
        p256_ord_sqr(x, x, s)
        p256_ord_mul(x, x, muls[i])
    }
    p256_ord_from_montgomery(j, x)
}

// P256OrdMontElement is a scalar field element in the Montgomery domain, as
// four uint64 limbs in little-endian order. It must be strictly less than
// ord(G) and in Montgomery form (with R 2²⁵⁶).
type P256OrdMontElement = [uint64; 4]

//go:linkname p256_ord_mul crypto/internal/fips140/nistec.p256OrdMul
// p256_ord_mul multiplies two field elements in the Montgomery domain.
function p256_ord_mul(mutable out1: &P256OrdMontElement, arg1: &P256OrdMontElement, arg2: &P256OrdMontElement) {
    let x1 = arg1[1]
    let x2 = arg1[2]
    let x3 = arg1[3]
    let x4 = arg1[0]
    let (x6, x5) = bits::mul64(x4, arg2[3])
    let (x8, x7) = bits::mul64(x4, arg2[2])
    let (x10, x9) = bits::mul64(x4, arg2[1])
    let (x12, x11) = bits::mul64(x4, arg2[0])
    let (x13, x14) = bits::add64(x12, x9, 0)
    let (x15, x16) = bits::add64(x10, x7, x14)
    let (x17, x18) = bits::add64(x8, x5, x16)
    let x19 = x18 + x6
    let (_, x20) = bits::mul64(x11, 0xccd1c8aaee00bc4f)
    let (x22, b22) = bits::sub64(0, x20 << 32, 0)
    let x23 = x20 - (x20 >> 32) - b22
    let (x24, b24) = bits::sub64(0, x20, 0)
    let x25 = x20 - b24
    let (x27, x26) = bits::mul64(x20, 0xbce6faada7179e84)
    let (x29, x28) = bits::mul64(x20, 0xf3b9cac2fc632551)
    let (x30, x31) = bits::add64(x29, x26, 0)
    let (x32, x33) = bits::add64(x27, x24, x31)
    let (x34, x35) = bits::add64(x25, x22, x33)
    let x36 = x35 + x23
    let (_, x38) = bits::add64(x11, x28, 0)
    let (x39, x40) = bits::add64(x13, x30, x38)
    let (x41, x42) = bits::add64(x15, x32, x40)
    let (x43, x44) = bits::add64(x17, x34, x42)
    let (x45, x46) = bits::add64(x19, x36, x44)
    let (x48, x47) = bits::mul64(x1, arg2[3])
    let (x50, x49) = bits::mul64(x1, arg2[2])
    let (x52, x51) = bits::mul64(x1, arg2[1])
    let (x54, x53) = bits::mul64(x1, arg2[0])
    let (x55, x56) = bits::add64(x54, x51, 0)
    let (x57, x58) = bits::add64(x52, x49, x56)
    let (x59, x60) = bits::add64(x50, x47, x58)
    let x61 = x60 + x48
    let (x62, x63) = bits::add64(x39, x53, 0)
    let (x64, x65) = bits::add64(x41, x55, x63)
    let (x66, x67) = bits::add64(x43, x57, x65)
    let (x68, x69) = bits::add64(x45, x59, x67)
    let (x70, x71) = bits::add64(x46, x61, x69)
    let (_, x72) = bits::mul64(x62, 0xccd1c8aaee00bc4f)
    let (x74, b74) = bits::sub64(0, x72 << 32, 0)
    let x75 = x72 - (x72 >> 32) - b74
    let (x76, b76) = bits::sub64(0, x72, 0)
    let x77 = x72 - b76
    let (x79, x78) = bits::mul64(x72, 0xbce6faada7179e84)
    let (x81, x80) = bits::mul64(x72, 0xf3b9cac2fc632551)
    let (x82, x83) = bits::add64(x81, x78, 0)
    let (x84, x85) = bits::add64(x79, x76, x83)
    let (x86, x87) = bits::add64(x77, x74, x85)
    let x88 = x87 + x75
    let (_, x90) = bits::add64(x62, x80, 0)
    let (x91, x92) = bits::add64(x64, x82, x90)
    let (x93, x94) = bits::add64(x66, x84, x92)
    let (x95, x96) = bits::add64(x68, x86, x94)
    let (x97, x98) = bits::add64(x70, x88, x96)
    let x99 = x98 + x71
    let (x101, x100) = bits::mul64(x2, arg2[3])
    let (x103, x102) = bits::mul64(x2, arg2[2])
    let (x105, x104) = bits::mul64(x2, arg2[1])
    let (x107, x106) = bits::mul64(x2, arg2[0])
    let (x108, x109) = bits::add64(x107, x104, 0)
    let (x110, x111) = bits::add64(x105, x102, x109)
    let (x112, x113) = bits::add64(x103, x100, x111)
    let x114 = x113 + x101
    let (x115, x116) = bits::add64(x91, x106, 0)
    let (x117, x118) = bits::add64(x93, x108, x116)
    let (x119, x120) = bits::add64(x95, x110, x118)
    let (x121, x122) = bits::add64(x97, x112, x120)
    let (x123, x124) = bits::add64(x99, x114, x122)
    let (_, x125) = bits::mul64(x115, 0xccd1c8aaee00bc4f)
    let (x127, b127) = bits::sub64(0, x125 << 32, 0)
    let x128 = x125 - (x125 >> 32) - b127
    let (x129, b129) = bits::sub64(0, x125, 0)
    let x130 = x125 - b129
    let (x132, x131) = bits::mul64(x125, 0xbce6faada7179e84)
    let (x134, x133) = bits::mul64(x125, 0xf3b9cac2fc632551)
    let (x135, x136) = bits::add64(x134, x131, 0)
    let (x137, x138) = bits::add64(x132, x129, x136)
    let (x139, x140) = bits::add64(x130, x127, x138)
    let x141 = x140 + x128
    let (_, x143) = bits::add64(x115, x133, 0)
    let (x144, x145) = bits::add64(x117, x135, x143)
    let (x146, x147) = bits::add64(x119, x137, x145)
    let (x148, x149) = bits::add64(x121, x139, x147)
    let (x150, x151) = bits::add64(x123, x141, x149)
    let x152 = x151 + x124
    let (x154, x153) = bits::mul64(x3, arg2[3])
    let (x156, x155) = bits::mul64(x3, arg2[2])
    let (x158, x157) = bits::mul64(x3, arg2[1])
    let (x160, x159) = bits::mul64(x3, arg2[0])
    let (x161, x162) = bits::add64(x160, x157, 0)
    let (x163, x164) = bits::add64(x158, x155, x162)
    let (x165, x166) = bits::add64(x156, x153, x164)
    let x167 = x166 + x154
    let (x168, x169) = bits::add64(x144, x159, 0)
    let (x170, x171) = bits::add64(x146, x161, x169)
    let (x172, x173) = bits::add64(x148, x163, x171)
    let (x174, x175) = bits::add64(x150, x165, x173)
    let (x176, x177) = bits::add64(x152, x167, x175)
    let (_, x178) = bits::mul64(x168, 0xccd1c8aaee00bc4f)
    let (x180, b180) = bits::sub64(0, x178 << 32, 0)
    let x181 = x178 - (x178 >> 32) - b180
    let (x182, b182) = bits::sub64(0, x178, 0)
    let x183 = x178 - b182
    let (x185, x184) = bits::mul64(x178, 0xbce6faada7179e84)
    let (x187, x186) = bits::mul64(x178, 0xf3b9cac2fc632551)
    let (x188, x189) = bits::add64(x187, x184, 0)
    let (x190, x191) = bits::add64(x185, x182, x189)
    let (x192, x193) = bits::add64(x183, x180, x191)
    let x194 = x193 + x181
    let (_, x196) = bits::add64(x168, x186, 0)
    let (x197, x198) = bits::add64(x170, x188, x196)
    let (x199, x200) = bits::add64(x172, x190, x198)
    let (x201, x202) = bits::add64(x174, x192, x200)
    let (x203, x204) = bits::add64(x176, x194, x202)
    let x205 = x204 + x177
    let (x206, x207) = bits::sub64(x197, 0xf3b9cac2fc632551, 0)
    let (x208, x209) = bits::sub64(x199, 0xbce6faada7179e84, x207)
    let (x210, x211) = bits::sub64(x201, 0xffffffffffffffff, x209)
    let (x212, x213) = bits::sub64(x203, 0xffffffff00000000, x211)
    let (_, x215) = bits::sub64(x205, 0, x213)
    let (mask, _) = bits::sub64(0, 0, x215)
    out1[0] = (x206 & ~mask) | (x197 & mask)
    out1[1] = (x208 & ~mask) | (x199 & mask)
    out1[2] = (x210 & ~mask) | (x201 & mask)
    out1[3] = (x212 & ~mask) | (x203 & mask)
}

//go:linkname p256_ord_sqr crypto/internal/fips140/nistec.p256OrdSqr
// p256_ord_sqr squares n times a field element in the Montgomery domain.
function p256_ord_sqr(mutable out1: &P256OrdMontElement, arg1: &P256OrdMontElement, n: integer) {
    let mutable x1 = arg1[1]
    let mutable x2 = arg1[2]
    let mutable x3 = arg1[3]
    let mutable x4 = arg1[0]
    for _ in 0..<n {
        let (x6, x5) = bits::mul64(x4, x3)
        let (x8, x7) = bits::mul64(x4, x2)
        let (x10, x9) = bits::mul64(x4, x1)
        let (x12, x11) = bits::mul64(x4, x4)
        let (x13, x14) = bits::add64(x12, x9, 0)
        let (x15, x16) = bits::add64(x10, x7, x14)
        let (x17, x18) = bits::add64(x8, x5, x16)
        let x19 = x18 + x6
        let (_, x20) = bits::mul64(x11, 0xccd1c8aaee00bc4f)
        let (x22, b22) = bits::sub64(0, x20 << 32, 0)
        let x23 = x20 - (x20 >> 32) - b22
        let (x24, b24) = bits::sub64(0, x20, 0)
        let x25 = x20 - b24
        let (x27, x26) = bits::mul64(x20, 0xbce6faada7179e84)
        let (x29, x28) = bits::mul64(x20, 0xf3b9cac2fc632551)
        let (x30, x31) = bits::add64(x29, x26, 0)
        let (x32, x33) = bits::add64(x27, x24, x31)
        let (x34, x35) = bits::add64(x25, x22, x33)
        let x36 = x35 + x23
        let (_, x38) = bits::add64(x11, x28, 0)
        let (x39, x40) = bits::add64(x13, x30, x38)
        let (x41, x42) = bits::add64(x15, x32, x40)
        let (x43, x44) = bits::add64(x17, x34, x42)
        let (x45, x46) = bits::add64(x19, x36, x44)
        let (x48, x47) = bits::mul64(x1, x3)
        let (x50, x49) = bits::mul64(x1, x2)
        let (x52, x51) = bits::mul64(x1, x1)
        let (x54, x53) = bits::mul64(x1, x4)
        let (x55, x56) = bits::add64(x54, x51, 0)
        let (x57, x58) = bits::add64(x52, x49, x56)
        let (x59, x60) = bits::add64(x50, x47, x58)
        let x61 = x60 + x48
        let (x62, x63) = bits::add64(x39, x53, 0)
        let (x64, x65) = bits::add64(x41, x55, x63)
        let (x66, x67) = bits::add64(x43, x57, x65)
        let (x68, x69) = bits::add64(x45, x59, x67)
        let (x70, x71) = bits::add64(x46, x61, x69)
        let (_, x72) = bits::mul64(x62, 0xccd1c8aaee00bc4f)
        let (x74, b74) = bits::sub64(0, x72 << 32, 0)
        let x75 = x72 - (x72 >> 32) - b74
        let (x76, b76) = bits::sub64(0, x72, 0)
        let x77 = x72 - b76
        let (x79, x78) = bits::mul64(x72, 0xbce6faada7179e84)
        let (x81, x80) = bits::mul64(x72, 0xf3b9cac2fc632551)
        let (x82, x83) = bits::add64(x81, x78, 0)
        let (x84, x85) = bits::add64(x79, x76, x83)
        let (x86, x87) = bits::add64(x77, x74, x85)
        let x88 = x87 + x75
        let (_, x90) = bits::add64(x62, x80, 0)
        let (x91, x92) = bits::add64(x64, x82, x90)
        let (x93, x94) = bits::add64(x66, x84, x92)
        let (x95, x96) = bits::add64(x68, x86, x94)
        let (x97, x98) = bits::add64(x70, x88, x96)
        let x99 = x98 + x71
        let (x101, x100) = bits::mul64(x2, x3)
        let (x103, x102) = bits::mul64(x2, x2)
        let (x105, x104) = bits::mul64(x2, x1)
        let (x107, x106) = bits::mul64(x2, x4)
        let (x108, x109) = bits::add64(x107, x104, 0)
        let (x110, x111) = bits::add64(x105, x102, x109)
        let (x112, x113) = bits::add64(x103, x100, x111)
        let x114 = x113 + x101
        let (x115, x116) = bits::add64(x91, x106, 0)
        let (x117, x118) = bits::add64(x93, x108, x116)
        let (x119, x120) = bits::add64(x95, x110, x118)
        let (x121, x122) = bits::add64(x97, x112, x120)
        let (x123, x124) = bits::add64(x99, x114, x122)
        let (_, x125) = bits::mul64(x115, 0xccd1c8aaee00bc4f)
        let (x127, b127) = bits::sub64(0, x125 << 32, 0)
        let x128 = x125 - (x125 >> 32) - b127
        let (x129, b129) = bits::sub64(0, x125, 0)
        let x130 = x125 - b129
        let (x132, x131) = bits::mul64(x125, 0xbce6faada7179e84)
        let (x134, x133) = bits::mul64(x125, 0xf3b9cac2fc632551)
        let (x135, x136) = bits::add64(x134, x131, 0)
        let (x137, x138) = bits::add64(x132, x129, x136)
        let (x139, x140) = bits::add64(x130, x127, x138)
        let x141 = x140 + x128
        let (_, x143) = bits::add64(x115, x133, 0)
        let (x144, x145) = bits::add64(x117, x135, x143)
        let (x146, x147) = bits::add64(x119, x137, x145)
        let (x148, x149) = bits::add64(x121, x139, x147)
        let (x150, x151) = bits::add64(x123, x141, x149)
        let x152 = x151 + x124
        let (x154, x153) = bits::mul64(x3, x3)
        let (x156, x155) = bits::mul64(x3, x2)
        let (x158, x157) = bits::mul64(x3, x1)
        let (x160, x159) = bits::mul64(x3, x4)
        let (x161, x162) = bits::add64(x160, x157, 0)
        let (x163, x164) = bits::add64(x158, x155, x162)
        let (x165, x166) = bits::add64(x156, x153, x164)
        let x167 = x166 + x154
        let (x168, x169) = bits::add64(x144, x159, 0)
        let (x170, x171) = bits::add64(x146, x161, x169)
        let (x172, x173) = bits::add64(x148, x163, x171)
        let (x174, x175) = bits::add64(x150, x165, x173)
        let (x176, x177) = bits::add64(x152, x167, x175)
        let (_, x178) = bits::mul64(x168, 0xccd1c8aaee00bc4f)
        let (x180, b180) = bits::sub64(0, x178 << 32, 0)
        let x181 = x178 - (x178 >> 32) - b180
        let (x182, b182) = bits::sub64(0, x178, 0)
        let x183 = x178 - b182
        let (x185, x184) = bits::mul64(x178, 0xbce6faada7179e84)
        let (x187, x186) = bits::mul64(x178, 0xf3b9cac2fc632551)
        let (x188, x189) = bits::add64(x187, x184, 0)
        let (x190, x191) = bits::add64(x185, x182, x189)
        let (x192, x193) = bits::add64(x183, x180, x191)
        let x194 = x193 + x181
        let (_, x196) = bits::add64(x168, x186, 0)
        let (x197, x198) = bits::add64(x170, x188, x196)
        let (x199, x200) = bits::add64(x172, x190, x198)
        let (x201, x202) = bits::add64(x174, x192, x200)
        let (x203, x204) = bits::add64(x176, x194, x202)
        let x205 = x204 + x177
        let (x206, x207) = bits::sub64(x197, 0xf3b9cac2fc632551, 0)
        let (x208, x209) = bits::sub64(x199, 0xbce6faada7179e84, x207)
        let (x210, x211) = bits::sub64(x201, 0xffffffffffffffff, x209)
        let (x212, x213) = bits::sub64(x203, 0xffffffff00000000, x211)
        let (_, x215) = bits::sub64(x205, 0, x213)
        let (mask, _) = bits::sub64(0, 0, x215)
        x4 = (x206 & ~mask) | (x197 & mask)
        x1 = (x208 & ~mask) | (x199 & mask)
        x2 = (x210 & ~mask) | (x201 & mask)
        x3 = (x212 & ~mask) | (x203 & mask)
    }
    out1[0] = x4
    out1[1] = x1
    out1[2] = x2
    out1[3] = x3
}

//go:linkname p256_ord_from_montgomery crypto/internal/fips140/nistec.p256OrdFromMontgomery
// p256_ord_from_montgomery translates a field element out of the Montgomery domain.
function p256_ord_from_montgomery(mutable out1: &P256OrdElement, arg1: &P256OrdMontElement) {
    let x1 = arg1[0]
    let (_, x2) = bits::mul64(x1, 0xccd1c8aaee00bc4f)
    let (x5, x4) = bits::mul64(x2, 0xffffffff00000000)
    let (x7, x6) = bits::mul64(x2, 0xffffffffffffffff)
    let (x9, x8) = bits::mul64(x2, 0xbce6faada7179e84)
    let (x11, x10) = bits::mul64(x2, 0xf3b9cac2fc632551)
    let (x12, x13) = bits::add64(x11, x8, 0)
    let (x14, x15) = bits::add64(x9, x6, x13)
    let (x16, x17) = bits::add64(x7, x4, x15)
    let (_, x19) = bits::add64(x1, x10, 0)
    let (x20, x21) = bits::add64(0, x12, x19)
    let (x22, x23) = bits::add64(0, x14, x21)
    let (x24, x25) = bits::add64(0, x16, x23)
    let (x26, x27) = bits::add64(x20, arg1[1], 0)
    let (x28, x29) = bits::add64(x22, 0, x27)
    let (x30, x31) = bits::add64(x24, 0, x29)
    let (_, x32) = bits::mul64(x26, 0xccd1c8aaee00bc4f)
    let (x35, x34) = bits::mul64(x32, 0xffffffff00000000)
    let (x37, x36) = bits::mul64(x32, 0xffffffffffffffff)
    let (x39, x38) = bits::mul64(x32, 0xbce6faada7179e84)
    let (x41, x40) = bits::mul64(x32, 0xf3b9cac2fc632551)
    let (x42, x43) = bits::add64(x41, x38, 0)
    let (x44, x45) = bits::add64(x39, x36, x43)
    let (x46, x47) = bits::add64(x37, x34, x45)
    let (_, x49) = bits::add64(x26, x40, 0)
    let (x50, x51) = bits::add64(x28, x42, x49)
    let (x52, x53) = bits::add64(x30, x44, x51)
    let (x54, x55) = bits::add64(x31 + x25 + x17 + x5, x46, x53)
    let (x56, x57) = bits::add64(x50, arg1[2], 0)
    let (x58, x59) = bits::add64(x52, 0, x57)
    let (x60, x61) = bits::add64(x54, 0, x59)
    let (_, x62) = bits::mul64(x56, 0xccd1c8aaee00bc4f)
    let (x65, x64) = bits::mul64(x62, 0xffffffff00000000)
    let (x67, x66) = bits::mul64(x62, 0xffffffffffffffff)
    let (x69, x68) = bits::mul64(x62, 0xbce6faada7179e84)
    let (x71, x70) = bits::mul64(x62, 0xf3b9cac2fc632551)
    let (x72, x73) = bits::add64(x71, x68, 0)
    let (x74, x75) = bits::add64(x69, x66, x73)
    let (x76, x77) = bits::add64(x67, x64, x75)
    let (_, x79) = bits::add64(x56, x70, 0)
    let (x80, x81) = bits::add64(x58, x72, x79)
    let (x82, x83) = bits::add64(x60, x74, x81)
    let (x84, x85) = bits::add64(x61 + x55 + x47 + x35, x76, x83)
    let (x86, x87) = bits::add64(x80, arg1[3], 0)
    let (x88, x89) = bits::add64(x82, 0, x87)
    let (x90, x91) = bits::add64(x84, 0, x89)
    let (_, x92) = bits::mul64(x86, 0xccd1c8aaee00bc4f)
    let (x95, x94) = bits::mul64(x92, 0xffffffff00000000)
    let (x97, x96) = bits::mul64(x92, 0xffffffffffffffff)
    let (x99, x98) = bits::mul64(x92, 0xbce6faada7179e84)
    let (x101, x100) = bits::mul64(x92, 0xf3b9cac2fc632551)
    let (x102, x103) = bits::add64(x101, x98, 0)
    let (x104, x105) = bits::add64(x99, x96, x103)
    let (x106, x107) = bits::add64(x97, x94, x105)
    let (_, x109) = bits::add64(x86, x100, 0)
    let (x110, x111) = bits::add64(x88, x102, x109)
    let (x112, x113) = bits::add64(x90, x104, x111)
    let (x114, x115) = bits::add64(x91 + x85 + x77 + x65, x106, x113)
    let x116 = x115 + x107 + x95
    let (x117, x118) = bits::sub64(x110, 0xf3b9cac2fc632551, 0)
    let (x119, x120) = bits::sub64(x112, 0xbce6faada7179e84, x118)
    let (x121, x122) = bits::sub64(x114, 0xffffffffffffffff, x120)
    let (x123, x124) = bits::sub64(x116, 0xffffffff00000000, x122)
    let (mask, _) = bits::sub64(0, 0, x124)
    out1[0] = (x117 & ~mask) | (x110 & mask)
    out1[1] = (x119 & ~mask) | (x112 & mask)
    out1[2] = (x121 & ~mask) | (x114 & mask)
    out1[3] = (x123 & ~mask) | (x116 & mask)
}

//go:linkname p256_ord_to_montgomery crypto/internal/fips140/nistec.p256OrdToMontgomery
// p256_ord_to_montgomery translates a field element into the Montgomery domain.
function p256_ord_to_montgomery(mutable out1: &P256OrdMontElement, arg1: &P256OrdElement) {
    let x1 = arg1[1]
    let x2 = arg1[2]
    let x3 = arg1[3]
    let x4 = arg1[0]
    let (x6, x5) = bits::mul64(x4, 0x66e12d94f3d95620)
    let (x8, x7) = bits::mul64(x4, 0x2845b2392b6bec59)
    let (x10, x9) = bits::mul64(x4, 0x4699799c49bd6fa6)
    let (x12, x11) = bits::mul64(x4, 0x83244c95be79eea2)
    let (x13, x14) = bits::add64(x12, x9, 0)
    let (x15, x16) = bits::add64(x10, x7, x14)
    let (x17, x18) = bits::add64(x8, x5, x16)
    let (_, x19) = bits::mul64(x11, 0xccd1c8aaee00bc4f)
    let (x22, x21) = bits::mul64(x19, 0xffffffff00000000)
    let (x24, x23) = bits::mul64(x19, 0xffffffffffffffff)
    let (x26, x25) = bits::mul64(x19, 0xbce6faada7179e84)
    let (x28, x27) = bits::mul64(x19, 0xf3b9cac2fc632551)
    let (x29, x30) = bits::add64(x28, x25, 0)
    let (x31, x32) = bits::add64(x26, x23, x30)
    let (x33, x34) = bits::add64(x24, x21, x32)
    let (_, x36) = bits::add64(x11, x27, 0)
    let (x37, x38) = bits::add64(x13, x29, x36)
    let (x39, x40) = bits::add64(x15, x31, x38)
    let (x41, x42) = bits::add64(x17, x33, x40)
    let (x43, x44) = bits::add64(x18 + x6, x34 + x22, x42)
    let (x46, x45) = bits::mul64(x1, 0x66e12d94f3d95620)
    let (x48, x47) = bits::mul64(x1, 0x2845b2392b6bec59)
    let (x50, x49) = bits::mul64(x1, 0x4699799c49bd6fa6)
    let (x52, x51) = bits::mul64(x1, 0x83244c95be79eea2)
    let (x53, x54) = bits::add64(x52, x49, 0)
    let (x55, x56) = bits::add64(x50, x47, x54)
    let (x57, x58) = bits::add64(x48, x45, x56)
    let (x59, x60) = bits::add64(x37, x51, 0)
    let (x61, x62) = bits::add64(x39, x53, x60)
    let (x63, x64) = bits::add64(x41, x55, x62)
    let (x65, x66) = bits::add64(x43, x57, x64)
    let (_, x67) = bits::mul64(x59, 0xccd1c8aaee00bc4f)
    let (x70, x69) = bits::mul64(x67, 0xffffffff00000000)
    let (x72, x71) = bits::mul64(x67, 0xffffffffffffffff)
    let (x74, x73) = bits::mul64(x67, 0xbce6faada7179e84)
    let (x76, x75) = bits::mul64(x67, 0xf3b9cac2fc632551)
    let (x77, x78) = bits::add64(x76, x73, 0)
    let (x79, x80) = bits::add64(x74, x71, x78)
    let (x81, x82) = bits::add64(x72, x69, x80)
    let (_, x84) = bits::add64(x59, x75, 0)
    let (x85, x86) = bits::add64(x61, x77, x84)
    let (x87, x88) = bits::add64(x63, x79, x86)
    let (x89, x90) = bits::add64(x65, x81, x88)
    let (x91, x92) = bits::add64(x66 + x44 + x58 + x46, x82 + x70, x90)
    let (x94, x93) = bits::mul64(x2, 0x66e12d94f3d95620)
    let (x96, x95) = bits::mul64(x2, 0x2845b2392b6bec59)
    let (x98, x97) = bits::mul64(x2, 0x4699799c49bd6fa6)
    let (x100, x99) = bits::mul64(x2, 0x83244c95be79eea2)
    let (x101, x102) = bits::add64(x100, x97, 0)
    let (x103, x104) = bits::add64(x98, x95, x102)
    let (x105, x106) = bits::add64(x96, x93, x104)
    let (x107, x108) = bits::add64(x85, x99, 0)
    let (x109, x110) = bits::add64(x87, x101, x108)
    let (x111, x112) = bits::add64(x89, x103, x110)
    let (x113, x114) = bits::add64(x91, x105, x112)
    let (_, x115) = bits::mul64(x107, 0xccd1c8aaee00bc4f)
    let (x118, x117) = bits::mul64(x115, 0xffffffff00000000)
    let (x120, x119) = bits::mul64(x115, 0xffffffffffffffff)
    let (x122, x121) = bits::mul64(x115, 0xbce6faada7179e84)
    let (x124, x123) = bits::mul64(x115, 0xf3b9cac2fc632551)
    let (x125, x126) = bits::add64(x124, x121, 0)
    let (x127, x128) = bits::add64(x122, x119, x126)
    let (x129, x130) = bits::add64(x120, x117, x128)
    let (_, x132) = bits::add64(x107, x123, 0)
    let (x133, x134) = bits::add64(x109, x125, x132)
    let (x135, x136) = bits::add64(x111, x127, x134)
    let (x137, x138) = bits::add64(x113, x129, x136)
    let (x139, x140) = bits::add64(x114 + x92 + x106 + x94, x130 + x118, x138)
    let (x142, x141) = bits::mul64(x3, 0x66e12d94f3d95620)
    let (x144, x143) = bits::mul64(x3, 0x2845b2392b6bec59)
    let (x146, x145) = bits::mul64(x3, 0x4699799c49bd6fa6)
    let (x148, x147) = bits::mul64(x3, 0x83244c95be79eea2)
    let (x149, x150) = bits::add64(x148, x145, 0)
    let (x151, x152) = bits::add64(x146, x143, x150)
    let (x153, x154) = bits::add64(x144, x141, x152)
    let (x155, x156) = bits::add64(x133, x147, 0)
    let (x157, x158) = bits::add64(x135, x149, x156)
    let (x159, x160) = bits::add64(x137, x151, x158)
    let (x161, x162) = bits::add64(x139, x153, x160)
    let (_, x163) = bits::mul64(x155, 0xccd1c8aaee00bc4f)
    let (x166, x165) = bits::mul64(x163, 0xffffffff00000000)
    let (x168, x167) = bits::mul64(x163, 0xffffffffffffffff)
    let (x170, x169) = bits::mul64(x163, 0xbce6faada7179e84)
    let (x172, x171) = bits::mul64(x163, 0xf3b9cac2fc632551)
    let (x173, x174) = bits::add64(x172, x169, 0)
    let (x175, x176) = bits::add64(x170, x167, x174)
    let (x177, x178) = bits::add64(x168, x165, x176)
    let (_, x180) = bits::add64(x155, x171, 0)
    let (x181, x182) = bits::add64(x157, x173, x180)
    let (x183, x184) = bits::add64(x159, x175, x182)
    let (x185, x186) = bits::add64(x161, x177, x184)
    let (x187, x188) = bits::add64(x162 + x140 + x154 + x142, x178 + x166, x186)
    let (x189, x190) = bits::sub64(x181, 0xf3b9cac2fc632551, 0)
    let (x191, x192) = bits::sub64(x183, 0xbce6faada7179e84, x190)
    let (x193, x194) = bits::sub64(x185, 0xffffffffffffffff, x192)
    let (x195, x196) = bits::sub64(x187, 0xffffffff00000000, x194)
    let (_, x198) = bits::sub64(x188, 0, x196)
    let (mask, _) = bits::sub64(0, 0, x198)
    out1[0] = (x189 & ~mask) | (x181 & mask)
    out1[1] = (x191 & ~mask) | (x183 & mask)
    out1[2] = (x193 & ~mask) | (x185 & mask)
    out1[3] = (x195 & ~mask) | (x187 & mask)
}
