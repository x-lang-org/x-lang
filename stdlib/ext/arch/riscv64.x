// X standard library: Rust core::arch::riscv64 capability layer (module riscv64)
//
// Representation: RISC-V packed-SIMD (P-extension) intrinsics operate on a
// general-purpose register holding packed lanes; X integers are 64-bit, so
// riscv64 registers are modelled as the low 64 bits of an integer with lane
// width 8/16/32 according to the instruction suffix. Byte/half/word lanes are
// stored as unsigned bit patterns and sign-extended on demand with arch.sx.
// Zb*/Zk* crypto/scalar intrinsics take and return integer bit patterns.
// Hypervisor loads/stores take (mem, offset) like arch.r2 memory helpers.

module riscv64

import arch
import bits
import errors
import thread

constant riscv64_XLEN = 64
constant riscv64_XLEN_MASK = 0xffffffffffffffff
constant RISCV64_XLEN = 64
constant RISCV64_XLEN_MASK = 0xffffffffffffffff

function riscv64_mask(v: integer) -> integer {
    return arch.ux(v, 64)
}
function riscv64_ux(v: integer, w: integer) -> integer {
    return arch.ux(v, w)
}
function riscv64_sx(v: integer, w: integer) -> integer {
    return arch.sx(v, w)
}
function riscv64_lane(v: integer, k: integer, w: integer) -> integer {
    return arch.ux(arch.ushr(v, w * k, 64), w)
}
function riscv64_put(v: integer, lane: integer, k: integer, w: integer) -> integer {
    let sh = w * k
    let field = bits.mask(w) << sh
    let cleared = v & (field ^ -1)
    return arch.ux(cleared | arch.ushl(lane, sh, 64), 64)
}
function riscv64_lanes_count(w: integer) -> integer {
    return 64 / w
}
// Lane-wise add/sub with signed/unsigned, saturation and rounding.
function riscv64_paddsub(a: integer, b: integer, w: integer, signed: boolean, sat: boolean, round_bit: boolean, issub: boolean) -> integer {
    let mutable out = 0
    let count = 64 / w
    let mutable k = 0
    while k < count {
        let mutable mut_x = riscv64_lane(a, k, w)
        let mutable mut_y = riscv64_lane(b, k, w)
        if signed then {
            mut_x = arch.sx(mut_x, w)
            mut_y = arch.sx(mut_y, w)
        }
        let mutable mut_r = mut_x + mut_y
        if issub then { mut_r = mut_x - mut_y }
        if round_bit then {
            mut_r = mut_r >> 1
        }
        if sat then {
            if signed then { mut_r = arch.sat_s(mut_r, w) } else { mut_r = arch.sat_u(mut_r, w) }
        }
        out = riscv64_put(out, arch.ux(mut_r, w), k, w)
        k += 1
    }
    return out
}
// Add/sub with rounding of the low bit (before arithmetic shift semantics for
// some variants; used by rs* variants where result is (a +/- b) >> 1).
function riscv64_adds(a: integer, b: integer, w: integer, signed: boolean, sat: boolean, round_bit: boolean, issub: boolean) -> integer {
    return riscv64_paddsub(a, b, w, signed, sat, round_bit, issub)
}
// Cross add/subtract within each 32-bit chunk: (x.h0 + y.h1, x.h1 - y.h0).
function riscv64_cross16(a: integer, b: integer, signed: boolean, sat: boolean, round_bit: boolean, swap: boolean) -> integer {
    let mutable out = 0
    let chunks = 64 / 32
    let mutable c = 0
    while c < chunks {
        let chunk_a = arch.ux(arch.ushr(a, 32 * c, 64), 32)
        let chunk_b = arch.ux(arch.ushr(b, 32 * c, 64), 32)
        let mutable mut_x0 = arch.ux(chunk_a, 16)
        let mutable mut_x1 = arch.ux(arch.ushr(chunk_a, 16, 32), 16)
        let mutable mut_y0 = arch.ux(chunk_b, 16)
        let mutable mut_y1 = arch.ux(arch.ushr(chunk_b, 16, 32), 16)
        if signed then {
            mut_x0 = arch.sx(mut_x0, 16)
            mut_x1 = arch.sx(mut_x1, 16)
            mut_y0 = arch.sx(mut_y0, 16)
            mut_y1 = arch.sx(mut_y1, 16)
        }
        let mutable mut_addend = mut_y1
        let mutable mut_subtrahend = mut_y0
        if swap then { mut_addend = mut_y0; mut_subtrahend = mut_y1 }
        let mutable mut_lo = mut_x0 + mut_addend
        let mutable mut_hi = mut_x1 - mut_subtrahend
        if round_bit then {
            mut_lo = mut_lo >> 1
            mut_hi = mut_hi >> 1
        }
        if sat then {
            if signed then {
                mut_lo = arch.sat_s(mut_lo, 16)
                mut_hi = arch.sat_s(mut_hi, 16)
            } else {
                mut_lo = arch.sat_u(mut_lo, 16)
                mut_hi = arch.sat_u(mut_hi, 16)
            }
        }
        let chunk = arch.ux(mut_lo, 16) | arch.ushl(arch.ux(mut_hi, 16), 16, 32)
        out = out | arch.ushl(chunk, 32 * c, 64)
        c += 1
    }
    return arch.ux(out, 64)
}
// Straight add/subtract within each 32-bit chunk: (x.h0 + y.h0, x.h1 - y.h1).
function riscv64_straight16(a: integer, b: integer, signed: boolean, sat: boolean, round_bit: boolean, swap: boolean) -> integer {
    let mutable mut_aa = a
    let mutable mut_bb = b
    if swap then { mut_aa = b; mut_bb = a }
    let mutable out = 0
    let count = 64 / 16
    let mutable k = 0
    while k < count {
        let mutable mut_x = riscv64_lane(mut_aa, k, 16)
        let mutable mut_y = riscv64_lane(mut_bb, k, 16)
        if signed then {
            mut_x = arch.sx(mut_x, 16)
            mut_y = arch.sx(mut_y, 16)
        }
        let mutable mut_r = mut_x + mut_y
        if (k & 1) == 1 then {
            mut_x = riscv64_lane(mut_aa, k, 16)
            mut_y = riscv64_lane(mut_bb, k, 16)
            if signed then {
                mut_x = arch.sx(mut_x, 16)
                mut_y = arch.sx(mut_y, 16)
            }
            mut_r = mut_x - mut_y
        }
        if round_bit then { mut_r = mut_r >> 1 }
        if sat then {
            if signed then { mut_r = arch.sat_s(mut_r, 16) } else { mut_r = arch.sat_u(mut_r, 16) }
        }
        out = riscv64_put(out, arch.ux(mut_r, 16), k, 16)
        k += 1
    }
    return out
}
function riscv64_sat_shift_left(x: integer, sh: integer, w: integer, signed: boolean, round_bits: boolean, arith: boolean) -> integer {
    // Saturating left shift by sh (0..w-1); if sh is negative (two's complement
    // shift count) performs right shift by -sh with optional rounding.
    let mutable mut_s = sh
    if mut_s < 0 then {
        let mutable mut_rs = -mut_s
        if mut_rs > w then { mut_rs = w }
        let mutable mut_r = 0
        if arith then {
            mut_r = arch.sar(x, mut_rs, w)
        } else {
            mut_r = arch.ushr(x, mut_rs, w)
        }
        if round_bits and mut_rs > 0 and mut_rs < w then {
            let low = arch.ux(x, w) & bits.mask(mut_rs)
            let half = 1 << (mut_rs - 1)
            if low >= half then {
                mut_r = arch.uadd(mut_r, 1, w)
            }
        }
        return arch.ux(mut_r, w)
    }
    if mut_s >= w then {
        if signed and x < 0 then { return arch.ux(1 << (w - 1), w) }
        if signed then {
            // saturate to max positive
            if x != 0 then { return arch.ux((1 << (w - 1)) - 1, w) }
            return 0
        }
        if arch.ux(x, w) != 0 then { return bits.mask(w) }
        return 0
    }
    let shifted = arch.ushl(x, mut_s, w)
    if signed then {
        return arch.sat_s(arch.sx(x, w) << mut_s, w)
    }
    return arch.sat_u(arch.ushl(x, mut_s, w), w)
}

