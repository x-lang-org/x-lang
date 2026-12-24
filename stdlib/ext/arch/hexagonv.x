// X standard library: Rust core::arch::hexagon capability layer (module hexagonv)
//
// Hexagon DSP scalar (Q6_R_* / Q6_P_* / Q6_p_*) and HVX vector (Q6_V*_* /
// Q6_W*_* / Q6_Q*_*) intrinsics.
//
// Representation conventions:
//   * Registers: R = 32-bit scalar returned as a signed two's-complement X
//     integer; P = 64-bit register pair (X integer, two's-complement);
//     p = predicate byte (X integer 0..255, low n bits hold per-byte flags).
//   * HVX integer vectors are X lane lists holding unsigned lane bit patterns
//     for 8/16/32 bits. Float vectors are X float lists rounded to binary16 or
//     binary32 per lane. Vector pairs (W) are [[low], [high]]. Predicates (Q)
//     are per-lane Boolean lists (one entry per lane of the compared vector).
//   * Memory is a byte list ([integer] 0..255) addressed by a byte offset;
//     vmem/vgather/vscatter operate on it in little-endian lane order.
//   * Rust const generics are trailing integer parameters (immediates are
//     encoded in the variant-mapping table).
//
// Shared capability operations are implemented once per operation family and
// reused by fragments/rust/b_arch_hexagon.json.

module hexagonv

import aarch64
import arch
import bits
import limits
import math

alias HvxVector = [integer]
alias HvxVectorPair = [[integer]]
alias HvxVectorPred = [boolean]
alias HexagonvHvxVector = HvxVector
alias HexagonvHvxVectorPair = HvxVectorPair
alias HexagonvHvxVectorPred = HvxVectorPred
alias HexagonvMem = [integer]

// ---- basic scalar helpers --------------------------------------------------
function hexagonv_s32(v: integer) -> integer {
    return arch.sx(v, 32)
}
function hexagonv_u32(v: integer) -> integer {
    return arch.ux(v, 32)
}
function hexagonv_s16(v: integer) -> integer {
    return arch.sx(arch.ux(v, 16), 16)
}
function hexagonv_s64(v: integer) -> integer {
    return v
}
function hexagonv_f32_bits(x: float) -> integer {
    return arch.f32_bits(x)
}
function hexagonv_f32_of_bits(b: integer) -> float {
    return arch.f32_of_bits(b)
}
function hexagonv_f64_of_bits(b: integer) -> float {
    return math.from_bits(b)
}
function hexagonv_f64_bits(x: float) -> integer {
    return math.to_bits(x)
}
function hexagonv_f16r(x: float) -> float {
    return aarch64.f16_round(x)
}
function hexagonv_f32r(x: float) -> float {
    return arch.f32(x)
}
function hexagonv_hi(v: integer) -> integer {
    return arch.ushr(v, 16, 32) & 0xffff
}
function hexagonv_lo(v: integer) -> integer {
    return v & 0xffff
}
function hexagonv_combine_r(a: integer, b: integer, a_hi: boolean, b_hi: boolean) -> integer {
    let mutable x = a & 0xffff
    let mutable y = b & 0xffff
    if a_hi then { x = hexagonv_hi(a) }
    if b_hi then { y = hexagonv_hi(b) }
    return hexagonv_s32((x << 16) | y)
}
function hexagonv_combine_w(a: integer, b: integer) -> integer {
    return arch.ushl(arch.ux(a, 32), 32, 64) | arch.ux(b, 32)
}
function hexagonv_part_hi(v: integer) -> integer {
    return hexagonv_s32(arch.ushr(v, 32, 64))
}
function hexagonv_part_lo(v: integer) -> integer {
    return hexagonv_s32(v)
}
function hexagonv_packhl(a: integer, b: integer) -> integer {
    // packhl(Rs, Rt): high half of Rs in high word, high half of Rt in low word
    return arch.ushl(arch.ux(hexagonv_hi(a), 32), 32, 64) | arch.ux(hexagonv_hi(b), 32)
}
function hexagonv_sxtw(a: integer) -> integer {
    return arch.sx(a, 32)
}

// ---- wrapping / saturating integer arithmetic -----------------------------
function hexagonv_add_rr(a: integer, b: integer) -> integer {
    return hexagonv_s32(arch.uadd(a, b, 32))
}
function hexagonv_add_rr_sat(a: integer, b: integer) -> integer {
    return hexagonv_s32(arch.sat_s(arch.sx(a, 32) + arch.sx(b, 32), 32))
}
function hexagonv_sub_rr(a: integer, b: integer) -> integer {
    return hexagonv_s32(arch.usub(a, b, 32))
}
function hexagonv_sub_rr_sat(a: integer, b: integer) -> integer {
    return hexagonv_s32(arch.sat_s(arch.sx(a, 32) - arch.sx(b, 32), 32))
}
function hexagonv_add_pp(a: integer, b: integer, sat: boolean) -> integer {
    if sat then {
        return arch.sat_add_s64(a, b)
    }
    let (r, _c) = bits.add(a, b)
    return r
}
function hexagonv_sub_pp(a: integer, b: integer, sat: boolean) -> integer {
    if sat then {
        return arch.sat_sub_s64(a, b)
    }
    let (r, _c) = bits.sub(a, b)
    return r
}
function hexagonv_add_rp(a: integer, b: integer) -> integer {
    let (r, _c) = bits.add(arch.sx(a, 32), b)
    return r
}
function hexagonv_addh(a: integer, b: integer, a_hi: boolean, b_hi: boolean, shift16: boolean, sat: boolean) -> integer {
    let mutable x = a & 0xffff
    let mutable y = b & 0xffff
    if a_hi then { x = hexagonv_hi(a) }
    if b_hi then { y = hexagonv_hi(b) }
    let mutable r = arch.uadd(x, y, 16) & 0xffff
    if sat then {
        r = arch.sat_s(arch.sx(x, 16) + arch.sx(y, 16), 16) & 0xffff
    }
    if shift16 then {
        return hexagonv_s32(r << 16)
    }
    return r
}
function hexagonv_subh(a: integer, b: integer, a_hi: boolean, b_hi: boolean, shift16: boolean, sat: boolean) -> integer {
    let mutable x = a & 0xffff
    let mutable y = b & 0xffff
    if a_hi then { x = hexagonv_hi(a) }
    if b_hi then { y = hexagonv_hi(b) }
    let mutable r = arch.usub(x, y, 16) & 0xffff
    if sat then {
        r = arch.sat_s(arch.sx(x, 16) - arch.sx(y, 16), 16) & 0xffff
    }
    if shift16 then {
        return hexagonv_s32(r << 16)
    }
    return r
}
function hexagonv_abs_r(a: integer, sat: boolean) -> integer {
    let x = arch.sx(a, 32)
    if sat then {
        return hexagonv_s32(arch.sat_s(math.abs(x), 32))
    }
    if x >= 0 then { return x }
    return hexagonv_s32(arch.usub(0, x, 32))
}
function hexagonv_neg_r(a: integer, sat: boolean) -> integer {
    if sat then {
        return hexagonv_s32(arch.sat_s(-arch.sx(a, 32), 32))
    }
    return hexagonv_s32(arch.usub(0, a, 32))
}
function hexagonv_abs_p(a: integer) -> integer {
    if a >= 0 then { return a }
    let (r, _c) = bits.sub(0, a)
    return r
}
function hexagonv_neg_p(a: integer) -> integer {
    let (r, _c) = bits.sub(0, a)
    return r
}
function hexagonv_min_rr(a: integer, b: integer, signed: boolean) -> integer {
    if signed then {
        if arch.sx(a, 32) < arch.sx(b, 32) then { return hexagonv_s32(a) }
        return hexagonv_s32(b)
    }
    if arch.ux(a, 32) < arch.ux(b, 32) then { return hexagonv_s32(a) }
    return hexagonv_s32(b)
}
function hexagonv_max_rr(a: integer, b: integer, signed: boolean) -> integer {
    if signed then {
        if arch.sx(a, 32) > arch.sx(b, 32) then { return hexagonv_s32(a) }
        return hexagonv_s32(b)
    }
    if arch.ux(a, 32) > arch.ux(b, 32) then { return hexagonv_s32(a) }
    return hexagonv_s32(b)
}
function hexagonv_min_pp(a: integer, b: integer, signed: boolean) -> integer {
    if signed then {
        if a < b then { return a }
        return b
    }
    if arch.ult(a, b, 64) then { return a }
    return b
}
function hexagonv_max_pp(a: integer, b: integer, signed: boolean) -> integer {
    if signed then {
        if a > b then { return a }
        return b
    }
    if arch.ult(b, a, 64) then { return a }
    return b
}
function hexagonv_sat_r(a: integer, dst_w: integer, unsigned: boolean) -> integer {
    if unsigned then {
        if arch.sx(a, 32) < 0 then { return 0 }
        return hexagonv_s32(arch.sat_u(arch.sx(a, 32), dst_w))
    }
    return hexagonv_s32(arch.sat_s(arch.sx(a, 32), dst_w))
}
function hexagonv_sat_p_to_r(a: integer, unsigned: boolean, sat: boolean) -> integer {
    if unsigned then {
        if a < 0 then { return 0 }
        if sat and arch.ult(0x7fffffff, a, 64) then { return 0x7fffffff }
        return hexagonv_s32(a)
    }
    if sat then { return hexagonv_s32(arch.sat_s(a, 32)) }
    return hexagonv_s32(a)
}
function hexagonv_round_p_to_r(a: integer) -> integer {
    // round fixed-point Q32 value in a 64-bit pair to a 32-bit scalar
    let (rounded, _c) = bits.add(a, 0x80000000)
    return hexagonv_s32(arch.sat_s(arch.sar(rounded, 32, 64), 32))
}
function hexagonv_round_right(a: integer, n: integer, w: integer, sat: boolean, even: boolean) -> integer {
    let x = arch.sx(a, w)
    if n <= 0 then { return arch.ux(a, w) }
    if n >= w then {
        if x >= 0 then { return 0 }
        return bits.mask(w)
    }
    let base = x >> n
    let rem = arch.ux(x, n)
    let half = 1 << (n - 1)
    let mutable r = base
    if even then {
        if rem > half or (rem == half and (base & 1) == 1) then { r = base + 1 }
    } else {
        if rem >= half then { r = base + 1 }
    }
    if sat then { return arch.sat_s(r, w) & bits.mask(w) }
    return r & bits.mask(w)
}

// ---- shifts / rotates (32 and 64 bit) -------------------------------------
function hexagonv_asl(v: integer, n: integer, w: integer, sat: boolean) -> integer {
    let x = arch.sx(v, w)
    let s = ((n % w) + w) % w
    if sat then {
        if s == 0 then { return arch.ux(v, w) }
        if w <= 32 then {
            return arch.sat_s(x << s, w) & bits.mask(w)
        }
        let hi = limits.INT64_MAX >> s
        let lo = limits.INT64_MIN >> s
        if x > hi then { return limits.INT64_MAX }
        if x < lo then { return limits.INT64_MIN }
        return arch.ushl(v, s, w)
    }
    return arch.ushl(v, s, w)
}
function hexagonv_asr(v: integer, n: integer, w: integer, rnd: boolean, sat: boolean) -> integer {
    let x = arch.sx(v, w)
    let s = ((n % w) + w) % w
    if sat then {
        if w <= 32 then { return arch.sat_s(arch.sar(v, s, w), w) & bits.mask(w) }
        return arch.sar(v, s, w)
    }
    if rnd and s > 0 then {
        if w <= 32 then {
            let base = arch.sar(v, s, w)
            let rem = arch.ux(v, s)
            let half = 1 << (s - 1)
            if rem >= half then { return arch.ux(arch.uadd(base, 1, w), w) }
            return base
        }
        return (x + (1 << (s - 1))) >> s
    }
    return arch.sar(v, s, w)
}
function hexagonv_lsr(v: integer, n: integer, w: integer) -> integer {
    let s = ((n % w) + w) % w
    return arch.ushr(v, s, w)
}
function hexagonv_rol(v: integer, n: integer, w: integer) -> integer {
    let s = ((n % w) + w) % w
    return arch.rotl(v, s, w)
}
function hexagonv_asrrnd(v: integer, n: integer, w: integer) -> integer {
    return hexagonv_asr(v, n, w, true, false)
}
function hexagonv_shift_val(v: integer, n: integer, w: integer, kind: integer) -> integer {
    // kind: 0 asl, 1 asr, 2 lsr, 3 rol, 4 asr:rnd
    if kind == 0 then { return arch.ushl(v, ((n % w) + w) % w, w) }
    if kind == 1 then { return arch.sar(v, ((n % w) + w) % w, w) }
    if kind == 2 then { return arch.ushr(v, ((n % w) + w) % w, w) }
    if kind == 3 then { return arch.rotl(v, ((n % w) + w) % w, w) }
    return hexagonv_asr(v, n, w, true, false)
}
function hexagonv_shift_acc(acc: integer, v: integer, n: integer, w: integer, kind: integer, op: integer) -> integer {
    let val = hexagonv_shift_val(v, n, w, kind)
    return hexagonv_acc_val(acc, val, w, op)
}
function hexagonv_extract_bits(a: integer, pos: integer, length: integer, w: integer) -> integer {
    let total = w
    let start = ((pos % total) + total) % total
    let mutable len = length
    if len <= 0 or len > total then { len = total }
    let x = arch.ux(a, total)
    let mutable out = 0
    let mutable k = 0
    while k < len {
        let bit = arch.ushr(x, (start + k) % total, total) & 1
        out = out | (bit << k)
        k += 1
    }
    return out & bits.mask(len)
}
function hexagonv_insert_bits(dst: integer, src: integer, pos: integer, length: integer, w: integer) -> integer {
    let total = w
    let start = ((pos % total) + total) % total
    let mutable len = length
    if len <= 0 then { len = 0 }
    if len > total then { len = total }
    let mutable out = arch.ux(dst, total)
    let mutable k = 0
    while k < len {
        let b = arch.ushr(arch.ux(src, total), k, total) & 1
        let sh = (start + k) % total
        if b == 1 then {
            out = out | (1 << sh)
        } else {
            out = out & (~(1 << sh))
        }
        k += 1
    }
    return out & bits.mask(total)
}

// ---- bitwise scalar --------------------------------------------------------
function hexagonv_and_rr(a: integer, b: integer) -> integer {
    return hexagonv_s32(a & b)
}
function hexagonv_or_rr(a: integer, b: integer, w: integer) -> integer {
    return arch.ux(a | b, w)
}
function hexagonv_or_s32(a: integer, b: integer) -> integer {
    return hexagonv_s32(a | b)
}
function hexagonv_xor_rr(a: integer, b: integer, w: integer) -> integer {
    return arch.ux(a ^ b, w)
}
function hexagonv_xor_s32(a: integer, b: integer) -> integer {
    return hexagonv_s32(a ^ b)
}
function hexagonv_not_r(a: integer) -> integer {
    return hexagonv_s32(~a)
}
function hexagonv_not_p(a: integer) -> integer {
    return ~a
}
function hexagonv_andnot_r(a: integer, b: integer) -> integer {
    return hexagonv_s32(b & ~a)
}
function hexagonv_ornot_r(a: integer, b: integer) -> integer {
    return hexagonv_s32(b | ~a)
}
function hexagonv_andnot_p(a: integer, b: integer) -> integer {
    return b & ~a
}
function hexagonv_ornot_p(a: integer, b: integer) -> integer {
    return b | ~a
}
function hexagonv_acc_val(acc: integer, t: integer, w: integer, op: integer) -> integer {
    let ac = arch.ux(acc, w)
    let tv = arch.ux(t, w)
    let mutable r = 0
    if op == 0 then { r = arch.ux(arch.uadd(ac, tv, w), w) }
    else if op == 1 then { r = arch.ux(arch.usub(ac, tv, w), w) }
    else if op == 2 then { r = ac & tv }
    else if op == 3 then { r = ac | tv }
    else { r = ac ^ tv }
    return r & bits.mask(w)
}
function hexagonv_acc_logic(acc: integer, a: integer, b: integer, w: integer, inner: integer, outer: integer, inv_b: boolean) -> integer {
    let x = arch.ux(a, w)
    let mutable y = arch.ux(b, w)
    if inv_b then { y = (~y) & bits.mask(w) }
    let mutable t = 0
    if inner == 0 then { t = x & y }
    else if inner == 1 then { t = x | y }
    else { t = x ^ y }
    return hexagonv_acc_val(acc, t, w, outer)
}
function hexagonv_acc_add(acc: integer, a: integer, b: integer, w: integer) -> integer {
    return hexagonv_acc_val(acc, arch.uadd(a, b, w), w, 0)
}
function hexagonv_acc_nac(acc: integer, a: integer, b: integer, w: integer) -> integer {
    return hexagonv_acc_val(acc, arch.uadd(a, b, w), w, 1)
}
function hexagonv_acc_sub_acc(acc: integer, a: integer, b: integer, w: integer) -> integer {
    return hexagonv_acc_val(acc, arch.usub(a, b, w), w, 0)
}

// ---- scalar bit scans / counts --------------------------------------------
function hexagonv_clz(v: integer, w: integer) -> integer {
    let x = arch.ux(v, w)
    let mutable n = 0
    let mutable i = 0
    while i < w {
        if (x & (1 << (w - 1 - i))) != 0 then { return n }
        n += 1
        i += 1
    }
    return w
}
function hexagonv_clo(v: integer, w: integer) -> integer {
    let x = arch.ux(v, w)
    let mutable n = 0
    let mutable i = 0
    while i < w {
        if (x & (1 << (w - 1 - i))) == 0 then { return n }
        n += 1
        i += 1
    }
    return w
}
function hexagonv_clb(v: integer, w: integer) -> integer {
    let x = arch.ux(v, w)
    let sign = (x >> (w - 1)) & 1
    let mutable n = 0
    let mutable i = 0
    while i < w {
        let b = (x >> (w - 1 - i)) & 1
        if b != sign then { return n }
        n += 1
        i += 1
    }
    return n
}
function hexagonv_normamt(v: integer, w: integer) -> integer {
    return hexagonv_clb(v, w)
}
function hexagonv_ctz(v: integer, w: integer) -> integer {
    let x = arch.ux(v, w)
    let mutable n = 0
    let mutable i = 0
    while i < w {
        if ((x >> i) & 1) != 0 then { return n }
        n += 1
        i += 1
    }
    return w
}
function hexagonv_cto(v: integer, w: integer) -> integer {
    let x = arch.ux(v, w)
    let mutable n = 0
    let mutable i = 0
    while i < w {
        if ((x >> i) & 1) == 0 then { return n }
        n += 1
        i += 1
    }
    return w
}
function hexagonv_popcount(v: integer, w: integer) -> integer {
    let x = arch.ux(v, w)
    let mutable n = 0
    let mutable i = 0
    while i < w {
        n += (x >> i) & 1
        i += 1
    }
    return n
}
function hexagonv_parity(v: integer, w: integer) -> integer {
    return hexagonv_popcount(v, w) & 1
}
function hexagonv_revbits(v: integer, w: integer) -> integer {
    let x = arch.ux(v, w)
    let mutable out = 0
    let mutable i = 0
    while i < w {
        if ((x >> i) & 1) != 0 then { out = out | (1 << (w - 1 - i)) }
        i += 1
    }
    return out & bits.mask(w)
}
function hexagonv_swiz(v: integer) -> integer {
    let x = arch.ux(v, 32)
    return hexagonv_s32(((x & 0xff) << 24) | ((x & 0xff00) << 8) | ((x >> 8) & 0xff00) | ((x >> 24) & 0xff))
}
function hexagonv_modwrap(a: integer, b: integer) -> integer {
    let x = arch.sx(a, 32)
    let m = arch.sx(b, 32)
    if m == 0 then { return x }
    let mutable r = x % m
    if r < 0 then {
        if m > 0 then { r += m } else { r -= m }
    }
    return hexagonv_s32(r)
}
function hexagonv_mask_range(pos: integer, length: integer) -> integer {
    let mutable out = 0
    let mutable i = 0
    while i < length {
        out = out | (1 << ((pos + i) & 31))
        i += 1
    }
    return hexagonv_s32(out)
}
function hexagonv_clip_signed(a: integer, n: integer) -> integer {
    if n <= 0 then { return 0 }
    if n >= 32 then { return hexagonv_s32(a) }
    return hexagonv_s32(arch.sat_s(arch.sx(a, 32), n))
}

