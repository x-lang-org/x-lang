// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.simd && (arm64 || wasm)

// Translated from go1.27.5 src/simd/archsimd/clmul_emulated.go
module archsimd

function new64x2(lo: uint64, hi: uint64) -> Uint64x2 {
    return Uint64x2 {}.set_elem(0, lo).set_elem(1, hi)
}

// These masks all have 4 zeroes between 1s.
let m0 = new64x2(0x1084210842108421, 0x2108421084210842)

let m1 = new64x2(0x2108421084210842, 0x4210842108421084)

let m2 = new64x2(0x4210842108421084, 0x8421084210842108)

let m3 = new64x2(0x8421084210842108, 0x0842108421084210)

let m4 = new64x2(0x0842108421084210, 0x1084210842108421)

// Selects the middle 64 bits of a 128-bit simd value
let middle = new64x2(0xffffffff00000000, 0x00000000ffffffff)

// Uint64x2.mwl is a 64x64 into 128 multiply that is missing
// some carries that we don't need for CLMUL emulation.
// The high 64 bits of each input are ignored.
// Also just for fun, accumulate sums with Xor.
function (x: Uint64x2).mwl(y: Uint64x2) -> Uint64x2 {
    let ab_ = x.reshape_to_uint32s()
    let cd_ = y.reshape_to_uint32s()
    let ac0_ac1_bd0_bd1 = ab_.mul_widen_lo(cd_)
    let dc_ = y.rotate_all_left(32).reshape_to_uint32s()
    let ad0_ad1_bc0_bc1 = ab_.mul_widen_lo(dc_)
    let bc0_bc1_ad0_ad1 = Uint64x2 {}.set_elem(0, ad0_ad1_bc0_bc1.get_elem(1)).set_elem(1, ad0_ad1_bc0_bc1.get_elem(0))
    let zzz_ad_pbc0_ad_pbc1_zzz = bc0_bc1_ad0_ad1.xor(ad0_ad1_bc0_bc1).rotate_all_left(32).and(middle)
    return ac0_ac1_bd0_bd1.xor(zzz_ad_pbc0_ad_pbc1_zzz)
}

// Uint64x2.carryless_multiply is constant time carrless multiply implemented with an
// absurd number of multiplication given that the emulation platforms only have
// 32x32 into 64, it might make sense to rework this into that primitive, but,
// for now this works and is easily tested in scalar Go.
function (x: Uint64x2).carryless_multiply(y: Uint64x2) -> Uint64x2 {
    let x0 = x.and(m0)
    let x1 = x.and(m1)
    let x2 = x.and(m2)
    let x3 = x.and(m3)
    let x4 = x.and(m4)
    let y0 = y.and(m0)
    let y1 = y.and(m1)
    let y2 = y.and(m2)
    let y3 = y.and(m3)
    let y4 = y.and(m4)
    let mutable z: Uint64x2 = any::zero()
    z = x0.mwl(y0).xor(x1.mwl(y4)).xor(x4.mwl(y1)).xor(x2.mwl(y3)).xor(x3.mwl(y2)).and(m0)
    z = x3.mwl(y3).xor(x2.mwl(y4)).xor(x4.mwl(y2)).xor(x0.mwl(y1)).xor(x1.mwl(y0)).and(m1).or(z)
    z = x1.mwl(y1).xor(x3.mwl(y4)).xor(x4.mwl(y3)).xor(x0.mwl(y2)).xor(x2.mwl(y0)).and(m2).or(z)
    z = x4.mwl(y4).xor(x0.mwl(y3)).xor(x3.mwl(y0)).xor(x1.mwl(y2)).xor(x2.mwl(y1)).and(m3).or(z)
    z = x2.mwl(y2).xor(x0.mwl(y4)).xor(x4.mwl(y0)).xor(x1.mwl(y3)).xor(x3.mwl(y1)).and(m4).or(z)
    return z
}