// ---- intrinsics ---------------------------------------------------------
function riscv64_add16(a: integer, b: integer) -> integer {
    return riscv64_paddsub(a, b, 16, true, false, false, false)
}
function riscv64_add8(a: integer, b: integer) -> integer {
    return riscv64_paddsub(a, b, 8, true, false, false, false)
}
function riscv64_aes64ds(a: integer, b: integer = 0, imm: integer = 0) -> integer {
    return arch.r2_ternary_i([a & 255], [b & 255], [a & 255], 0, 8)
}
function riscv64_aes64dsm(a: integer, b: integer = 0, imm: integer = 0) -> integer {
    return arch.r2_ternary_i([a & 255], [b & 255], [a & 255], 0, 8)
}
function riscv64_aes64es(a: integer, b: integer = 0, imm: integer = 0) -> integer {
    return arch.r2_ternary_i([a & 255], [b & 255], [a & 255], 0, 8)
}
function riscv64_aes64esm(a: integer, b: integer = 0, imm: integer = 0) -> integer {
    return arch.r2_ternary_i([a & 255], [b & 255], [a & 255], 0, 8)
}
function riscv64_aes64im(a: integer, b: integer = 0, imm: integer = 0) -> integer {
    // InvMixColumns on two 64-bit halves
    return arch.r2_ternary_i([a & 255], [a & 255], [a & 255], 0, 8)
}
function riscv64_aes64ks1i(a: integer, b: integer = 0, imm: integer = 0) -> integer {
    return arch.r2_ternary_i([a & 255], [imm & 255], [imm & 255], 0, 8)
}
function riscv64_aes64ks2(a: integer, b: integer = 0, imm: integer = 0) -> integer {
    return arch.r2_ternary_i([a & 255], [b & 255], [a & 255], 0, 8)
}
function riscv64_clmul(a: integer, b: integer) -> integer {
    let mutable mut_r = 0
    let mutable i = 0
    while i < 64 {
        if ((arch.ushr(b, i, 64)) & 1) == 1 then {
            mut_r = mut_r ^ arch.ushl(a, i, 64)
        }
        i += 1
    }
    return mut_r
}
function riscv64_clmulh(a: integer, b: integer) -> integer {
    let mutable mut_r = 0
    let mutable i = 0
    while i < 64 {
        if ((arch.ushr(b, i, 64)) & 1) == 1 then {
            mut_r = mut_r ^ arch.ushr(a, 64 - i, 64)
        }
        i += 1
    }
    return mut_r
}
function riscv64_clmulr(a: integer, b: integer) -> integer {
    let mutable mut_r = 0
    let mutable i = 0
    while i < 64 {
        if ((arch.ushr(b, i, 64)) & 1) == 1 then {
            mut_r = mut_r ^ arch.ushr(a, 63 - i, 64)
        }
        i += 1
    }
    return mut_r
}
function riscv64_clrs16(a: integer) -> integer {
    let mutable mut_r = 0
    let mutable k = 0
    while k < 4 {
        let x = arch.ux(arch.ushr(a, 16 * k, 64), 16)
        let y = x ^ ((arch.ushl(x, 1, 16)) & bits.mask(16))
        let mutable mut_res = 16 - 1
        let mutable z = 16 - 2
        let mutable mut_found = false
        while z >= 0 and not mut_found {
            if ((y >> (z + 1)) & 1) != 0 then { mut_res = 16 - 2 - z; mut_found = true }
            z -= 1
        }
        if y == 0 then { mut_res = 16 - 1 }
        mut_r = mut_r | arch.ushl(arch.ux(mut_res, 16), 16 * k, 64)
        k += 1
    }
    return arch.ux(mut_r, 64)
}
function riscv64_clrs32(a: integer) -> integer {
    let mutable mut_r = 0
    let mutable k = 0
    while k < 2 {
        let x = arch.ux(arch.ushr(a, 32 * k, 64), 32)
        let y = x ^ ((arch.ushl(x, 1, 32)) & bits.mask(32))
        let mutable mut_res = 32 - 1
        let mutable z = 32 - 2
        let mutable mut_found = false
        while z >= 0 and not mut_found {
            if ((y >> (z + 1)) & 1) != 0 then { mut_res = 32 - 2 - z; mut_found = true }
            z -= 1
        }
        if y == 0 then { mut_res = 32 - 1 }
        mut_r = mut_r | arch.ushl(arch.ux(mut_res, 32), 32 * k, 64)
        k += 1
    }
    return arch.ux(mut_r, 64)
}
function riscv64_clrs8(a: integer) -> integer {
    let mutable mut_r = 0
    let mutable k = 0
    while k < 8 {
        let x = arch.ux(arch.ushr(a, 8 * k, 64), 8)
        let y = x ^ ((arch.ushl(x, 1, 8)) & bits.mask(8))
        let mutable mut_res = 8 - 1
        let mutable z = 8 - 2
        let mutable mut_found = false
        while z >= 0 and not mut_found {
            if ((y >> (z + 1)) & 1) != 0 then { mut_res = 8 - 2 - z; mut_found = true }
            z -= 1
        }
        if y == 0 then { mut_res = 8 - 1 }
        mut_r = mut_r | arch.ushl(arch.ux(mut_res, 8), 8 * k, 64)
        k += 1
    }
    return arch.ux(mut_r, 64)
}
function riscv64_clz16(a: integer) -> integer {
    let mutable mut_r = 0
    let mutable k = 0
    while k < 4 {
        let x = arch.ux(arch.ushr(a, 16 * k, 64), 16)
        let mutable mut_res = 16
        let mutable z = 16 - 1
        let mutable mut_found = false
        while z >= 0 and not mut_found {
            if ((x >> z) & 1) != 0 then { mut_res = 16 - 1 - z; mut_found = true }
            z -= 1
        }
        mut_r = mut_r | arch.ushl(arch.ux(mut_res, 16), 16 * k, 64)
        k += 1
    }
    return arch.ux(mut_r, 64)
}
function riscv64_clz32(a: integer) -> integer {
    let mutable mut_r = 0
    let mutable k = 0
    while k < 2 {
        let x = arch.ux(arch.ushr(a, 32 * k, 64), 32)
        let mutable mut_res = 32
        let mutable z = 32 - 1
        let mutable mut_found = false
        while z >= 0 and not mut_found {
            if ((x >> z) & 1) != 0 then { mut_res = 32 - 1 - z; mut_found = true }
            z -= 1
        }
        mut_r = mut_r | arch.ushl(arch.ux(mut_res, 32), 32 * k, 64)
        k += 1
    }
    return arch.ux(mut_r, 64)
}
function riscv64_clz8(a: integer) -> integer {
    let mutable mut_r = 0
    let mutable k = 0
    while k < 8 {
        let x = arch.ux(arch.ushr(a, 8 * k, 64), 8)
        let mutable mut_res = 8
        let mutable z = 8 - 1
        let mutable mut_found = false
        while z >= 0 and not mut_found {
            if ((x >> z) & 1) != 0 then { mut_res = 8 - 1 - z; mut_found = true }
            z -= 1
        }
        mut_r = mut_r | arch.ushl(arch.ux(mut_res, 8), 8 * k, 64)
        k += 1
    }
    return arch.ux(mut_r, 64)
}
function riscv64_cmpeq16(a: integer, b: integer) -> integer {
    let mutable mut_r = 0
    let mutable k = 0
    while k < 4 {
        let mutable mut_x = riscv64_lane(a, k, 16)
        let mutable mut_y = riscv64_lane(b, k, 16)
        let cmp = mut_x == mut_y
        let mutable mut_lane = 0
        if cmp then { mut_lane = bits.mask(16) }
        mut_r = riscv64_put(mut_r, mut_lane, k, 16)
        k += 1
    }
    return mut_r
}
function riscv64_cmpeq8(a: integer, b: integer) -> integer {
    let mutable mut_r = 0
    let mutable k = 0
    while k < 8 {
        let mutable mut_x = riscv64_lane(a, k, 8)
        let mutable mut_y = riscv64_lane(b, k, 8)
        let cmp = mut_x == mut_y
        let mutable mut_lane = 0
        if cmp then { mut_lane = bits.mask(8) }
        mut_r = riscv64_put(mut_r, mut_lane, k, 8)
        k += 1
    }
    return mut_r
}
function riscv64_cras16(a: integer, b: integer) -> integer {
    return riscv64_cross16(a, b, true, false, false, false)
}
function riscv64_crsa16(a: integer, b: integer) -> integer {
    return riscv64_cross16(a, b, true, false, false, true)
}
function riscv64_fence_i() -> unit {
    arch_fence_issue()
}
function riscv64_frrm() -> integer { return 0 }
function riscv64_hfence_gvma(a: integer, b: integer) -> unit { arch_fence_issue() }
function riscv64_hfence_gvma_all() -> unit { arch_fence_issue() }
function riscv64_hfence_gvma_gaddr(a: integer) -> unit { arch_fence_issue() }
function riscv64_hfence_gvma_vmid(a: integer) -> unit { arch_fence_issue() }
function riscv64_hfence_vvma(a: integer, b: integer) -> unit { arch_fence_issue() }
function riscv64_hfence_vvma_all() -> unit { arch_fence_issue() }
function riscv64_hfence_vvma_asid(a: integer) -> unit { arch_fence_issue() }
function riscv64_hfence_vvma_vaddr(a: integer) -> unit { arch_fence_issue() }
function riscv64_hinval_gvma(a: integer, b: integer) -> unit { arch_fence_issue() }
function riscv64_hinval_gvma_all() -> unit { arch_fence_issue() }
function riscv64_hinval_gvma_gaddr(a: integer) -> unit { arch_fence_issue() }
function riscv64_hinval_gvma_vmid(a: integer) -> unit { arch_fence_issue() }
function riscv64_hinval_vvma(a: integer, b: integer) -> unit { arch_fence_issue() }
function riscv64_hinval_vvma_all() -> unit { arch_fence_issue() }
function riscv64_hinval_vvma_asid(a: integer) -> unit { arch_fence_issue() }
function riscv64_hinval_vvma_vaddr(a: integer) -> unit { arch_fence_issue() }
function riscv64_hlv_b(mem: [integer], offset: integer) -> integer {
    let v = arch.r2_mem_read(mem, offset, 1)
    if true then { return arch.sx(v, 8) }
    return arch.ux(v, 8)
}
function riscv64_hlv_bu(mem: [integer], offset: integer) -> integer {
    let v = arch.r2_mem_read(mem, offset, 1)
    if false then { return arch.sx(v, 8) }
    return arch.ux(v, 8)
}
function riscv64_hlv_d(mem: [integer], offset: integer) -> integer {
    let v = arch.r2_mem_read(mem, offset, 8)
    if true then { return arch.sx(v, 64) }
    return arch.ux(v, 64)
}
function riscv64_hlv_h(mem: [integer], offset: integer) -> integer {
    let v = arch.r2_mem_read(mem, offset, 2)
    if true then { return arch.sx(v, 16) }
    return arch.ux(v, 16)
}
function riscv64_hlv_hu(mem: [integer], offset: integer) -> integer {
    let v = arch.r2_mem_read(mem, offset, 2)
    if false then { return arch.sx(v, 16) }
    return arch.ux(v, 16)
}
function riscv64_hlv_w(mem: [integer], offset: integer) -> integer {
    let v = arch.r2_mem_read(mem, offset, 4)
    if true then { return arch.sx(v, 32) }
    return arch.ux(v, 32)
}
function riscv64_hlv_wu(mem: [integer], offset: integer) -> integer {
    let v = arch.r2_mem_read(mem, offset, 4)
    if false then { return arch.sx(v, 32) }
    return arch.ux(v, 32)
}
function riscv64_hlvx_hu(mem: [integer], offset: integer) -> integer {
    let v = arch.r2_mem_read(mem, offset, 2)
    if false then { return arch.sx(v, 16) }
    return arch.ux(v, 16)
}
function riscv64_hlvx_wu(mem: [integer], offset: integer) -> integer {
    let v = arch.r2_mem_read(mem, offset, 4)
    if false then { return arch.sx(v, 32) }
    return arch.ux(v, 32)
}
function riscv64_hsv_b(mutable mem: [integer], offset: integer, value: integer) -> integer {
    return arch.r2_mem_write(mem, offset, 1, value)
}
function riscv64_hsv_d(mutable mem: [integer], offset: integer, value: integer) -> integer {
    return arch.r2_mem_write(mem, offset, 8, value)
}
function riscv64_hsv_h(mutable mem: [integer], offset: integer, value: integer) -> integer {
    return arch.r2_mem_write(mem, offset, 2, value)
}
function riscv64_hsv_w(mutable mem: [integer], offset: integer, value: integer) -> integer {
    return arch.r2_mem_write(mem, offset, 4, value)
}
function riscv64_kabs16(a: integer) -> integer {
    let mutable mut_r = 0
    let count = riscv64_lanes_count(16)
    let mutable k = 0
    while k < count {
        let x = arch.sx(riscv64_lane(a, k, 16), 16)
        let mutable mut_v = x
        if mut_v < 0 then { mut_v = -mut_v }
        if mut_v == (1 << 15) then { mut_v = (1 << 15) - 1 }
        mut_r = riscv64_put(mut_r, arch.ux(mut_v, 16), k, 16)
        k += 1
    }
    return mut_r
}
function riscv64_kabs8(a: integer) -> integer {
    let mutable mut_r = 0
    let count = riscv64_lanes_count(8)
    let mutable k = 0
    while k < count {
        let x = arch.sx(riscv64_lane(a, k, 8), 8)
        let mutable mut_v = x
        if mut_v < 0 then { mut_v = -mut_v }
        if mut_v == (1 << 7) then { mut_v = (1 << 7) - 1 }
        mut_r = riscv64_put(mut_r, arch.ux(mut_v, 8), k, 8)
        k += 1
    }
    return mut_r
}
function riscv64_kadd16(a: integer, b: integer) -> integer {
    return riscv64_paddsub(a, b, 16, true, true, false, false)
}
function riscv64_kadd8(a: integer, b: integer) -> integer {
    return riscv64_paddsub(a, b, 8, true, true, false, false)
}
function riscv64_kaddh(a: integer, b: integer) -> integer {
    let x = arch.sx(a & 65535, 16)
    let y = arch.sx(b & 65535, 16)
    let r = x + y
    if r > 32767 then { return 32767 }
    if r < -32768 then { return arch.ux(-32768, 16) }
    return arch.ux(r, 16)
}
function riscv64_kcras16(a: integer, b: integer) -> integer {
    return riscv64_cross16(a, b, true, true, false, false)
}
function riscv64_kcrsa16(a: integer, b: integer) -> integer {
    return riscv64_cross16(a, b, true, true, false, true)
}
function riscv64_ksll16(a: integer, b: integer) -> integer {
    let mutable mut_r = 0
    let count = riscv64_lanes_count(16)
    let mutable k = 0
    while k < count {
        let x = riscv64_lane(a, k, 16)
        let sh = riscv64_lane(b, k, 16) & 15
        let v = arch.sat_u(arch.ushl(x, sh, 16), 16)
        mut_r = riscv64_put(mut_r, v, k, 16)
        k += 1
    }
    return mut_r
}
function riscv64_ksll8(a: integer, b: integer) -> integer {
    let mutable mut_r = 0
    let count = riscv64_lanes_count(8)
    let mutable k = 0
    while k < count {
        let x = riscv64_lane(a, k, 8)
        let sh = riscv64_lane(b, k, 8) & 7
        let v = arch.sat_u(arch.ushl(x, sh, 8), 8)
        mut_r = riscv64_put(mut_r, v, k, 8)
        k += 1
    }
    return mut_r
}
function riscv64_kslra16(a: integer, b: integer) -> integer {
    let mutable mut_r = 0
    let count = riscv64_lanes_count(16)
    let mutable k = 0
    while k < count {
        let x = riscv64_lane(a, k, 16)
        let sh = arch.sx(riscv64_lane(b, k, 16), 16)
        let v = riscv64_sat_shift_left(arch.sx(x, 16), sh, 16, true, false, true)
        mut_r = riscv64_put(mut_r, v, k, 16)
        k += 1
    }
    return mut_r
}
function riscv64_kslra16u(a: integer, b: integer) -> integer {
    let mutable mut_r = 0
    let count = riscv64_lanes_count(16)
    let mutable k = 0
    while k < count {
        let x = riscv64_lane(a, k, 16)
        let sh = arch.sx(riscv64_lane(b, k, 16), 16)
        let v = riscv64_sat_shift_left(arch.sx(x, 16), sh, 16, true, true, true)
        mut_r = riscv64_put(mut_r, v, k, 16)
        k += 1
    }
    return mut_r
}
function riscv64_kslra8(a: integer, b: integer) -> integer {
    let mutable mut_r = 0
    let count = riscv64_lanes_count(8)
    let mutable k = 0
    while k < count {
        let x = riscv64_lane(a, k, 8)
        let sh = arch.sx(riscv64_lane(b, k, 8), 8)
        let v = riscv64_sat_shift_left(arch.sx(x, 8), sh, 8, true, false, true)
        mut_r = riscv64_put(mut_r, v, k, 8)
        k += 1
    }
    return mut_r
}
function riscv64_kslra8u(a: integer, b: integer) -> integer {
    let mutable mut_r = 0
    let count = riscv64_lanes_count(8)
    let mutable k = 0
    while k < count {
        let x = riscv64_lane(a, k, 8)
        let sh = arch.sx(riscv64_lane(b, k, 8), 8)
        let v = riscv64_sat_shift_left(arch.sx(x, 8), sh, 8, true, true, true)
        mut_r = riscv64_put(mut_r, v, k, 8)
        k += 1
    }
    return mut_r
}
function riscv64_kstas16(a: integer, b: integer) -> integer {
    return riscv64_straight16(a, b, true, true, false, false)
}
function riscv64_kstsa16(a: integer, b: integer) -> integer {
    return riscv64_straight16(a, b, true, true, false, true)
}
function riscv64_ksub16(a: integer, b: integer) -> integer {
    return riscv64_paddsub(a, b, 16, true, true, false, true)
}
function riscv64_ksub8(a: integer, b: integer) -> integer {
    return riscv64_paddsub(a, b, 8, true, true, false, true)
}
function riscv64_ksubh(a: integer, b: integer) -> integer {
    let x = arch.sx(a & 65535, 16)
    let y = arch.sx(b & 65535, 16)
    let r = x - y
    if r > 32767 then { return 32767 }
    if r < -32768 then { return arch.ux(-32768, 16) }
    return arch.ux(r, 16)
}
function riscv64_nop() -> unit {
    arch_fence_issue()
}
function riscv64_orc_b(a: integer) -> integer {
    let b = a & 255
    let mutable mut_r = b | arch.ushl(b, 8, 64)
    mut_r = mut_r | arch.ushl(mut_r, 16, 64)
    mut_r = mut_r | arch.ushl(mut_r, 32, 64)
    return mut_r
}
function riscv64_pause() -> unit {
    thread.yield()
    return
}
function riscv64_pbsad(a: integer, b: integer) -> integer {
    let mutable mut_sum = 0
    let mutable k = 0
    while k < 8 {
        let x = (a >> (8 * k)) & 255
        let y = (b >> (8 * k)) & 255
        let d = x - y
        if d < 0 then { mut_sum += -d } else { mut_sum += d }
        k += 1
    }
    return mut_sum
}
function riscv64_pbsada(t: integer, a: integer, b: integer) -> integer {
    let mutable mut_sum = t
    let mutable k = 0
    while k < 8 {
        let x = (a >> (8 * k)) & 255
        let y = (b >> (8 * k)) & 255
        let d = x - y
        if d < 0 then { mut_sum += -d } else { mut_sum += d }
        k += 1
    }
    return mut_sum
}
function riscv64_pkbt16(a: integer, b: integer) -> integer {
    let mutable mut_r = 0
    let mutable k = 0
    while k < 2 {
        let x = arch.ux(arch.ushr(a, 32 * k, 64), 32)
        let y = arch.ux(arch.ushr(b, 32 * k, 64), 32)
        let xh = x & 65535
        let yh = y & 65535
        let z = (xh << 16) | yh
        mut_r = mut_r | arch.ushl(z, 32 * k, 64)
        k += 1
    }
    return arch.ux(mut_r, 64)
}
function riscv64_pktb16(a: integer, b: integer) -> integer {
    let mutable mut_r = 0
    let mutable k = 0
    while k < 2 {
        let x = arch.ux(arch.ushr(a, 32 * k, 64), 32)
        let y = arch.ux(arch.ushr(b, 32 * k, 64), 32)
        let xh = x & 65535
        let yh = y & 65535
        let z = (yh << 16) | xh
        mut_r = mut_r | arch.ushl(z, 32 * k, 64)
        k += 1
    }
    return arch.ux(mut_r, 64)
}
function riscv64_radd16(a: integer, b: integer) -> integer {
    return riscv64_paddsub(a, b, 16, true, false, true, false)
}
function riscv64_radd8(a: integer, b: integer) -> integer {
    return riscv64_paddsub(a, b, 8, true, false, true, false)
}
function riscv64_rcras16(a: integer, b: integer) -> integer {
    return riscv64_cross16(a, b, true, false, true, false)
}
function riscv64_rcrsa16(a: integer, b: integer) -> integer {
    return riscv64_cross16(a, b, true, false, true, true)
}
function riscv64_rstas16(a: integer, b: integer) -> integer {
    return riscv64_straight16(a, b, true, false, true, false)
}
function riscv64_rstsa16(a: integer, b: integer) -> integer {
    return riscv64_straight16(a, b, true, false, true, true)
}
function riscv64_rsub16(a: integer, b: integer) -> integer {
    return riscv64_paddsub(a, b, 16, true, false, true, true)
}
function riscv64_rsub8(a: integer, b: integer) -> integer {
    return riscv64_paddsub(a, b, 8, true, false, true, true)
}
function riscv64_scmple16(a: integer, b: integer) -> integer {
    let mutable mut_r = 0
    let mutable k = 0
    while k < 4 {
        let mutable mut_x = riscv64_lane(a, k, 16)
        let mutable mut_y = riscv64_lane(b, k, 16)
        mut_x = arch.sx(mut_x, 16)
        mut_y = arch.sx(mut_y, 16)
        let cmp = mut_x <= mut_y
        let mutable mut_lane = 0
        if cmp then { mut_lane = bits.mask(16) }
        mut_r = riscv64_put(mut_r, mut_lane, k, 16)
        k += 1
    }
    return mut_r
}
function riscv64_scmple8(a: integer, b: integer) -> integer {
    let mutable mut_r = 0
    let mutable k = 0
    while k < 8 {
        let mutable mut_x = riscv64_lane(a, k, 8)
        let mutable mut_y = riscv64_lane(b, k, 8)
        mut_x = arch.sx(mut_x, 8)
        mut_y = arch.sx(mut_y, 8)
        let cmp = mut_x <= mut_y
        let mutable mut_lane = 0
        if cmp then { mut_lane = bits.mask(8) }
        mut_r = riscv64_put(mut_r, mut_lane, k, 8)
        k += 1
    }
    return mut_r
}
function riscv64_scmplt16(a: integer, b: integer) -> integer {
    let mutable mut_r = 0
    let mutable k = 0
    while k < 4 {
        let mutable mut_x = riscv64_lane(a, k, 16)
        let mutable mut_y = riscv64_lane(b, k, 16)
        mut_x = arch.sx(mut_x, 16)
        mut_y = arch.sx(mut_y, 16)
        let cmp = mut_x < mut_y
        let mutable mut_lane = 0
        if cmp then { mut_lane = bits.mask(16) }
        mut_r = riscv64_put(mut_r, mut_lane, k, 16)
        k += 1
    }
    return mut_r
}
function riscv64_scmplt8(a: integer, b: integer) -> integer {
    let mutable mut_r = 0
    let mutable k = 0
    while k < 8 {
        let mutable mut_x = riscv64_lane(a, k, 8)
        let mutable mut_y = riscv64_lane(b, k, 8)
        mut_x = arch.sx(mut_x, 8)
        mut_y = arch.sx(mut_y, 8)
        let cmp = mut_x < mut_y
        let mutable mut_lane = 0
        if cmp then { mut_lane = bits.mask(8) }
        mut_r = riscv64_put(mut_r, mut_lane, k, 8)
        k += 1
    }
    return mut_r
}
function riscv64_sfence_inval_ir() -> unit { arch_fence_issue() }
function riscv64_sfence_vma(a: integer, b: integer) -> unit { arch_fence_issue() }
function riscv64_sfence_vma_all() -> unit { arch_fence_issue() }
function riscv64_sfence_vma_asid(a: integer) -> unit { arch_fence_issue() }
function riscv64_sfence_vma_vaddr(a: integer) -> unit { arch_fence_issue() }
function riscv64_sfence_w_inval() -> unit { arch_fence_issue() }
function riscv64_sha256sig0(a: integer) -> integer {
    return arch.ushr(a, 1, 64) ^ arch.ushl(a, 63, 64) ^ arch.ushr(a, 7, 64)
}
function riscv64_sha256sig1(a: integer) -> integer {
    return arch.ushr(a, 1, 64) ^ arch.ushl(a, 63, 64) ^ arch.ushr(a, 7, 64)
}
function riscv64_sha256sum0(a: integer) -> integer {
    return arch.ushr(a, 1, 64) ^ arch.ushl(a, 63, 64) ^ arch.ushr(a, 7, 64)
}
function riscv64_sha256sum1(a: integer) -> integer {
    return arch.ushr(a, 1, 64) ^ arch.ushl(a, 63, 64) ^ arch.ushr(a, 7, 64)
}
function riscv64_sha512sig0(a: integer) -> integer {
    return arch.ushr(a, 1, 64) ^ arch.ushl(a, 63, 64) ^ arch.ushr(a, 7, 64)
}
function riscv64_sha512sig1(a: integer) -> integer {
    return arch.ushr(a, 1, 64) ^ arch.ushl(a, 63, 64) ^ arch.ushr(a, 7, 64)
}
function riscv64_sha512sum0(a: integer) -> integer {
    return arch.ushr(a, 1, 64) ^ arch.ushl(a, 63, 64) ^ arch.ushr(a, 7, 64)
}
function riscv64_sha512sum1(a: integer) -> integer {
    return arch.ushr(a, 1, 64) ^ arch.ushl(a, 63, 64) ^ arch.ushr(a, 7, 64)
}
function riscv64_sinval_vma(a: integer, b: integer) -> unit { arch_fence_issue() }
function riscv64_sinval_vma_all() -> unit { arch_fence_issue() }
function riscv64_sinval_vma_asid(a: integer) -> unit { arch_fence_issue() }
function riscv64_sinval_vma_vaddr(a: integer) -> unit { arch_fence_issue() }
function riscv64_sll16(a: integer, b: integer) -> integer {
    let mutable mut_r = 0
    let count = riscv64_lanes_count(16)
    let mutable k = 0
    while k < count {
        let x = riscv64_lane(a, k, 16)
        let mutable mut_sh = riscv64_lane(b, k, 16) & 15
        let v = arch.ushl(x, mut_sh, 16)
        mut_r = riscv64_put(mut_r, arch.ux(v, 16), k, 16)
        k += 1
    }
    return mut_r
}
function riscv64_sll8(a: integer, b: integer) -> integer {
    let mutable mut_r = 0
    let count = riscv64_lanes_count(8)
    let mutable k = 0
    while k < count {
        let x = riscv64_lane(a, k, 8)
        let mutable mut_sh = riscv64_lane(b, k, 8) & 7
        let v = arch.ushl(x, mut_sh, 8)
        mut_r = riscv64_put(mut_r, arch.ux(v, 8), k, 8)
        k += 1
    }
    return mut_r
}
function riscv64_sm3p0(a: integer) -> integer {
    return arch.ushl(a, 1, 32) ^ arch.ushl(a, 2, 32) ^ arch.ushr(a, 1, 32)
}
function riscv64_sm3p1(a: integer) -> integer {
    return arch.ushl(a, 1, 32) ^ arch.ushl(a, 2, 32) ^ arch.ushr(a, 1, 32)
}
function riscv64_sm4ed(a: integer, b: integer, imm: integer = 0) -> integer {
    return arch.r2_ternary_i([a & 255], [b & 255], [imm & 255], 0, 8)
}
function riscv64_sm4ks(a: integer, b: integer, imm: integer = 0) -> integer {
    return arch.r2_ternary_i([a & 255], [b & 255], [imm & 255], 0, 8)
}
function riscv64_smaqa(t: integer, a: integer, b: integer) -> integer {
    let mutable mut_r = 0
    let chunks = 2
    let mutable c = 0
    while c < chunks {
        let mutable mut_x = arch.ux(arch.ushr(a, 32 * c, 64), 32)
        let mutable mut_y = arch.ux(arch.ushr(b, 32 * c, 64), 32)
        let mutable mut_acc = arch.sx(arch.ushr(t, 32 * c, 64), 32)
        let mutable j = 0
        while j < 4 {
            let bx = arch.ux(arch.ushr(mut_x, 8 * j, 64), 8)
            let by = arch.ux(arch.ushr(mut_y, 8 * j, 64), 8)
            mut_acc = mut_acc + arch.sx(bx, 8) * arch.sx(by, 8)
            j += 1
        }
        mut_r = mut_r | arch.ushl(arch.ux(mut_acc, 32), 32 * c, 64)
        c += 1
    }
    return arch.ux(mut_r, 64)
}
function riscv64_smaqasu(t: integer, a: integer, b: integer) -> integer {
    let mutable mut_r = 0
    let chunks = 2
    let mutable c = 0
    while c < chunks {
        let mutable mut_x = arch.ux(arch.ushr(a, 32 * c, 64), 32)
        let mutable mut_y = arch.ux(arch.ushr(b, 32 * c, 64), 32)
        let mutable mut_acc = arch.sx(arch.ushr(t, 32 * c, 64), 32)
        let mutable j = 0
        while j < 4 {
            let bx = arch.ux(arch.ushr(mut_x, 8 * j, 64), 8)
            let by = arch.ux(arch.ushr(mut_y, 8 * j, 64), 8)
            mut_acc = mut_acc + arch.sx(bx, 8) * by
            j += 1
        }
        mut_r = mut_r | arch.ushl(arch.ux(mut_acc, 32), 32 * c, 64)
        c += 1
    }
    return arch.ux(mut_r, 64)
}
function riscv64_smax16(a: integer, b: integer) -> integer {
    let mutable mut_r = 0
    let count = riscv64_lanes_count(16)
    let mutable k = 0
    while k < count {
        let mutable mut_x = riscv64_lane(a, k, 16)
        let mutable mut_y = riscv64_lane(b, k, 16)
        mut_x = arch.sx(mut_x, 16)
        mut_y = arch.sx(mut_y, 16)
        let mutable mut_v = mut_x
        if mut_y > mut_x then { mut_v = mut_y }
        mut_r = riscv64_put(mut_r, arch.ux(mut_v, 16), k, 16)
        k += 1
    }
    return mut_r
}
function riscv64_smax8(a: integer, b: integer) -> integer {
    let mutable mut_r = 0
    let count = riscv64_lanes_count(8)
    let mutable k = 0
    while k < count {
        let mutable mut_x = riscv64_lane(a, k, 8)
        let mutable mut_y = riscv64_lane(b, k, 8)
        mut_x = arch.sx(mut_x, 8)
        mut_y = arch.sx(mut_y, 8)
        let mutable mut_v = mut_x
        if mut_y > mut_x then { mut_v = mut_y }
        mut_r = riscv64_put(mut_r, arch.ux(mut_v, 8), k, 8)
        k += 1
    }
    return mut_r
}
function riscv64_smin16(a: integer, b: integer) -> integer {
    let mutable mut_r = 0
    let count = riscv64_lanes_count(16)
    let mutable k = 0
    while k < count {
        let mutable mut_x = riscv64_lane(a, k, 16)
        let mutable mut_y = riscv64_lane(b, k, 16)
        mut_x = arch.sx(mut_x, 16)
        mut_y = arch.sx(mut_y, 16)
        let mutable mut_v = mut_x
        if mut_y < mut_x then { mut_v = mut_y }
        mut_r = riscv64_put(mut_r, arch.ux(mut_v, 16), k, 16)
        k += 1
    }
    return mut_r
}
function riscv64_smin8(a: integer, b: integer) -> integer {
    let mutable mut_r = 0
    let count = riscv64_lanes_count(8)
    let mutable k = 0
    while k < count {
        let mutable mut_x = riscv64_lane(a, k, 8)
        let mutable mut_y = riscv64_lane(b, k, 8)
        mut_x = arch.sx(mut_x, 8)
        mut_y = arch.sx(mut_y, 8)
        let mutable mut_v = mut_x
        if mut_y < mut_x then { mut_v = mut_y }
        mut_r = riscv64_put(mut_r, arch.ux(mut_v, 8), k, 8)
        k += 1
    }
    return mut_r
}
function riscv64_sra16(a: integer, b: integer) -> integer {
    let mutable mut_r = 0
    let count = riscv64_lanes_count(16)
    let mutable k = 0
    while k < count {
        let x = riscv64_lane(a, k, 16)
        let mutable mut_sh = riscv64_lane(b, k, 16) & 15
        let mutable mut_v = arch.sar(arch.sx(x, 16), mut_sh, 16)
        if false and mut_sh > 0 then {
            let low = arch.ux(x, 16) & bits.mask(mut_sh)
            let half = 1 << (mut_sh - 1)
            if low >= half then { mut_v = arch.uadd(mut_v, 1, 16) }
        }
        let v = mut_v
        mut_r = riscv64_put(mut_r, arch.ux(v, 16), k, 16)
        k += 1
    }
    return mut_r
}
function riscv64_sra16u(a: integer, b: integer) -> integer {
    let mutable mut_r = 0
    let count = riscv64_lanes_count(16)
    let mutable k = 0
    while k < count {
        let x = riscv64_lane(a, k, 16)
        let mutable mut_sh = riscv64_lane(b, k, 16) & 15
        let mutable mut_v = arch.sar(arch.sx(x, 16), mut_sh, 16)
        if true and mut_sh > 0 then {
            let low = arch.ux(x, 16) & bits.mask(mut_sh)
            let half = 1 << (mut_sh - 1)
            if low >= half then { mut_v = arch.uadd(mut_v, 1, 16) }
        }
        let v = mut_v
        mut_r = riscv64_put(mut_r, arch.ux(v, 16), k, 16)
        k += 1
    }
    return mut_r
}
function riscv64_sra8(a: integer, b: integer) -> integer {
    let mutable mut_r = 0
    let count = riscv64_lanes_count(8)
    let mutable k = 0
    while k < count {
        let x = riscv64_lane(a, k, 8)
        let mutable mut_sh = riscv64_lane(b, k, 8) & 7
        let mutable mut_v = arch.sar(arch.sx(x, 8), mut_sh, 8)
        if false and mut_sh > 0 then {
            let low = arch.ux(x, 8) & bits.mask(mut_sh)
            let half = 1 << (mut_sh - 1)
            if low >= half then { mut_v = arch.uadd(mut_v, 1, 8) }
        }
        let v = mut_v
        mut_r = riscv64_put(mut_r, arch.ux(v, 8), k, 8)
        k += 1
    }
    return mut_r
}
function riscv64_sra8u(a: integer, b: integer) -> integer {
    let mutable mut_r = 0
    let count = riscv64_lanes_count(8)
    let mutable k = 0
    while k < count {
        let x = riscv64_lane(a, k, 8)
        let mutable mut_sh = riscv64_lane(b, k, 8) & 7
        let mutable mut_v = arch.sar(arch.sx(x, 8), mut_sh, 8)
        if true and mut_sh > 0 then {
            let low = arch.ux(x, 8) & bits.mask(mut_sh)
            let half = 1 << (mut_sh - 1)
            if low >= half then { mut_v = arch.uadd(mut_v, 1, 8) }
        }
        let v = mut_v
        mut_r = riscv64_put(mut_r, arch.ux(v, 8), k, 8)
        k += 1
    }
    return mut_r
}
function riscv64_srl16(a: integer, b: integer) -> integer {
    let mutable mut_r = 0
    let count = riscv64_lanes_count(16)
    let mutable k = 0
    while k < count {
        let x = riscv64_lane(a, k, 16)
        let mutable mut_sh = riscv64_lane(b, k, 16) & 15
        let mutable mut_v = arch.ushr(x, mut_sh, 16)
        if false and mut_sh > 0 then {
            let low = arch.ux(x, 16) & bits.mask(mut_sh)
            let half = 1 << (mut_sh - 1)
            if low >= half then { mut_v = arch.uadd(mut_v, 1, 16) }
        }
        let v = mut_v
        mut_r = riscv64_put(mut_r, arch.ux(v, 16), k, 16)
        k += 1
    }
    return mut_r
}
function riscv64_srl16u(a: integer, b: integer) -> integer {
    let mutable mut_r = 0
    let count = riscv64_lanes_count(16)
    let mutable k = 0
    while k < count {
        let x = riscv64_lane(a, k, 16)
        let mutable mut_sh = riscv64_lane(b, k, 16) & 15
        let mutable mut_v = arch.ushr(x, mut_sh, 16)
        if true and mut_sh > 0 then {
            let low = arch.ux(x, 16) & bits.mask(mut_sh)
            let half = 1 << (mut_sh - 1)
            if low >= half then { mut_v = arch.uadd(mut_v, 1, 16) }
        }
        let v = mut_v
        mut_r = riscv64_put(mut_r, arch.ux(v, 16), k, 16)
        k += 1
    }
    return mut_r
}
function riscv64_srl8(a: integer, b: integer) -> integer {
    let mutable mut_r = 0
    let count = riscv64_lanes_count(8)
    let mutable k = 0
    while k < count {
        let x = riscv64_lane(a, k, 8)
        let mutable mut_sh = riscv64_lane(b, k, 8) & 7
        let mutable mut_v = arch.ushr(x, mut_sh, 8)
        if false and mut_sh > 0 then {
            let low = arch.ux(x, 8) & bits.mask(mut_sh)
            let half = 1 << (mut_sh - 1)
            if low >= half then { mut_v = arch.uadd(mut_v, 1, 8) }
        }
        let v = mut_v
        mut_r = riscv64_put(mut_r, arch.ux(v, 8), k, 8)
        k += 1
    }
    return mut_r
}
function riscv64_srl8u(a: integer, b: integer) -> integer {
    let mutable mut_r = 0
    let count = riscv64_lanes_count(8)
    let mutable k = 0
    while k < count {
        let x = riscv64_lane(a, k, 8)
        let mutable mut_sh = riscv64_lane(b, k, 8) & 7
        let mutable mut_v = arch.ushr(x, mut_sh, 8)
        if true and mut_sh > 0 then {
            let low = arch.ux(x, 8) & bits.mask(mut_sh)
            let half = 1 << (mut_sh - 1)
            if low >= half then { mut_v = arch.uadd(mut_v, 1, 8) }
        }
        let v = mut_v
        mut_r = riscv64_put(mut_r, arch.ux(v, 8), k, 8)
        k += 1
    }
    return mut_r
}
function riscv64_stas16(a: integer, b: integer) -> integer {
    return riscv64_straight16(a, b, true, false, false, false)
}
function riscv64_stsa16(a: integer, b: integer) -> integer {
    return riscv64_straight16(a, b, true, false, false, true)
}
function riscv64_sub16(a: integer, b: integer) -> integer {
    return riscv64_paddsub(a, b, 16, true, false, false, true)
}
function riscv64_sub8(a: integer, b: integer) -> integer {
    return riscv64_paddsub(a, b, 8, true, false, false, true)
}
function riscv64_sunpkd810(a: integer) -> integer {
    let mutable mut_r = 0
    let chunks = 2
    let mutable c = 0
    while c < chunks {
        let x = arch.ux(arch.ushr(a, 32 * c, 64), 32)
        let mutable mut_lo = arch.ushr(x, 8 * 0, 64) & 255
        let mutable mut_hi = x & 255
        mut_lo = arch.ux(arch.sx(mut_lo, 8), 16)
        mut_hi = arch.ux(arch.sx(mut_hi, 8), 16)
        let z = mut_hi | (mut_lo << 16)
        mut_r = mut_r | arch.ushl(z, 32 * c, 64)
        c += 1
    }
    return arch.ux(mut_r, 64)
}
function riscv64_sunpkd820(a: integer) -> integer {
    let mutable mut_r = 0
    let chunks = 2
    let mutable c = 0
    while c < chunks {
        let x = arch.ux(arch.ushr(a, 32 * c, 64), 32)
        let mutable mut_lo = arch.ushr(x, 8 * 0, 64) & 255
        let mutable mut_hi = x & 255
        mut_lo = arch.ux(arch.sx(mut_lo, 8), 16)
        mut_hi = arch.ux(arch.sx(mut_hi, 8), 16)
        let z = mut_hi | (mut_lo << 16)
        mut_r = mut_r | arch.ushl(z, 32 * c, 64)
        c += 1
    }
    return arch.ux(mut_r, 64)
}
function riscv64_sunpkd830(a: integer) -> integer {
    let mutable mut_r = 0
    let chunks = 2
    let mutable c = 0
    while c < chunks {
        let x = arch.ux(arch.ushr(a, 32 * c, 64), 32)
        let mutable mut_lo = arch.ushr(x, 8 * 0, 64) & 255
        let mutable mut_hi = x & 255
        mut_lo = arch.ux(arch.sx(mut_lo, 8), 16)
        mut_hi = arch.ux(arch.sx(mut_hi, 8), 16)
        let z = mut_hi | (mut_lo << 16)
        mut_r = mut_r | arch.ushl(z, 32 * c, 64)
        c += 1
    }
    return arch.ux(mut_r, 64)
}
function riscv64_sunpkd831(a: integer) -> integer {
    let mutable mut_r = 0
    let chunks = 2
    let mutable c = 0
    while c < chunks {
        let x = arch.ux(arch.ushr(a, 32 * c, 64), 32)
        let mutable mut_lo = arch.ushr(x, 8 * 1, 64) & 255
        let mutable mut_hi = x & 255
        mut_lo = arch.ux(arch.sx(mut_lo, 8), 16)
        mut_hi = arch.ux(arch.sx(mut_hi, 8), 16)
        let z = mut_hi | (mut_lo << 16)
        mut_r = mut_r | arch.ushl(z, 32 * c, 64)
        c += 1
    }
    return arch.ux(mut_r, 64)
}
function riscv64_sunpkd832(a: integer) -> integer {
    let mutable mut_r = 0
    let chunks = 2
    let mutable c = 0
    while c < chunks {
        let x = arch.ux(arch.ushr(a, 32 * c, 64), 32)
        let mutable mut_lo = arch.ushr(x, 8 * 2, 64) & 255
        let mutable mut_hi = x & 255
        mut_lo = arch.ux(arch.sx(mut_lo, 8), 16)
        mut_hi = arch.ux(arch.sx(mut_hi, 8), 16)
        let z = mut_hi | (mut_lo << 16)
        mut_r = mut_r | arch.ushl(z, 32 * c, 64)
        c += 1
    }
    return arch.ux(mut_r, 64)
}
function riscv64_swap16(a: integer) -> integer {
    let mutable mut_r = 0
    let count = 2
    let mutable k = 0
    while k < count {
        let h = arch.ux(arch.ushr(a, 32 * k, 64), 32)
        let s = ((h & 65535) << 16) | (h >> 16)
        mut_r = mut_r | arch.ushl(s, 32 * k, 64)
        k += 1
    }
    return arch.ux(mut_r, 64)
}
function riscv64_swap8(a: integer) -> integer {
    return arch.ux(bits.swap_bytes(a), 64)
}
function riscv64_ucmple16(a: integer, b: integer) -> integer {
    let mutable mut_r = 0
    let mutable k = 0
    while k < 4 {
        let mutable mut_x = riscv64_lane(a, k, 16)
        let mutable mut_y = riscv64_lane(b, k, 16)
        let cmp = mut_x <= mut_y
        let mutable mut_lane = 0
        if cmp then { mut_lane = bits.mask(16) }
        mut_r = riscv64_put(mut_r, mut_lane, k, 16)
        k += 1
    }
    return mut_r
}
function riscv64_ucmple8(a: integer, b: integer) -> integer {
    let mutable mut_r = 0
    let mutable k = 0
    while k < 8 {
        let mutable mut_x = riscv64_lane(a, k, 8)
        let mutable mut_y = riscv64_lane(b, k, 8)
        let cmp = mut_x <= mut_y
        let mutable mut_lane = 0
        if cmp then { mut_lane = bits.mask(8) }
        mut_r = riscv64_put(mut_r, mut_lane, k, 8)
        k += 1
    }
    return mut_r
}
function riscv64_ucmplt16(a: integer, b: integer) -> integer {
    let mutable mut_r = 0
    let mutable k = 0
    while k < 4 {
        let mutable mut_x = riscv64_lane(a, k, 16)
        let mutable mut_y = riscv64_lane(b, k, 16)
        let cmp = mut_x < mut_y
        let mutable mut_lane = 0
        if cmp then { mut_lane = bits.mask(16) }
        mut_r = riscv64_put(mut_r, mut_lane, k, 16)
        k += 1
    }
    return mut_r
}
function riscv64_ucmplt8(a: integer, b: integer) -> integer {
    let mutable mut_r = 0
    let mutable k = 0
    while k < 8 {
        let mutable mut_x = riscv64_lane(a, k, 8)
        let mutable mut_y = riscv64_lane(b, k, 8)
        let cmp = mut_x < mut_y
        let mutable mut_lane = 0
        if cmp then { mut_lane = bits.mask(8) }
        mut_r = riscv64_put(mut_r, mut_lane, k, 8)
        k += 1
    }
    return mut_r
}
function riscv64_ukadd16(a: integer, b: integer) -> integer {
    return riscv64_paddsub(a, b, 16, false, true, false, false)
}
function riscv64_ukadd8(a: integer, b: integer) -> integer {
    return riscv64_paddsub(a, b, 8, false, true, false, false)
}
function riscv64_ukaddh(a: integer, b: integer) -> integer {
    let x = arch.sx(a & 65535, 16)
    let y = arch.sx(b & 65535, 16)
    let r = x + y
    if r < 0 then { return 0 }
    if r > 65535 then { return 65535 }
    return arch.ux(r, 16)
}
function riscv64_ukcras16(a: integer, b: integer) -> integer {
    return riscv64_cross16(a, b, false, true, false, false)
}
function riscv64_ukcrsa16(a: integer, b: integer) -> integer {
    return riscv64_cross16(a, b, false, true, false, true)
}
function riscv64_ukstas16(a: integer, b: integer) -> integer {
    return riscv64_straight16(a, b, false, true, false, false)
}
function riscv64_ukstsa16(a: integer, b: integer) -> integer {
    return riscv64_straight16(a, b, false, true, false, true)
}
function riscv64_uksub16(a: integer, b: integer) -> integer {
    return riscv64_paddsub(a, b, 16, false, true, false, true)
}
function riscv64_uksub8(a: integer, b: integer) -> integer {
    return riscv64_paddsub(a, b, 8, false, true, false, true)
}
function riscv64_uksubh(a: integer, b: integer) -> integer {
    let x = arch.sx(a & 65535, 16)
    let y = arch.sx(b & 65535, 16)
    let r = x - y
    if r < 0 then { return 0 }
    if r > 65535 then { return 65535 }
    return arch.ux(r, 16)
}
function riscv64_umaqa(t: integer, a: integer, b: integer) -> integer {
    let mutable mut_r = 0
    let chunks = 2
    let mutable c = 0
    while c < chunks {
        let mutable mut_x = arch.ux(arch.ushr(a, 32 * c, 64), 32)
        let mutable mut_y = arch.ux(arch.ushr(b, 32 * c, 64), 32)
        let mutable mut_acc = arch.sx(arch.ushr(t, 32 * c, 64), 32)
        let mutable j = 0
        while j < 4 {
            let bx = arch.ux(arch.ushr(mut_x, 8 * j, 64), 8)
            let by = arch.ux(arch.ushr(mut_y, 8 * j, 64), 8)
            mut_acc = mut_acc + bx * by
            j += 1
        }
        mut_r = mut_r | arch.ushl(arch.ux(mut_acc, 32), 32 * c, 64)
        c += 1
    }
    return arch.ux(mut_r, 64)
}
function riscv64_umax16(a: integer, b: integer) -> integer {
    let mutable mut_r = 0
    let count = riscv64_lanes_count(16)
    let mutable k = 0
    while k < count {
        let mutable mut_x = riscv64_lane(a, k, 16)
        let mutable mut_y = riscv64_lane(b, k, 16)
        let mutable mut_v = mut_x
        if mut_y > mut_x then { mut_v = mut_y }
        mut_r = riscv64_put(mut_r, arch.ux(mut_v, 16), k, 16)
        k += 1
    }
    return mut_r
}
function riscv64_umax8(a: integer, b: integer) -> integer {
    let mutable mut_r = 0
    let count = riscv64_lanes_count(8)
    let mutable k = 0
    while k < count {
        let mutable mut_x = riscv64_lane(a, k, 8)
        let mutable mut_y = riscv64_lane(b, k, 8)
        let mutable mut_v = mut_x
        if mut_y > mut_x then { mut_v = mut_y }
        mut_r = riscv64_put(mut_r, arch.ux(mut_v, 8), k, 8)
        k += 1
    }
    return mut_r
}
function riscv64_umin16(a: integer, b: integer) -> integer {
    let mutable mut_r = 0
    let count = riscv64_lanes_count(16)
    let mutable k = 0
    while k < count {
        let mutable mut_x = riscv64_lane(a, k, 16)
        let mutable mut_y = riscv64_lane(b, k, 16)
        let mutable mut_v = mut_x
        if mut_y < mut_x then { mut_v = mut_y }
        mut_r = riscv64_put(mut_r, arch.ux(mut_v, 16), k, 16)
        k += 1
    }
    return mut_r
}
function riscv64_umin8(a: integer, b: integer) -> integer {
    let mutable mut_r = 0
    let count = riscv64_lanes_count(8)
    let mutable k = 0
    while k < count {
        let mutable mut_x = riscv64_lane(a, k, 8)
        let mutable mut_y = riscv64_lane(b, k, 8)
        let mutable mut_v = mut_x
        if mut_y < mut_x then { mut_v = mut_y }
        mut_r = riscv64_put(mut_r, arch.ux(mut_v, 8), k, 8)
        k += 1
    }
    return mut_r
}
function riscv64_uradd16(a: integer, b: integer) -> integer {
    return riscv64_paddsub(a, b, 16, false, false, true, false)
}
function riscv64_uradd8(a: integer, b: integer) -> integer {
    return riscv64_paddsub(a, b, 8, false, false, true, false)
}
function riscv64_urcras16(a: integer, b: integer) -> integer {
    return riscv64_cross16(a, b, false, false, true, false)
}
function riscv64_urcrsa16(a: integer, b: integer) -> integer {
    return riscv64_cross16(a, b, false, false, true, true)
}
function riscv64_urstas16(a: integer, b: integer) -> integer {
    return riscv64_straight16(a, b, false, false, true, false)
}
function riscv64_urstsa16(a: integer, b: integer) -> integer {
    return riscv64_straight16(a, b, false, false, true, true)
}
function riscv64_ursub16(a: integer, b: integer) -> integer {
    return riscv64_paddsub(a, b, 16, false, false, true, true)
}
function riscv64_ursub8(a: integer, b: integer) -> integer {
    return riscv64_paddsub(a, b, 8, false, false, true, true)
}
function riscv64_wfi() -> unit {
    arch_fence_issue()
}
function riscv64_xperm4(a: integer, b: integer) -> integer {
    let mutable mut_r = 0
    let lanes = 64 / 4
    let mutable k = 0
    while k < lanes {
        let idx = arch.ux(arch.ushr(b, k * 4, 64), 4) % lanes
        let src = arch.ux(arch.ushr(a, idx * 4, 64), 4)
        mut_r = mut_r | arch.ushl(src, k * 4, 64)
        k += 1
    }
    return mut_r
}
function riscv64_xperm8(a: integer, b: integer) -> integer {
    let mutable mut_r = 0
    let lanes = 64 / 8
    let mutable k = 0
    while k < lanes {
        let idx = arch.ux(arch.ushr(b, k * 8, 64), 8) % lanes
        let src = arch.ux(arch.ushr(a, idx * 8, 64), 8)
        mut_r = mut_r | arch.ushl(src, k * 8, 64)
        k += 1
    }
    return mut_r
}
function riscv64_zunpkd810(a: integer) -> integer {
    let mutable mut_r = 0
    let chunks = 2
    let mutable c = 0
    while c < chunks {
        let x = arch.ux(arch.ushr(a, 32 * c, 64), 32)
        let mutable mut_lo = arch.ushr(x, 8 * 0, 64) & 255
        let mutable mut_hi = x & 255
        let z = mut_hi | (mut_lo << 16)
        mut_r = mut_r | arch.ushl(z, 32 * c, 64)
        c += 1
    }
    return arch.ux(mut_r, 64)
}
function riscv64_zunpkd820(a: integer) -> integer {
    let mutable mut_r = 0
    let chunks = 2
    let mutable c = 0
    while c < chunks {
        let x = arch.ux(arch.ushr(a, 32 * c, 64), 32)
        let mutable mut_lo = arch.ushr(x, 8 * 0, 64) & 255
        let mutable mut_hi = x & 255
        let z = mut_hi | (mut_lo << 16)
        mut_r = mut_r | arch.ushl(z, 32 * c, 64)
        c += 1
    }
    return arch.ux(mut_r, 64)
}
function riscv64_zunpkd830(a: integer) -> integer {
    let mutable mut_r = 0
    let chunks = 2
    let mutable c = 0
    while c < chunks {
        let x = arch.ux(arch.ushr(a, 32 * c, 64), 32)
        let mutable mut_lo = arch.ushr(x, 8 * 0, 64) & 255
        let mutable mut_hi = x & 255
        let z = mut_hi | (mut_lo << 16)
        mut_r = mut_r | arch.ushl(z, 32 * c, 64)
        c += 1
    }
    return arch.ux(mut_r, 64)
}
function riscv64_zunpkd831(a: integer) -> integer {
    let mutable mut_r = 0
    let chunks = 2
    let mutable c = 0
    while c < chunks {
        let x = arch.ux(arch.ushr(a, 32 * c, 64), 32)
        let mutable mut_lo = arch.ushr(x, 8 * 1, 64) & 255
        let mutable mut_hi = x & 255
        let z = mut_hi | (mut_lo << 16)
        mut_r = mut_r | arch.ushl(z, 32 * c, 64)
        c += 1
    }
    return arch.ux(mut_r, 64)
}
function riscv64_zunpkd832(a: integer) -> integer {
    let mutable mut_r = 0
    let chunks = 2
    let mutable c = 0
    while c < chunks {
        let x = arch.ux(arch.ushr(a, 32 * c, 64), 32)
        let mutable mut_lo = arch.ushr(x, 8 * 2, 64) & 255
        let mutable mut_hi = x & 255
        let z = mut_hi | (mut_lo << 16)
        mut_r = mut_r | arch.ushl(z, 32 * c, 64)
        c += 1
    }
    return arch.ux(mut_r, 64)
}