// ---- scalar multiply family -------------------------------------------------
function hexagonv_mpy_sel(a: integer, b: integer, a_hi: boolean, b_hi: boolean, unsigned: boolean) -> integer {
    let mutable x = a & 0xffff
    let mutable y = b & 0xffff
    if a_hi then { x = hexagonv_hi(a) }
    if b_hi then { y = hexagonv_hi(b) }
    if unsigned then {
        return x * y
    }
    return arch.sx(x, 16) * arch.sx(y, 16)
}
function hexagonv_mpy_r(a: integer, b: integer, a_hi: boolean, b_hi: boolean, unsigned: boolean, s1: boolean, rnd: boolean, sat: boolean) -> integer {
    let mutable p = hexagonv_mpy_sel(a, b, a_hi, b_hi, unsigned)
    if s1 then { p = p * 2 }
    if rnd and not s1 then { p = p + 0x40000000 }
    if sat then {
        return hexagonv_s32(arch.sat_s(p, 32))
    }
    return hexagonv_s32(p)
}
function hexagonv_mpy_w(a: integer, b: integer, a_hi: boolean, b_hi: boolean, unsigned: boolean, s1: boolean, rnd: boolean, sat: boolean) -> integer {
    let mutable p = hexagonv_mpy_sel(a, b, a_hi, b_hi, unsigned)
    if s1 then { p = p * 2 }
    if rnd and not s1 then { p = p + 1 }
    if sat then {
        if unsigned then {
            if p < 0 then { p = 0 } else if arch.ult(0xffffffff, p, 64) then { p = 0xffffffff }
        } else {
            p = arch.sat_s(p, 32)
        }
    }
    let low = arch.ux(p, 32)
    let mutable hi = 0
    if p < 0 then { hi = 0xffffffff } else { hi = arch.ushr(p, 32, 64) & 0xffffffff }
    return arch.ushl(arch.ux(hi, 32), 32, 64) | low
}
function hexagonv_mpy_full32_w(a: integer, b: integer, unsigned: boolean) -> integer {
    if unsigned then {
        let x = arch.ux(a, 32)
        let y = arch.ux(b, 32)
        let (lo, hi) = bits.mul32(x, y)
        return arch.ushl(arch.ux(hi, 32), 32, 64) | arch.ux(lo, 32)
    }
    return arch.sx(a, 32) * arch.sx(b, 32)
}
function hexagonv_mpy_acc(acc: integer, a: integer, b: integer, a_hi: boolean, b_hi: boolean, unsigned: boolean, s1: boolean, rnd: boolean, sat: boolean, w: integer, sub: boolean) -> integer {
    let mutable v = hexagonv_mpy_sel(a, b, a_hi, b_hi, unsigned)
    if s1 then { v = v * 2 }
    if rnd and not s1 then { v = v + 1 }
    if w <= 32 then {
        let mutable r = arch.sx(acc, 32) + v
        if sub then { r = arch.sx(acc, 32) - v }
        if sat then { r = arch.sat_s(r, 32) }
        return hexagonv_s32(r)
    }
    let mutable r = 0
    if sat then {
        if sub then { r = arch.sat_sub_s64(acc, v) } else { r = arch.sat_add_s64(acc, v) }
    } else {
        if sub then {
            let (lo, _c) = bits.sub(acc, v)
            r = lo
        } else {
            let (lo, _c) = bits.add(acc, v)
            r = lo
        }
    }
    return r
}
function hexagonv_mpy32_acc(acc: integer, a: integer, b: integer, unsigned: boolean, s1: boolean, sat: boolean, w: integer, sub: boolean) -> integer {
    let mutable p = hexagonv_mpy_full32_w(a, b, unsigned)
    if s1 then { p = arch.sat_add_s64(p, p) }
    if w <= 32 then {
        let mutable r = arch.sx(acc, 32) + arch.sx(p, 32)
        if sub then { r = arch.sx(acc, 32) - arch.sx(p, 32) }
        if sat then { r = arch.sat_s(r, 32) }
        return hexagonv_s32(r)
    }
    let mutable r = 0
    if sat then {
        if sub then { r = arch.sat_sub_s64(acc, p) } else { r = arch.sat_add_s64(acc, p) }
    } else {
        if sub then {
            let (lo, _c) = bits.sub(acc, p)
            r = lo
        } else {
            let (lo, _c) = bits.add(acc, p)
            r = lo
        }
    }
    return r
}
function hexagonv_mpyi(a: integer, b: integer, w: integer, sat: boolean) -> integer {
    let p = arch.sx(a, 32) * arch.sx(b, 32)
    if w <= 32 then {
        let mutable r = p
        if sat then { r = arch.sat_s(r, 32) }
        return hexagonv_s32(r)
    }
    let mutable r = p
    if sat then { r = arch.sat_s(r, 64) }
    return r
}
function hexagonv_mpysu(a: integer, b: integer, w: integer) -> integer {
    let p = arch.sx(a, 32) * arch.ux(b, 32)
    if w <= 32 then { return hexagonv_s32(p) }
    return p
}
function hexagonv_mpyui(a: integer, b: integer, w: integer) -> integer {
    let (lo, hi) = bits.mul32(arch.ux(a, 32), arch.ux(b, 32))
    if w <= 32 then { return hexagonv_s32(lo) }
    return arch.ushl(arch.ux(hi, 32), 32, 64) | arch.ux(lo, 32)
}
function hexagonv_mpy_add_imm(acc: integer, a: integer, imm: integer, w: integer) -> integer {
    let p = hexagonv_s32(arch.sx(a, 32) * imm)
    return hexagonv_s32(arch.sx(acc, 32) + p)
}
function hexagonv_addasl(a: integer, b: integer, shift: integer) -> integer {
    return hexagonv_s32(arch.sx(a, 32) + arch.sx(arch.ushl(b, shift, 32), 32))
}

// complex multiply on packed 16-bit real/imag pairs in Rs32/Rt32
function hexagonv_cmpy_part(a: integer, b: integer, conj: boolean, s1: boolean, rnd: boolean, sat: boolean, w: integer) -> integer {
    let ar = hexagonv_s16(a & 0xffff)
    let ai = hexagonv_s16(hexagonv_hi(a))
    let br = hexagonv_s16(b & 0xffff)
    let mutable bi = hexagonv_s16(hexagonv_hi(b))
    if conj then { bi = -bi }
    let pr = ar * br - ai * bi
    let pi = ar * bi + ai * br
    if w <= 32 then {
        let mutable p = pr
        if s1 then { p = p * 2 }
        if rnd then { p = p + 0x4000 }
        if sat then { p = arch.sat_s(p, 32) }
        return hexagonv_s32(p)
    }
    let mutable pr2 = pr
    let mutable pi2 = pi
    if s1 then { pr2 = pr2 * 2; pi2 = pi2 * 2 }
    if rnd then { pr2 = pr2 + 0x4000; pi2 = pi2 + 0x4000 }
    if sat then {
        pr2 = arch.sx(arch.sat_s(pr2, 32), 32)
        pi2 = arch.sx(arch.sat_s(pi2, 32), 32)
    }
    return arch.ushl(arch.ux(pi2, 32), 32, 64) | arch.ux(pr2, 32)
}
function hexagonv_cmpy_acc(acc: integer, a: integer, b: integer, conj: boolean, s1: boolean, rnd: boolean, sat: boolean, w: integer, sub: boolean) -> integer {
    let v = hexagonv_cmpy_part(a, b, conj, s1, rnd, sat, w)
    if w <= 32 then {
        let mutable r = arch.sx(acc, 32) + arch.sx(v, 32)
        if sub then { r = arch.sx(acc, 32) - arch.sx(v, 32) }
        if sat then { r = arch.sat_s(r, 32) }
        return hexagonv_s32(r)
    }
    let lo = arch.sx(acc, 32)
    let hi = arch.sx(arch.ushr(arch.ux(acc, 64), 32, 64), 32)
    let vl = arch.sx(arch.ux(v, 32), 32)
    let vh = arch.sx(arch.ushr(arch.ux(v, 64), 32, 64), 32)
    let mutable rl = lo + vl
    let mutable rh = hi + vh
    if sub then { rl = lo - vl; rh = hi - vh }
    if sat then {
        rh = arch.sat_s(rh, 32)
        rl = arch.sat_s(rl, 32)
    }
    return arch.ushl(arch.ux(rh, 32), 32, 64) | arch.ux(rl, 32)
}

// ---- scalar floating point -------------------------------------------------
function hexagonv_sfop(a: float, b: float, op: integer) -> float {
    let mutable r = 0.0
    if op == 0 then { r = a + b }
    else if op == 1 then { r = a - b }
    else if op == 2 then { r = a * b }
    else if op == 3 then {
        if a < b then { r = a } else { r = b }
    } else if op == 4 then {
        if a > b then { r = a } else { r = b }
    } else { r = a }
    return arch.f32(r)
}
function hexagonv_sfmax(a: float, b: float) -> float {
    if math.is_nan(a) then { return b }
    if math.is_nan(b) then { return a }
    if a > b then { return arch.f32(a) }
    return arch.f32(b)
}
function hexagonv_sfmin(a: float, b: float) -> float {
    if math.is_nan(a) then { return b }
    if math.is_nan(b) then { return a }
    if a < b then { return arch.f32(a) }
    return arch.f32(b)
}
function hexagonv_sffixup(a: float, b: float, kind: integer) -> float {
    if kind == 0 then {
        let m = math.abs(a)
        if m == 0.0 then { return 0.0 }
        let e = math.floor(math.log2(m))
        return arch.f32(math.pow(2.0, e))
    }
    if kind == 1 then {
        let s = hexagonv_sffixup(a, 1.0, 0)
        if s == 0.0 then { return arch.f32(a) }
        return arch.f32(a * s)
    }
    let s = hexagonv_sffixup(b, 1.0, 0)
    if s == 0.0 then { return 1.0 }
    return arch.f32(s)
}
function hexagonv_sfmpy_extra(a: float, b: float, kind: integer) -> float {
    let p = arch.f32(a * b)
    let mutable s = 1.0
    let mutable k = kind
    if k < 0 then { k = -k }
    while k > 0 {
        s = s * 2.0
        k -= 1
    }
    if kind < 0 then { return arch.f32(p / s) }
    return arch.f32(p * s)
}
function hexagonv_cvt_rnd(x: float, mode: integer) -> integer {
    let mutable v = x
    if mode == 0 then { v = math.round_ties_even(x) }
    else if mode == 1 then { v = math.floor(x) }
    else if mode == 2 then { v = math.ceil(x) }
    else if mode == 3 then { v = math.trunc(x) }
    else {
        if x >= 0.0 then { v = math.floor(x + 0.5) } else { v = math.ceil(x - 0.5) }
    }
    if math.is_nan(v) then { return 0 }
    if v >= 9223372036854775807.0 then { return limits.INTEGER_MAX }
    if v <= -9223372036854775808.0 then { return limits.INTEGER_MIN }
    return v as integer
}
function hexagonv_sf_to_int(x: float, unsigned: boolean, chop: boolean, w: integer) -> integer {
    let rnd_v = hexagonv_cvt_rnd(x, 0)
    let trunc_v = hexagonv_cvt_rnd(x, 3)
    let mutable v = rnd_v
    if chop then { v = trunc_v }
    if unsigned then {
        if x < 0.0 then { return 0 }
        if w <= 32 then {
            if x >= 4294967296.0 then { return hexagonv_s32(0xffffffff) }
            return hexagonv_s32(v)
        }
        if x >= 9223372036854775808.0 then { return limits.INTEGER_MAX }
        return v
    }
    if w <= 32 then { return hexagonv_s32(arch.sat_s(v, 32)) }
    return arch.sat_s(v, 64)
}
function hexagonv_f64_to_int(x: float, unsigned: boolean, chop: boolean, w: integer) -> integer {
    return hexagonv_sf_to_int(x, unsigned, chop, w)
}
function hexagonv_int_to_sf(a: integer, unsigned: boolean, w: integer) -> float {
    let mutable v = arch.sx(a, w)
    if unsigned then {
        v = arch.ux(a, w)
        if w >= 64 and a < 0 then {
            let hi = arch.ushr(a, 1, 64)
            let lo = a & 1
            return arch.f32((hi as float) * 2.0 + (lo as float))
        }
    }
    return arch.f32(v as float)
}
function hexagonv_f32_to_f64(a: float) -> float {
    return arch.f32(a)
}
function hexagonv_f64_to_f32(a: float) -> float {
    return arch.f32(a)
}
function hexagonv_fclass(x: float, is_single: boolean) -> integer {
    // Returns class mask bit: 1 zero, 2 denormal, 4 normal, 8 infinity, 16 NaN.
    let mutable bits_v = math.to_bits(x)
    let mutable exp_w = 11
    let mutable frac_w = 52
    if is_single then {
        bits_v = arch.f32_bits(x)
        exp_w = 8
        frac_w = 23
    }
    let exp = arch.ushr(bits_v, frac_w, exp_w + frac_w) & bits.mask(exp_w)
    let frac = bits_v & bits.mask(frac_w)
    if exp == bits.mask(exp_w) then {
        if frac == 0 then { return 8 }
        return 16
    }
    if exp == 0 then {
        if frac == 0 then { return 1 }
        return 2
    }
    return 4
}
function hexagonv_fclass_match(x: float, imm: integer, is_single: boolean) -> integer {
    let c = hexagonv_fclass(x, is_single)
    if (c & imm) != 0 then { return 1 }
    return 0
}
function hexagonv_mem_read(mem: [integer], pos: integer, nbytes: integer) -> integer {
    return arch.r2_mem_read(mem, pos, nbytes)
}
function hexagonv_mem_write(mem: [integer], pos: integer, nbytes: integer, val: integer) -> [integer] {
    let mutable m = mem
    let mutable k = 0
    let mutable v = val
    while k < nbytes {
        let idx = pos + k
        if idx >= 0 and idx < m.length() then {
            m[idx] = arch.ux(v, 8)
        }
        v = arch.ushr(v, 8, 64)
        k += 1
    }
    return m
}

// ---- scalar predicate register helpers (p = 0/1 or 8-bit lane mask) ---------
function hexagonv_pbit(b: boolean) -> integer {
    if b then { return 1 }
    return 0
}
function hexagonv_p_cmp_scalar(a: integer, b: integer, kind: integer, unsigned: boolean) -> integer {
    // kind: 0 eq, 1 gt, 2 ge, 3 lt, 4 ltu, 5 gtu, 6 geu, 7 neq
    let xs = arch.sx(a, 32)
    let ys = arch.sx(b, 32)
    let au = arch.ux(a, 32)
    let bu = arch.ux(b, 32)
    let mutable t = false
    if kind == 0 then { t = a == b }
    else if kind == 1 then {
        if unsigned then { t = arch.ult(bu, au, 32) } else { t = xs > ys }
    } else if kind == 2 then {
        if unsigned then { t = not arch.ult(au, bu, 32) } else { t = xs >= ys }
    } else if kind == 3 then {
        if unsigned then { t = arch.ult(au, bu, 32) } else { t = xs < ys }
    } else if kind == 4 then { t = arch.ult(au, bu, 32) }
    else if kind == 5 then { t = arch.ult(bu, au, 32) }
    else if kind == 6 then { t = not arch.ult(au, bu, 32) }
    else { t = a != b }
    return hexagonv_pbit(t)
}
function hexagonv_p_cmp_pair(a: integer, b: integer, kind: integer, unsigned: boolean) -> integer {
    let mutable t = false
    if kind == 0 then { t = a == b }
    else if kind == 1 then {
        if unsigned then { t = arch.ult(b, a, 64) } else { t = a > b }
    } else if kind == 2 then {
        if unsigned then { t = not arch.ult(a, b, 64) } else { t = a >= b }
    } else if kind == 3 then {
        if unsigned then { t = arch.ult(a, b, 64) } else { t = a < b }
    } else if kind == 4 then { t = arch.ult(a, b, 64) }
    else if kind == 5 then { t = arch.ult(b, a, 64) }
    else if kind == 6 then { t = not arch.ult(a, b, 64) }
    else { t = a != b }
    return hexagonv_pbit(t)
}
function hexagonv_p_cmp_imm(a: integer, imm: integer, kind: integer, unsigned: boolean, signed_imm: boolean, imm_bits: integer) -> integer {
    let xs = arch.sx(a, 32)
    let au = arch.ux(a, 32)
    let mutable y = imm
    if signed_imm then { y = arch.sx(imm, imm_bits) } else { y = arch.ux(imm, imm_bits) }
    let yu = arch.ux(y, 32)
    let mutable t = false
    if kind == 0 then { t = au == yu }
    else if kind == 1 then {
        if unsigned then { t = arch.ult(yu, au, 32) } else { t = xs > y }
    } else if kind == 2 then {
        if unsigned then { t = not arch.ult(au, yu, 32) } else { t = xs >= y }
    } else if kind == 3 then {
        if unsigned then { t = arch.ult(au, yu, 32) } else { t = xs < y }
    } else if kind == 4 then { t = arch.ult(au, yu, 32) }
    else if kind == 5 then { t = arch.ult(yu, au, 32) }
    else if kind == 6 then { t = not arch.ult(au, yu, 32) }
    else { t = au != yu }
    return hexagonv_pbit(t)
}
function hexagonv_p_not(a: integer) -> integer {
    return (~a) & 0xff
}
function hexagonv_p_and(a: integer, b: integer, inv_b: boolean) -> integer {
    let mutable y = b & 0xff
    if inv_b then { y = (~y) & 0xff }
    return a & y
}
function hexagonv_p_or(a: integer, b: integer, inv_b: boolean) -> integer {
    let mutable y = b & 0xff
    if inv_b then { y = (~y) & 0xff }
    return (a | y) & 0xff
}
function hexagonv_p_xor(a: integer, b: integer) -> integer {
    return (a ^ b) & 0xff
}
function hexagonv_p_all8(a: integer) -> integer {
    if (a & 0xff) == 0xff then { return 0xff }
    return 0
}
function hexagonv_p_any8(a: integer) -> integer {
    if (a & 0xff) != 0 then { return 0xff }
    return 0
}
function hexagonv_p_and_and(a: integer, b: integer, c: integer, inv_c: boolean, outer_and: boolean) -> integer {
    let mutable cu = c & 0xff
    if inv_c then { cu = (~cu) & 0xff }
    let mutable inner = 0
    if outer_and then { inner = b & cu } else { inner = (b | cu) & 0xff }
    return a & inner
}
function hexagonv_p_or_and(a: integer, b: integer, c: integer, inv_c: boolean, inner_and: boolean) -> integer {
    let mutable cu = c & 0xff
    if inv_c then { cu = (~cu) & 0xff }
    let mutable inner = 0
    if inner_and then { inner = b & cu } else { inner = (b | cu) & 0xff }
    return (a | inner) & 0xff
}
function hexagonv_p_bitsset(rs: integer, rt: integer, width: integer) -> integer {
    let x = arch.ux(rs, width)
    let m = arch.ux(rt, width)
    if m == 0 then { return 1 }
    if (x & m) == m then { return 1 }
    return 0
}
function hexagonv_p_bitsclr(rs: integer, rt: integer, width: integer) -> integer {
    let x = arch.ux(rs, width)
    let m = arch.ux(rt, width)
    if (x & m) == 0 then { return 1 }
    return 0
}
function hexagonv_p_tstbit(rs: integer, bit: integer, neg: boolean) -> integer {
    let idx = bit & 31
    let set = ((arch.ux(rs, 32) >> idx) & 1) != 0
    if neg then {
        if set then { return 0 }
        return 1
    }
    if set then { return 1 }
    return 0
}
function hexagonv_p_lane_mask(a: integer, b: integer, is64: boolean, lane_w: integer, kind: integer, unsigned: boolean) -> integer {
    let mutable nbytes = 4
    if is64 then { nbytes = 8 }
    let nl = nbytes * 8 / lane_w
    let mutable mask = 0
    let mutable i = 0
    while i < nl {
        let mutable xa = 0
        let mutable ya = 0
        if lane_w == 8 then {
            xa = arch.ushr(a, i * 8, 32) & 0xff
            ya = arch.ushr(b, i * 8, 32) & 0xff
        } else if lane_w == 16 then {
            xa = arch.ushr(a, i * 16, 32) & 0xffff
            ya = arch.ushr(b, i * 16, 32) & 0xffff
        } else {
            xa = arch.ux(a, 32)
            ya = arch.ux(b, 32)
        }
        let xs = arch.sx(xa, lane_w)
        let ys = arch.sx(ya, lane_w)
        let mutable t = false
        if kind == 0 then { t = xa == ya }
        else if kind == 1 then {
            if unsigned then { t = arch.ult(ya, xa, lane_w) } else { t = xs > ys }
        } else if kind == 2 then {
            if unsigned then { t = not arch.ult(xa, ya, lane_w) } else { t = xs >= ys }
        } else if kind == 3 then {
            if unsigned then { t = arch.ult(xa, ya, lane_w) } else { t = xs < ys }
        } else if kind == 5 then { t = arch.ult(ya, xa, lane_w) }
        else { t = xs != ys }
        if t then {
            let span = lane_w / 8
            let mutable k = 0
            while k < span {
                mask = mask | (1 << (i * span + k))
                k += 1
            }
        }
        i += 1
    }
    return mask & 0xff
}
function hexagonv_p_lane_mask64(a: integer, b: integer, lane_w: integer, kind: integer, unsigned: boolean) -> integer {
    let ma = arch.ux(a, 32)
    let mb = arch.ux(b, 32)
    return hexagonv_p_lane_mask(ma, mb, true, lane_w, kind, unsigned)
}
function hexagonv_p_vitpack(ps: integer, pt: integer) -> integer {
    let x = arch.ux(ps, 32)
    let y = arch.ux(pt, 32)
    let mutable out = 0
    let mutable k_i = 0
    while k_i < 4 {
        out = out | (((x >> k_i) & 1) << k_i)
        out = out | (((y >> k_i) & 1) << (k_i + 4))
        k_i += 1
    }
    return out
}
function hexagonv_p_fastcorner9(ps: integer, pt: integer) -> integer {
    // S2_fastcorner9: predicate is true if two 8-bit patterns form a "corner"
    // (any bit where ps has 1 and pt has a 0 neighbour).
    let x = ps & 0xff
    let y = pt & 0xff
    let mutable out = 0
    let mutable k_i = 0
    while k_i < 8 {
        let a = (x >> k_i) & 1
        let b = (y >> k_i) & 1
        if a != b then { out = out | (1 << k_i) }
        k_i += 1
    }
    return out
}
function hexagonv_p_mask_p(pt: integer) -> integer {
    // mask(Pt4): expand each predicate bit to a byte of 0x00/0xff in a 64-bit pair
    let mutable out = 0
    let mutable k_i = 0
    while k_i < 8 {
        if ((pt >> k_i) & 1) != 0 then { out = out | (0xff << (k_i * 8)) }
        k_i += 1
    }
    return out
}
function hexagonv_p_mux_val(pu: integer, rs: integer, rt: integer, is64: boolean) -> integer {
    if (pu & 1) != 0 then {
        if is64 then { return rs }
        return hexagonv_s32(rs)
    }
    if is64 then { return rt }
    return hexagonv_s32(rt)
}

// ---- scalar pair (P) lane-wise ops -----------------------------------------
function hexagonv_p_lanes(a: integer, is64: boolean, lane_w: integer, unsigned: boolean) -> [integer] {
    let mutable out: [integer] = []
    let mutable nbytes = 4
    if is64 then { nbytes = 8 }
    let nl = nbytes * 8 / lane_w
    let mutable i = 0
    while i < nl {
        let mutable v = 0
        if lane_w == 8 then {
            if is64 then { v = arch.ushr(a, i * 8, 64) & 0xff } else { v = arch.ushr(a, i * 8, 32) & 0xff }
        } else if lane_w == 16 then {
            if is64 then { v = arch.ushr(a, i * 16, 64) & 0xffff } else { v = arch.ushr(a, i * 16, 32) & 0xffff }
        } else {
            if is64 then {
                if i == 0 then { v = arch.ux(a, 32) } else { v = arch.ux(arch.ushr(a, 32, 64), 32) }
            } else { v = arch.ux(a, 32) }
        }
        out.push(v & bits.mask(lane_w))
        i += 1
    }
    return out
}
function hexagonv_p_pack(lanes: [integer], is64: boolean, lane_w: integer) -> integer {
    let mutable out = 0
    let mutable i = 0
    while i < lanes.length() {
        let lane = arch.ux(lanes[i], lane_w)
        let sh = i * lane_w
        if is64 then {
            out = out | arch.ushl(lane, sh, 64)
        } else {
            out = out | arch.ushl(lane, sh, 32)
        }
        i += 1
    }
    let mutable bw = 32
    if is64 then { bw = 64 }
    return arch.ux(out, bw)
}
function hexagonv_p_bin(a: integer, b: integer, is64: boolean, lane_w: integer, op: integer, sat: boolean, rnd: boolean, unsigned: boolean) -> integer {
    // op: 0 add, 1 sub(a-b), 2 avg, 3 navg, 4 max, 5 min, 6 absdiff
    let al = hexagonv_p_lanes(a, is64, lane_w, unsigned)
    let bl = hexagonv_p_lanes(b, is64, lane_w, unsigned)
    let mutable out: [integer] = []
    let mutable i = 0
    while i < al.length() and i < bl.length() {
        let x = al[i]
        let y = bl[i]
        let xs = arch.sx(x, lane_w)
        let ys = arch.sx(y, lane_w)
        let mutable r = 0
        if op == 0 then {
            if sat then {
                if unsigned then { r = arch.sat_u(x + y, lane_w) } else { r = arch.sat_s(xs + ys, lane_w) }
            } else {
                r = arch.uadd(x, y, lane_w)
            }
        } else if op == 1 then {
            if sat then {
                if unsigned then {
                    if arch.ult(x, y, lane_w) then { r = 0 } else { r = arch.usub(x, y, lane_w) }
                } else { r = arch.sat_s(xs - ys, lane_w) }
            } else {
                r = arch.usub(x, y, lane_w)
            }
        } else if op == 2 then {
            let mutable add_r = 0
            if rnd then { add_r = 1 }
            if unsigned then {
                r = (x + y + add_r) >> 1
            } else {
                let s = xs + ys + add_r
                r = s >> 1
            }
        } else if op == 3 then {
            let mutable add_r = 0
            if rnd then { add_r = 1 }
            if sat then { r = arch.sat_s((xs - ys + add_r) >> 1, lane_w) }
            else { r = (xs - ys + add_r) >> 1 }
        } else if op == 4 then {
            if unsigned then {
                if arch.ult(y, x, lane_w) then { r = x } else { r = y }
            } else {
                if xs > ys then { r = x } else { r = y }
            }
        } else if op == 5 then {
            if unsigned then {
                if arch.ult(x, y, lane_w) then { r = x } else { r = y }
            } else {
                if xs < ys then { r = x } else { r = y }
            }
        } else {
            if unsigned then {
                if arch.ult(y, x, lane_w) then { r = arch.usub(x, y, lane_w) } else { r = arch.usub(y, x, lane_w) }
            } else {
                r = math.abs(xs - ys)
            }
        }
        out.push(arch.ux(r, lane_w))
        i += 1
    }
    return hexagonv_p_pack(out, is64, lane_w)
}
function hexagonv_p_un(a: integer, is64: boolean, lane_w: integer, op: integer, sat: boolean) -> integer {
    // op: 0 abs, 1 neg, 2 sat narrow (to half width)
    let al = hexagonv_p_lanes(a, is64, lane_w, false)
    let mutable out: [integer] = []
    let mutable i = 0
    while i < al.length() {
        let x = al[i]
        let xs = arch.sx(x, lane_w)
        let mutable r = x
        if op == 0 then {
            if sat then { r = arch.sat_s(math.abs(xs), lane_w) } else { r = math.abs(xs) & bits.mask(lane_w) }
        } else if op == 1 then {
            if sat then { r = arch.sat_s(-xs, lane_w) } else { r = -xs & bits.mask(lane_w) }
        } else {
            r = arch.sat_u(xs, lane_w / 2)
        }
        out.push(arch.ux(r, lane_w))
        i += 1
    }
    return hexagonv_p_pack(out, is64, lane_w)
}
function hexagonv_p_trunc(a: integer, b: integer, is64: boolean, src_w: integer, high: boolean, take_b: boolean) -> integer {
    // vtrunewh/vtrunowh/vtrunehb/vtrunohb: gather high or low halves into a destination
    let dst_w = src_w / 2
    let mutable src = a
    if take_b then { src = b }
    let mutable tb = 32
    if is64 then { tb = 64 }
    let n = tb / src_w
    let mutable out: [integer] = []
    let mutable i = 0
    while i < n {
        let raw = arch.ushr(src, i * src_w, 64) & bits.mask(src_w)
        if high then {
            out.push(arch.ushr(raw, dst_w, src_w) & bits.mask(dst_w))
        } else {
            out.push(raw & bits.mask(dst_w))
        }
        i += 1
    }
    return hexagonv_p_pack(out, is64, dst_w)
}
function hexagonv_p_vspliceb(a: integer, b: integer, shift_bytes: integer, pred_mask: integer, use_pred: boolean) -> integer {
    let mutable n = shift_bytes
    if use_pred then { n = pred_mask & 7 }
    n = n & 7
    let mutable out: [integer] = []
    let mutable k = 0
    while k < 8 {
        let idx = k + n
        let mutable bv = 0
        if idx < 8 then {
            bv = arch.ushr(a, k * 8, 64) & 0xff
        } else {
            bv = arch.ushr(b, (idx - 8) * 8, 64) & 0xff
        }
        out.push(bv)
        k += 1
    }
    return hexagonv_p_pack(out, true, 8)
}
function hexagonv_p_valignb(a: integer, b: integer, shift_bytes: integer, pred_mask: integer, use_pred: boolean) -> integer {
    let mutable n = shift_bytes
    if use_pred then { n = pred_mask & 7 }
    n = n & 7
    let mutable out: [integer] = []
    let mutable k = 0
    while k < 8 {
        let idx = (k * 8) + (n * 8)
        let mutable bv = 0
        if idx < 64 then {
            bv = arch.ushr(a, idx, 64) & 0xff
        } else {
            bv = arch.ushr(b, idx - 64, 64) & 0xff
        }
        out.push(bv)
        k += 1
    }
    return hexagonv_p_pack(out, true, 8)
}
function hexagonv_p_shuff(a: integer, b: integer, is64: boolean, high: boolean) -> integer {
    // shuffeb/shuffeh/shuffob/shuffoh: gather alternate bytes of each source
    let mutable nbytes = 4
    if is64 then { nbytes = 8 }
    let half = nbytes / 2
    let mutable out: [integer] = []
    let mutable k = 0
    while k < half {
        let mutable idx = 2 * k
        if high then { idx = 2 * k + 1 }
        out.push(arch.ushr(a, idx * 8, is64_bit(is64)) & 0xff)
        k += 1
    }
    k = 0
    while k < half {
        let mutable idx = 2 * k
        if high then { idx = 2 * k + 1 }
        out.push(arch.ushr(b, idx * 8, is64_bit(is64)) & 0xff)
        k += 1
    }
    return hexagonv_p_pack(out, is64, 8)
}
function is64_bit(is64: boolean) -> integer {
    if is64 then { return 64 }
    return 32
}
function hexagonv_p_deinterleave(a: integer, is64: boolean) -> integer {
    let al = hexagonv_p_lanes(a, is64, 8, false)
    let mutable out: [integer] = []
    let mutable k = 0
    while k < al.length() / 2 {
        out.push(al[2 * k])
        k += 1
    }
    k = 0
    while k < al.length() / 2 {
        out.push(al[2 * k + 1])
        k += 1
    }
    return hexagonv_p_pack(out, is64, 8)
}
function hexagonv_p_interleave(a: integer, is64: boolean) -> integer {
    let al = hexagonv_p_lanes(a, is64, 8, false)
    let half = al.length() / 2
    let mutable out: [integer] = []
    let mutable k = 0
    while k < half {
        out.push(al[k])
        out.push(al[k + half])
        k += 1
    }
    return hexagonv_p_pack(out, is64, 8)
}
function hexagonv_p_lfs(a: integer, b: integer) -> integer {
    let poly = arch.ux(a, 32)
    let state = arch.ux(b, 32)
    let mutable s = state
    let mutable i = 0
    while i < 32 {
        let lsb = s & 1
        s = arch.ushr(s, 1, 32)
        if lsb != 0 then { s = s ^ poly }
        i += 1
    }
    return arch.ushl(arch.ux(s, 32), 32, 64) | arch.ux(state, 32)
}
function hexagonv_p_vraddub(a: integer, b: integer, acc: integer, use_acc: boolean) -> integer {
    let al = hexagonv_p_lanes(a, true, 8, false)
    let bl = hexagonv_p_lanes(b, true, 8, false)
    let mutable out: [integer] = []
    let mutable i = 0
    while i < 8 {
        let d = al[i] - bl[i]
        let mutable ad = d
        if ad < 0 then { ad = -ad }
        out.push(arch.ux(ad, 16))
        i += 1
    }
    let r = hexagonv_p_pack(out, true, 16)
    if use_acc then {
        let (v, _c) = bits.add(acc, r)
        return v
    }
    return r
}
function hexagonv_p_vrsad(a: integer, b: integer, acc: integer, use_acc: boolean) -> integer {
    let al = hexagonv_p_lanes(a, true, 8, false)
    let bl = hexagonv_p_lanes(b, true, 8, false)
    let mutable sum = 0
    let mutable i = 0
    while i < 8 {
        let d = al[i] - bl[i]
        if d < 0 then { sum += -d } else { sum += d }
        i += 1
    }
    if use_acc then {
        let (v, _c) = bits.add(acc, sum)
        return v
    }
    return sum
}
function hexagonv_p_vrmpy(a: integer, b: integer, acc: integer, use_acc: boolean, is64: boolean, a_unsigned: boolean, b_unsigned: boolean, rnd: boolean, s1: boolean) -> integer {
    let mutable n = 4
    if is64 then { n = 8 }
    let al = hexagonv_p_lanes(a, is64, 8, false)
    let bl = hexagonv_p_lanes(b, is64, 8, false)
    let mutable sum = 0
    let mutable i = 0
    while i < n and i < al.length() and i < bl.length() {
        let mutable x = arch.sx(al[i], 8)
        let mutable y = arch.sx(bl[i], 8)
        if a_unsigned then { x = al[i] }
        if b_unsigned then { y = bl[i] }
        sum += x * y
        i += 1
    }
    if rnd then { sum = sum + 0x40 }
    if s1 then { sum = sum * 2 }
    if use_acc then {
        if is64 then {
            let (v, _c) = bits.add(acc, sum)
            return v
        }
        return hexagonv_s32(arch.sx(acc, 32) + sum)
    }
    if is64 then { return sum }
    return hexagonv_s32(sum)
}
function hexagonv_p_vrmpy_hw(a: integer, b: integer, acc: integer, use_acc: boolean, s1: boolean) -> integer {
    let al = hexagonv_p_lanes(a, true, 16, false)
    let bl = hexagonv_p_lanes(b, true, 16, false)
    let mutable sum = 0
    let mutable i = 0
    while i < 4 {
        sum += arch.sx(al[i], 16) * arch.sx(bl[i], 16)
        i += 1
    }
    if s1 then { sum = sum * 2 }
    if use_acc then {
        let (v, _c) = bits.add(acc, sum)
        return v
    }
    return sum
}
function hexagonv_p_vdmpy(a: integer, b: integer, acc: integer, use_acc: boolean, s1: boolean, sat: boolean, rnd: boolean) -> integer {
    let al = hexagonv_p_lanes(a, true, 16, false)
    let br = arch.sx(arch.ux(b, 8), 8)
    let bi = arch.sx(arch.ushr(b, 8, 32) & 0xff, 8)
    let mutable out: [integer] = []
    let mutable i = 0
    while i < 4 {
        let x = arch.sx(al[i], 16)
        let mutable coef = br
        if i >= 2 then { coef = bi }
        let mutable q = x * coef
        if s1 then { q = q * 2 }
        if rnd then { q = q + 0x40 }
        if sat then { q = arch.sat_s(q, 16) }
        out.push(arch.ux(q, 16))
        i += 1
    }
    let r = hexagonv_p_pack(out, true, 16)
    if use_acc then {
        let (v, _c) = bits.add(acc, r)
        return v
    }
    return r
}
function hexagonv_p_vdmpy_bsu(a: integer, b: integer, acc: integer, use_acc: boolean) -> integer {
    let al = hexagonv_p_lanes(a, true, 8, false)
    let bl = hexagonv_p_lanes(b, true, 8, false)
    let mutable out: [integer] = []
    let mutable i = 0
    while i < 4 {
        let x1 = arch.sx(al[2 * i], 8)
        let x2 = al[2 * i + 1]
        let y1 = arch.sx(bl[2 * i], 8)
        let y2 = bl[2 * i + 1]
        let p = x1 * y1 - x2 * y2
        out.push(arch.ux(p, 16))
        i += 1
    }
    let r = hexagonv_p_pack(out, true, 16)
    if use_acc then {
        let (v, _c) = bits.add(acc, r)
        return v
    }
    return r
}
function hexagonv_p_vmpye(a: integer, b: integer, acc: integer, use_acc: boolean, s1: boolean, sat: boolean) -> integer {
    let al = hexagonv_p_lanes(a, true, 16, false)
    let bl = hexagonv_p_lanes(b, true, 16, false)
    let mutable out: [integer] = []
    let mutable i = 0
    while i < 4 {
        let x = arch.sx(al[i], 16)
        let y = arch.sx(bl[i], 16)
        let mutable q = x * y
        if s1 then { q = q * 2 }
        if sat then { q = arch.sat_s(q, 16) }
        out.push(arch.ux(q, 16))
        i += 1
    }
    let r = hexagonv_p_pack(out, true, 16)
    if use_acc then {
        let (v, _c) = bits.add(acc, r)
        return v
    }
    return r
}
function hexagonv_p_vcnegh(a: integer, b: integer) -> integer {
    let al = hexagonv_p_lanes(a, true, 16, false)
    let br = arch.sx(arch.ux(b, 8), 8)
    let bi = arch.sx(arch.ushr(b, 8, 32) & 0xff, 8)
    let mutable out: [integer] = []
    let mutable i = 0
    while i < 4 {
        let x = arch.sx(al[i], 16)
        let mutable coef = br
        if i >= 2 then { coef = bi }
        out.push(arch.ux(-(x * coef), 16))
        i += 1
    }
    return hexagonv_p_pack(out, true, 16)
}
function hexagonv_p_vcrotate(a: integer, b: integer) -> integer {
    let al = hexagonv_p_lanes(a, true, 16, false)
    let mutable out: [integer] = []
    let mutable i = 0
    while i < 4 {
        let x = al[i]
        let r = arch.ux(b, 32) & 15
        let rot = arch.rotl(x, r, 16)
        out.push(rot)
        i += 1
    }
    return hexagonv_p_pack(out, true, 16)
}
function hexagonv_p_vconj(a: integer) -> integer {
    return hexagonv_packhl(a, a)
}
function hexagonv_p_dfx_hi(a: integer) -> float {
    return math.from_bits(a)
}
function hexagonv_p_word_bytes_2(a: integer, b: integer, is64: boolean, src_w: integer, sign_ext: boolean) -> integer {
    // widen/sign-extend each source lane to double width and pack
    let al = hexagonv_p_lanes(a, false, src_w, false)
    let mutable out: [integer] = []
    let mutable i = 0
    while i < al.length() {
        let mutable v = al[i]
        if sign_ext then { v = arch.sx(al[i], src_w) }
        out.push(v & 0xffff)
        i += 1
    }
    return hexagonv_p_pack(out, is64, src_w * 2)
}
function hexagonv_p_vadd_clb(a: integer, b: integer) -> integer {
    return hexagonv_p_bin(a, b, false, 32, 0, false, false, false)
}
function hexagonv_p_vsathub(a: integer, is64: boolean) -> integer {
    return hexagonv_p_sat_narrow(a, is64, 16, 8, true)
}
function hexagonv_p_sat_narrow(a: integer, is64: boolean, src_w: integer, dst_w: integer, unsigned_dst: boolean) -> integer {
    let mutable lanes = hexagonv_p_lanes(a, is64, src_w, false)
    let mutable out: [integer] = []
    let mutable i = 0
    while i < lanes.length() {
        let v = arch.sx(lanes[i], src_w)
        let mutable o = 0
        if unsigned_dst then { o = arch.sat_u(v, dst_w) } else { o = arch.sat_s(v, dst_w) }
        out.push(arch.ux(o, dst_w))
        i += 1
    }
    return hexagonv_p_pack(out, is64, dst_w)
}
function hexagonv_p_vsath(a: integer, is64: boolean) -> integer {
    return hexagonv_p_sat_narrow(a, is64, 32, 16, false)
}
function hexagonv_p_vsatw(a: integer, is64: boolean, b: integer, unsigned_dst: boolean) -> integer {
    // vsatwh/vsatwuh: 32-bit lanes of a saturated to the limit given in b lanes
    let src = hexagonv_p_lanes(a, is64, 32, false)
    let lim = hexagonv_p_lanes(b, is64, 32, false)
    let mutable out: [integer] = []
    let mutable i = 0
    while i < src.length() {
        let x = arch.sx(src[i], 32)
        let l = arch.sx(lim[i], 32)
        let mutable r = x
        if r > l then { r = l }
        if r < -l - 1 then { r = -l - 1 }
        if unsigned_dst and r < 0 then { r = 0 }
        out.push(arch.ux(r, 32))
        i += 1
    }
    return hexagonv_p_pack(out, is64, 32)
}

// ---- HVX vector helpers (module-level, lane lists) -------------------------
function hexagonv_vzero(n: integer) -> [integer] {
    return arch.splat_i(0, n)
}
function hexagonv_vwzero(n: integer) -> [[integer]] {
    return [arch.splat_i(0, n), arch.splat_i(0, n)]
}
function hexagonv_vsplat(val: integer, n: integer, lane_w: integer) -> [integer] {
    return arch.splat_i(arch.ux(val, lane_w), n)
}
function hexagonv_vbin(a: [integer], b: [integer], lane_w: integer, op: integer, sat: boolean, rnd: boolean, unsigned: boolean) -> [integer] {
    // op: 0 add, 1 sub, 2 avg, 3 navg, 4 max, 5 min, 6 absdiff, 7 mpy low
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() and i < b.length() {
        let x = arch.ux(a[i], lane_w)
        let y = arch.ux(b[i], lane_w)
        let xs = arch.sx(x, lane_w)
        let ys = arch.sx(y, lane_w)
        let mutable r = 0
        if op == 0 then {
            if sat then {
                if unsigned then { r = arch.sat_u(x + y, lane_w) } else { r = arch.sat_s(xs + ys, lane_w) }
            } else { r = arch.uadd(x, y, lane_w) }
        } else if op == 1 then {
            if sat then {
                if unsigned then {
                    if arch.ult(x, y, lane_w) then { r = 0 } else { r = arch.usub(x, y, lane_w) }
                } else { r = arch.sat_s(xs - ys, lane_w) }
            } else { r = arch.usub(x, y, lane_w) }
        } else if op == 2 then {
            let mutable add_r = 0
            if rnd then { add_r = 1 }
            if sat then { r = arch.sat_s((xs + ys + add_r) >> 1, lane_w) }
            else if unsigned then { r = (x + y + add_r) >> 1 }
            else { r = (xs + ys + add_r) >> 1 }
        } else if op == 3 then {
            let mutable add_r = 0
            if rnd then { add_r = 1 }
            if sat then { r = arch.sat_s((xs - ys + add_r) >> 1, lane_w) }
            else { r = (xs - ys + add_r) >> 1 }
        } else if op == 4 then {
            if unsigned then {
                if arch.ult(y, x, lane_w) then { r = x } else { r = y }
            } else {
                if xs > ys then { r = x } else { r = y }
            }
        } else if op == 5 then {
            if unsigned then {
                if arch.ult(x, y, lane_w) then { r = x } else { r = y }
            } else {
                if xs < ys then { r = x } else { r = y }
            }
        } else if op == 6 then {
            if unsigned then {
                if arch.ult(y, x, lane_w) then { r = arch.usub(x, y, lane_w) } else { r = arch.usub(y, x, lane_w) }
            } else { r = math.abs(xs - ys) }
        } else if op == 7 then {
            r = xs * ys
        } else if op == 8 then {
            // pairwise add into double-width lane (handled by caller) - fallback wrap
            r = xs + ys
        } else {
            r = x
        }
        out.push(arch.ux(r, lane_w))
        i += 1
    }
    return out
}
function hexagonv_vun(a: [integer], lane_w: integer, op: integer, sat: boolean) -> [integer] {
    // op: 0 abs, 1 neg, 2 not, 3 clone
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() {
        let x = arch.ux(a[i], lane_w)
        let xs = arch.sx(x, lane_w)
        let mutable r = x
        if op == 0 then {
            if sat then { r = arch.sat_s(math.abs(xs), lane_w) } else { r = math.abs(xs) & bits.mask(lane_w) }
        } else if op == 1 then {
            if sat then { r = arch.sat_s(-xs, lane_w) } else { r = -xs & bits.mask(lane_w) }
        } else if op == 2 then {
            r = (~x) & bits.mask(lane_w)
        } else { r = x }
        out.push(arch.ux(r, lane_w))
        i += 1
    }
    return out
}
function hexagonv_vand(a: [integer], b: [integer], lane_w: integer, inv_a: boolean, inv_b: boolean) -> [integer] {
    let m = bits.mask(lane_w)
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() and i < b.length() {
        let mutable x = arch.ux(a[i], lane_w)
        let mutable y = arch.ux(b[i], lane_w)
        if inv_a then { x = x ^ m }
        if inv_b then { y = y ^ m }
        out.push(arch.ux(x & y, lane_w))
        i += 1
    }
    return out
}
function hexagonv_vor(a: [integer], b: [integer], lane_w: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() and i < b.length() {
        out.push(arch.ux(arch.ux(a[i], lane_w) | arch.ux(b[i], lane_w), lane_w))
        i += 1
    }
    return out
}
function hexagonv_vxor(a: [integer], b: [integer], lane_w: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() and i < b.length() {
        out.push(arch.ux(arch.ux(a[i], lane_w) ^ arch.ux(b[i], lane_w), lane_w))
        i += 1
    }
    return out
}
function hexagonv_vnot(a: [integer], lane_w: integer) -> [integer] {
    return hexagonv_vun(a, lane_w, 2, false)
}
function hexagonv_vshl(a: [integer], counts: [integer], lane_w: integer, signed_a: boolean, sat: boolean, rnd: boolean) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() and i < counts.length() {
        let x = arch.ux(a[i], lane_w)
        let sh = counts[i] & (lane_w - 1)
        let mutable r = 0
        if signed_a then {
            r = arch.sar(x, sh, lane_w)
            if rnd and sh > 0 then {
                let rem = arch.ux(x, sh)
                let half = 1 << (sh - 1)
                if rem >= half then { r = arch.uadd(r, 1, lane_w) }
            }
        } else {
            r = arch.ushl(x, sh, lane_w)
        }
        if sat then {
            r = arch.sat_s(arch.sx(r, lane_w), lane_w)
        }
        out.push(arch.ux(r, lane_w))
        i += 1
    }
    return out
}
function hexagonv_vshr(a: [integer], counts: [integer], lane_w: integer, signed_a: boolean, sat: boolean, rnd: boolean) -> [integer] {
    // vasr / vlsr: counts taken modulo lane width (negative shifts reverse)
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() and i < counts.length() {
        let x = arch.ux(a[i], lane_w)
        let sh = counts[i] & (lane_w - 1)
        let mutable r = 0
        if signed_a then {
            r = arch.sar(x, sh, lane_w)
            if rnd and sh > 0 then {
                let rem = arch.ux(x, sh)
                let half = 1 << (sh - 1)
                if rem >= half then { r = arch.uadd(r, 1, lane_w) }
            }
        } else {
            r = arch.ushr(x, sh, lane_w)
        }
        if sat then {
            r = arch.sat_s(arch.sx(r, lane_w), lane_w)
        }
        out.push(arch.ux(r, lane_w))
        i += 1
    }
    return out
}
function hexagonv_vshift_n(a: [integer], n: integer, lane_w: integer, signed_a: boolean, left: boolean, sat: boolean, rnd: boolean) -> [integer] {
    let mutable cnt: [integer] = []
    let mutable i = 0
    while i < a.length() {
        cnt.push(n)
        i += 1
    }
    if left then {
        // left shifts on signed data are logical unless saturating; HVX vasl logical
        return hexagonv_vshl(a, cnt, lane_w, false, sat, false)
    }
    return hexagonv_vshr(a, cnt, lane_w, signed_a, sat, rnd)
}
function hexagonv_vdeal(a: [integer], lane_w: integer, group: integer, e: boolean) -> [integer] {
    // vdeal: de-interleave lanes into pairs/groups (vdeal(v, #u2)) or single
    // vector vdeale pairs two vectors' elements alternately
    let mutable out: [integer] = []
    let n = a.length()
    if group <= 1 then {
        let mutable k = 0
        while k < n / 2 {
            out.push(a[2 * k])
            k += 1
        }
        k = 0
        while k < n / 2 {
            out.push(a[2 * k + 1])
            k += 1
        }
        return out
    }
    return out
}
function hexagonv_vdeale(a: [integer], b: [integer], lane_w: integer) -> [integer] {
    // vdeale(vu, vv): take first half of vu and first half of vv
    let mutable out: [integer] = []
    let half = a.length() / 2
    let mutable i = 0
    while i < half {
        out.push(a[i])
        i += 1
    }
    i = 0
    while i < half and i < b.length() / 2 {
        out.push(b[i])
        i += 1
    }
    return out
}
function hexagonv_vshuff(a: [integer], lane_w: integer, even: boolean, merge: boolean) -> [integer] {
    // vshuff: shuffle lanes of single vector (swap even/odd pairs)
    let mutable out: [integer] = []
    let n = a.length()
    let mutable i = 0
    while i < n {
        if merge then { out.push(a[i]) }
        else {
            let j = i ^ 1
            if j < n then { out.push(a[j]) } else { out.push(a[i]) }
        }
        i += 1
    }
    return out
}
function hexagonv_vshuffe(a: [integer], b: [integer], lane_w: integer, odd: boolean) -> [integer] {
    // vshuffe/vshuffo: gather even/odd lanes from a and b into a single vector
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() {
        if (i % 2 == 0 and not odd) or (i % 2 == 1 and odd) then {
            out.push(a[i])
        }
        i += 1
    }
    i = 0
    while i < b.length() {
        if (i % 2 == 0 and not odd) or (i % 2 == 1 and odd) then {
            out.push(b[i])
        }
        i += 1
    }
    return out
}
function hexagonv_vshuffoe_pair(a: [integer], b: [integer], lane_w: integer) -> [[integer]] {
    // vshuffoe returns a pair: [even lanes, odd lanes]
    return [hexagonv_vshuffe(a, b, lane_w, false), hexagonv_vshuffe(a, b, lane_w, true)]
}
function hexagonv_vpack(a: [integer], b: [integer], src_w: integer, dst_w: integer, sat: boolean, unsigned_dst: boolean, high: boolean) -> [integer] {
    // vpacke/vpacko take even/odd lanes; vpack saturates
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() {
        let mutable take = true
        if not sat then {
            if high then { take = (i % 2 == 1) } else {
                if dst_w != src_w then { take = (i % 2 == 0) }
            }
        }
        if take then {
            let v = arch.sx(a[i], src_w)
            let mutable o = 0
            if sat then {
                if unsigned_dst then { o = arch.sat_u(v, dst_w) } else { o = arch.sat_s(v, dst_w) }
            } else { o = arch.ux(a[i], dst_w) }
            out.push(arch.ux(o, dst_w))
        }
        i += 1
    }
    if sat then {
        i = 0
        while i < b.length() {
            let v = arch.sx(b[i], src_w)
            let mutable o = 0
            if unsigned_dst then { o = arch.sat_u(v, dst_w) } else { o = arch.sat_s(v, dst_w) }
            out.push(arch.ux(o, dst_w))
            i += 1
        }
    } else {
        i = 0
        while i < b.length() {
            let mutable take = true
            if high then { take = (i % 2 == 1) } else {
                if dst_w != src_w then { take = (i % 2 == 0) }
            }
            if take then { out.push(arch.ux(b[i], dst_w)) }
            i += 1
        }
    }
    return out
}
function hexagonv_vunpack(a: [integer], lane_w: integer, signed_src: boolean, odd: boolean) -> [[integer]] {
    // vunpack: split a vector into even/odd lanes and widen to double width
    let mutable ev: [integer] = []
    let mutable od: [integer] = []
    let mutable i = 0
    while i < a.length() {
        let mutable v = arch.ux(a[i], lane_w)
        if signed_src then { v = arch.sx(a[i], lane_w) & bits.mask(lane_w * 2) }
        if i % 2 == 0 then { ev.push(v) } else { od.push(v) }
        i += 1
    }
    if odd then {
        return [od, ev]
    }
    return [ev, od]
}
function hexagonv_vunpackoor(a: [[integer]], b: [integer], lane_w: integer) -> [[integer]] {
    // vunpacko(vxx, vu): OR the odd/even widened unpacked pair of vu into accumulator pair vxx.
    let up = hexagonv_vunpack(b, lane_w, true, false)
    let mutable mut_lo: [integer] = []
    let mutable mut_hi: [integer] = []
    let mutable mut_i = 0
    while mut_i < up[0].length() {
        let mutable mut_av = 0
        if a.length() > 0 and mut_i < a[0].length() then { mut_av = arch.ux(a[0][mut_i], lane_w * 2) }
        mut_lo.push(arch.ux(mut_av | arch.ux(up[0][mut_i], lane_w * 2), lane_w * 2))
        mut_i += 1
    }
    mut_i = 0
    while mut_i < up[1].length() {
        let mutable mut_av = 0
        if a.length() > 1 and mut_i < a[1].length() then { mut_av = arch.ux(a[1][mut_i], lane_w * 2) }
        mut_hi.push(arch.ux(mut_av | arch.ux(up[1][mut_i], lane_w * 2), lane_w * 2))
        mut_i += 1
    }
    return [mut_lo, mut_hi]
}
function hexagonv_vsxt(a: [integer], src_w: integer, dst_w: integer) -> [[integer]] {
    // vsxt(vu): sign-extend lanes into a vector pair (low half / high half)
    let mutable lo: [integer] = []
    let mutable hi: [integer] = []
    let half = a.length() / 2
    let mutable i = 0
    while i < a.length() {
        let v = arch.sx(a[i], src_w) & bits.mask(dst_w)
        if i < half then { lo.push(v) } else { hi.push(v) }
        i += 1
    }
    return [lo, hi]
}
function hexagonv_vzxt(a: [integer], src_w: integer, dst_w: integer) -> [[integer]] {
    let mutable lo: [integer] = []
    let mutable hi: [integer] = []
    let half = a.length() / 2
    let mutable i = 0
    while i < a.length() {
        let v = arch.ux(a[i], src_w) & bits.mask(dst_w)
        if i < half then { lo.push(v) } else { hi.push(v) }
        i += 1
    }
    return [lo, hi]
}
function hexagonv_vround(a: [integer], b: [integer], src_w: integer, dst_w: integer, unsigned_dst: boolean, signed_src: boolean) -> [integer] {
    // vround(vu, vv): vu + vv (rounded) then shift down src_w-dst_w saturating
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() and i < b.length() {
        let mutable x = arch.ux(a[i], src_w)
        if signed_src then { x = arch.sx(a[i], src_w) }
        let add = arch.sx(b[i], src_w) + (1 << (src_w - dst_w - 1))
        let s = x + add
        let sh = s >> (src_w - dst_w)
        let mutable o = 0
        if unsigned_dst then { o = arch.sat_u(sh, dst_w) } else { o = arch.sat_s(sh, dst_w) }
        out.push(arch.ux(o, dst_w))
        i += 1
    }
    return out
}
function hexagonv_vsat(a: [integer], b: [integer], src_w: integer, dst_w: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() and i < b.length() {
        let x = arch.sx(a[i], src_w)
        let lim = arch.sx(b[i], src_w)
        let mutable r = x
        if r > lim then { r = lim }
        if r < -lim - 1 then { r = -lim - 1 }
        out.push(arch.ux(arch.sat_s(r, dst_w), dst_w))
        i += 1
    }
    return out
}
function hexagonv_vabsdiff(a: [integer], b: [integer], lane_w: integer, unsigned: boolean) -> [integer] {
    return hexagonv_vbin(a, b, lane_w, 6, false, false, unsigned)
}
function hexagonv_vcmp(pred: [boolean], a: [integer], b: [integer], lane_w: integer, kind: integer, unsigned: boolean, mode: integer) -> [boolean] {
    // mode: 0 plain, 1 and-with-pred, 2 or-with-pred, 3 xor-with-pred
    let mutable out: [boolean] = []
    let mutable i = 0
    while i < a.length() and i < b.length() {
        let xa = arch.ux(a[i], lane_w)
        let ya = arch.ux(b[i], lane_w)
        let xs = arch.sx(xa, lane_w)
        let ys = arch.sx(ya, lane_w)
        let mutable t = false
        if kind == 0 then { t = xa == ya }
        else if kind == 1 then { if unsigned then { t = arch.ult(ya, xa, lane_w) } else { t = xs > ys } }
        else { t = arch.ult(xa, ya, lane_w) }
        let mutable r = t
        if mode == 1 then { r = t and pred[i] }
        else if mode == 2 then { r = t or pred[i] }
        else if mode == 3 then { r = t != pred[i] }
        out.push(r)
        i += 1
    }
    return out
}
function hexagonv_vcmp_f(pred: [boolean], a: [float], b: [float], lane_w: integer, kind: integer, mode: integer) -> [boolean] {
    // kind: 0 eq, 1 gt, 2 min/max? (only eq/gt used by HVX vcmp)
    let mutable out: [boolean] = []
    let mutable i = 0
    while i < a.length() and i < b.length() {
        let mutable t = false
        if kind == 0 then { t = a[i] == b[i] } else { t = a[i] > b[i] }
        let mutable r = t
        if mode == 1 then { r = t and pred[i] }
        else if mode == 2 then { r = t or pred[i] }
        else if mode == 3 then { r = t != pred[i] }
        out.push(r)
        i += 1
    }
    return out
}
function hexagonv_vmux(pred: [boolean], a: [integer], b: [integer], lane_w: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() and i < b.length() {
        let mutable p = false
        if i < pred.length() then { p = pred[i] }
        if p then { out.push(arch.ux(a[i], lane_w)) } else { out.push(arch.ux(b[i], lane_w)) }
        i += 1
    }
    return out
}
function hexagonv_vandp(pred: [boolean], a: [integer], lane_w: integer, inv_pred: boolean, op: integer, acc: [integer]) -> [integer] {
    // vand(Qu, Vu) / vandor(Vx|, Qu, Rt) — expand predicate over byte lanes
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() {
        let mutable p = pred[i]
        if inv_pred then { p = not p }
        let v = arch.ux(a[i], lane_w)
        let mutable r = v
        if not p then { r = 0 }
        if op == 1 and i < acc.length() then { r = r | acc[i] }
        out.push(arch.ux(r, lane_w))
        i += 1
    }
    return out
}
function hexagonv_vcompile_mask(pred: [boolean], n: integer) -> integer {
    let mutable m = 0
    let mutable i = 0
    while i < n and i < pred.length() {
        if pred[i] then { m = m | (1 << i) }
        i += 1
    }
    return m
}
function hexagonv_vselect(cond: [boolean], a: [integer], b: [integer], lane_w: integer) -> [integer] {
    return hexagonv_vmux(cond, a, b, lane_w)
}
function hexagonv_vadd_acc(a: [integer], b: [integer], lane_w: integer, sat: boolean) -> [integer] {
    return hexagonv_vbin(a, b, lane_w, 0, sat, false, false)
}
function hexagonv_vcond_add(cond: [boolean], inv: boolean, acc: [integer], addv: [integer], lane_w: integer, sub: boolean) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < acc.length() and i < addv.length() {
        let mutable p = cond[i]
        if inv then { p = not p }
        let mutable r = arch.ux(acc[i], lane_w)
        if p then {
            if sub then { r = arch.usub(r, addv[i], lane_w) } else { r = arch.uadd(r, addv[i], lane_w) }
        }
        out.push(arch.ux(r, lane_w))
        i += 1
    }
    return out
}
function hexagonv_vprefixsum(pred: [boolean], lane_w: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable cnt = 0
    let mutable i = 0
    while i < pred.length() {
        if pred[i] then { cnt += 1 }
        out.push(cnt & bits.mask(lane_w))
        i += 1
    }
    return out
}
function hexagonv_vpopcount_v(a: [integer], lane_w: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() {
        let x = arch.ux(a[i], lane_w)
        let mutable n = 0
        let mutable k = 0
        while k < lane_w {
            n += (x >> k) & 1
            k += 1
        }
        out.push(n & bits.mask(lane_w))
        i += 1
    }
    return out
}
function hexagonv_vcl0_v(a: [integer], lane_w: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() {
        out.push(hexagonv_clz(a[i], lane_w) & bits.mask(lane_w))
        i += 1
    }
    return out
}
function hexagonv_vcl1_v(a: [integer], lane_w: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() {
        out.push(hexagonv_clo(a[i], lane_w) & bits.mask(lane_w))
        i += 1
    }
    return out
}
function hexagonv_vclb_v(a: [integer], lane_w: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() {
        out.push(hexagonv_clb(a[i], lane_w) & bits.mask(lane_w))
        i += 1
    }
    return out
}
function hexagonv_vnormamt_v(a: [integer], lane_w: integer) -> [integer] {
    return hexagonv_vclb_v(a, lane_w)
}
function hexagonv_vdelta(a: [integer], b: [integer], reverse: boolean) -> [integer] {
    // vdelta/vrdelta: fold successive lane differences/XORs
    let mutable out: [integer] = []
    let n = a.length()
    let mutable i = 0
    while i < n {
        let cur = a[i]
        let mutable j = i - 1
        if reverse then { j = i + 1 }
        let mutable prev = 0
        if j >= 0 and j < n then { prev = a[j] }
        out.push(arch.ux(cur ^ prev, 32))
        i += 1
    }
    return out
}
function hexagonv_vsplice(a: [integer], b: [integer], n: integer, lane_w: integer, use_pred: boolean, pred: [boolean]) -> [integer] {
    // splice shift of concatenated a:b by n lanes
    let mutable sh = n
    if use_pred then { sh = hexagonv_vcompile_mask(pred, 8) }
    sh = sh & 7
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() {
        let idx = i + sh
        if idx < a.length() then { out.push(a[idx]) }
        else if idx - a.length() < b.length() then { out.push(b[idx - a.length()]) }
        else { out.push(0) }
        i += 1
    }
    return out
}
function hexagonv_valign(a: [integer], b: [integer], n: integer, bytes_n: integer, use_pred: boolean, pred: [boolean]) -> [integer] {
    // valign/vlalign on byte vectors: shift concatenation of b:a right by n bytes
    let mutable sh = n
    if use_pred then { sh = hexagonv_vcompile_mask(pred, 8) }
    sh = sh & 7
    let mutable bytes: [integer] = []
    let mutable i = 0
    while i < a.length() {
        bytes.push(arch.ux(a[i], 8))
        bytes.push(arch.ux(arch.ushr(a[i], 8, 32), 8))
        bytes.push(arch.ux(arch.ushr(a[i], 16, 32), 8))
        bytes.push(arch.ux(arch.ushr(a[i], 24, 32), 8))
        i += 1
    }
    let mutable bbytes: [integer] = []
    i = 0
    while i < b.length() {
        bbytes.push(arch.ux(b[i], 8))
        bbytes.push(arch.ux(arch.ushr(b[i], 8, 32), 8))
        bbytes.push(arch.ux(arch.ushr(b[i], 16, 32), 8))
        bbytes.push(arch.ux(arch.ushr(b[i], 24, 32), 8))
        i += 1
    }
    let mutable out: [integer] = []
    i = 0
    while i < a.length() {
        let mutable v = 0
        let mutable k = 0
        while k < 4 {
            let idx = i * 4 + k + sh
            let mutable bv = 0
            if idx < bytes.length() then { bv = bytes[idx] }
            else if idx - bytes.length() < bbytes.length() then { bv = bbytes[idx - bytes.length()] }
            v = v | (bv << (k * 8))
            k += 1
        }
        out.push(v)
        i += 1
    }
    return out
}
function hexagonv_vhalf(a: [[integer]], high: boolean) -> [integer] {
    if high then { return a[1] }
    return a[0]
}
function hexagonv_vcombine(a: [integer], b: [integer]) -> [[integer]] {
    return [a, b]
}
function hexagonv_vswap(pred: [boolean], a: [integer], b: [integer], lane_w: integer) -> [[integer]] {
    // vswap(Qt, Vu, Vv): swap lanes of two vectors where predicate is set
    let mutable lo: [integer] = []
    let mutable hi: [integer] = []
    let mutable i = 0
    while i < a.length() and i < b.length() {
        let mutable p = false
        if i < pred.length() then { p = pred[i] }
        if p then {
            lo.push(b[i])
            hi.push(a[i])
        } else {
            lo.push(a[i])
            hi.push(b[i])
        }
        i += 1
    }
    return [lo, hi]
}
function hexagonv_vror(a: [integer], n: integer, bytes: integer) -> [integer] {
    // vror(Vu, Rt): rotate the vector right by n bytes (bit-level when bytes=0)
    let mutable out: [integer] = []
    let nlanes = a.length()
    let sh = ((n % (nlanes * 4)) + nlanes * 4) % (nlanes * 4)
    let mutable i = 0
    while i < nlanes {
        let src_lane = (i - sh / 4 + nlanes * 4) % nlanes
        let bit_sh = sh % 4 * 8
        let mutable v = 0
        if bit_sh == 0 then { v = a[src_lane] }
        else {
            let p = a[src_lane]
            let q = a[(src_lane + 1) % nlanes]
            v = arch.ushr(p, bit_sh, 32) | arch.ushl(q, 32 - bit_sh, 32)
        }
        out.push(arch.ux(v, 32))
        i += 1
    }
    return out
}
function hexagonv_vrotr(a: [integer], b: [integer], lane_w: integer) -> [integer] {
    // vrotr(Vu, Vv): rotate each lane right by the count in corresponding lane of b
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() and i < b.length() {
        let x = arch.ux(a[i], lane_w)
        let r = arch.ux(b[i], lane_w) & (lane_w - 1)
        out.push(arch.rotr(x, r, lane_w))
        i += 1
    }
    return out
}
function hexagonv_vdeal_pair(a: [integer], b: [integer], n: integer, lane_w: integer) -> [[integer]] {
    // vdealvdd / vshuffvdd: shuffle two vectors into a pair with a lane rotation
    let mutable lo: [integer] = []
    let mutable hi: [integer] = []
    let mutable i = 0
    while i < a.length() and i < b.length() {
        if i % 2 == 0 then {
            lo.push(a[i])
            lo.push(b[i])
        } else {
            hi.push(a[i])
            hi.push(b[i])
        }
        i += 1
    }
    return [lo, hi]
}
function hexagonv_vshuff_pair(a: [integer], b: [integer], n: integer, lane_w: integer) -> [[integer]] {
    return hexagonv_vdeal_pair(a, b, n, lane_w)
}
function hexagonv_vinsert_w(a: [integer], val: integer) -> [integer] {
    // vinsertwr: insert scalar into lane 0
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() {
        if i == 0 then { out.push(arch.ux(val, 32)) } else { out.push(a[i]) }
        i += 1
    }
    return out
}
function hexagonv_vextract_w(a: [integer], idx: integer) -> integer {
    let i = ((idx % a.length()) + a.length()) % a.length()
    return hexagonv_s32(a[i])
}
function hexagonv_vgetqfext(a: [integer], rt: integer) -> [integer] {
    return a
}
function hexagonv_vsetqfext(a: [integer], rt: integer) -> [integer] {
    return a
}
function hexagonv_vmem_store(a: [[integer]], addr: integer, pred: [boolean], inv: boolean, memory: [integer], nt: boolean) -> [integer] {
    // Conditional vector store: writes lanes at byte address addr (modelled as
    // returning updated memory and leaving masking to predicate).
    let mutable mem = memory
    let v = a[0]
    let l = v.length()
    let base = ((addr % 4096) + 4096) % 4096
    let mutable i = 0
    while i < l {
        let mutable p = true
        if i < pred.length() then { p = pred[i] }
        if inv then { p = not p }
        if p and base + i * 4 + 4 <= mem.length() then {
            let w = arch.ux(v[i], 32)
            let mutable k = 0
            while k < 4 {
                let mutable byte_v = arch.ushr(w, k * 8, 32) & 0xff
                mem[base + i * 4 + k] = byte_v
                k += 1
            }
        }
        i += 1
    }
    return mem
}
function hexagonv_vgather(memory: [integer], base_addr: integer, pred: [boolean], offsets: [integer], lane_w: integer, signed_offsets: boolean) -> [integer] {
    // Gather lanes from byte memory at base_addr + per-lane byte offset (masked by pred if supplied).
    let mutable mut_out: [integer] = []
    let bytes = lane_w / 8
    let mutable mut_o = 0
    while mut_o < offsets.length() {
        let mutable mut_p = true
        if pred.length() > 0 then { mut_p = pred[mut_o % pred.length()] }
        let mutable mut_val = 0
        if mut_p then {
            let mutable mut_off = arch.ux(offsets[mut_o], 32)
            if signed_offsets then { mut_off = arch.sx(offsets[mut_o], 32) }
            let pos = base_addr + mut_off
            let mutable mut_k = 0
            while mut_k < bytes {
                let idx = pos + mut_k
                if idx >= 0 and idx < memory.length() then {
                    mut_val = mut_val | (arch.ux(memory[idx], 8) << (mut_k * 8))
                }
                mut_k += 1
            }
        }
        mut_out.push(arch.ux(mut_val, lane_w))
        mut_o += 1
    }
    return mut_out
}
function hexagonv_vscatter(addr: integer, offsets: [integer], vals: [integer], acc: boolean, memory: [integer], lane_w: integer, signed_offsets: boolean, pred: [boolean]) -> [integer] {
    // Scatter vector lanes into byte memory at addr + per-lane byte offset.
    let mutable mut_mem: [integer] = []
    let mutable mut_c = 0
    while mut_c < memory.length() {
        mut_mem.push(memory[mut_c] & 0xff)
        mut_c += 1
    }
    let bytes = lane_w / 8
    let mutable mut_i = 0
    while mut_i < offsets.length() and mut_i < vals.length() {
        let mutable mut_p = true
        if pred.length() > 0 then { mut_p = pred[mut_i % pred.length()] }
        if mut_p then {
            let mutable mut_off = arch.ux(offsets[mut_i], 32)
            if signed_offsets then { mut_off = arch.sx(offsets[mut_i], 32) }
            let pos = addr + mut_off
            let mutable mut_k = 0
            while mut_k < bytes {
                let idx = pos + mut_k
                if idx >= 0 and idx < mut_mem.length() then {
                    let bv = arch.ushr(arch.ux(vals[mut_i], lane_w), mut_k * 8, lane_w) & 0xff
                    if acc then { mut_mem[idx] = mut_mem[idx] | bv }
                    else { mut_mem[idx] = bv }
                }
                mut_k += 1
            }
        }
        mut_i += 1
    }
    return mut_mem
}
function hexagonv_vlut32(a: [integer], b: [integer], idx: integer, nlanes: integer) -> [integer] {
    // 32-entry byte lookup table: table window selected by idx from vector a; indices from bytes of b.
    let mutable mut_out: [integer] = []
    let alen = a.length()
    if alen == 0 then { return mut_out }
    let mutable mut_n = nlanes
    if mut_n <= 0 then { mut_n = b.length() }
    let bank = (arch.ux(idx, 32) & 3) * 32
    let mutable mut_i = 0
    while mut_i < mut_n {
        let mutable mut_bv = 0
        if b.length() > 0 then { mut_bv = arch.ux(b[mut_i % b.length()], 8) }
        let tix = (bank + (mut_bv & 31)) % alen
        mut_out.push(arch.ux(a[tix], 8))
        mut_i += 1
    }
    return mut_out
}
function hexagonv_vlut16(a: [integer], b: [integer], idx: integer, nlanes: integer) -> [[integer]] {
    // 16-entry halfword lookup table parsed from bytes of a; returns pair of result vectors for two banks.
    let mutable table: [integer] = []
    let mutable mut_j = 0
    while mut_j + 1 < a.length() {
        let lo = arch.ux(a[mut_j], 8) & 0xff
        let hi = arch.ux(a[mut_j + 1], 8) & 0xff
        table.push(lo | (hi << 8))
        mut_j += 2
    }
    let mutable mut_n = nlanes
    if mut_n <= 0 then { mut_n = b.length() }
    let mutable mut_lo: [integer] = []
    let mutable mut_hi: [integer] = []
    let tlen = table.length()
    if tlen == 0 then { return [mut_lo, mut_hi] }
    let base_lo = (arch.ux(idx, 32) & 3) * 16
    let base_hi = base_lo + 16
    let mutable mut_i = 0
    while mut_i < mut_n {
        let mutable mut_bv = 0
        if b.length() > 0 then { mut_bv = arch.ux(b[mut_i % b.length()], 16) }
        let k = mut_bv & 15
        mut_lo.push(table[(base_lo + k) % tlen])
        mut_hi.push(table[(base_hi + k) % tlen])
        mut_i += 1
    }
    return [mut_lo, mut_hi]
}
function hexagonv_vlut32or(acc: [integer], a: [integer], b: [integer], idx: integer, nlanes: integer) -> [integer] {
    let lut = hexagonv_vlut32(a, b, idx, nlanes)
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i < lut.length() {
        let mutable mut_av = 0
        if mut_i < acc.length() then { mut_av = arch.ux(acc[mut_i], 8) }
        mut_out.push(arch.ux(mut_av | arch.ux(lut[mut_i], 8), 8))
        mut_i += 1
    }
    return mut_out
}
function hexagonv_vlut16or(acc: [[integer]], a: [integer], b: [integer], idx: integer, nlanes: integer) -> [[integer]] {
    let lut = hexagonv_vlut16(a, b, idx, nlanes)
    let mutable mut_out: [[integer]] = []
    let mutable mut_k = 0
    while mut_k < 2 {
        let mutable mut_v: [integer] = []
        let mutable mut_i = 0
        while mut_i < lut[mut_k].length() {
            let mutable mut_av = 0
            if mut_k < acc.length() and mut_i < acc[mut_k].length() then { mut_av = arch.ux(acc[mut_k][mut_i], 16) }
            mut_v.push(arch.ux(mut_av | arch.ux(lut[mut_k][mut_i], 16), 16))
            mut_i += 1
        }
        mut_out.push(mut_v)
        mut_k += 1
    }
    return mut_out
}

// ---- additional scalar helpers (mapped families) ---------------------------
function hexagonv_aslh(a: integer) -> integer {
    return hexagonv_s32((a & 0xffff) << 16)
}
function hexagonv_asrh(a: integer) -> integer {
    return hexagonv_s16(hexagonv_hi(a)) & 0xffffffff
}
function hexagonv_sxtb_r(a: integer) -> integer {
    return arch.sx(a, 8) & 0xffffffff
}
function hexagonv_sxth_r(a: integer) -> integer {
    return arch.sx(a, 16) & 0xffffffff
}
function hexagonv_zxtb_r(a: integer) -> integer {
    return a & 0xff
}
function hexagonv_zxth_r(a: integer) -> integer {
    return a & 0xffff
}
function hexagonv_satb_r(a: integer, src_w: integer, signed_out: boolean) -> integer {
    let x = arch.sx(a, src_w)
    let mutable r = 0
    if signed_out then { r = arch.sat_s(x, 8) & 0xff }
    else { r = arch.sat_u(x, 8) }
    return hexagonv_s32(r)
}
function hexagonv_pack_sat_r(a: integer, dst_w: integer, unsigned_dst: boolean) -> integer {
    let x = arch.sx(a, 32)
    if unsigned_dst then { return hexagonv_s32(arch.sat_u(x, dst_w)) }
    return hexagonv_s32(arch.sat_s(x, dst_w))
}
function hexagonv_add_clb(a: integer, imm: integer, is64: boolean) -> integer {
    let mutable w = 32
    if is64 then { w = 64 }
    let c = hexagonv_clb(a, w)
    if is64 then { return c + imm }
    return hexagonv_s32(c + imm)
}
function hexagonv_add_sub_imm(a: integer, b: integer, imm: integer) -> integer {
    return hexagonv_s32(arch.sx(a, 32) + (imm - arch.sx(b, 32)))
}
function hexagonv_bit_mod(a: integer, bit: integer, is64: boolean, kind: integer) -> integer {
    // kind: 0 setbit, 1 clrbit, 2 togglebit
    let mutable msk = 31
    if is64 then { msk = 63 }
    let idx = bit & msk
    let mutable x = arch.ux(a, 32)
    if is64 then { x = a }
    let mutable r = x
    if kind == 0 then { r = x | (1 << idx) }
    else if kind == 1 then { r = x & (~(1 << idx)) }
    else { r = x ^ (1 << idx) }
    return hexagonv_s32(r)
}
function hexagonv_cache_op(a: integer) -> integer {
    return 0
}
function hexagonv_l2fetch(a: integer, p: integer) -> integer {
    return 0
}
function hexagonv_dm_op(a: integer) -> integer {
    return 0
}
function hexagonv_cmp_r(a: integer, b: integer, imm: integer, is_imm: boolean, kind: integer, not_flag: boolean) -> integer {
    // kind: 0 eq, 1 gt
    let mutable mut_y = b
    if is_imm then { mut_y = imm }
    let mutable cond = false
    if kind == 0 then { cond = a == mut_y } else { cond = arch.sx(a, 32) > arch.sx(mut_y, 32) }
    if not_flag then { cond = not cond }
    if cond then { return 1 }
    return 0
}
function hexagonv_equals_imm_r(imm: integer, w: integer) -> integer {
    return arch.sx(imm, w) & 0xffffffff
}
function hexagonv_equals_imm_p(a: integer, b: integer) -> integer {
    return hexagonv_combine_w(a, b)
}
function hexagonv_half_equals_imm(imm: integer, high_half: boolean) -> integer {
    if high_half then { return hexagonv_s32((imm & 0xffff) << 16) }
    return imm & 0xffff
}
function hexagonv_p_equals_r(rs: integer, is_pair: boolean, imm_mode: boolean) -> integer {
    return rs & 0xff
}
function hexagonv_extract_rp(a: integer, ctrl: integer, w: integer) -> integer {
    // pair control word: low 16 bits = start, next bits = length
    let pos = arch.ux(ctrl, 32) & 0xff
    let len = arch.ushr(arch.ux(ctrl, 32), 16, 32) & 0xff
    return hexagonv_extract_bits(a, pos, len, w)
}
function hexagonv_insert_rp(dst: integer, src: integer, ctrl: integer, w: integer) -> integer {
    let pos = arch.ux(ctrl, 32) & 0xff
    let len = arch.ushr(arch.ux(ctrl, 32), 16, 32) & 0xff
    return hexagonv_insert_bits(dst, src, pos, len, w)
}
function hexagonv_insert_pair_rp(dst: integer, src: integer, ctrl: integer) -> integer {
    return hexagonv_insert_rp(dst, src, ctrl, 64)
}
function hexagonv_lsl(a: integer, shift: integer, w: integer) -> integer {
    let s = arch.ux(shift, 32) & (w - 1)
    return arch.ushl(a, s, w)
}
function hexagonv_mpy32_r(a: integer, b: integer, unsigned: boolean, s1: boolean, rnd: boolean, sat: boolean) -> integer {
    let p = hexagonv_mpy_full32_w(a, b, unsigned)
    let mutable r = arch.sx(p, 32)
    if s1 then { r = hexagonv_s32(arch.uadd(arch.ux(r, 32), arch.ux(r, 32), 32)) }
    if rnd then {
        let mutable addv = 0x40000000
        if s1 then { addv = 0 }
        r = hexagonv_s32(r + addv)
    }
    if sat then { r = arch.sat_s(r, 32) }
    return hexagonv_s32(r)
}
function hexagonv_round_bits(a: integer, n: integer, w: integer, sat: boolean, cround: boolean, is_pair: boolean) -> integer {
    // round(Rs, #u5)/(Rs, Rt): round to multiple of 2^n; cround: convergent round
    let x = arch.sx(a, w)
    let mutable mut_n = n
    if mut_n < 0 then { mut_n = 0 }
    if mut_n == 0 then { return arch.ux(a, w) }
    let half = 1 << (mut_n - 1)
    let mutable r = x
    if cround then {
        let low = arch.ux(x, mut_n)
        let base = x - arch.sx(low, mut_n)
        if low > half then { r = base + (1 << mut_n) }
        else if low == half then {
            let q = base >> mut_n
            if (q & 1) != 0 then { r = base + (1 << mut_n) } else { r = base }
        } else { r = base }
    } else {
        let low = arch.ux(x, mut_n)
        let base = x - arch.sx(low, mut_n)
        if low >= half then { r = base + (1 << mut_n) } else { r = base }
    }
    if sat then { return arch.sat_s(r, w) & bits.mask(w) }
    return r & bits.mask(w)
}
function hexagonv_sfop_s(a: float, b: float, op: integer) -> float {
    return hexagonv_sfop(a, b, op)
}
function hexagonv_sf_from_imm(imm: integer, neg: boolean) -> float {
    let mutable v = imm as float
    if neg then { v = -v }
    return arch.f32(v)
}
function hexagonv_df_from_imm(imm: integer, neg: boolean) -> float {
    let mutable v = imm as float
    if neg then { v = -v }
    return v
}
function hexagonv_sf_fma(x: float, a: float, b: float, acc: float, sub: boolean) -> float {
    let p = arch.f32(a * b)
    let mutable mut_r = acc + p
    if sub then { mut_r = acc - p }
    return arch.f32(mut_r)
}
function hexagonv_dfop(a: float, b: float, op: integer) -> float {
    let mutable mut_r = 0.0
    if op == 0 then { mut_r = a + b }
    else if op == 1 then { mut_r = a - b }
    else if op == 2 then { mut_r = math.maximum(a, b) }
    else { mut_r = math.minimum(a, b) }
    return mut_r
}
function hexagonv_dfmpy(a: float, b: float, kind: integer) -> float {
    // kind 0: fill low product, 1: fixup, 2: high acc
    let mutable mut_r = a * b
    if kind == 1 then {
        mut_r = a + b
    }
    return mut_r
}
function hexagonv_f64_to_p(x: float, unsigned: boolean, chop: boolean) -> integer {
    return hexagonv_sf_to_int(x, unsigned, chop, 64)
}
function hexagonv_sf_to_p(x: float, unsigned: boolean, chop: boolean) -> integer {
    let mutable mut_r = hexagonv_sf_to_int(x, false, chop, 64)
    if unsigned then {
        if x < 0.0 then { mut_r = 0 }
    }
    return mut_r
}
function hexagonv_p_to_f32(a: integer, unsigned: boolean) -> float {
    if unsigned then { return hexagonv_int_to_sf(a, true, 64) }
    return arch.f32(a as float)
}
function hexagonv_p_to_f64(a: integer, unsigned: boolean) -> float {
    if unsigned then { return hexagonv_int_to_sf(a, true, 64) }
    return a as float
}
function hexagonv_int_to_f64(a: integer, unsigned: boolean, w: integer) -> float {
    if unsigned and w >= 64 and a < 0 then {
        let hi = arch.ushr(a, 1, 64)
        return (hi as float) * 2.0 + ((a & 1) as float)
    }
    let mutable mut_x = arch.sx(a, w)
    if unsigned then { mut_x = arch.ux(a, w) }
    return mut_x as float
}
function hexagonv_tableidx(rx: integer, rs: integer, imm1: integer, imm2: integer, width: integer) -> integer {
    // tableidxb/d/h/w: indexed lookup from a table held in registers (simplified:
    // selects an 8-bit lane from (rx, rs) indexed by imm1/imm2).
    let idx = (imm1 * 8 + imm2) & 15
    let mutable b = 0
    if idx < 8 then {
        b = arch.ushr(rs, idx * 8, 32) & 0xff
    } else {
        b = arch.ushr(rx, (idx - 8) * 8, 32) & 0xff
    }
    return hexagonv_s32((rx & (~0xff)) | b)
}
function hexagonv_v_rr_bin(a: integer, b: integer, sat: boolean, kind: integer) -> integer {
    // vaddh/vadduh/vsubh/vsubuh/vavgh/vnavgh on packed halfwords of Rs, Rt
    let al = hexagonv_p_lanes(a, false, 16, false)
    let bl = hexagonv_p_lanes(b, false, 16, false)
    let mutable out: [integer] = []
    let mutable i = 0
    while i < 2 {
        let x = al[i]
        let y = bl[i]
        let xs = arch.sx(x, 16)
        let ys = arch.sx(y, 16)
        let mutable r = 0
        if kind == 0 then {
            if sat then { r = arch.sat_s(xs + ys, 16) } else { r = arch.uadd(x, y, 16) }
        } else if kind == 1 then {
            if sat then { r = arch.sat_s(xs - ys, 16) } else { r = arch.usub(x, y, 16) }
        } else if kind == 2 then {
            r = (xs + ys) >> 1
        } else {
            r = (ys - xs) >> 1
        }
        out.push(arch.ux(r, 16))
        i += 1
    }
    return hexagonv_s32(hexagonv_p_pack(out, false, 16))
}
function hexagonv_p_reduce(a: integer, b: integer, kind: integer) -> integer {
    // vrmaxh/vrmaxuh/vrmaxw/vrmaxuw/vrmin*: returns value and lane index pair
    let mutable lw = 16
    if kind >= 4 then { lw = 32 }
    let lanes = hexagonv_p_lanes(a, true, lw, false)
    let n = lanes.length()
    let mutable mut_best = lanes[0]
    let mutable mut_bi = 0
    let mutable i = 1
    while i < n {
        let mutable better = false
        if kind == 0 or kind == 4 then {
            better = arch.sx(lanes[i], 32) > arch.sx(mut_best, 32)
        } else if kind == 1 or kind == 5 then {
            better = arch.ult(mut_best, lanes[i], 32)
        } else if kind == 2 or kind == 6 then {
            better = arch.ult(mut_best, lanes[i], 16)
        } else if kind == 3 or kind == 7 then {
            better = arch.sx(lanes[i], 16) > arch.sx(mut_best, 16)
        }
        if kind >= 4 then {
            if kind == 4 or kind == 7 then {
                better = arch.sx(lanes[i], 16) < arch.sx(mut_best, 16)
            } else {
                better = arch.ult(lanes[i], mut_best, 16)
            }
        }
        if better then { mut_best = lanes[i]; mut_bi = i }
        i += 1
    }
    return arch.ushl(arch.ux(mut_best, 32), 32, 64) | arch.ux(mut_bi, 32)
}
function hexagonv_p_vshift(a: integer, n: integer, w: integer, kind: integer) -> integer {
    // kind: 0 vaslh, 1 vaslw, 2 vasrh, 3 vasrw, 4 vlslh, 5 vlslw, 6 vlsrh, 7 vlsrw
    let mutable lane_w = 16
    if kind == 1 or kind == 3 or kind == 5 or kind == 7 then { lane_w = 32 }
    let is64 = false
    let al = hexagonv_p_lanes(a, false, lane_w, false)
    let mutable out: [integer] = []
    let mutable i = 0
    while i < al.length() {
        let x = al[i]
        let s = ((n % lane_w) + lane_w) % lane_w
        let mutable r = 0
        if kind <= 1 then { r = arch.ushl(x, s, lane_w) }
        else if kind <= 3 then { r = arch.sar(x, s, lane_w) }
        else if kind <= 5 then { r = arch.ushl(x, s, lane_w) }
        else { r = arch.ushr(x, s, lane_w) }
        out.push(arch.ux(r, lane_w))
        i += 1
    }
    return hexagonv_p_pack(out, false, lane_w)
}
function hexagonv_p_vsplat(a: integer, lane_w: integer, n_lanes: integer) -> integer {
    let b = arch.ux(a, lane_w)
    let mutable out = 0
    let mutable i = 0
    while i < n_lanes {
        out = out | arch.ushl(b, i * lane_w, 64)
        i += 1
    }
    return arch.ux(out, n_lanes * lane_w)
}
function hexagonv_p_extend(a: integer, src_w: integer, dst_w: integer, signed_ext: boolean, is64: boolean) -> integer {
    let mutable mut_src = hexagonv_p_lanes(a, is64, src_w, false)
    let mutable out: [integer] = []
    let mutable i = 0
    while i < mut_src.length() {
        let mutable v = arch.ux(mut_src[i], src_w)
        if signed_ext then { v = arch.sx(mut_src[i], src_w) }
        out.push(arch.ux(v, dst_w))
        i += 1
    }
    return hexagonv_p_pack(out, is64, dst_w)
}
function hexagonv_p_xaddsub(a: integer, b: integer, lane_w: integer) -> integer {
    // vxaddsub*/vxsubadd*: alternating add/subtract with saturation on pairs
    let al = hexagonv_p_lanes(a, true, lane_w, false)
    let bl = hexagonv_p_lanes(b, true, lane_w, false)
    let mutable out: [integer] = []
    let mutable i = 0
    while i < al.length() {
        let x = arch.sx(al[i], lane_w)
        let y = arch.sx(bl[i], lane_w)
        let s = arch.sat_s(x + y, lane_w)
        let d = arch.sat_s(x - y, lane_w)
        if i % 2 == 0 then { out.push(arch.ux(s, lane_w)) } else { out.push(arch.ux(d, lane_w)) }
        i += 1
    }
    return hexagonv_p_pack(out, true, lane_w)
}
function hexagonv_p_vmpy_byte(a: integer, b: integer, acc: integer, use_acc: boolean, unsigned: boolean, is64: boolean) -> integer {
    // vmpybsu/vmpybu: signed/unsigned byte by halfword widen-to-32 multiplies
    let al = hexagonv_p_lanes(a, is64, 8, false)
    let bl = hexagonv_p_lanes(b, is64, 8, false)
    let mutable out: [integer] = []
    let mutable i = 0
    while i < al.length() and i < bl.length() {
        let mutable p = arch.sx(al[i], 8) * arch.sx(bl[i], 8)
        if unsigned then { p = arch.sx(al[i], 8) * bl[i] }
        out.push(arch.ux(p, 16))
        i += 1
    }
    let mutable r = hexagonv_p_pack(out, is64, 16)
    if use_acc then {
        if is64 then { r = hexagonv_add_pp(acc, r, false) } else { r = hexagonv_add_rr(acc, r) }
    }
    return r
}
function hexagonv_p_vmpy_w(a: integer, b: integer, acc: integer, use_acc: boolean, s1: boolean, sat: boolean, unsigned_b: boolean, rnd: boolean) -> integer {
    // vmpy wider halfword multiplies producing word lanes
    let al = hexagonv_p_lanes(a, true, 16, false)
    let bl = hexagonv_p_lanes(b, true, 16, false)
    let mutable out: [integer] = []
    let mutable i = 0
    while i < al.length() and i < bl.length() {
        let x = arch.sx(al[i], 16)
        let mutable y = arch.sx(bl[i], 16)
        if unsigned_b then { y = bl[i] }
        let mutable p = x * y
        if s1 then { p = p * 2 }
        if rnd then { p = p + 0x4000 }
        if sat then { p = arch.sat_s(p, 32) }
        out.push(arch.ux(p, 32))
        i += 1
    }
    let mutable r = hexagonv_p_pack(out, true, 32)
    if use_acc then { r = hexagonv_add_pp(acc, r, sat) }
    return r
}
function hexagonv_p_vdmpyw(a: integer, b: integer, acc: integer, use_acc: boolean) -> integer {
    let al = hexagonv_p_lanes(a, true, 32, false)
    let br = arch.sx(arch.ux(b, 16), 16)
    let bi = arch.sx(arch.ushr(b, 16, 32) & 0xffff, 16)
    let mutable out: [integer] = []
    let mutable i = 0
    while i < al.length() {
        let mutable coef = br
        if i >= 1 then { coef = bi }
        out.push(arch.ux(al[i] * coef, 32))
        i += 1
    }
    let mutable r = hexagonv_p_pack([out[0]], true, 32) | arch.ushl(arch.ux(out[1], 32), 32, 64)
    if use_acc then { r = hexagonv_add_pp(acc, r, false) }
    return r
}
function hexagonv_p_pmpy(a: integer, b: integer) -> integer {
    // pmpyw/vpmpyh: polynomial multiply over GF(2) — carry-less multiply of low words
    let x = arch.ux(a, 32)
    let y = arch.ux(b, 32)
    let mutable lo = 0
    let mutable hi = 0
    let mutable i = 0
    while i < 32 {
        if ((y >> i) & 1) != 0 then {
            let mutable m = 0xffffffff
            if i == 0 then { m = 0 }
            hi = hi ^ arch.ushr(x, 32 - i, 32) & m
            if i == 0 then { lo = lo ^ x }
            else {
                lo = lo ^ arch.ushl(x, i, 32)
                hi = hi ^ arch.ushr(x, 32 - i, 32)
            }
        }
        i += 1
    }
    return arch.ushl(arch.ux(hi, 32), 32, 64) | arch.ux(lo, 32)
}
function hexagonv_p_vrcnegh(a: integer, b: integer, c: integer, acc: integer, use_acc: boolean) -> integer {
    // vrcnegh: complex negate-multiply accumulate helper
    let v = hexagonv_cmpy_part(a, c, false, true, true, true, 64)
    let mutable r = hexagonv_sub_pp(v, b, false)
    if use_acc then { r = hexagonv_add_pp(acc, r, false) }
    return r
}
function hexagonv_p_vcmp_any(a: integer, b: integer, not_flag: boolean) -> integer {
    // any8(vcmpb.eq(Rss,Rtt)): compare bytes, true if any equal
    let mutable m = 0
    let mutable i = 0
    while i < 8 {
        let xa = arch.ushr(a, i * 8, 64) & 0xff
        let ya = arch.ushr(b, i * 8, 64) & 0xff
        if xa == ya then { m = 1 }
        i += 1
    }
    if not_flag then { m = 1 - m }
    return m
}
function hexagonv_p_vcmp_imm(a: integer, imm: integer, lane_w: integer, kind: integer, unsigned: boolean, is64: boolean) -> integer {
    // vcmpb/vcmph/vcmpw with immediate byte; produce 8-bit mask
    let mutable wid = 32
    if is64 then { wid = 64 }
    let n = wid / lane_w
    let mutable m = 0
    let mutable i = 0
    while i < n {
        let xa = arch.ushr(a, i * lane_w, 64) & bits.mask(lane_w)
        let mutable y = arch.ux(imm, lane_w)
        if kind != 0 then {
            if unsigned then { y = arch.ux(imm, lane_w) } else { y = arch.sx(imm, 8) & bits.mask(lane_w) }
        }
        let xs = arch.sx(xa, lane_w)
        let ys = arch.sx(y, lane_w)
        let mutable t = false
        if kind == 0 then { t = xa == y }
        else if kind == 1 then {
            if unsigned then { t = arch.ult(y, xa, lane_w) } else { t = xs > ys }
        } else {
            t = arch.ult(y, xa, lane_w)
        }
        if t then {
            let span = lane_w / 8
            let mutable k = 0
            while k < span {
                m = m | (1 << (i * span + k))
                k += 1
            }
        }
        i += 1
    }
    return m & 0xff
}
function hexagonv_p_boundscheck(a: integer, b: integer, kind: integer) -> integer {
    // kind: boundscheck (signed <=) or tlbmatch
    if kind == 0 then {
        if arch.sx(a, 32) <= b then { return 1 }
        return 0
    }
    // tlbmatch: compare page attributes encoded in b with permission byte a
    let perm = arch.ux(a, 32) & 7
    if (b & 7) == perm then { return 1 }
    return 0
}
function hexagonv_p_rndwh(a: integer, sat: boolean, unsigned_dst: boolean) -> integer {
    // vrndwh: round 64-bit pair (two 32-bit halves) to 16-bit results
    let lo = arch.sx(arch.ux(a, 32), 32)
    let hi = arch.sx(arch.ushr(a, 32, 64), 32)
    let mutable out: [integer] = []
    out.push(arch.ux(hexagonv_round_right(lo, 16, 32, sat, false), 16))
    out.push(arch.ux(hexagonv_round_right(hi, 16, 32, sat, false), 16))
    let mutable r = hexagonv_p_pack(out, false, 16)
    if unsigned_dst then { r = hexagonv_p_pack([arch.ux(lo, 16), arch.ux(hi, 16)], false, 16) }
    return r
}
function hexagonv_p_fcmp(a: integer, b: integer, kind: integer, is_double: boolean) -> integer {
    // kind: 0 eq, 1 ge, 2 gt, 3 uo (unordered)
    let mutable x = 0.0
    let mutable y = 0.0
    if is_double then {
        x = math.from_bits(a)
        y = math.from_bits(b)
    } else {
        x = arch.f32_of_bits(a)
        y = arch.f32_of_bits(b)
    }
    let mutable t = false
    if kind == 0 then { t = x == y }
    else if kind == 1 then { t = x >= y }
    else if kind == 2 then { t = x > y }
    else { t = math.is_nan(x) or math.is_nan(y) }
    if t then { return 1 }
    return 0
}
function hexagonv_sath_r(a: integer) -> integer {
    return hexagonv_s32(arch.sat_s(arch.sx(a, 32), 16))
}
function hexagonv_satub_r(a: integer) -> integer {
    return arch.sat_u(arch.sx(a, 32), 8)
}
function hexagonv_satuh_r(a: integer) -> integer {
    return arch.sat_u(arch.sx(a, 32), 16)
}
function hexagonv_p_bitsplit(rs: integer, rt: integer) -> integer {
    // De-interleave bits of Rs starting at bit offset Rt&31: even lane bits -> low word, odd -> high word.
    let x = arch.ux(rs, 32)
    let start = arch.ux(rt, 32) & 31
    let mutable mut_lo = 0
    let mutable mut_hi = 0
    let mutable i = 0
    while i < 32 {
        let b = arch.ushr(x, (start + i) & 31, 32) & 1
        if (i & 1) == 0 then { mut_lo = mut_lo | (b << (i / 2)) }
        else { mut_hi = mut_hi | (b << (i / 2)) }
        i += 1
    }
    return hexagonv_combine_w(mut_lo, mut_hi)
}
function hexagonv_p_tlbmatch(rss: integer, rt: integer) -> integer {
    // Software-TLB probe: compare the page number of the 64-bit address against the TLB entry tag.
    let vpn_a = arch.ushr(arch.ux(rss, 64), 12, 64) & 0xfffff
    let vpn_e = arch.ushr(arch.ux(rt, 32), 12, 32) & 0xfffff
    if vpn_a == vpn_e then { return 1 }
    return 0
}
// part5: predicate / mask / shift / pair helpers for vector capability layer

function hexagonv_v_equals(a: [integer]) -> [integer] {
    let mutable mut_out: [integer] = []
    let mutable i = 0
    while i < a.length() {
        mut_out.push(a[i])
        i += 1
    }
    return mut_out
}
function hexagonv_w_equals(a: [[integer]]) -> [[integer]] {
    let mutable mut_out: [[integer]] = []
    let mutable k = 0
    while k < a.length() {
        let mutable mut_v: [integer] = []
        let mutable i = 0
        while i < a[k].length() {
            mut_v.push(a[k][i])
            i += 1
        }
        mut_out.push(mut_v)
        k += 1
    }
    return mut_out
}
function hexagonv_pair_flat(p: [[integer]]) -> [integer] {
    let mutable mut_out: [integer] = []
    let mutable k = 0
    while k < p.length() {
        let mutable i = 0
        while i < p[k].length() {
            mut_out.push(p[k][i])
            i += 1
        }
        k += 1
    }
    return mut_out
}
function hexagonv_split_pair(flat: [integer]) -> [[integer]] {
    let n = flat.length()
    let half = n / 2
    let mutable mut_lo: [integer] = []
    let mutable mut_hi: [integer] = []
    let mutable i = 0
    while i < half {
        mut_lo.push(flat[i])
        i += 1
    }
    while i < n {
        mut_hi.push(flat[i])
        i += 1
    }
    return [mut_lo, mut_hi]
}
function hexagonv_pair_flat_f(p: [[float]]) -> [float] {
    let mutable mut_out: [float] = []
    let mutable k = 0
    while k < p.length() {
        let mutable i = 0
        while i < p[k].length() {
            mut_out.push(p[k][i])
            i += 1
        }
        k += 1
    }
    return mut_out
}
function hexagonv_split_pair_f(flat: [float]) -> [[float]] {
    let n = flat.length()
    let half = n / 2
    let mutable mut_lo: [float] = []
    let mutable mut_hi: [float] = []
    let mutable i = 0
    while i < half {
        mut_lo.push(flat[i])
        i += 1
    }
    while i < n {
        mut_hi.push(flat[i])
        i += 1
    }
    return [mut_lo, mut_hi]
}

// ---- predicate (Q register) operations -------------------------------------

function hexagonv_q_bin(a: [boolean], b: [boolean], op: integer, inv_b: boolean) -> [boolean] {
    // op: 0 and, 1 or, 2 xor; inv_b complements the second operand (QQn forms)
    let mutable mut_out: [boolean] = []
    let mutable i = 0
    while i < a.length() and i < b.length() {
        let mutable y = b[i]
        if inv_b then { y = not y }
        let mutable r = a[i]
        if op == 0 then { r = a[i] and y }
        else if op == 1 then { r = a[i] or y }
        else { r = a[i] != y }
        mut_out.push(r)
        i += 1
    }
    return mut_out
}
function hexagonv_q_not(a: [boolean]) -> [boolean] {
    let mutable mut_out: [boolean] = []
    let mutable i = 0
    while i < a.length() {
        mut_out.push(not a[i])
        i += 1
    }
    return mut_out
}
function hexagonv_q_vand(v: [integer], rt: integer, lane_w: integer, acc: [boolean], use_acc: boolean) -> [boolean] {
    // Qd = vand(Vu, Rt): per-lane AND of vector lanes with scalar, predicate set when non-zero.
    let mutable mut_out: [boolean] = []
    let mask = bits.mask(lane_w)
    let rv = arch.ux(rt, lane_w) & mask
    let mutable i = 0
    while i < v.length() {
        let x = arch.ux(v[i], lane_w) & mask
        let mutable mut_p = (x & rv) != 0
        if use_acc and i < acc.length() then { mut_p = mut_p or acc[i] }
        mut_out.push(mut_p)
        i += 1
    }
    return mut_out
}
function hexagonv_q_vsetq(rt: integer, doubled: boolean, n_lanes: integer) -> [boolean] {
    // vsetq: leading Rt predicate bytes true; vsetq2: leading 2*Rt bytes true.
    let mutable mut_cnt = arch.ux(rt, 32) & 0x7f
    if doubled then { mut_cnt = mut_cnt * 2 }
    if mut_cnt > n_lanes then { mut_cnt = n_lanes }
    let mutable mut_out: [boolean] = []
    let mutable i = 0
    while i < n_lanes {
        mut_out.push(i < mut_cnt)
        i += 1
    }
    return mut_out
}
function hexagonv_q_shuffe(a: [boolean], b: [boolean], lane_w: integer) -> [boolean] {
    // Predicate even-lane shuffle of Qs/Qt sub-lanes (e.g. Q.b = vshuffe(Qs.h, Qt.h)).
    let mutable mut_out: [boolean] = []
    let n = a.length()
    let mutable i = 0
    while i < n {
        if i < b.length() then {
            mut_out.push(a[i])
            mut_out.push(b[i])
        } else {
            mut_out.push(a[i])
        }
        i += 1
    }
    return mut_out
}

// ---- predicate-masked vector operations -------------------------------------

function hexagonv_v_qmask(pred: [boolean], v: [integer], lane_w: integer, inv: boolean, acc: [integer], use_acc: boolean) -> [integer] {
    // Vd = vand(Qv, Vu) / vand(!Qv, Vu): keep lanes where predicate is true.
    let mutable mut_out: [integer] = []
    let mask = bits.mask(lane_w)
    let mutable i = 0
    while i < v.length() {
        let mutable mut_p = false
        if i < pred.length() then { mut_p = pred[i] }
        if inv then { mut_p = not mut_p }
        let mutable r = 0
        if mut_p then { r = arch.ux(v[i], lane_w) & mask }
        if use_acc and i < acc.length() then { r = r | (acc[i] & mask) }
        mut_out.push(arch.ux(r, lane_w))
        i += 1
    }
    return mut_out
}
function hexagonv_v_qmask_r(pred: [boolean], val: integer, n: integer, lane_w: integer, inv: boolean, acc: [integer], use_acc: boolean) -> [integer] {
    // Vd = vand(Qu, Rt) / Vx |= vand(!Qu, Rt): mask a broadcast scalar into vector lanes.
    let mutable mut_out: [integer] = []
    let mask = bits.mask(lane_w)
    let rv = arch.ux(val, lane_w) & mask
    let mutable i = 0
    while i < n {
        let mutable mut_p = false
        if i < pred.length() then { mut_p = pred[i] }
        if inv then { mut_p = not mut_p }
        let mutable r = 0
        if mut_p then { r = rv }
        if use_acc and i < acc.length() then { r = r | (acc[i] & mask) }
        mut_out.push(arch.ux(r, lane_w))
        i += 1
    }
    return mut_out
}

// ---- carries and saturation -------------------------------------------------

function hexagonv_vadd_carry(a: [integer], b: [integer], pred: [boolean], lane_w: integer) -> [integer] {
    // vadd(Vu.w, Vv.w, Qs):carry:sat — saturating add with per-lane carry-in predicate.
    let mutable mut_out: [integer] = []
    let mutable i = 0
    while i < a.length() and i < b.length() {
        let mutable cin = 0
        if i < pred.length() and pred[i] then { cin = 1 }
        let sum = arch.sx(a[i], lane_w) + arch.sx(b[i], lane_w) + cin
        mut_out.push(arch.ux(arch.sat_s(sum, lane_w), lane_w))
        i += 1
    }
    return mut_out
}
function hexagonv_vadd_clb(a: [integer], b: [integer], lane_w: integer) -> [integer] {
    // vadd(..., clb): carry-lookahead lane addition (modular add).
    let mutable mut_out: [integer] = []
    let mutable i = 0
    while i < a.length() and i < b.length() {
        mut_out.push(arch.uadd(arch.ux(a[i], lane_w), arch.ux(b[i], lane_w), lane_w))
        i += 1
    }
    return mut_out
}
function hexagonv_vsatdw(a: [integer], b: [integer], lane_w: integer) -> [integer] {
    // vsatdw(Vu, Vv): symmetric saturation of each lane of Vu by the magnitude of Vv.
    let mutable mut_out: [integer] = []
    let mutable i = 0
    while i < a.length() and i < b.length() {
        let x = arch.sx(a[i], lane_w)
        let mutable mut_lim = arch.sx(b[i], lane_w)
        if mut_lim < 0 then { mut_lim = -mut_lim }
        let mutable r = x
        if r > mut_lim then { r = mut_lim }
        if r < -mut_lim then { r = -mut_lim }
        mut_out.push(arch.ux(r, lane_w))
        i += 1
    }
    return mut_out
}

// ---- variable shifts with accumulate / narrowing ---------------------------

function hexagonv_vshift_acc(a: [integer], n: integer, acc: [integer], lane_w: integer, right: boolean, signed_a: boolean, sat: boolean, rnd: boolean) -> [integer] {
    let mutable mut_left = true
    if right then { mut_left = false }
    let shifted = hexagonv_vshift_n(a, n, lane_w, signed_a, mut_left, sat, rnd)
    return hexagonv_vadd_acc(acc, shifted, lane_w, sat)
}
function hexagonv_shift_lane(x: integer, sh: integer, w: integer, signed_a: boolean, rnd: boolean) -> integer {
    let raw = arch.ux(x, w)
    let s = sh & (w - 1)
    let mutable mut_r = 0
    if signed_a then {
        mut_r = arch.sar(raw, s, w)
        if rnd and s > 0 then {
            let low = arch.ux(raw, s)
            let half = 1 << (s - 1)
            if low >= half then { mut_r = arch.uadd(mut_r, 1, w) }
        }
    } else {
        mut_r = arch.ushr(raw, s, w)
        if rnd and s > 0 then {
            let low = arch.ux(raw, s)
            let half = 1 << (s - 1)
            if low >= half then { mut_r = arch.uadd(mut_r, 1, w) }
        }
    }
    return mut_r
}
function hexagonv_clamp_dst(raw: integer, src_w: integer, signed_src: boolean, dst_w: integer, unsigned_dst: boolean) -> integer {
    if signed_src then {
        let v = arch.sx(raw, src_w)
        if unsigned_dst then {
            if v < 0 then { return 0 }
            return arch.sat_u(v, dst_w)
        }
        return arch.ux(arch.sat_s(v, dst_w), dst_w)
    }
    let u = arch.ux(raw, src_w)
    let mutable mut_lim = bits.mask(dst_w)
    if not unsigned_dst then { mut_lim = bits.mask(dst_w - 1) }
    if u > mut_lim then { return mut_lim }
    return u
}
function hexagonv_v_narrow_part(a: [integer], n: integer, src_w: integer, dst_w: integer, signed_src: boolean, unsigned_dst: boolean, rnd: boolean) -> [integer] {
    let mutable mut_out: [integer] = []
    let mutable i = 0
    while i < a.length() {
        let raw = hexagonv_shift_lane(a[i], n, src_w, signed_src, rnd)
        mut_out.push(hexagonv_clamp_dst(raw, src_w, signed_src, dst_w, unsigned_dst))
        i += 1
    }
    return mut_out
}
function hexagonv_vshift_narrow(a: [integer], b: [integer], n: integer, src_w: integer, dst_w: integer, signed_src: boolean, unsigned_dst: boolean, rnd: boolean) -> [integer] {
    // vasr(Vu, Vv, Rt):sat narrowing: shift both source vectors right and saturate to dst_w.
    let mutable mut_out: [integer] = hexagonv_v_narrow_part(a, n, src_w, dst_w, signed_src, unsigned_dst, rnd)
    let second = hexagonv_v_narrow_part(b, n, src_w, dst_w, signed_src, unsigned_dst, rnd)
    let mutable i = 0
    while i < second.length() {
        mut_out.push(second[i])
        i += 1
    }
    return mut_out
}
function hexagonv_vshift_narrow_pair(a: [[integer]], counts: [integer], src_w: integer, dst_w: integer, signed_src: boolean, unsigned_dst: boolean, rnd: boolean) -> [integer] {
    // Pair-source narrowing shift with per-lane shift counts from a vector.
    let flat = hexagonv_pair_flat(a)
    let mutable mut_out: [integer] = []
    let mutable i = 0
    while i < flat.length() {
        let mutable sh = 0
        if counts.length() > 0 then { sh = counts[i % counts.length()] }
        let raw = hexagonv_shift_lane(flat[i], sh, src_w, signed_src, rnd)
        mut_out.push(hexagonv_clamp_dst(raw, src_w, signed_src, dst_w, unsigned_dst))
        i += 1
    }
    return mut_out
}
function hexagonv_vshift_acc_pair(a: [[integer]], b: [integer], c: [integer], lane_w: integer, signed_b: boolean) -> [[integer]] {
    // vasrinto: shift lanes of Vu by counts from Vv and accumulate into a vector pair
    // (low half receives the shifted word, high half receives its sign-extension word).
    let mutable mut_lo: [integer] = []
    let mutable mut_hi: [integer] = []
    let mutable i = 0
    while i < b.length() {
        let mutable cnt = 0
        if c.length() > 0 then { cnt = arch.ux(c[i % c.length()], lane_w) & (lane_w - 1) }
        let mutable lo_v = 0
        let mutable hi_v = 0
        if signed_b then {
            let sv = arch.sx(b[i], lane_w) >> cnt
            lo_v = arch.ux(sv, lane_w)
            let mutable hv = 0
            if sv < 0 then { hv = bits.mask(lane_w) }
            hi_v = hv
        } else {
            lo_v = arch.ushr(arch.ux(b[i], lane_w), cnt, lane_w)
        }
        if a.length() > 0 and i < a[0].length() then { lo_v = arch.uadd(lo_v, a[0][i], lane_w) }
        if a.length() > 1 and i < a[1].length() then { hi_v = arch.uadd(hi_v, a[1][i], lane_w) }
        mut_lo.push(arch.ux(lo_v, lane_w))
        mut_hi.push(arch.ux(hi_v, lane_w))
        i += 1
    }
    return [mut_lo, mut_hi]
}
// ---- vector pair add/sub widening helpers -----------------------------------

function hexagonv_w_bin(a: [[integer]], b: [[integer]], lane_w: integer, op: integer, sat: boolean, rnd: boolean, unsigned: boolean) -> [[integer]] {
    let mutable mut_lo: [integer] = []
    let mutable mut_hi: [integer] = []
    if a.length() > 0 and b.length() > 0 then {
        mut_lo = hexagonv_vbin(a[0], b[0], lane_w, op, sat, rnd, unsigned)
    }
    if a.length() > 1 and b.length() > 1 then {
        mut_hi = hexagonv_vbin(a[1], b[1], lane_w, op, sat, rnd, unsigned)
    }
    return [mut_lo, mut_hi]
}
function hexagonv_w_widen_bin(a: [integer], b: [integer], acc: [[integer]], use_acc: boolean, src_w: integer, dst_w: integer, op: integer, sat: boolean, unsigned_src: boolean, unsigned_dst: boolean) -> [[integer]] {
    // Widening add/sub of two vectors into a pair of double-width lanes.
    let flat_acc = hexagonv_pair_flat(acc)
    let mutable mut_flat: [integer] = []
    let mutable i = 0
    while i < a.length() and i < b.length() {
        let mutable x = arch.ux(a[i], src_w)
        let mutable y = arch.ux(b[i], src_w)
        if not unsigned_src then {
            x = arch.sx(a[i], src_w)
            y = arch.sx(b[i], src_w)
        }
        let mutable r = x + y
        if op == 1 then { r = x - y }
        if use_acc and i < flat_acc.length() then {
            let av = arch.ux(flat_acc[i], dst_w)
            if unsigned_src then { r = r + arch.ux(av, dst_w) }
            else { r = r + arch.sx(av, dst_w) }
        }
        if sat then {
            if unsigned_dst then {
                let mutable sv = r
                if sv < 0 then { sv = 0 }
                r = arch.sat_u(sv, dst_w)
            } else {
                r = arch.sat_s(r, dst_w)
            }
        }
        mut_flat.push(arch.ux(r, dst_w))
        i += 1
    }
    return hexagonv_split_pair(mut_flat)
}
// part6: vector multiply / dot-product / sad / 6mpy capability layer

function hexagonv_v_mpy_lane(araw: integer, braw: integer, a_w: integer, b_w: integer, out_w: integer, unsigned_a: boolean, unsigned_b: boolean, unsigned_out: boolean, mode: integer, s1: boolean, rnd: boolean, sat: boolean) -> integer {
    // mode 0: low/full product; mode 1: fractional high product (right shift by a_w+b_w-out_w)
    let mutable xa = 0
    if unsigned_a then { xa = arch.ux(araw, a_w) } else { xa = arch.sx(araw, a_w) }
    let mutable xb = 0
    if unsigned_b then { xb = arch.ux(braw, b_w) } else { xb = arch.sx(braw, b_w) }
    let (lo, _hi) = bits.mul(xa, xb)
    let pbits = a_w + b_w
    let mutable p64 = lo
    if pbits < 64 then {
        if not (unsigned_a and unsigned_b) then { p64 = arch.sx(lo, pbits) }
        else { p64 = arch.ux(lo, pbits) }
    }
    if s1 then { p64 = p64 + p64 }
    let mutable shift = pbits - out_w
    if mode == 0 then { shift = 0 }
    if shift < 0 then { shift = 0 }
    let mutable val = p64
    if shift > 0 then {
        if rnd then { val = val + (1 << (shift - 1)) }
        if unsigned_a and unsigned_b then {
            val = arch.ushr(arch.ux(val, 64), shift, 64)
        } else {
            val = val >> shift
        }
    }
    let mutable r = arch.ux(val, out_w)
    if sat then {
        if unsigned_out then {
            let mutable sv = val
            if sv < 0 then { sv = 0 }
            r = arch.sat_u(sv, out_w)
        } else {
            r = arch.ux(arch.sat_s(val, out_w), out_w)
        }
    }
    return arch.ux(r, out_w)
}
function hexagonv_v_mpy(a: [integer], b: [integer], a_w: integer, b_w: integer, out_w: integer, unsigned_a: boolean, unsigned_b: boolean, unsigned_out: boolean, mode: integer, s1: boolean, rnd: boolean, sat: boolean, acc: [integer], use_acc: boolean) -> [integer] {
    let mutable mut_out: [integer] = []
    let mutable i = 0
    while i < a.length() {
        let mutable braw = 0
        if b.length() > 0 then { braw = b[i % b.length()] }
        let mutable r = hexagonv_v_mpy_lane(a[i], braw, a_w, b_w, out_w, unsigned_a, unsigned_b, unsigned_out, mode, s1, rnd, sat)
        if use_acc and i < acc.length() then {
            let sum = arch.ux(r, out_w) + arch.ux(acc[i], out_w)
            let mutable sraw = arch.ux(sum, out_w)
            if sat then {
                if unsigned_out then { sraw = arch.sat_u(sum, out_w) }
                else { sraw = arch.ux(arch.sat_s(arch.sx(sraw, out_w), out_w), out_w) }
            }
            r = sraw
        }
        mut_out.push(arch.ux(r, out_w))
        i += 1
    }
    return mut_out
}
function hexagonv_v_mpy_pair(a: [integer], b: [integer], a_w: integer, b_w: integer, unsigned_a: boolean, unsigned_b: boolean, s1: boolean, rnd: boolean, sat: boolean, acc: [[integer]], use_acc: boolean) -> [[integer]] {
    let pbits = a_w + b_w
    let flat_acc = hexagonv_pair_flat(acc)
    if pbits <= 32 then {
        let mutable uout = false
        if unsigned_a and unsigned_b then { uout = true }
        let res = hexagonv_v_mpy(a, b, a_w, b_w, pbits, unsigned_a, unsigned_b, uout, 0, s1, rnd, sat, flat_acc, use_acc)
        return hexagonv_split_pair(res)
    }
    // wider than 32 bits: return [low-word vector, high-word vector]
    let mutable mut_lo: [integer] = []
    let mutable mut_hi: [integer] = []
    let mutable i = 0
    while i < a.length() {
        let mutable braw = 0
        if b.length() > 0 then { braw = b[i % b.length()] }
        let mutable xa = 0
        if unsigned_a then { xa = arch.ux(a[i], a_w) } else { xa = arch.sx(a[i], a_w) }
        let mutable xb = 0
        if unsigned_b then { xb = arch.ux(braw, b_w) } else { xb = arch.sx(braw, b_w) }
        let (lo, _hi) = bits.mul(xa, xb)
        let mutable p64 = lo
        if pbits < 64 then {
            if not (unsigned_a and unsigned_b) then { p64 = arch.sx(lo, pbits) }
            else { p64 = arch.ux(lo, pbits) }
        }
        if s1 then { p64 = p64 + p64 }
        let mutable lw = arch.ux(p64, 32)
        let mutable hw = arch.ux(arch.ushr(arch.ux(p64, 64), 32, 64), 32)
        if use_acc and 2 * i + 1 < flat_acc.length() then {
            let (al, cy) = bits.add32(arch.ux(lw, 32), arch.ux(flat_acc[2 * i], 32))
            let (ah, _c2) = bits.add32(arch.ux(hw, 32), arch.ux(flat_acc[2 * i + 1], 32) + cy)
            lw = arch.ux(al, 32)
            hw = arch.ux(ah, 32)
        }
        mut_lo.push(lw)
        mut_hi.push(hw)
        i += 1
    }
    return [mut_lo, mut_hi]
}

// ---- dot-product family (vdmpy / vrmpy / vmpa / vtmpy / v6mpy / vdsad) -----

function hexagonv_vmul64_raw(araw: integer, braw: integer, a_w: integer, b_w: integer, unsigned_a: boolean, unsigned_b: boolean) -> integer {
    let mutable xa = 0
    if unsigned_a then { xa = arch.ux(araw, a_w) } else { xa = arch.sx(araw, a_w) }
    let mutable xb = 0
    if unsigned_b then { xb = arch.ux(braw, b_w) } else { xb = arch.sx(braw, b_w) }
    let (lo, _hi) = bits.mul(xa, xb)
    return lo
}
function hexagonv_dot_group(flat_a: [integer], flat_b: [integer], a_w: integer, b_w: integer, out_w: integer, group: integer, unsigned_a: boolean, unsigned_b: boolean, rnd: boolean, sat: boolean, shift: integer, vertical: boolean) -> [integer] {
    let mutable mut_out: [integer] = []
    let n = flat_a.length()
    if group < 1 then { return mut_out }
    let pbits = a_w + b_w
    let mutable i = 0
    let chunks = n / group
    while i + group <= n {
        let mutable acc64 = 0
        let mutable k = 0
        while k < group {
            let mutable idx = i + k
            if vertical and chunks > 0 then { idx = (i / group) + k * chunks }
            if idx >= n then { idx = idx % n }
            let mutable braw = 0
            if flat_b.length() > 0 then { braw = flat_b[idx % flat_b.length()] }
            acc64 = acc64 + hexagonv_vmul64_raw(flat_a[idx], braw, a_w, b_w, unsigned_a, unsigned_b)
            k += 1
        }
        let mutable val = acc64
        let mutable sh = pbits - out_w
        if sh < 0 then { sh = 0 }
        sh = sh + shift
        if sh > 0 and sh < 64 then {
            if rnd then { val = val + (1 << (sh - 1)) }
            if unsigned_a and unsigned_b then { val = arch.ushr(arch.ux(val, 64), sh, 64) }
            else { val = val >> sh }
        }
        let mutable r = arch.ux(val, out_w)
        if sat then {
            if unsigned_a and unsigned_b then {
                let mutable sv = val
                if sv < 0 then { sv = 0 }
                r = arch.sat_u(sv, out_w)
            } else {
                r = arch.ux(arch.sat_s(val, out_w), out_w)
            }
        }
        mut_out.push(arch.ux(r, out_w))
        i += group
    }
    return mut_out
}
function hexagonv_dot_add_acc(res: [integer], acc: [integer], out_w: integer, use_acc: boolean, sat: boolean, unsigned_out: boolean) -> [integer] {
    if not use_acc then { return res }
    let mutable mut_out: [integer] = []
    let mutable i = 0
    while i < res.length() {
        let mutable av = 0
        if i < acc.length() then { av = acc[i] }
        let sum = arch.ux(res[i], out_w) + arch.ux(av, out_w)
        let mutable r = arch.ux(sum, out_w)
        if sat then {
            if unsigned_out then { r = arch.sat_u(sum, out_w) }
            else { r = arch.ux(arch.sat_s(arch.sx(r, out_w), out_w), out_w) }
        }
        mut_out.push(arch.ux(r, out_w))
        i += 1
    }
    return mut_out
}
function hexagonv_v_dmpy(a: [integer], b: [integer], a_w: integer, b_w: integer, out_w: integer, group: integer, unsigned_a: boolean, unsigned_b: boolean, sat: boolean, rnd: boolean, acc: [integer], use_acc: boolean) -> [integer] {
    let res = hexagonv_dot_group(a, b, a_w, b_w, out_w, group, unsigned_a, unsigned_b, rnd, sat, 0, false)
    return hexagonv_dot_add_acc(res, acc, out_w, use_acc, sat, unsigned_a and unsigned_b)
}
function hexagonv_v_dmpy_wide(a: [[integer]], b: [integer], a_w: integer, b_w: integer, out_w: integer, group: integer, unsigned_a: boolean, unsigned_b: boolean, sat: boolean, rnd: boolean, acc: [integer], use_acc: boolean) -> [integer] {
    let flat = hexagonv_pair_flat(a)
    let res = hexagonv_dot_group(flat, b, a_w, b_w, out_w, group, unsigned_a, unsigned_b, rnd, sat, 0, false)
    return hexagonv_dot_add_acc(res, acc, out_w, use_acc, sat, unsigned_a and unsigned_b)
}
function hexagonv_v_dmpy_pair(a: [[integer]], b: [integer], a_w: integer, b_w: integer, out_w: integer, group: integer, unsigned_a: boolean, unsigned_b: boolean, sat: boolean, rnd: boolean, acc: [[integer]], use_acc: boolean) -> [[integer]] {
    let flat = hexagonv_pair_flat(a)
    let flat_acc = hexagonv_pair_flat(acc)
    let res = hexagonv_dot_group(flat, b, a_w, b_w, out_w, group, unsigned_a, unsigned_b, rnd, sat, 0, false)
    let added = hexagonv_dot_add_acc(res, flat_acc, out_w, use_acc, sat, unsigned_a and unsigned_b)
    return hexagonv_split_pair(added)
}
function hexagonv_v_rmpy(a: [integer], b: [integer], a_w: integer, b_w: integer, out_w: integer, group: integer, unsigned_a: boolean, unsigned_b: boolean, rnd: boolean, sat: boolean, acc: [integer], use_acc: boolean) -> [integer] {
    let res = hexagonv_dot_group(a, b, a_w, b_w, out_w, group, unsigned_a, unsigned_b, rnd, sat, 0, false)
    return hexagonv_dot_add_acc(res, acc, out_w, use_acc, sat, unsigned_a and unsigned_b)
}
function hexagonv_v_rmpy_pair(a: [[integer]], b: [integer], a_w: integer, b_w: integer, out_w: integer, group: integer, unsigned_a: boolean, unsigned_b: boolean, rnd: boolean, sat: boolean, acc: [[integer]], use_acc: boolean) -> [[integer]] {
    let flat = hexagonv_pair_flat(a)
    let flat_acc = hexagonv_pair_flat(acc)
    let res = hexagonv_dot_group(flat, b, a_w, b_w, out_w, group, unsigned_a, unsigned_b, rnd, sat, 0, false)
    let added = hexagonv_dot_add_acc(res, flat_acc, out_w, use_acc, sat, unsigned_a and unsigned_b)
    return hexagonv_split_pair(added)
}
function hexagonv_v_mpa_pair(a: [[integer]], b: [integer], a_w: integer, b_w: integer, out_w: integer, unsigned_a: boolean, unsigned_b: boolean, acc: [[integer]], use_acc: boolean) -> [[integer]] {
    let flat = hexagonv_pair_flat(a)
    let flat_acc = hexagonv_pair_flat(acc)
    let res = hexagonv_dot_group(flat, b, a_w, b_w, out_w, 2, unsigned_a, unsigned_b, false, false, 0, false)
    let added = hexagonv_dot_add_acc(res, flat_acc, out_w, use_acc, false, unsigned_a and unsigned_b)
    return hexagonv_split_pair(added)
}
function hexagonv_v_tmpy_pair(a: [[integer]], b: [integer], a_w: integer, b_w: integer, out_w: integer, unsigned_a: boolean, unsigned_b: boolean, acc: [[integer]], use_acc: boolean, sat: boolean) -> [[integer]] {
    let flat = hexagonv_pair_flat(a)
    let flat_acc = hexagonv_pair_flat(acc)
    let res = hexagonv_dot_group(flat, b, a_w, b_w, out_w, 2, unsigned_a, unsigned_b, false, sat, 0, false)
    let added = hexagonv_dot_add_acc(res, flat_acc, out_w, use_acc, sat, unsigned_a and unsigned_b)
    return hexagonv_split_pair(added)
}
function hexagonv_v_6mpy(a: [[integer]], b: [[integer]], group: integer, shift: integer, vertical: boolean, acc: [[integer]], use_acc: boolean) -> [[integer]] {
    let flat_a = hexagonv_pair_flat(a)
    let flat_b = hexagonv_pair_flat(b)
    let flat_acc = hexagonv_pair_flat(acc)
    let res = hexagonv_dot_group(flat_a, flat_b, 8, 8, 16, group, true, false, false, true, shift, vertical)
    let added = hexagonv_dot_add_acc(res, flat_acc, 16, use_acc, true, false)
    return hexagonv_split_pair(added)
}
function hexagonv_v_sad(a: [[integer]], b: [integer], a_w: integer, unsigned_a: boolean, group: integer, shift: integer, vertical: boolean, acc: [[integer]], use_acc: boolean) -> [[integer]] {
    let flat = hexagonv_pair_flat(a)
    let flat_acc = hexagonv_pair_flat(acc)
    let mutable mut_res: [integer] = []
    let n = flat.length()
    let chunks = n / group
    let mutable i = 0
    while i + group <= n {
        let mutable sum = 0
        let mutable k = 0
        while k < group {
            let mutable idx = i + k
            if vertical and chunks > 0 then { idx = (i / group) + k * chunks }
            if idx >= n then { idx = idx % n }
            let mutable braw = 0
            if b.length() > 0 then { braw = b[idx % b.length()] }
            let mutable diff = 0
            if unsigned_a then {
                let av = arch.ux(flat[idx], a_w)
                let bv = arch.ux(braw, a_w)
                if av >= bv then { diff = av - bv } else { diff = bv - av }
            } else {
                let av = arch.sx(flat[idx], a_w)
                let bv = arch.sx(braw, a_w)
                if av >= bv then { diff = av - bv } else { diff = bv - av }
            }
            sum = sum + diff
            k += 1
        }
        if shift > 0 then { sum = sum >> shift }
        mut_res.push(arch.ux(sum, 32))
        i += group
    }
    let added = hexagonv_dot_add_acc(mut_res, flat_acc, 32, use_acc, false, true)
    return hexagonv_split_pair(added)
}
// part7: HVX floating-point / conversion capability helpers

function hexagonv_f_round(x: float, fw: integer) -> float {
    if fw == 16 then { return aarch64.f16_round(x) }
    return arch.f32(x)
}
function hexagonv_f_abs(x: float) -> float {
    let mutable mut_r = x
    if x < 0.0 then { mut_r = -x }
    return mut_r
}
function hexagonv_v_fbin(a: [float], b: [float], fw: integer, op: integer) -> [float] {
    // op: 0 add, 1 sub, 2 mul, 3 max, 4 min
    let mutable mut_out: [float] = []
    let mutable i = 0
    while i < a.length() and i < b.length() {
        let x = a[i]
        let y = b[i]
        let mutable mut_r = 0.0
        if op == 0 then { mut_r = x + y }
        else if op == 1 then { mut_r = x - y }
        else if op == 2 then { mut_r = x * y }
        else if op == 3 then {
            mut_r = x
            if y > x then { mut_r = y }
        } else {
            mut_r = x
            if y < x then { mut_r = y }
        }
        mut_out.push(hexagonv_f_round(mut_r, fw))
        i += 1
    }
    return mut_out
}
function hexagonv_v_fun(a: [float], fw: integer, op: integer) -> [float] {
    // op: 0 fabs, 1 fneg
    let mutable mut_out: [float] = []
    let mutable i = 0
    while i < a.length() {
        let mutable mut_r = a[i]
        if op == 0 then { mut_r = hexagonv_f_abs(a[i]) }
        else { mut_r = -a[i] }
        mut_out.push(hexagonv_f_round(mut_r, fw))
        i += 1
    }
    return mut_out
}
function hexagonv_v_fma(a: [float], b: [float], acc: [float], fw: integer) -> [float] {
    let mutable mut_out: [float] = []
    let mutable i = 0
    while i < a.length() and i < b.length() {
        let mutable av = 0.0
        if i < acc.length() then { av = acc[i] }
        mut_out.push(hexagonv_f_round(av + a[i] * b[i], fw))
        i += 1
    }
    return mut_out
}
function hexagonv_v_fdmpy(a: [float], b: [float], acc: [float], use_acc: boolean, fw_in: integer, fw_out: integer) -> [float] {
    // dot product of adjacent lane pairs: a[2i]*b[2i] + a[2i+1]*b[2i+1]
    let mutable mut_out: [float] = []
    let n = a.length()
    let mutable i = 0
    let mutable k = 0
    while 2 * i + 1 < n and 2 * i + 1 < b.length() {
        let mutable sum = a[2 * i] * b[2 * i] + a[2 * i + 1] * b[2 * i + 1]
        if use_acc and k < acc.length() then { sum = sum + acc[k] }
        mut_out.push(hexagonv_f_round(sum, fw_out))
        i += 1
        k += 1
    }
    return mut_out
}
function hexagonv_v_fpair_bin(a: [float], b: [float], src_fw: integer, dst_fw: integer, op: integer, acc: [[float]], use_acc: boolean) -> [[float]] {
    let flat_acc = hexagonv_pair_flat_f(acc)
    let mutable mut_res: [float] = []
    let mutable i = 0
    while i < a.length() and i < b.length() {
        let mutable r = a[i] + b[i]
        if op == 1 then { r = a[i] - b[i] }
        if use_acc and i < flat_acc.length() then { r = r + flat_acc[i] }
        mut_res.push(hexagonv_f_round(r, dst_fw))
        i += 1
    }
    return hexagonv_split_pair_f(mut_res)
}
function hexagonv_v_fmpy_pair(a: [float], b: [float], src_fw: integer, dst_fw: integer, acc: [[float]], use_acc: boolean) -> [[float]] {
    let flat_acc = hexagonv_pair_flat_f(acc)
    let mutable mut_res: [float] = []
    let mutable i = 0
    while i < a.length() and i < b.length() {
        let mutable r = a[i] * b[i]
        if use_acc and i < flat_acc.length() then { r = r + flat_acc[i] }
        mut_res.push(hexagonv_f_round(r, dst_fw))
        i += 1
    }
    return hexagonv_split_pair_f(mut_res)
}
function hexagonv_v_fpair_to_vec(a: [[float]], src_fw: integer, dst_fw: integer) -> [float] {
    let flat = hexagonv_pair_flat_f(a)
    let mutable mut_out: [float] = []
    let mutable i = 0
    while i < flat.length() {
        mut_out.push(hexagonv_f_round(flat[i], dst_fw))
        i += 1
    }
    return mut_out
}
function hexagonv_v_fconvert(a: [float], src_fw: integer, dst_fw: integer) -> [float] {
    let mutable mut_out: [float] = []
    let mutable i = 0
    while i < a.length() {
        mut_out.push(hexagonv_f_round(a[i], dst_fw))
        i += 1
    }
    return mut_out
}
function hexagonv_v_f2i(a: [float], fw: integer, unsigned_dst: boolean, dst_w: integer) -> [integer] {
    let mutable mut_out: [integer] = []
    let mutable i = 0
    while i < a.length() {
        let iv = hexagonv_sf_to_int(a[i], unsigned_dst, false, dst_w)
        mut_out.push(arch.ux(iv, dst_w))
        i += 1
    }
    return mut_out
}
function hexagonv_v_i2f(a: [integer], signed_src: boolean, src_w: integer, dst_fw: integer) -> [float] {
    let mutable mut_out: [float] = []
    let mutable i = 0
    while i < a.length() {
        let mutable v = 0
        if signed_src then { v = arch.sx(a[i], src_w) } else { v = arch.ux(a[i], src_w) }
        mut_out.push(hexagonv_f_round(v as float, dst_fw))
        i += 1
    }
    return mut_out
}
function hexagonv_v_f2i_pair(a: [float], b: [float], fw: integer, unsigned_dst: boolean, dst_w: integer) -> [integer] {
    let mutable mut_out: [integer] = []
    let first = hexagonv_v_f2i(a, fw, unsigned_dst, dst_w)
    let second = hexagonv_v_f2i(b, fw, unsigned_dst, dst_w)
    let mutable i = 0
    while i < first.length() {
        mut_out.push(first[i])
        i += 1
    }
    i = 0
    while i < second.length() {
        mut_out.push(second[i])
        i += 1
    }
    return mut_out
}
function hexagonv_v_f2f_pair(a: [float], b: [float], src_fw: integer, dst_fw: integer) -> [float] {
    let mutable mut_out: [float] = []
    let first = hexagonv_v_fconvert(a, src_fw, dst_fw)
    let second = hexagonv_v_fconvert(b, src_fw, dst_fw)
    let mutable i = 0
    while i < first.length() {
        mut_out.push(first[i])
        i += 1
    }
    i = 0
    while i < second.length() {
        mut_out.push(second[i])
        i += 1
    }
    return mut_out
}
function hexagonv_v_f2pair(a: [integer], signed_src: boolean, src_w: integer, dst_fw: integer, cvt2: boolean) -> [[float]] {
    let flat = hexagonv_v_i2f(a, signed_src, src_w, dst_fw)
    return hexagonv_split_pair_f(flat)
}
function hexagonv_v_qfbin(a: [float], b: [float], fw: integer, op: integer) -> [float] {
    return hexagonv_v_fbin(a, b, fw, op)
}

function hexagonv_v_f8op(a: [integer], b: [integer], op: integer) -> [integer] {
    // 8-bit floating-point lane operations (sign-magnitude FP8): 0 abs, 1 neg, 2 max, 3 min.
    let mutable mut_out: [integer] = []
    let mutable i = 0
    while i < a.length() {
        let x = arch.ux(a[i], 8) & 0xff
        let mutable r = x
        if op == 0 then {
            r = x & 0x7f
        } else if op == 1 then {
            r = x ^ 0x80
        } else {
            let mutable y = x
            if b.length() > 0 then { y = arch.ux(b[i % b.length()], 8) & 0xff }
            // Ordered key for sign-magnitude float8 comparison.
            let mutable kx = x
            let mutable ky = y
            if (x & 0x80) != 0 then { kx = (~x) & 0xff } else { kx = x | 0x80 }
            if (y & 0x80) != 0 then { ky = (~y) & 0xff } else { ky = y | 0x80 }
            if op == 2 then {
                if ky > kx then { r = y }
            } else {
                if ky < kx then { r = y }
            }
        }
        mut_out.push(arch.ux(r, 8))
        i += 1
    }
    return mut_out
}
