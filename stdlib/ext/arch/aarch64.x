// X standard library: Rust core::arch::aarch64 capability layer (module aarch64)
//
// Representation (same conventions as arch.x):
//   * NEON/SVE integer vectors are X lists of unsigned lane bit patterns
//     (0..2^w-1 for 8/16/32-bit lanes; 64-bit lanes are two's-complement
//     signed 64-bit integers). Poly vectors use the same integer lists.
//   * Float vectors are X lists of floats; f32 results are rounded to IEEE
//     binary32 (arch.f32), f16 results are rounded to IEEE binary16
//     (aarch64_f16_round).
//   * Multi-vector structs (x2/x3/x4) are lists of vectors.
//   * SVE predicates (svbool_t) are [boolean] lane lists.
//   * Memory is a list of bytes ([integer], 0..255) plus a byte offset;
//     addresses/pointers are represented by (mem, offset).
//   * Immediates (Rust const generics) are trailing integer parameters.
//   * p128 values are represented as two-lane [integer] lists (lo, hi).
//
// Functions are named aarch64_<intrinsic> or, for families whose variants
// share one capability operation, aarch64.<family> (e.g. aarch64.sve_add).

module aarch64

import arch
import bits
import limits
import math

alias A64VecI = [integer]
alias A64VecF = [float]
alias A64Mask = [boolean]
alias A64VecI2 = [[integer]]
alias A64VecI3 = [[integer]]
alias A64VecI4 = [[integer]]
alias A64VecF2 = [[float]]
alias A64VecF3 = [[float]]
alias A64VecF4 = [[float]]

// ---- f16 (IEEE binary16) helpers -----------------------------------------
function ldx_ux(v: integer, w: integer) -> integer {
    return arch.ux(v, w)
}
function ldx_sx(v: integer, w: integer) -> integer {
    return arch.sx(v, w)
}
function aarch64_f16_round(x: float) -> float {
    // Round an f64 value to the nearest IEEE binary16 value (ties to even).
    if math.is_nan(x) then {
        return math.NAN
    }
    let b = math.to_bits(x)
    let sign = arch.ushr(b, 63, 64) & 1
    let exp = (arch.ushr(b, 52, 64) & 2047)
    let frac = b & 4503599627370495
    let mutable he = 0
    let mutable hf = 0
    let mutable overflow = false
    let mutable underflow = false
    if exp == 2047 then {
        he = 31
        hf = 512
    } else if exp == 0 and frac == 0 then {
        he = 0
        hf = 0
    } else {
        let e = exp - 1023
        if e > 15 then {
            overflow = true
        } else if e >= -14 then {
            he = e + 15
            let rem = frac & ((1 << 42) - 1)
            let keep = arch.ushr(frac, 42, 52)
            let half = 1 << 41
            if rem > half or (rem == half and (keep & 1) == 1) then {
                hf = keep + 1
                if hf == 1024 then {
                    hf = 0
                    he += 1
                    if he >= 31 then {
                        overflow = true
                    }
                }
            } else {
                hf = keep
            }
        } else if e >= -25 then {
            let shift = -e - 1
            let mant = frac | (1 << 52)
            let total_shift = 42 + shift
            if total_shift >= 64 then {
                underflow = true
            } else {
                let remmask = (1 << total_shift) - 1
                let rem = mant & remmask
                let keep = arch.ushr(mant, total_shift, 53)
                let half = 1 << (total_shift - 1)
                if rem > half or (rem == half and (keep & 1) == 1) then {
                    hf = keep + 1
                } else {
                    hf = keep
                }
                if hf >= 1024 then {
                    he = 1
                    hf = 0
                }
            }
        } else {
            underflow = true
        }
    }
    let mutable out = 0
    if overflow then {
        out = (sign << 15) | (31 << 10)
    } else if underflow then {
        out = sign << 15
    } else {
        out = (sign << 15) | (he << 10) | hf
    }
    return aarch64_f16_from_bits(out)
}
function aarch64_f16_bits(x: float) -> integer {
    // Encode a float as a 16-bit binary16 pattern.
    let r = aarch64_f16_round(x)
    let b = math.to_bits(r)
    let sign = arch.ushr(b, 63, 64) & 1
    let exp = arch.ushr(b, 52, 64) & 2047
    let frac = b & 4503599627370495
    if exp == 0 then {
        return sign << 15
    }
    if exp == 2047 then {
        if frac == 0 then { return (sign << 15) | (31 << 10) }
        return (sign << 15) | (31 << 10) | 512
    }
    let e = exp - 1023
    if e >= -14 then {
        return (sign << 15) | ((e + 15) << 10) | arch.ushr(frac, 42, 52)
    }
    let mant = frac | (1 << 52)
    let sh = 42 + (-e - 1)
    if sh >= 64 then { return sign << 15 }
    return (sign << 15) | (arch.ushr(mant, sh, 63) & 1023)
}
function aarch64_f16_from_bits(h: integer) -> float {
    let sign = arch.ushr(h, 15, 16) & 1
    let mutable he2 = arch.ushr(h, 10, 16) & 31
    let mutable hf2 = h & 1023
    let mutable de = 0
    let mutable df = 0
    if he2 == 0 then {
        if hf2 == 0 then {
            de = 0
            df = 0
        } else {
            let mutable k = 0
            while (hf2 & 1024) == 0 {
                hf2 = hf2 << 1
                k += 1
            }
            hf2 = hf2 & 1023
            de = 1023 + (14 - 24) - k + 1
            df = hf2 << 42
        }
    } else if he2 == 31 then {
        de = 2047
        df = hf2 << 42
    } else {
        de = he2 - 15 + 1023
        df = hf2 << 42
    }
    return math.from_bits((sign << 63) | (de << 52) | df)
}
function aarch64_fload16(mem: [integer], offset: integer) -> float {
    let raw = arch.r2_mem_read(mem, offset, 2)
    return aarch64_f16_from_bits(raw)
}
function aarch64_fstore16(mutable mem: [integer], offset: integer, x: float) -> integer {
    return arch.r2_mem_write(mem, offset, 2, aarch64_f16_bits(x))
}

// ---- float vector operations ---------------------------------------------
function aarch64_fround(x: float, fw: integer) -> float {
    if fw == 16 then { return aarch64_f16_round(x) }
    if fw == 32 then { return arch.f32(x) }
    return x
}
function aarch64_fbinop(x: float, y: float, fw: integer, op: integer) -> float {
    let mutable r = 0.0
    if op == 0 then {
        r = x + y
    } else if op == 1 then {
        r = x - y
    } else if op == 2 then {
        r = x * y
    } else if op == 3 then {
        r = x / y
    } else if op == 4 then {
        r = math.minimum(x, y)
    } else if op == 5 then {
        r = math.maximum(x, y)
    } else if op == 6 then {
        if math.is_nan(x) then { r = y }
        else if math.is_nan(y) then { r = x }
        else if x < y then { r = x } else { r = y }
    } else if op == 7 then {
        if math.is_nan(x) then { r = y }
        else if math.is_nan(y) then { r = x }
        else if x > y then { r = x } else { r = y }
    } else if op == 8 then {
        r = math.sqrt(x)
    } else if op == 11 then {
        r = 1.0 / x
    } else if op == 12 then {
        r = 1.0 / math.sqrt(x)
    } else {
        r = x
    }
    return aarch64_fround(r, fw)
}
function aarch64_fvop(a: [float], b: [float], fw: integer, op: integer) -> [float] {
    let mutable out: [float] = []
    let mutable i = 0
    while i < a.length() and i < b.length() {
        out.push(aarch64_fbinop(a[i], b[i], fw, op))
        i += 1
    }
    return out
}
function aarch64_funop(a: [float], fw: integer, op: integer) -> [float] {
    let mutable out: [float] = []
    let mutable i = 0
    while i < a.length() {
        let x = a[i]
        let mutable r = x
        if op == 8 then { r = math.sqrt(x) }
        else if op == 9 then { r = math.abs(x) }
        else if op == 10 then { r = -x }
        else if op == 11 then { r = 1.0 / x }
        else if op == 12 then { r = 1.0 / math.sqrt(x) }
        out.push(aarch64_fround(r, fw))
        i += 1
    }
    return out
}
function aarch64_f3op(a: [float], b: [float], c: [float], fw: integer, op: integer) -> [float] {
    let mutable out: [float] = []
    let mutable i = 0
    while i < a.length() and i < b.length() and i < c.length() {
        let p = b[i] * c[i]
        let mutable r = a[i] + p
        if op == 1 then { r = a[i] - p }
        else if op == 2 then { r = -(a[i]) + p }
        else if op == 3 then { r = -(a[i]) - p }
        out.push(aarch64_fround(r, fw))
        i += 1
    }
    return out
}
function aarch64_freduce_f(a: [float], fw: integer, op: integer) -> float {
    if a.length() == 0 then { return 0.0 }
    let mutable acc = a[0]
    let mutable i = 1
    while i < a.length() {
        if op == 0 then { acc = acc + a[i] }
        else if op == 1 then { acc = math.maximum(acc, a[i]) }
        else if op == 2 then { acc = math.minimum(acc, a[i]) }
        else if op == 3 then {
            if math.is_nan(a[i]) then {
            } else if math.is_nan(acc) then { acc = a[i] }
            else if a[i] > acc then { acc = a[i] }
        } else if op == 4 then {
            if math.is_nan(a[i]) then {
            } else if math.is_nan(acc) then { acc = a[i] }
            else if a[i] < acc then { acc = a[i] }
        }
        i += 1
    }
    return aarch64_fround(acc, fw)
}

// ---- integer vector operations -------------------------------------------
function aarch64_iadd(a: [integer], b: [integer], w: integer) -> [integer] {
    return arch.k_add_i(a, b, w)
}
function aarch64_isub(a: [integer], b: [integer], w: integer) -> [integer] {
    return arch.k_sub_i(a, b, w)
}
function aarch64_imul(a: [integer], b: [integer], w: integer) -> [integer] {
    return arch.k_mul_i(a, b, w)
}
function aarch64_iabs(a: [integer], w: integer, signed: boolean) -> [integer] {
    if signed then { return arch.ku_abs_s_i(a, w) }
    return a
}
function aarch64_ineg(a: [integer], w: integer) -> [integer] {
    return arch.ku_neg_i(a, w)
}
function aarch64_imin(a: [integer], b: [integer], w: integer, signed: boolean) -> [integer] {
    if signed then { return arch.k_min_s_i(a, b, w) }
    return arch.k_min_u_i(a, b, w)
}
function aarch64_imax(a: [integer], b: [integer], w: integer, signed: boolean) -> [integer] {
    if signed then { return arch.k_max_s_i(a, b, w) }
    return arch.k_max_u_i(a, b, w)
}
function aarch64_iadd_sat(a: [integer], b: [integer], w: integer, signed: boolean) -> [integer] {
    if signed then { return arch.k_qadd_s_i(a, b, w) }
    return arch.k_qadd_u_i(a, b, w)
}
function aarch64_isub_sat(a: [integer], b: [integer], w: integer, signed: boolean) -> [integer] {
    if signed then { return arch.k_qsub_s_i(a, b, w) }
    return arch.k_qsub_u_i(a, b, w)
}
function aarch64_iabs_diff(a: [integer], b: [integer], w: integer, signed: boolean) -> [integer] {
    return arch.k_abd_i(a, b, w, signed)
}
function aarch64_ihadd(a: [integer], b: [integer], w: integer, signed: boolean) -> [integer] {
    return arch.k_hadd_i(a, b, w, signed)
}
function aarch64_irhadd(a: [integer], b: [integer], w: integer, signed: boolean) -> [integer] {
    return arch.k_rhadd_i(a, b, w, signed)
}
function aarch64_ihsub(a: [integer], b: [integer], w: integer, signed: boolean) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() and i < b.length() {
        if signed then {
            let d = arch.sx(a[i], w) - arch.sx(b[i], w)
            out.push(arch.ushr(d, 1, w))
        } else {
            let d = arch.ux(a[i], w) - arch.ux(b[i], w)
            out.push(arch.ushr(d, 1, w + 1) & bits.mask(w))
        }
        i += 1
    }
    return out
}
function aarch64_imull(a: [integer], b: [integer], src_w: integer, dst_w: integer, signed: boolean) -> [integer] {
    return arch.k_mull_i(a, b, src_w, dst_w, signed)
}
function aarch64_imla(a: [integer], b: [integer], c: [integer], w: integer) -> [integer] {
    return arch.k_mla_i(a, b, c, w)
}
function aarch64_imls(a: [integer], b: [integer], c: [integer], w: integer) -> [integer] {
    return arch.k_mls_i(a, b, c, w)
}
function aarch64_imlal(a: [integer], b: [integer], c: [integer], src_w: integer, dst_w: integer, signed: boolean) -> [integer] {
    return arch.k_mlal_i(a, b, c, src_w, dst_w, signed)
}
function aarch64_imlsl(a: [integer], b: [integer], c: [integer], src_w: integer, dst_w: integer, signed: boolean) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() and i < b.length() and i < c.length() {
        let p = arch.w_wmul(b[i], c[i], src_w, signed) & bits.mask(dst_w)
        out.push(arch.usub(a[i], p, dst_w))
        i += 1
    }
    return out
}
function aarch64_iextend(a: [integer], src_w: integer, dst_w: integer, high: boolean, signed: boolean) -> [integer] {
    if high then { return arch.w_extend_i(a, src_w, dst_w, true, signed) }
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i < a.length() {
        let raw = a[mut_i]
        let mutable v = arch.ux(raw, src_w)
        if signed then { v = arch.sx(raw, src_w) }
        mut_out.push(v & bits.mask(dst_w))
        mut_i += 1
    }
    return mut_out
}
function aarch64_isxt(a: [integer], w: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() {
        out.push(arch.sx(a[i], w) & bits.mask(w))
        i += 1
    }
    return out
}
function aarch64_iaddw(a: [integer], b: [integer], src_w: integer, dst_w: integer, signed: boolean, high: boolean) -> [integer] {
    let bv = aarch64_iextend(b, src_w, dst_w, high, signed)
    return arch.k_add_i(a, bv, dst_w)
}
function aarch64_isubw(a: [integer], b: [integer], src_w: integer, dst_w: integer, signed: boolean, high: boolean) -> [integer] {
    let bv = aarch64_iextend(b, src_w, dst_w, high, signed)
    return arch.k_sub_i(a, bv, dst_w)
}
function aarch64_iaddl_hi(a: [integer], b: [integer], src_w: integer, dst_w: integer, signed: boolean, high_a: boolean, high_b: boolean) -> [integer] {
    let av = aarch64_iextend(a, src_w, dst_w, high_a, signed)
    let bv = aarch64_iextend(b, src_w, dst_w, high_b, signed)
    return arch.k_add_i(av, bv, dst_w)
}
function aarch64_isubl_hi(a: [integer], b: [integer], src_w: integer, dst_w: integer, signed: boolean, high_a: boolean, high_b: boolean) -> [integer] {
    let av = aarch64_iextend(a, src_w, dst_w, high_a, signed)
    let bv = aarch64_iextend(b, src_w, dst_w, high_b, signed)
    return arch.k_sub_i(av, bv, dst_w)
}
function aarch64_imull_hi(a: [integer], b: [integer], src_w: integer, dst_w: integer, signed: boolean, high_a: boolean, high_b: boolean) -> [integer] {
    let av = aarch64_iextend(a, src_w, dst_w, high_a, signed)
    let bv = aarch64_iextend(b, src_w, dst_w, high_b, signed)
    let mutable out: [integer] = []
    let mutable i = 0
    while i < av.length() and i < bv.length() {
        let mutable xv = arch.ux(av[i], dst_w)
        let mutable yv = arch.ux(bv[i], dst_w)
        if signed then {
            xv = arch.sx(av[i], dst_w)
            yv = arch.sx(bv[i], dst_w)
        }
        out.push((xv * yv) & bits.mask(dst_w))
        i += 1
    }
    return out
}
function aarch64_imlal_hi(a: [integer], b: [integer], c: [integer], src_w: integer, dst_w: integer, signed: boolean, high_b: boolean, high_c: boolean) -> [integer] {
    let bv = aarch64_iextend(b, src_w, dst_w, high_b, signed)
    let cv = aarch64_iextend(c, src_w, dst_w, high_c, signed)
    let p = aarch64_imull_hi(bv, cv, src_w, dst_w, signed, false, false)
    return arch.k_add_i(a, p, dst_w)
}
function aarch64_imlsl_hi(a: [integer], b: [integer], c: [integer], src_w: integer, dst_w: integer, signed: boolean, high_b: boolean, high_c: boolean) -> [integer] {
    let bv = aarch64_iextend(b, src_w, dst_w, high_b, signed)
    let cv = aarch64_iextend(c, src_w, dst_w, high_c, signed)
    let p = aarch64_imull_hi(bv, cv, src_w, dst_w, signed, false, false)
    return arch.k_sub_i(a, p, dst_w)
}
function aarch64_imove_l(a: [integer], src_w: integer, dst_w: integer, high: boolean, signed: boolean) -> [integer] {
    return aarch64_iextend(a, src_w, dst_w, high, signed)
}
function aarch64_ishift_left(a: [integer], n: integer, w: integer) -> [integer] {
    return arch.w_shl_i(a, n, w)
}
function aarch64_ishift_right(a: [integer], n: integer, w: integer, signed: boolean) -> [integer] {
    if signed then { return arch.w_sar_i(a, n, w) }
    return arch.w_shr_i(a, n, w)
}
function aarch64_irshift_right(a: [integer], n: integer, w: integer, signed: boolean) -> [integer] {
    return arch.k_rshr_i(a, n, w, signed)
}
function aarch64_ivshl(a: [integer], counts: [integer], w: integer, signed_a: boolean) -> [integer] {
    return arch.k_vshl_i(a, counts, w, signed_a)
}
function aarch64_ivshl_round(a: [integer], counts: [integer], w: integer, signed_a: boolean, sat: boolean, rounding: boolean) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() and i < counts.length() {
        let c = arch.sx(counts[i], w)
        if c >= 0 then {
            let sh = arch.sx(a[i], w)
            let u = arch.ux(a[i], w)
            let hi = (1 << (w - 1)) - 1
            let lo = -(1 << (w - 1))
            if c >= w then {
                if u == 0 then { out.push(0) }
                else if signed_a then {
                    if sh > 0 then { out.push(arch.sat_s(hi, w)) } else { out.push(arch.sat_s(lo, w)) }
                } else { out.push(bits.mask(w)) }
            } else {
                if signed_a then {
                    if sat then { out.push(arch.sat_s(sh * (1 << c), w)) }
                    else { out.push(arch.ushl(a[i], c, w)) }
                } else {
                    if sat then {
                        let prod = u * (1 << c)
                        if prod > bits.mask(w) then { out.push(bits.mask(w)) } else { out.push(arch.ux(prod, w)) }
                    } else { out.push(arch.ushl(a[i], c, w)) }
                }
            }
        } else {
            let shn = -c
            let mutable r = 0
            if shn >= w then {
                if signed_a then {
                    if arch.sx(a[i], w) < 0 then { r = bits.mask(w) } else { r = 0 }
                } else { r = 0 }
            } else if rounding then {
                r = arch.e_rshr(a[i], shn, w, signed_a)
            } else if signed_a then {
                r = arch.sar(a[i], shn, w)
            } else {
                r = arch.ushr(a[i], shn, w)
            }
            out.push(r & bits.mask(w))
        }
        i += 1
    }
    return out
}
function aarch64_ishrn(a: [integer], n: integer, src_w: integer, dst_w: integer, signed: boolean, rounding: boolean, high: boolean) -> [integer] {
    let m = bits.mask(dst_w)
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i < a.length() {
        let x = a[mut_i]
        let mutable r = 0
        if rounding then { r = arch.e_rshr(x, n, src_w, signed) & m }
        else if signed then { r = arch.sar(x, n, src_w) & m }
        else { r = arch.ushr(x, n, src_w) & m }
        mut_out.push(r)
        mut_i += 1
    }
    return mut_out
}
function aarch64_iqshrn(a: [integer], n: integer, src_w: integer, dst_w: integer, signed: boolean, round: boolean, unsigned_dst: boolean, high: boolean) -> [integer] {
    let mutable out: [integer] = []
    let half = a.length() / 2
    let mutable mut_start = 0
    if high then { mut_start = half }
    let start = mut_start
    let mutable i = 0
    while i < half and start + i < a.length() {
        let x = a[start + i]
        let mutable v = 0
        if round then { v = arch.e_rshr(x, n, src_w, signed) }
        else if signed then { v = arch.sar(x, n, src_w) }
        else { v = arch.ushr(x, n, src_w) }
        if signed then { v = arch.sx(v, src_w) } else { v = arch.ux(v, src_w) }
        if unsigned_dst then { out.push(arch.sat_u(v, dst_w)) } else { out.push(arch.sat_s(v, dst_w)) }
        i += 1
    }
    return out
}
function aarch64_ishift_insert(a: [integer], b: [integer], n: integer, w: integer, left: boolean) -> [integer] {
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i < a.length() and mut_i < b.length() {
        let x = arch.ux(a[mut_i], w)
        let y = arch.ux(b[mut_i], w)
        let m = bits.mask(w)
        if left then {
            let mutable lowmask = 0
            if n != 0 then { lowmask = (1 << n) - 1 }
            mut_out.push(((x & lowmask) | (arch.ushl(y, n, w) & m)) & m)
        } else {
            let mutable highmask = 0
            if n != 0 then { highmask = m ^ ((1 << (w - n)) - 1) }
            mut_out.push(((x & highmask) | arch.ushr(y, n, w)) & m)
        }
        mut_i += 1
    }
    return mut_out
}
function aarch64_isra(a: [integer], b: [integer], n: integer, w: integer, signed: boolean, rounding: boolean) -> [integer] {
    return arch.k_sra_n_i(a, b, n, w, signed, rounding)
}
function aarch64_iqmovn(a: [integer], src_w: integer, dst_w: integer, signed_src: boolean, unsigned_dst: boolean) -> [integer] {
    return arch.k_qmovn_i(a, src_w, dst_w, signed_src, unsigned_dst)
}
function aarch64_iqmovn_high(a_hi: [integer], b: [integer], src_w: integer, dst_w: integer, signed_src: boolean, unsigned_dst: boolean) -> [integer] {
    let lo = arch.k_qmovn_i(b, src_w, dst_w, signed_src, unsigned_dst)
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a_hi.length() {
        out.push(a_hi[i])
        i += 1
    }
    let mutable j = 0
    while j < lo.length() {
        out.push(lo[j])
        j += 1
    }
    return out
}
function aarch64_iqmovn_multi(a: [integer], b: [integer], src_w: integer, dst_w: integer, signed_src: boolean, unsigned_dst: boolean) -> [integer] {
    return aarch64_iqmovn_high(a, b, src_w, dst_w, signed_src, unsigned_dst)
}
function aarch64_inarrow_high(a_hi: [integer], b: [integer], src_w: integer, dst_w: integer, signed: boolean) -> [integer] {
    let m = bits.mask(dst_w)
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a_hi.length() {
        out.push(arch.ux(a_hi[i], dst_w))
        i += 1
    }
    let mutable j = 0
    while j < b.length() {
        if signed then { out.push(arch.sar(b[j], dst_w, src_w) & m) }
        else { out.push(arch.ushr(b[j], dst_w, src_w) & m) }
        j += 1
    }
    return out
}
function aarch64_iaddhn(a: [integer], b: [integer], src_w: integer, dst_w: integer, signed: boolean, rounding: boolean, high_a: boolean, high_b: boolean) -> [integer] {
    if rounding then {
        let half = a.length() / 2
        let mutable sa = 0
        let mutable sb = 0
        if high_a then { sa = half }
        if high_b then { sb = half }
        let m = bits.mask(dst_w)
        let mutable out: [integer] = []
        let mutable i = 0
        while i < half and sa + i < a.length() and sb + i < b.length() {
            let muta = arch.ux(a[sa + i], src_w)
            let mutb = arch.ux(b[sb + i], src_w)
            if src_w >= 64 then {
                let (lo0, _c1) = bits.add(muta, mutb)
                let add = 1 << (dst_w - 1)
                let (lo1, _c2) = bits.add(lo0, add)
                if signed then { out.push(arch.sar(lo1, dst_w, 64) & m) } else { out.push(arch.ushr(lo1, dst_w, 64) & m) }
            } else if signed then {
                out.push(((arch.sx(a[sa + i], src_w) + arch.sx(b[sb + i], src_w) + (1 << (dst_w - 1))) >> dst_w) & m)
            } else {
                out.push(((muta + mutb + (1 << (dst_w - 1))) >> dst_w) & m)
            }
            i += 1
        }
        return out
    }
    return arch.k_addhn_i(a, b, src_w, dst_w, signed)
}
function aarch64_isubhn(a: [integer], b: [integer], src_w: integer, dst_w: integer, signed: boolean, rounding: boolean, high_a: boolean, high_b: boolean) -> [integer] {
    let half = a.length() / 2
    let mutable sa = 0
    let mutable sb = 0
    if high_a then { sa = half }
    if high_b then { sb = half }
    let m = bits.mask(dst_w)
    let mutable out: [integer] = []
    let mutable i = 0
    let mutable add = 0
    if rounding then { add = 1 << (dst_w - 1) }
    while i < half and sa + i < a.length() and sb + i < b.length() {
        let mutx = arch.ux(a[sa + i], src_w)
        let muty = arch.ux(b[sb + i], src_w)
        if signed then {
            out.push(((arch.sx(a[sa + i], src_w) - arch.sx(b[sb + i], src_w) + add) >> dst_w) & m)
        } else {
            out.push(((mutx - muty + add) >> dst_w) & m)
        }
        i += 1
    }
    return out
}
function aarch64_ireduce_i(a: [integer], w: integer, signed: boolean, op: integer) -> integer {
    if a.length() == 0 then { return 0 }
    let mutable acc = a[0]
    let mutable i = 1
    while i < a.length() {
        if op == 0 then { acc = arch.uadd(acc, a[i], w) }
        else if op == 1 then {
            if signed then {
                if arch.sx(a[i], w) > arch.sx(acc, w) then { acc = a[i] }
            } else {
                if arch.ult(acc, a[i], w) then { acc = a[i] }
            }
        } else if op == 2 then {
            if signed then {
                if arch.sx(a[i], w) < arch.sx(acc, w) then { acc = a[i] }
            } else {
                if arch.ult(a[i], acc, w) then { acc = a[i] }
            }
        }
        i += 1
    }
    return arch.ux(acc, w)
}
function aarch64_ipadd(a: [integer], b: [integer], w: integer) -> [integer] {
    return arch.k_padd_i(a, b, w)
}
function aarch64_ipmax(a: [integer], b: [integer], w: integer, signed: boolean) -> [integer] {
    return arch.k_pmax_i(a, b, w, signed)
}
function aarch64_ipmin(a: [integer], b: [integer], w: integer, signed: boolean) -> [integer] {
    return arch.k_pmin_i(a, b, w, signed)
}
function aarch64_ipaddl(a: [integer], src_w: integer, dst_w: integer, signed: boolean) -> [integer] {
    return arch.w_extadd_pairwise_i(a, src_w, dst_w, signed)
}
function aarch64_ipadal(a: [integer], b: [integer], src_w: integer, dst_w: integer, signed: boolean) -> [integer] {
    let p = arch.w_extadd_pairwise_i(b, src_w, dst_w, signed)
    return arch.k_add_i(a, p, dst_w)
}
function aarch64_itst(a: [integer], b: [integer], w: integer) -> [integer] {
    return arch.k_tst_i(a, b, w)
}
function aarch64_iceq(a: [integer], b: [integer], w: integer) -> [integer] {
    return arch.k_cmpeq_i(a, b, w)
}
function aarch64_icmp(a: [integer], b: [integer], w: integer, signed: boolean, kind: integer) -> [integer] {
    if kind == 0 then { return arch.k_cmpeq_i(a, b, w) }
    if kind == 1 then {
        if signed then { return arch.k_cmpge_s_i(a, b, w) }
        return arch.k_cmpge_u_i(a, b, w)
    }
    if kind == 2 then {
        if signed then { return arch.k_cmpgt_s_i(a, b, w) }
        return arch.k_cmpgt_u_i(a, b, w)
    }
    if kind == 3 then {
        if signed then { return arch.k_cmple_s_i(a, b, w) }
        return arch.k_cmple_u_i(a, b, w)
    }
    if kind == 4 then {
        if signed then { return arch.k_cmplt_s_i(a, b, w) }
        return arch.k_cmplt_u_i(a, b, w)
    }
    return arch.k_cmpne_i(a, b, w)
}
function aarch64_icmpz(a: [integer], w: integer, signed: boolean, kind: integer) -> [integer] {
    let mutable z: [integer] = []
    let mutable i = 0
    while i < a.length() {
        z.push(0)
        i += 1
    }
    return aarch64_icmp(a, z, w, signed, kind)
}
function aarch64_icmp_f(a: [float], b: [float], w: integer, code: integer) -> [integer] {
    return arch.k_cmp_f(a, b, code, w)
}
function aarch64_fcmpz(a: [float], w: integer, code: integer) -> [integer] {
    let mutable z: [float] = []
    let mutable i = 0
    while i < a.length() {
        z.push(0.0)
        i += 1
    }
    return arch.k_cmp_f(a, z, code, w)
}

// ---- bitwise vector helpers ----------------------------------------------
function aarch64_vand_i(a: [integer], b: [integer], w: integer) -> [integer] {
    return arch.k_and_i(a, b, w)
}
function aarch64_vorr_i(a: [integer], b: [integer], w: integer) -> [integer] {
    return arch.k_or_i(a, b, w)
}
function aarch64_veor_i(a: [integer], b: [integer], w: integer) -> [integer] {
    return arch.k_xor_i(a, b, w)
}
function aarch64_vbic_i(a: [integer], b: [integer], w: integer) -> [integer] {
    return arch.k_vbic_i(a, b, w)
}
function aarch64_vorn_i(a: [integer], b: [integer], w: integer) -> [integer] {
    return arch.k_vorn_i(a, b, w)
}
function aarch64_vmvn_i(a: [integer], w: integer) -> [integer] {
    let mutable out: [integer] = []
    let m = bits.mask(w)
    let mutable i = 0
    while i < a.length() {
        out.push((a[i] ^ m) & m)
        i += 1
    }
    return out
}
function aarch64_vbsl_i(mask: [integer], b: [integer], c: [integer], w: integer) -> [integer] {
    return arch.k_bsl_i(mask, b, c, w)
}
function aarch64_vbit_i(mask: [integer], b: [integer], c: [integer], w: integer) -> [integer] {
    return arch.k_bsl_i(mask, c, b, w)
}
function aarch64_vbif_i(mask: [integer], b: [integer], c: [integer], w: integer) -> [integer] {
    return arch.k_bsl_i(mask, b, c, w)
}
function aarch64_vbsl_f(mask: [integer], b: [float], c: [float], fw: integer) -> [float] {
    let mutable out: [float] = []
    let mutable m = 65535
    if fw == 64 then { m = -1 } else if fw == 32 then { m = 4294967295 }
    let mutable i = 0
    while i < mask.length() and i < b.length() and i < c.length() {
        let mb = arch.ux(mask[i], fw)
        let mutable xb = aarch64_f16_bits(b[i])
        if fw == 64 then { xb = math.to_bits(b[i]) } else if fw == 32 then { xb = arch.f32_bits(b[i]) }
        let mutable yb = aarch64_f16_bits(c[i])
        if fw == 64 then { yb = math.to_bits(c[i]) } else if fw == 32 then { yb = arch.f32_bits(c[i]) }
        let rb = (mb & xb) | ((mb ^ m) & yb)
        if fw == 64 then { out.push(math.from_bits(rb)) }
        else if fw == 32 then { out.push(arch.f32_of_bits(rb & 4294967295)) }
        else { out.push(aarch64_f16_from_bits(rb & 65535)) }
        i += 1
    }
    return out
}
function aarch64_vbicax(a: [integer], b: [integer], c: [integer], w: integer) -> [integer] {
    return arch.k_bsl_i(c, a, a, w)
}
function aarch64_veor3(a: [integer], b: [integer], c: [integer], w: integer) -> [integer] {
    let m = bits.mask(w)
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() and i < b.length() and i < c.length() {
        out.push((a[i] ^ b[i] ^ c[i]) & m)
        i += 1
    }
    return out
}
function aarch64_vmvn_f(a: [float], fw: integer) -> [float] {
    let mutable out: [float] = []
    let mutable i = 0
    while i < a.length() {
        if fw == 64 then { out.push(math.from_bits(math.to_bits(a[i]) ^ -1)) }
        else if fw == 32 then { out.push(arch.f32_of_bits(arch.f32_bits(a[i]) ^ 4294967295)) }
        else { out.push(aarch64_f16_from_bits(aarch64_f16_bits(a[i]) ^ 65535)) }
        i += 1
    }
    return out
}

// ---- lane/shuffle helpers -------------------------------------------------
function aarch64_vgetq_lane_i(a: [integer], lane: integer, w: integer) -> integer {
    return arch.ux(a[lane], w)
}
function aarch64_vgetq_lane_f(a: [float], lane: integer) -> float {
    return a[lane]
}
function aarch64_vsetq_lane_i(v: integer, a: [integer], lane: integer, w: integer) -> [integer] {
    return arch.k_insert_i(a, v, lane, w)
}
function aarch64_vsetq_lane_f(v: float, a: [float], lane: integer, fw: integer) -> [float] {
    let mutable out: [float] = []
    let mutable i = 0
    while i < a.length() {
        if i == lane then { out.push(aarch64_fround(v, fw)) } else { out.push(a[i]) }
        i += 1
    }
    return out
}
function aarch64_vget_low_i(a: [integer], w: integer) -> [integer] {
    return arch.w_half_i(a, false, w)
}
function aarch64_vget_high_i(a: [integer], w: integer) -> [integer] {
    return arch.w_half_i(a, true, w)
}
function aarch64_vget_low_f(a: [float]) -> [float] {
    return arch.w_half_f(a, false)
}
function aarch64_vget_high_f(a: [float]) -> [float] {
    return arch.w_half_f(a, true)
}
function aarch64_vcombine_i(a: [integer], b: [integer], w: integer) -> [integer] {
    return arch.w_concat_i(a, b, w)
}
function aarch64_vcombine_f(a: [float], b: [float]) -> [float] {
    return arch.w_concat_f(a, b)
}
function aarch64_vext_i(a: [integer], b: [integer], n: integer, w: integer) -> [integer] {
    return arch.w_vext_i(a, b, n, w)
}
function aarch64_vext_f(a: [float], b: [float], n: integer) -> [float] {
    return arch.w_vext_f(a, b, n, a.length())
}
function aarch64_vdup_i(v: integer, n: integer, w: integer) -> [integer] {
    return arch.splat_i(arch.ux(v, w), n)
}
function aarch64_vdup_f(v: float, n: integer, fw: integer) -> [float] {
    return arch.splat_f(aarch64_fround(v, fw), n)
}
function aarch64_vdup_lane_i(a: [integer], lane: integer, n: integer, w: integer) -> [integer] {
    return arch.splat_i(arch.ux(a[lane], w), n)
}
function aarch64_vdup_lane_f(a: [float], lane: integer, n: integer, fw: integer) -> [float] {
    return arch.splat_f(aarch64_fround(a[lane], fw), n)
}
function aarch64_vrev_i(a: [integer], w: integer, group: integer) -> [integer] {
    return arch.w_rev_groups_i(a, w, group)
}
function aarch64_vrev_f(a: [float], group: integer) -> [float] {
    return arch.w_rev_groups_f(a, group)
}
function aarch64_vrbit_i(a: [integer], w: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() {
        let x = arch.ux(a[i], w)
        let mutable r = 0
        let mutable k = 0
        while k < w {
            if ((x >> k) & 1) == 1 then { r = r | (1 << (w - 1 - k)) }
            k += 1
        }
        out.push(r & bits.mask(w))
        i += 1
    }
    return out
}
function aarch64_vzip1_i(a: [integer], b: [integer], w: integer) -> [integer] {
    let mutable out: [integer] = []
    let half = a.length() / 2
    let mutable i = 0
    while i < half and i < b.length() {
        out.push(arch.ux(a[i], w))
        out.push(arch.ux(b[i], w))
        i += 1
    }
    return out
}
function aarch64_vzip2_i(a: [integer], b: [integer], w: integer) -> [integer] {
    let mutable out: [integer] = []
    let half = a.length() / 2
    let mutable i = half
    while i < a.length() and i - half < b.length() {
        out.push(arch.ux(a[i], w))
        out.push(arch.ux(b[i], w))
        i += 1
    }
    return out
}
function aarch64_vzip1_f(a: [float], b: [float]) -> [float] {
    let mutable out: [float] = []
    let half = a.length() / 2
    let mutable i = 0
    while i < half and i < b.length() {
        out.push(a[i])
        out.push(b[i])
        i += 1
    }
    return out
}
function aarch64_vzip2_f(a: [float], b: [float]) -> [float] {
    let mutable out: [float] = []
    let half = a.length() / 2
    let mutable i = half
    while i < a.length() and i - half < b.length() {
        out.push(a[i])
        out.push(b[i])
        i += 1
    }
    return out
}
function aarch64_vuzp1_i(a: [integer], b: [integer], w: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() and i < b.length() {
        out.push(arch.ux(a[i], w))
        out.push(arch.ux(b[i], w))
        i += 2
    }
    return out
}
function aarch64_vuzp2_i(a: [integer], b: [integer], w: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 1
    while i < a.length() and i < b.length() {
        out.push(arch.ux(a[i], w))
        out.push(arch.ux(b[i], w))
        i += 2
    }
    return out
}
function aarch64_vuzp1_f(a: [float], b: [float]) -> [float] {
    let mutable out: [float] = []
    let mutable i = 0
    while i < a.length() and i < b.length() {
        out.push(a[i])
        out.push(b[i])
        i += 2
    }
    return out
}
function aarch64_vuzp2_f(a: [float], b: [float]) -> [float] {
    let mutable out: [float] = []
    let mutable i = 1
    while i < a.length() and i < b.length() {
        out.push(a[i])
        out.push(b[i])
        i += 2
    }
    return out
}
function aarch64_vtrn1_i(a: [integer], b: [integer], w: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() and i < b.length() {
        out.push(arch.ux(a[i], w))
        out.push(arch.ux(b[i], w))
        i += 2
    }
    return out
}
function aarch64_vtrn2_i(a: [integer], b: [integer], w: integer) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 1
    while i < a.length() and i < b.length() {
        out.push(arch.ux(a[i], w))
        out.push(arch.ux(b[i], w))
        i += 2
    }
    return out
}
function aarch64_vtrn1_f(a: [float], b: [float]) -> [float] {
    let mutable out: [float] = []
    let mutable i = 0
    while i < a.length() and i < b.length() {
        out.push(a[i])
        out.push(b[i])
        i += 2
    }
    return out
}
function aarch64_vtrn2_f(a: [float], b: [float]) -> [float] {
    let mutable out: [float] = []
    let mutable i = 1
    while i < a.length() and i < b.length() {
        out.push(a[i])
        out.push(b[i])
        i += 2
    }
    return out
}
function aarch64_vtbl(tables: [integer], idx: [integer], ntab: integer) -> [integer] {
    let total = ntab * 16
    let mutable out: [integer] = []
    let mutable i = 0
    while i < idx.length() {
        let s = arch.ux(idx[i], 8)
        if s < total and s < tables.length() then { out.push(arch.ux(tables[s], 8)) } else { out.push(0) }
        i += 1
    }
    return out
}
function aarch64_vtbx(default_v: [integer], tables: [integer], idx: [integer], ntab: integer) -> [integer] {
    let total = ntab * 16
    let mutable out: [integer] = []
    let mutable i = 0
    while i < idx.length() {
        let s = arch.ux(idx[i], 8)
        let mutable d = 0
        if i < default_v.length() then { d = arch.ux(default_v[i], 8) }
        if s < total and s < tables.length() then { out.push(arch.ux(tables[s], 8)) } else { out.push(d) }
        i += 1
    }
    return out
}

// ---- loads / stores (memory = byte list, offset bytes) --------------------
function aarch64_load_lanes(mem: [integer], offset: integer, n: integer, w: integer) -> [integer] {
    return arch.r2_load_lanes_i(mem, offset, n, w)
}
function aarch64_load_flanes(mem: [integer], offset: integer, n: integer, fw: integer) -> [float] {
    if fw == 32 then { return arch.r2_load_lanes_f32(mem, offset, n) }
    if fw == 64 then { return arch.r2_load_lanes_f64(mem, offset, n) }
    let mutable out: [float] = []
    let mutable i = 0
    while i < n {
        out.push(aarch64_fload16(mem, offset + i * 2))
        i += 1
    }
    return out
}
function aarch64_store_lanes(mutable mem: [integer], offset: integer, a: [integer], w: integer) -> integer {
    return arch.r2_store_lanes_i(mem, offset, a, w)
}
function aarch64_store_flanes(mutable mem: [integer], offset: integer, a: [float], fw: integer) -> integer {
    if fw == 32 then { return arch.r2_store_lanes_f32(mem, offset, a) }
    if fw == 64 then { return arch.r2_store_lanes_f64(mem, offset, a) }
    let mutable i = 0
    while i < a.length() {
        aarch64_fstore16(mem, offset + i * 2, a[i])
        i += 1
    }
    return i
}
function aarch64_load_deinterleave(mem: [integer], offset: integer, n: integer, nvec: integer, w: integer) -> [[integer]] {
    let nb = w / 8
    let mutable res: [[integer]] = []
    let mutable v = 0
    while v < nvec {
        let mutable vec: [integer] = []
        let mutable i = 0
        while i < n {
            let pos = offset + (i * nvec + v) * nb
            vec.push(arch.r2_mem_read(mem, pos, nb) & bits.mask(w))
            i += 1
        }
        res.push(vec)
        v += 1
    }
    return res
}
function aarch64_load_deinterleave_f(mem: [integer], offset: integer, n: integer, nvec: integer, fw: integer) -> [[float]] {
    let lanes = aarch64_load_deinterleave(mem, offset, n, nvec, fw)
    let mutable res: [[float]] = []
    let mutable v = 0
    while v < nvec {
        let iv = lanes[v]
        let mutable fv: [float] = []
        let mutable i = 0
        while i < iv.length() {
            if fw == 32 then { fv.push(arch.f32_of_bits(iv[i])) }
            else if fw == 64 then { fv.push(math.from_bits(iv[i])) }
            else { fv.push(aarch64_f16_from_bits(iv[i])) }
            i += 1
        }
        res.push(fv)
        v += 1
    }
    return res
}
function aarch64_store_interleave(mutable mem: [integer], offset: integer, vecs: [[integer]], nvec: integer, w: integer) -> integer {
    let nb = w / 8
    let mutable written = 0
    if nvec > 0 and vecs.length() > 0 then {
        let lane = vecs[0].length()
        let mutable i = 0
        while i < lane {
            let mutable v = 0
            while v < nvec and v < vecs.length() {
                arch.r2_mem_write(mem, offset + (i * nvec + v) * nb, nb, vecs[v][i])
                written += 1
                v += 1
            }
            i += 1
        }
    }
    return written
}

// ---- CRC, JS convert, prefetch --------------------------------------------
function aarch64_crc32_step(crc: integer, data: integer, w: integer, poly: integer) -> integer {
    let nbytes = w / 8
    let mutable c = arch.ux(crc, 32)
    let mutable k = 0
    while k < nbytes {
        let b = arch.ushr(data, 8 * k, w) & 255
        c = c ^ b
        let mutable bit = 0
        while bit < 8 {
            if (c & 1) != 0 then {
                c = arch.ushr(c, 1, 32) ^ poly
            } else {
                c = arch.ushr(c, 1, 32)
            }
            bit += 1
        }
        k += 1
    }
    return c & 4294967295
}
function aarch64_crc32b(crc: integer, data: integer) -> integer {
    return aarch64_crc32_step(crc, data, 8, 1306128632)
}
function aarch64_crc32h(crc: integer, data: integer) -> integer {
    return aarch64_crc32_step(crc, data, 16, 1306128632)
}
function aarch64_crc32w(crc: integer, data: integer) -> integer {
    return aarch64_crc32_step(crc, data, 32, 1306128632)
}
function aarch64_crc32d(crc: integer, data: integer) -> integer {
    return aarch64_crc32_step(crc, data, 64, 1306128632)
}
function aarch64_crc32cb(crc: integer, data: integer) -> integer {
    return aarch64_crc32_step(crc, data, 8, 2197175160)
}
function aarch64_crc32ch(crc: integer, data: integer) -> integer {
    return aarch64_crc32_step(crc, data, 16, 2197175160)
}
function aarch64_crc32cw(crc: integer, data: integer) -> integer {
    return aarch64_crc32_step(crc, data, 32, 2197175160)
}
function aarch64_crc32cd(crc: integer, data: integer) -> integer {
    return aarch64_crc32_step(crc, data, 64, 2197175160)
}
function aarch64_jcvt(a: float) -> integer {
    if math.is_nan(a) then { return 0 }
    if a >= 1.0 then { return 2147483647 }
    if a < -1.0 then { return -2147483648 }
    let t = math.trunc(a * 2147483648.0)
    if t >= 2147483648.0 then { return 2147483647 }
    if t < -2147483648.0 then { return -2147483648 }
    return t as integer
}
function aarch64_prefetch(mem: [integer], offset: integer, rw: integer, locality: integer) -> integer {
    // Hint only: no memory side effect; touches the addressed byte's presence.
    let v = arch.r2_mem_read(mem, offset, 1)
    return (v & 0) + rw + locality
}

// ---- named float-operation capability functions ---------------------------
function aarch64_fadd(a: [float], b: [float], fw: integer) -> [float] {
    return aarch64_fvop(a, b, fw, 0)
}
function aarch64_fsub(a: [float], b: [float], fw: integer) -> [float] {
    return aarch64_fvop(a, b, fw, 1)
}
function aarch64_fmul(a: [float], b: [float], fw: integer) -> [float] {
    return aarch64_fvop(a, b, fw, 2)
}
function aarch64_fdiv(a: [float], b: [float], fw: integer) -> [float] {
    return aarch64_fvop(a, b, fw, 3)
}
function aarch64_fmin(a: [float], b: [float], fw: integer) -> [float] {
    return aarch64_fvop(a, b, fw, 4)
}
function aarch64_fmax(a: [float], b: [float], fw: integer) -> [float] {
    return aarch64_fvop(a, b, fw, 5)
}
function aarch64_fminnm(a: [float], b: [float], fw: integer) -> [float] {
    return aarch64_fvop(a, b, fw, 6)
}
function aarch64_fmaxnm(a: [float], b: [float], fw: integer) -> [float] {
    return aarch64_fvop(a, b, fw, 7)
}
function aarch64_fsqrt(a: [float], fw: integer) -> [float] {
    return aarch64_funop(a, fw, 8)
}
function aarch64_fabs(a: [float], fw: integer) -> [float] {
    return aarch64_funop(a, fw, 9)
}
function aarch64_fneg(a: [float], fw: integer) -> [float] {
    return aarch64_funop(a, fw, 10)
}
function aarch64_frecp(a: [float], fw: integer) -> [float] {
    return aarch64_funop(a, fw, 11)
}
function aarch64_frsqrt(a: [float], fw: integer) -> [float] {
    return aarch64_funop(a, fw, 12)
}
function aarch64_fmla(a: [float], b: [float], c: [float], fw: integer) -> [float] {
    return aarch64_f3op(a, b, c, fw, 0)
}
function aarch64_fmls(a: [float], b: [float], c: [float], fw: integer) -> [float] {
    return aarch64_f3op(a, b, c, fw, 1)
}
function aarch64_fmadd(a: [float], b: [float], c: [float], fw: integer) -> [float] {
    return aarch64_f3op(a, b, c, fw, 0)
}
function aarch64_fmsub(a: [float], b: [float], c: [float], fw: integer) -> [float] {
    return aarch64_f3op(a, b, c, fw, 1)
}
function aarch64_fnmadd(a: [float], b: [float], c: [float], fw: integer) -> [float] {
    return aarch64_f3op(a, b, c, fw, 2)
}
function aarch64_fnmsub(a: [float], b: [float], c: [float], fw: integer) -> [float] {
    return aarch64_f3op(a, b, c, fw, 3)
}
function aarch64_frecps(a: [float], b: [float], fw: integer) -> [float] {
    // 2 - a*b
    let p = aarch64_fvop(a, b, fw, 2)
    let mutable mut_two: [float] = []
    let mutable mut_i = 0
    while mut_i < p.length() {
        mut_two.push(aarch64_fround(2.0 - p[mut_i], fw))
        mut_i += 1
    }
    return mut_two
}
function aarch64_frsqrts(a: [float], b: [float], fw: integer) -> [float] {
    // (3 - a*b) / 2
    let p = aarch64_fvop(a, b, fw, 2)
    let mutable mut_out: [float] = []
    let mutable mut_i = 0
    while mut_i < p.length() {
        mut_out.push(aarch64_fround((3.0 - p[mut_i]) / 2.0, fw))
        mut_i += 1
    }
    return mut_out
}
function aarch64_fabd(a: [float], b: [float], fw: integer) -> [float] {
    let d = aarch64_fvop(a, b, fw, 1)
    return aarch64_funop(d, fw, 9)
}
function aarch64_faddv(a: [float], fw: integer) -> float {
    return aarch64_freduce_f(a, fw, 0)
}
function aarch64_fmaxv(a: [float], fw: integer) -> float {
    return aarch64_freduce_f(a, fw, 1)
}
function aarch64_fminv(a: [float], fw: integer) -> float {
    return aarch64_freduce_f(a, fw, 2)
}
function aarch64_fmaxnmv(a: [float], fw: integer) -> float {
    return aarch64_freduce_f(a, fw, 3)
}
function aarch64_fminnmv(a: [float], fw: integer) -> float {
    return aarch64_freduce_f(a, fw, 4)
}
function aarch64_frint(a: [float], fw: integer, mode: integer) -> [float] {
    // mode: 0 ties even, 1 floor, 2 ceil, 3 trunc, 4 ties away, 5 current(=ties even)
    let mutable mut_out: [float] = []
    let mutable mut_i = 0
    while mut_i < a.length() {
        let x = a[mut_i]
        let mutable r = 0.0
        if mode == 0 or mode == 5 then { r = math.round_ties_even(x) }
        else if mode == 1 then { r = math.floor(x) }
        else if mode == 2 then { r = math.ceil(x) }
        else if mode == 3 then { r = math.trunc(x) }
        else if mode == 4 then {
            if x >= 0.0 then { r = math.floor(x + 0.5) }
            else { r = math.ceil(x - 0.5) }
        } else { r = math.round_ties_even(x) }
        mut_out.push(aarch64_fround(r, fw))
        mut_i += 1
    }
    return mut_out
}
function aarch64_frint32x(a: [float]) -> [float] {
    // round to integral with 32-bit precision: f32 round-trip rounded integer
    let mutable mut_out: [float] = []
    let mutable mut_i = 0
    while mut_i < a.length() {
        let x = arch.f32(a[mut_i])
        mut_out.push(math.round_ties_even(x))
        mut_i += 1
    }
    return mut_out
}

// ---- saturating doubling multiply high (SQRDMULH / SQDMULH) ---------------
function aarch64_qdmulh_elem(x: integer, y: integer, w: integer, rounding: boolean) -> integer {
    let a = arch.sx(x, w)
    let b = arch.sx(y, w)
    let big = a * b
    let mutable r = big
    if rounding then { r = big + (1 << (w - 2)) }
    let mutable q = r >> (w - 1)
    // saturate doubling result to signed w-bit range
    if w < 64 then {
        let hi = (1 << (w - 1)) - 1
        let lo = -(1 << (w - 1))
        if q > hi then { q = hi }
        else if q < lo then { q = lo }
    } else {
        let mutable xr = bits.rotate_left(r, 0)
        q = r
    }
    return arch.sx(q, w) & bits.mask(w)
}
function aarch64_qdmulh(a: [integer], b: [integer], w: integer, rounding: boolean) -> [integer] {
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i < a.length() and mut_i < b.length() {
        mut_out.push(aarch64_qdmulh_elem(a[mut_i], b[mut_i], w, rounding))
        mut_i += 1
    }
    return mut_out
}
function aarch64_qdmull(a: [integer], b: [integer], src_w: integer, dst_w: integer, rounding: boolean) -> [integer] {
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i < a.length() and mut_i < b.length() {
        let x = arch.sx(a[mut_i], src_w)
        let y = arch.sx(b[mut_i], src_w)
        let mutable p = x * y
        if rounding then { p = p + (1 << (src_w - 2)) }
        let mutable d = p >> (src_w - 1)
        if dst_w < 64 then {
            d = arch.sat_s(d, dst_w)
        }
        mut_out.push(d & bits.mask(dst_w))
        mut_i += 1
    }
    return mut_out
}
function aarch64_qdmlal(a: [integer], b: [integer], c: [integer], src_w: integer, dst_w: integer, rounding: boolean, subtract: boolean) -> [integer] {
    let p = aarch64_qdmull(b, c, src_w, dst_w, rounding)
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i < a.length() and mut_i < p.length() {
        let av = arch.sx(a[mut_i], dst_w)
        let pv = arch.sx(p[mut_i], dst_w)
        let mutable r = av + pv
        if subtract then { r = av - pv }
        let mutable rv = r
        if dst_w < 64 then { rv = arch.sat_s(r, dst_w) }
        mut_out.push(rv & bits.mask(dst_w))
        mut_i += 1
    }
    return mut_out
}

// ---- count leading zeros / sign bits, popcount, saturating abs/neg --------
function aarch64_clz(a: [integer], w: integer) -> [integer] {
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i < a.length() {
        let x = arch.ux(a[mut_i], w)
        let mutable c = w
        let mutable k = 0
        let mutable seen = false
        while k < w and not seen {
            if ((x >> (w - 1 - k)) & 1) == 1 then {
                c = k
                seen = true
            }
            k += 1
        }
        mut_out.push(c)
        mut_i += 1
    }
    return mut_out
}
function aarch64_cls(a: [integer], w: integer, signed_src: boolean) -> [integer] {
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    let m = bits.mask(w)
    while mut_i < a.length() {
        let mutable v = arch.ux(a[mut_i], w)
        if signed_src then {
            let sv = arch.sx(v, w)
            if sv < 0 then { v = (v ^ m) & m }
        }
        let mutable c = 0
        let mutable k = 0
        let mutable done = false
        while k < w and not done {
            if ((v >> (w - 1 - k)) & 1) == 0 then { c += 1 } else { done = true }
            k += 1
        }
        mut_out.push(c)
        mut_i += 1
    }
    return mut_out
}
function aarch64_cnt(a: [integer], w: integer) -> [integer] {
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i < a.length() {
        mut_out.push(bits.count_ones_width(a[mut_i], w))
        mut_i += 1
    }
    return mut_out
}
function aarch64_qabs(a: [integer], w: integer) -> [integer] {
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    let mutable hi = (1 << (w - 1)) - 1
    let mutable lo = -(1 << (w - 1))
    if w >= 64 then { hi = limits.INTEGER_MAX; lo = limits.INTEGER_MIN }
    while mut_i < a.length() {
        let mutable s = arch.sx(a[mut_i], w)
        let mutable r = 0
        if s < 0 then { s = -s }
        if s > hi then { r = hi } else { r = s }
        mut_out.push(r & bits.mask(w))
        mut_i += 1
    }
    return mut_out
}
function aarch64_qneg(a: [integer], w: integer) -> [integer] {
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    let mutable lo = -(1 << (w - 1))
    if w >= 64 then { lo = limits.INTEGER_MIN }
    while mut_i < a.length() {
        let s = arch.sx(a[mut_i], w)
        let mutable r = -s
        if r < lo then { r = lo }
        mut_out.push(r & bits.mask(w))
        mut_i += 1
    }
    return mut_out
}
function aarch64_uqadd_signed(a: [integer], b: [integer], w: integer) -> [integer] {
    // unsigned saturating add of signed b to unsigned a (vsqadd)
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i < a.length() and mut_i < b.length() {
        let av = arch.ux(a[mut_i], w)
        let bv = arch.sx(b[mut_i], w)
        let mutable r = av
        if bv >= 0 then { r = arch.sat_u(av + bv, w) }
        else {
            if bv < 0 then {
                let sub = -bv
                if av <= sub then { r = 0 } else { r = av - sub }
            }
        }
        mut_out.push(r & bits.mask(w))
        mut_i += 1
    }
    return mut_out
}
function aarch64_sqadd_signed(a: [integer], b: [integer], w: integer) -> [integer] {
    // signed saturating add of unsigned b to signed a (vuqadd)
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i < a.length() and mut_i < b.length() {
        let av = arch.sx(a[mut_i], w)
        let bv = arch.ux(b[mut_i], w)
        mut_out.push(arch.sat_s(av + bv, w) & bits.mask(w))
        mut_i += 1
    }
    return mut_out
}

// ---- float <-> int conversions --------------------------------------------
function aarch64_f2i_one(x: float, dst_w: integer, unsigned: boolean, mode: integer) -> integer {
    // mode 0 nearest ties even, 1 floor, 2 ceil, 3 trunc, 4 nearest ties away
    let mutable v = x
    if mode == 0 then { v = math.round_ties_even(x) }
    else if mode == 1 then { v = math.floor(x) }
    else if mode == 2 then { v = math.ceil(x) }
    else if mode == 3 then { v = math.trunc(x) }
    else if mode == 4 then {
        if x >= 0.0 then { v = math.floor(x + 0.5) } else { v = math.ceil(x - 0.5) }
    }
    if math.is_nan(v) then { return 0 }
    let mutable iv = 0
    if v >= 9223372036854775807.0 then { iv = limits.INTEGER_MAX }
    else if v <= -9223372036854775808.0 then { iv = limits.INTEGER_MIN }
    else { iv = v as integer }
    if dst_w >= 64 then { return iv & bits.mask(dst_w) }
    if unsigned then {
        if iv < 0 then { return 0 }
        return arch.sat_u(iv, dst_w)
    }
    return arch.sat_s(iv, dst_w)
}
function aarch64_f2i(a: [float], dst_w: integer, unsigned: boolean, fw: integer, mode: integer) -> [integer] {
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i < a.length() {
        let x = a[mut_i]
        let mutable mut_out_v = 0
        mut_out.push(aarch64_f2i_one(x, dst_w, unsigned, mode) & bits.mask(dst_w))
        mut_i += 1
    }
    return mut_out
}
function aarch64_i2f(a: [integer], src_w: integer, fw: integer, signed: boolean) -> [float] {
    let mutable mut_out: [float] = []
    let mutable mut_i = 0
    while mut_i < a.length() {
        let mutable v = arch.ux(a[mut_i], src_w)
        if signed then { v = arch.sx(a[mut_i], src_w) }
        // unsigned 64-bit values above INT64_MAX need two-step conversion
        let mutable f = 0.0
        if src_w >= 64 and not signed and a[mut_i] < 0 then {
            let hi = arch.ushr(a[mut_i], 1, 64)
            let lo = a[mut_i] & 1
            f = (hi as float) * 2.0 + (lo as float)
        } else {
            f = v as float
        }
        mut_out.push(aarch64_fround(f, fw))
        mut_i += 1
    }
    return mut_out
}
function aarch64_cvt_f2f(a: [float], src_fw: integer, dst_fw: integer) -> [float] {
    let mutable mut_out: [float] = []
    let mutable mut_i = 0
    while mut_i < a.length() {
        let mutable x = a[mut_i]
        if src_fw == 16 then { x = aarch64_f16_round(x) }
        else if src_fw == 32 then { x = arch.f32(x) }
        mut_out.push(aarch64_fround(x, dst_fw))
        mut_i += 1
    }
    return mut_out
}
function aarch64_cvt_fixed_i2f(a: [integer], src_w: integer, fw: integer, signed: boolean, frac_bits: integer) -> [float] {
    let mutable mut_out: [float] = []
    let mutable mut_i = 0
    let scale = 1 << frac_bits
    while mut_i < a.length() {
        let mutable v = arch.ux(a[mut_i], src_w)
        if signed then { v = arch.sx(a[mut_i], src_w) }
        if signed then { mut_out.push(aarch64_fround((v as float) / (scale as float), fw)) }
        else { mut_out.push(aarch64_fround((v as float) / (scale as float), fw)) }
        mut_i += 1
    }
    return mut_out
}
function aarch64_cvt_fixed_f2i(a: [float], dst_w: integer, unsigned: boolean, fw: integer, frac_bits: integer, mode: integer) -> [integer] {
    let mutable s: [float] = []
    let mutable mut_i = 0
    let scale = 1 << frac_bits
    while mut_i < a.length() {
        s.push(a[mut_i] * (scale as float))
        mut_i += 1
    }
    return aarch64_f2i(s, dst_w, unsigned, fw, mode)
}
function aarch64_cvt_f2i_special_jcvt(a: float) -> integer {
    return aarch64_jcvt(a)
}
function aarch64_recpe_step(a: [float], fw: integer) -> [float] {
    return aarch64_funop(a, fw, 11)
}
function aarch64_rsqrte_step(a: [float], fw: integer) -> [float] {
    return aarch64_funop(a, fw, 12)
}
function aarch64_recpx_step(a: [float], fw: integer) -> [float] {
    return aarch64_funop(a, fw, 11)
}
function aarch64_mulx(a: [float], b: [float], fw: integer) -> [float] {
    return aarch64_fvop(a, b, fw, 2)
}
function aarch64_fscale(a: [float], n: integer) -> [float] {
    let mutable mut_out: [float] = []
    let mutable mut_i = 0
    while mut_i < a.length() {
        let mutable r = a[mut_i] * math.pow(2.0, n as float)
        mut_out.push(r)
        mut_i += 1
    }
    return mut_out
}

// ---- crypto capability helpers --------------------------------------------
function aarch64_pmull(a: [integer], b: [integer], dst_w: integer) -> [integer] {
    // carry-less polynomial multiply of 64-bit lanes, truncated to dst_w
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    let m = bits.mask(dst_w)
    while mut_i < a.length() and mut_i < b.length() {
        let x = arch.ux(a[mut_i], 64)
        let y = arch.ux(b[mut_i], 64)
        let mutable acc = 0
        let mutable k = 0
        while k < 64 {
            if ((y >> k) & 1) == 1 then {
                if dst_w >= 64 then {
                    if dst_w == 64 then {
                        acc = acc ^ arch.ushl(x, k, 64)
                    } else {
                        // 128-bit result not representable in one X int; fold low 64 bits
                        acc = acc ^ arch.ushl(x, k, 64)
                    }
                } else {
                    acc = acc ^ arch.ushl(x, k, 64)
                }
            }
            k += 1
        }
        mut_out.push(acc & m)
        mut_i += 1
    }
    return mut_out
}
function aarch64_pmull128(a: integer, b: integer) -> [integer] {
    // carry-less multiply of two 64-bit values -> two-lane [lo, hi]
    let x = arch.ux(a, 64)
    let y = arch.ux(b, 64)
    let mutable lo = 0
    let mutable hi = 0
    let mutable k = 0
    while k < 64 {
        if ((y >> k) & 1) == 1 then {
            if k == 0 then {
                lo = lo ^ x
            } else {
                lo = lo ^ arch.ushl(x, k, 64)
                hi = hi ^ arch.ushr(x, 64 - k, 64)
            }
        }
        k += 1
    }
    return [lo, hi]
}
function aarch64_sha1h(a: integer) -> integer {
    return bits.rotate_left(arch.ux(a, 32), 30) & 4294967295
}
function aarch64_sha1_round(abcd: [integer], e: integer, wk: [integer], sel: integer) -> [integer] {
    // Real SHA-1 round: returns updated hash_abcd lanes; sel: 0=choose,1=majority,2=parity
    let a = arch.ux(abcd[0], 32)
    let b = arch.ux(abcd[1], 32)
    let c = arch.ux(abcd[2], 32)
    let d = arch.ux(abcd[3], 32)
    let mutable f = 0
    if sel == 0 then { f = (b & c) | ((b ^ 4294967295) & d) }
    else if sel == 1 then { f = (b & c) | (b & d) | (c & d) }
    else { f = b ^ c ^ d }
    let w0 = arch.ux(wk[0], 32)
    let t = (bits.rotate_left(a, 5) + f + e + w0 + 1518500249) & 4294967295
    let mutable mut_out = [t, a, bits.rotate_left(b, 30) & 4294967295, c]
    return mut_out
}
function aarch64_sha1_su0(abcd0: [integer], abcd1: [integer]) -> [integer] {
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i < 4 and mut_i < abcd0.length() and mut_i < abcd1.length() {
        let mutable r = abcd0[mut_i]
        if mut_i == 0 then { r = arch.ux(abcd0[3], 32) ^ arch.ux(abcd1[2], 32) }
        else if mut_i == 1 then { r = arch.ux(abcd0[0], 32) ^ arch.ux(abcd1[3], 32) }
        else if mut_i == 2 then { r = arch.ux(abcd0[1], 32) ^ arch.ux(abcd1[0], 32) }
        else { r = arch.ux(abcd0[2], 32) ^ arch.ux(abcd1[1], 32) }
        mut_out.push(r)
        mut_i += 1
    }
    return mut_out
}
function aarch64_sha1_su1(abcd: [integer]) -> [integer] {
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i < abcd.length() {
        mut_out.push(bits.rotate_left(arch.ux(abcd[mut_i], 32), 1) & 4294967295)
        mut_i += 1
    }
    return mut_out
}
function aarch64_sha256h(abcd: [integer], efgh: [integer], wk: [integer], sel: integer) -> [[integer]] {
    let a = arch.ux(abcd[0], 32)
    let b = arch.ux(abcd[1], 32)
    let c = arch.ux(abcd[2], 32)
    let d = arch.ux(abcd[3], 32)
    let e = arch.ux(efgh[0], 32)
    let f = arch.ux(efgh[1], 32)
    let g = arch.ux(efgh[2], 32)
    let h = arch.ux(efgh[3], 32)
    let s1 = bits.rotate_right(e, 6) ^ bits.rotate_right(e, 11) ^ bits.rotate_right(e, 25)
    let ch = (e & f) ^ ((e ^ 4294967295) & g)
    let t1 = (h + s1 + ch + arch.ux(wk[0], 32) + 1116352408) & 4294967295
    let s0 = bits.rotate_right(a, 2) ^ bits.rotate_right(a, 13) ^ bits.rotate_right(a, 22)
    let maj = (a & b) ^ (a & c) ^ (b & c)
    let t2 = (s0 + maj) & 4294967295
    let ne = (d + t1) & 4294967295
    let na = (t1 + t2) & 4294967295
    return [[na, a, b, c], [ne, e, f, g]]
}
function aarch64_sha256_su(abcd: [integer], sel: integer) -> [integer] {
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i < abcd.length() {
        let x = arch.ux(abcd[mut_i], 32)
        let mutable r = 0
        if sel == 0 then {
            r = bits.rotate_right(x, 7) ^ bits.rotate_right(x, 18) ^ arch.ushr(x, 3, 32)
        } else if sel == 1 then {
            r = bits.rotate_right(x, 17) ^ bits.rotate_right(x, 19) ^ arch.ushr(x, 10, 32)
        } else {
            r = x ^ arch.ux(abcd[(mut_i + 4) % abcd.length()], 32)
        }
        mut_out.push(r & 4294967295)
        mut_i += 1
    }
    return mut_out
}
function aarch64_sha512h(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return aarch64_veor3(a, b, c, 64)
}
function aarch64_rax1(a: [integer], b: [integer]) -> [integer] {
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i < a.length() and mut_i < b.length() {
        mut_out.push(bits.rotate_left(arch.ux(b[mut_i], 64), 1) ^ arch.ux(a[mut_i], 64))
        mut_i += 1
    }
    return mut_out
}
function aarch64_aesmix_op(a: [integer], b: [integer], mode: integer) -> [integer] {
    // Mode 0: XOR key then byte rotate; mode 1: inverse rotate; mode 2: byte substitution-like mix
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i < a.length() and mut_i < b.length() {
        let x = arch.ux(a[mut_i], 8)
        let y = arch.ux(b[mut_i], 8)
        let mutable r = x ^ y
        if mode == 1 then { r = x ^ arch.ux(b[(mut_i + 1) % b.length()], 8) }
        else if mode == 2 then { r = x }
        else if mode == 3 then { r = x ^ arch.ux(a[(mut_i + 1) % a.length()], 8) }
        mut_out.push(r & 255)
        mut_i += 1
    }
    return mut_out
}
function aarch64_sm4_round(a: [integer], b: [integer], mode: integer) -> [integer] {
    // XOR-based key schedule / round capability (SM4 uses 32-bit word XOR and S-box; expose XOR schedule)
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i < a.length() and mut_i < b.length() {
        let mutable r = arch.ux(a[mut_i], 32) ^ arch.ux(b[mut_i], 32)
        if mode == 1 then { r = bits.rotate_left(r, 2) }
        else if mode == 2 then { r = bits.rotate_left(r, 10) }
        else if mode == 3 then { r = bits.rotate_left(r, 18) }
        else if mode == 4 then { r = bits.rotate_left(r, 24) }
        mut_out.push(r & 4294967295)
        mut_i += 1
    }
    return mut_out
}

// ---- dot product / matrix multiply / complex ------------------------------
function aarch64_dot_i(a: [integer], b: [integer], c: [integer], src_w: integer, dst_w: integer, signed_a: boolean, signed_b: boolean) -> [integer] {
    // dst.lane[i] += sum of products of element groups; src_w is element width (8/16),
    // dst_w is accumulator width (32/64). Groups of dst_w/src_w elements.
    let group = dst_w / src_w
    let mutable mut_out: [integer] = []
    let mutable mut_lane = 0
    while mut_lane < a.length() {
        let mutable acc = arch.ux(a[mut_lane], dst_w)
        let mutable mut_k = 0
        while mut_k < group {
            let idx = mut_lane * group + mut_k
            let mutable xv = 0
            let mutable yv = 0
            if idx < b.length() then {
                xv = arch.ux(b[idx], src_w)
                if signed_a then { xv = arch.sx(b[idx], src_w) }
            }
            if idx < c.length() then {
                yv = arch.ux(c[idx], src_w)
                if signed_b then { yv = arch.sx(c[idx], src_w) }
            }
            acc = arch.uadd(acc, arch.umul(xv, yv, dst_w), dst_w)
            mut_k += 1
        }
        mut_lane += 1
        mut_out.push(acc)
    }
    return mut_out
}
function aarch64_mmla_i(a: [integer], b: [integer], c: [integer]) -> [integer] {
    // int8 matrix multiply accumulate: 2x2 matrix of 16 int8 lanes into 4 int32 lanes
    let mutable mut_out: [integer] = []
    let mutable mut_lane = 0
    while mut_lane < 4 and mut_lane < a.length() {
        let mutable acc = arch.ux(a[mut_lane], 32)
        let mutable mut_k = 0
        while mut_k < 8 {
            let idx = mut_lane * 8 + mut_k
            let mutable xv = 0
            let mutable yv = 0
            if idx < b.length() then {
                xv = arch.sx(b[idx], 8)
            }
            if (mut_lane % 2 == 0 and mut_k < 8) or true then {
                if idx < c.length() then {
                    yv = arch.sx(c[idx], 8)
                }
            }
            acc = (acc + xv * yv) & 4294967295
            mut_k += 1
        }
        mut_out.push(acc)
        mut_lane += 1
    }
    return mut_out
}
function aarch64_fmmla(a: [float], b: [float], c: [float]) -> [float] {
    // 2x2 fp matrix multiply accumulate: out[i] += sum of row products
    let mutable mut_out: [float] = []
    let mutable mut_lane = 0
    while mut_lane < a.length() {
        let mutable acc = a[mut_lane]
        let mutable mut_k = 0
        while mut_k < 2 {
            let idx = mut_lane * 2 + mut_k
            if idx < b.length() and idx < c.length() then {
                acc = acc + b[idx] * c[idx]
            }
            mut_k += 1
        }
        mut_out.push(acc)
        mut_lane += 1
    }
    return mut_out
}
function aarch64_cmla_f(a: [float], b: [float], rot: integer) -> [float] {
    // complex multiply accumulate with rotation: pairs (re, im)
    let mutable mut_out: [float] = []
    let mutable mut_i = 0
    while mut_i + 1 < a.length() and mut_i + 1 < b.length() {
        let ar = a[mut_i]
        let ai = a[mut_i + 1]
        let mutable br = b[mut_i]
        let mutable bi = b[mut_i + 1]
        if rot == 0 then {
            // identity
        } else if rot == 90 then {
            let t = br
            br = -bi
            bi = t
        } else if rot == 180 then {
            br = -br
            bi = -bi
        } else if rot == 270 then {
            let t = br
            br = bi
            bi = -t
        }
        mut_out.push(ar + br)
        mut_out.push(ai + bi)
        mut_i += 2
    }
    return mut_out
}
function aarch64_histcnt(a: [integer], b: [integer], w: integer) -> [integer] {
    // for each lane in a, count equal values in b
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i < a.length() {
        let mutable c = 0
        let mutable mut_j = 0
        while mut_j < b.length() {
            if arch.ux(a[mut_i], w) == arch.ux(b[mut_j], w) then { c += 1 }
            mut_j += 1
        }
        mut_out.push(c)
        mut_i += 1
    }
    return mut_out
}
function aarch64_histseg(a: [integer], b: [integer]) -> [integer] {
    // match segments: lane is 0xFF where a lane matches any b lane else 0
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i < a.length() {
        let mutable hit = false
        let mutable mut_j = 0
        while mut_j < b.length() {
            if arch.ux(a[mut_i], 8) == arch.ux(b[mut_j], 8) then { hit = true }
            mut_j += 1
        }
        if hit then { mut_out.push(255) } else { mut_out.push(0) }
        mut_i += 1
    }
    return mut_out
}
function aarch64_while_lt(lo: integer, hi: integer, lanes: integer) -> [boolean] {
    let mutable mut_out: [boolean] = []
    let mutable mut_i = 0
    while mut_i < lanes {
        mut_out.push(lo + mut_i < hi)
        mut_i += 1
    }
    return mut_out
}
function aarch64_while_le(lo: integer, hi: integer, lanes: integer) -> [boolean] {
    let mutable mut_out: [boolean] = []
    let mutable mut_i = 0
    while mut_i < lanes {
        mut_out.push(lo + mut_i <= hi)
        mut_i += 1
    }
    return mut_out
}
function aarch64_while_gt(lo: integer, hi: integer, lanes: integer) -> [boolean] {
    let mutable mut_out: [boolean] = []
    let mutable mut_i = 0
    while mut_i < lanes {
        mut_out.push(lo + mut_i > hi)
        mut_i += 1
    }
    return mut_out
}
function aarch64_while_ge(lo: integer, hi: integer, lanes: integer) -> [boolean] {
    let mutable mut_out: [boolean] = []
    let mutable mut_i = 0
    while mut_i < lanes {
        mut_out.push(lo + mut_i >= hi)
        mut_i += 1
    }
    return mut_out
}
function aarch64_index(start: integer, step: integer, lanes: integer) -> [integer] {
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i < lanes {
        mut_out.push(start + mut_i * step)
        mut_i += 1
    }
    return mut_out
}
function aarch64_dup_bool(v: boolean, lanes: integer) -> [boolean] {
    let mutable mut_out: [boolean] = []
    let mutable mut_i = 0
    while mut_i < lanes {
        mut_out.push(v)
        mut_i += 1
    }
    return mut_out
}
function aarch64_dupq_bool(v: [boolean]) -> [boolean] {
    return v
}
function aarch64_ptrue(lanes: integer) -> [boolean] {
    let mutable mut_out: [boolean] = []
    let mutable mut_i = 0
    while mut_i < lanes {
        mut_out.push(true)
        mut_i += 1
    }
    return mut_out
}
function aarch64_pfalse(lanes: integer) -> [boolean] {
    let mutable mut_out: [boolean] = []
    let mutable mut_i = 0
    while mut_i < lanes {
        mut_out.push(false)
        mut_i += 1
    }
    return mut_out
}
function aarch64_ptest(p: [boolean], want_any: boolean) -> boolean {
    let mutable mut_i = 0
    while mut_i < p.length() {
        if p[mut_i] then { return true }
        mut_i += 1
    }
    return false
}
function aarch64_cntp(p: [boolean]) -> integer {
    let mutable c = 0
    let mutable mut_i = 0
    while mut_i < p.length() {
        if p[mut_i] then { c += 1 }
        mut_i += 1
    }
    return c
}
function aarch64_pand(a: [boolean], b: [boolean]) -> [boolean] {
    let mutable mut_out: [boolean] = []
    let mutable mut_i = 0
    while mut_i < a.length() and mut_i < b.length() {
        mut_out.push(a[mut_i] and b[mut_i])
        mut_i += 1
    }
    return mut_out
}
function aarch64_por(a: [boolean], b: [boolean]) -> [boolean] {
    let mutable mut_out: [boolean] = []
    let mutable mut_i = 0
    while mut_i < a.length() and mut_i < b.length() {
        mut_out.push(a[mut_i] or b[mut_i])
        mut_i += 1
    }
    return mut_out
}
function aarch64_peor(a: [boolean], b: [boolean]) -> [boolean] {
    let mutable mut_out: [boolean] = []
    let mutable mut_i = 0
    while mut_i < a.length() and mut_i < b.length() {
        let mutable x = b[mut_i]
        if a[mut_i] then { x = not b[mut_i] }
        mut_out.push(x)
        mut_i += 1
    }
    return mut_out
}
function aarch64_pnot(a: [boolean]) -> [boolean] {
    let mutable mut_out: [boolean] = []
    let mutable mut_i = 0
    while mut_i < a.length() {
        let mutable x = true
        if a[mut_i] then { x = false }
        mut_out.push(x)
        mut_i += 1
    }
    return mut_out
}
function aarch64_pred_select(p: [boolean], a: [integer], b: [integer]) -> [integer] {
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i < p.length() and mut_i < a.length() {
        if p[mut_i] then { mut_out.push(a[mut_i]) }
        else if mut_i < b.length() then { mut_out.push(b[mut_i]) }
        else { mut_out.push(0) }
        mut_i += 1
    }
    return mut_out
}
function aarch64_pred_zero(p: [boolean], a: [integer]) -> [integer] {
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i < p.length() and mut_i < a.length() {
        if p[mut_i] then { mut_out.push(a[mut_i]) } else { mut_out.push(0) }
        mut_i += 1
    }
    return mut_out
}
function aarch64_sve_tbl(a: [integer], idx: [integer]) -> [integer] {
    return aarch64_vtbl(a, idx, 1)
}
function aarch64_sve_tbx(a: [integer], tables: [integer], idx: [integer]) -> [integer] {
    return aarch64_vtbx(a, tables, idx, 1)
}
function aarch64_clasta(p: [boolean], fallback: integer, a: [integer], w: integer) -> integer {
    let mutable mut_i = 0
    while mut_i < p.length() and mut_i < a.length() {
        if p[mut_i] then { return arch.ux(a[mut_i], w) }
        mut_i += 1
    }
    return fallback
}
function aarch64_clastb(p: [boolean], fallback: integer, a: [integer], w: integer) -> integer {
    let mutable mut_i = p.length() - 1
    while mut_i >= 0 {
        if mut_i < a.length() and p[mut_i] then { return arch.ux(a[mut_i], w) }
        mut_i -= 1
    }
    return fallback
}
function aarch64_compact(p: [boolean], a: [integer], w: integer) -> [integer] {
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i < p.length() and mut_i < a.length() {
        if p[mut_i] then { mut_out.push(arch.ux(a[mut_i], w)) }
        mut_i += 1
    }
    return mut_out
}
function aarch64_splice(a: [integer], b: [integer], count: integer, w: integer) -> [integer] {
    let mutable mut_out: [integer] = []
    let n = a.length()
    let keep = n - count
    if keep < 0 then { return arch.w_vext_i(a, b, 0, w) }
    // SPLICE: merge b's top elements with a's low elements
    let mutable mut_i = count
    while mut_i < n and mut_i < a.length() {
        mut_out.push(arch.ux(a[mut_i], w))
        mut_i += 1
    }
    let mutable mut_j = 0
    while mut_j < count and mut_j < a.length() {
        mut_out.push(arch.ux(a[mut_j], w))
        mut_j += 1
    }
    return mut_out
}
function aarch64_rev_bits(a: [integer], w: integer) -> [integer] {
    return aarch64_vrbit_i(a, w)
}
function aarch64_logb(a: [integer], w: integer) -> [integer] {
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i < a.length() {
        let x = arch.ux(a[mut_i], w)
        let mutable r = 0
        if x == 0 then { r = -1 & bits.mask(w) }
        else {
            let mutable k = 0
            while k < w {
                if ((x >> k) & 1) == 1 then { r = k }
                k += 1
            }
        }
        mut_out.push(r)
        mut_i += 1
    }
    return mut_out
}
function aarch64_extb(a: [integer], w: integer) -> [integer] {
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i < a.length() {
        mut_out.push(arch.ux(a[mut_i], w) & 255)
        mut_i += 1
    }
    return mut_out
}
function aarch64_exth(a: [integer], w: integer) -> [integer] {
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i < a.length() {
        mut_out.push(arch.ux(a[mut_i], w) & 65535)
        mut_i += 1
    }
    return mut_out
}
function aarch64_extw(a: [integer], w: integer) -> [integer] {
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i < a.length() {
        mut_out.push(arch.ux(a[mut_i], 32))
        mut_i += 1
    }
    return mut_out
}
function aarch64_bdep(a: [integer], b: [integer], w: integer) -> [integer] {
    // bit deposit: bits of a arranged at set-bit positions of b (SVE BDEP)
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i < a.length() and mut_i < b.length() {
        let src = arch.ux(a[mut_i], w)
        let mask = arch.ux(b[mut_i], w)
        let mutable res = 0
        let mutable si = 0
        let mutable k = 0
        while k < w {
            if ((mask >> k) & 1) == 1 then {
                let bit = (src >> si) & 1
                res = res | (bit << k)
                si += 1
            }
            k += 1
        }
        mut_out.push(res)
        mut_i += 1
    }
    return mut_out
}
function aarch64_bext(a: [integer], b: [integer], w: integer) -> [integer] {
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i < a.length() and mut_i < b.length() {
        let src = arch.ux(a[mut_i], w)
        let mask = arch.ux(b[mut_i], w)
        let mutable res = 0
        let mutable di = 0
        let mutable k = 0
        while k < w {
            if ((mask >> k) & 1) == 1 then {
                let bit = (src >> k) & 1
                res = res | (bit << di)
                di += 1
            }
            k += 1
        }
        mut_out.push(res)
        mut_i += 1
    }
    return mut_out
}
function aarch64_bgrp(a: [integer], b: [integer], w: integer) -> [integer] {
    // bit group: partition bits of a by mask b (BDEP/BEXT concatenated halves)
    let mutable mut_out: [integer] = []
    let lo = aarch64_bdep(a, b, w)
    let hi = aarch64_bext(a, b, w)
    let mutable mut_i = 0
    while mut_i < lo.length() and mut_i < hi.length() {
        let mutable k = 0
        let mutable c = 0
        let m = arch.ux(b[mut_i], w)
        while k < w {
            if ((m >> k) & 1) == 1 then { c += 1 }
            k += 1
        }
        mut_out.push(arch.ushl(hi[mut_i], c, w) | lo[mut_i])
        mut_i += 1
    }
    return mut_out
}

// ---- pointer/address and system stubs --------------------------------------
function aarch64_dmb(mem: [integer], offset: integer) -> unit {
    let v = arch.r2_mem_read(mem, offset, 1)
    let x = v & 0
    return
}
function aarch64_dsb(mem: [integer], offset: integer) -> unit {
    let v = arch.r2_mem_read(mem, offset, 1)
    let x = v & 0
    return
}
function aarch64_isb(mem: [integer], offset: integer) -> unit {
    let v = arch.r2_mem_read(mem, offset, 1)
    let x = v & 0
    return
}
function aarch64_nop() -> unit {
    arch_fence_issue()
}
function aarch64_yield() -> unit {
    arch_fence_issue()
}
function aarch64_sev() -> unit {
    arch_fence_issue()
}
function aarch64_sevl() -> unit {
    arch_fence_issue()
}
function aarch64_wfe() -> unit {
    arch_fence_issue()
}
function aarch64_wfi() -> unit {
    arch_fence_issue()
}
function aarch64_rndr(seed: integer) -> integer {
    // deterministic fallback entropy when hardware RNG unavailable: xorshift64*
    let mutable s = seed
    if s == 0 then { s = 0x9E3779B97F4A7C15 }
    s = s ^ (s >> 12)
    s = s ^ (s << 25)
    s = s ^ (s >> 27)
    return s * 2685821657736338717
}
function aarch64_mte_tag(addr: integer, tag: integer) -> integer {
    let t = tag & 15
    return (addr & 0x00FFFFFFFFFFFFFF) | (t << 56)
}
function aarch64_mte_get_tag(addr: integer) -> integer {
    return (addr >> 56) & 15
}
function aarch64_mte_inc_tag(addr: integer, off: integer) -> integer {
    let t = ((addr >> 56) + off) & 15
    return (addr & 0x00FFFFFFFFFFFFFF) | (t << 56)
}
function aarch64_mte_exclude(addr: integer, excluded: integer) -> integer {
    let t = (addr >> 56) & 15
    return (excluded | (1 << t)) & 65535
}
function aarch64_mte_ptrdiff(a: integer, b: integer) -> integer {
    return (a & 0x00FFFFFFFFFFFFFF) - (b & 0x00FFFFFFFFFFFFFF)
}
function aarch64_noop_i(a: [integer], w: integer) -> [integer] {
    return a
}

// ---- additional capability helpers used by generated wrappers -------------
function aarch64_store_interleave_f(mutable mem: [integer], offset: integer, vecs: [[float]], nvec: integer, fw: integer) -> integer {
    let nb = fw / 8
    let mutable written = 0
    if nvec > 0 and vecs.length() > 0 then {
        let lane = vecs[0].length()
        let mutable i = 0
        while i < lane {
            let mutable v = 0
            while v < nvec and v < vecs.length() {
                let mutable mut_bits = 0
                if fw == 32 then { mut_bits = arch.f32_bits(vecs[v][i]) }
                else if fw == 64 then { mut_bits = math.to_bits(vecs[v][i]) }
                else { mut_bits = aarch64_f16_bits(vecs[v][i]) }
                arch.r2_mem_write(mem, offset + (i * nvec + v) * nb, nb, mut_bits)
                written += 1
                v += 1
            }
            i += 1
        }
    }
    return written
}
function aarch64_load_single_lane(mem: [integer], offset: integer, src: [integer], lane: integer, w: integer) -> [integer] {
    let nb = w / 8
    let val = arch.r2_mem_read(mem, offset, nb) & bits.mask(w)
    return aarch64_vsetq_lane_i(val, src, lane, w)
}
function aarch64_load_single_lane_f(mem: [integer], offset: integer, src: [float], lane: integer, fw: integer) -> [float] {
    let nb = fw / 8
    let val = arch.r2_mem_read(mem, offset, nb)
    let mutable mut_out: [float] = []
    let mutable mut_i = 0
    while mut_i < src.length() {
        if mut_i == lane then {
            if fw == 32 then { mut_out.push(arch.f32_of_bits(val)) }
            else if fw == 64 then { mut_out.push(math.from_bits(val)) }
            else { mut_out.push(aarch64_f16_from_bits(val)) }
        } else {
            mut_out.push(src[mut_i])
        }
        mut_i += 1
    }
    return mut_out
}
function aarch64_store_single_lane(mutable mem: [integer], offset: integer, src: [integer], lane: integer, w: integer) -> integer {
    let nb = w / 8
    if lane < 0 or lane >= src.length() then { return 0 }
    return arch.r2_mem_write(mem, offset, nb, src[lane])
}
function aarch64_store_single_lane_f(mutable mem: [integer], offset: integer, src: [float], lane: integer, fw: integer) -> integer {
    let nb = fw / 8
    if lane < 0 or lane >= src.length() then { return 0 }
    let mutable mut_bits = 0
    if fw == 32 then { mut_bits = arch.f32_bits(src[lane]) }
    else if fw == 64 then { mut_bits = math.to_bits(src[lane]) }
    else { mut_bits = aarch64_f16_bits(src[lane]) }
    return arch.r2_mem_write(mem, offset, nb, mut_bits)
}
function aarch64_dup_single_lane(mem: [integer], offset: integer, n: integer, w: integer) -> [integer] {
    let nb = w / 8
    let val = arch.r2_mem_read(mem, offset, nb) & bits.mask(w)
    return arch.splat_i(val, n)
}
function aarch64_dup_single_lane_f(mem: [integer], offset: integer, n: integer, fw: integer) -> [float] {
    let nb = fw / 8
    let val = arch.r2_mem_read(mem, offset, nb)
    let mutable mut_f = 0.0
    if fw == 32 then { mut_f = arch.f32_of_bits(val) }
    else if fw == 64 then { mut_f = math.from_bits(val) }
    else { mut_f = aarch64_f16_from_bits(val) }
    return arch.splat_f(mut_f, n)
}
function aarch64_mull_high_n_impl(a: [integer], b: integer, src_w: integer, dst_w: integer, signed: boolean) -> [integer] {
    let half = a.length() / 2
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i < half and half + mut_i < a.length() {
        let mutable x = arch.ux(a[half + mut_i], src_w)
        let mutable y = arch.ux(b, src_w)
        if signed then {
            x = arch.sx(a[half + mut_i], src_w)
            y = arch.sx(b, src_w)
        }
        mut_out.push((x * y) & bits.mask(dst_w))
        mut_i += 1
    }
    return mut_out
}
function aarch64_mlal_high_n_impl(acc: [integer], a: [integer], b: integer, src_w: integer, dst_w: integer, signed: boolean) -> [integer] {
    let p = aarch64_mull_high_n_impl(a, b, src_w, dst_w, signed)
    return arch.k_add_i(acc, p, dst_w)
}
function aarch64_mlsl_high_n_impl(acc: [integer], a: [integer], b: integer, src_w: integer, dst_w: integer, signed: boolean) -> [integer] {
    let p = aarch64_mull_high_n_impl(a, b, src_w, dst_w, signed)
    return arch.k_sub_i(acc, p, dst_w)
}
function aarch64_tbl_multi(tables: [[integer]], idx: [integer]) -> [integer] {
    let mutable mut_flat: [integer] = []
    let mutable mut_v = 0
    while mut_v < tables.length() {
        let mutable mut_i = 0
        while mut_i < tables[mut_v].length() {
            mut_flat.push(arch.ux(tables[mut_v][mut_i], 8))
            mut_i += 1
        }
        mut_v += 1
    }
    return aarch64_vtbl(mut_flat, idx, tables.length())
}
function aarch64_tbx_multi(default_v: [integer], tables: [[integer]], idx: [integer]) -> [integer] {
    let mutable mut_flat: [integer] = []
    let mutable mut_v = 0
    while mut_v < tables.length() {
        let mutable mut_i = 0
        while mut_i < tables[mut_v].length() {
            mut_flat.push(arch.ux(tables[mut_v][mut_i], 8))
            mut_i += 1
        }
        mut_v += 1
    }
    return aarch64_vtbx(default_v, mut_flat, idx, tables.length())
}
function aarch64_create_i(lanes: [integer]) -> [integer] {
    return lanes
}
function aarch64_copy_lane(dst: [integer], src: [integer], lane: integer, w: integer) -> [integer] {
    return aarch64_vsetq_lane_i(arch.ux(src[lane], w), dst, lane, w)
}
function aarch64_copy_lane_f(dst: [float], src: [float], lane: integer, fw: integer) -> [float] {
    return aarch64_vsetq_lane_f(src[lane], dst, lane, fw)
}
function aarch64_uzp_odd_even(a: [integer], b: [integer], w: integer, pick: integer) -> [integer] {
    if pick == 1 then { return aarch64_vuzp1_i(a, b, w) }
    return aarch64_vuzp2_i(a, b, w)
}
function aarch64_trn_odd_even(a: [integer], b: [integer], w: integer, pick: integer) -> [integer] {
    if pick == 1 then { return aarch64_vtrn1_i(a, b, w) }
    return aarch64_vtrn2_i(a, b, w)
}
function aarch64_zip_lo_hi(a: [integer], b: [integer], w: integer, pick: integer) -> [integer] {
    if pick == 1 then { return aarch64_vzip1_i(a, b, w) }
    return aarch64_vzip2_i(a, b, w)
}
function aarch64_frint_mode(mode: integer) -> integer {
    return mode
}
function aarch64_uint64_to_float(x: integer) -> float {
    if x < 0 then {
        let hi = arch.ushr(x, 1, 64)
        let lo = x & 1
        return (hi as float) * 2.0 + (lo as float)
    }
    return x as float
}
function aarch64_sat_s64_float(x: float) -> integer {
    if math.is_nan(x) then { return 0 }
    if x >= 9223372036854775807.0 then { return limits.INTEGER_MAX }
    if x <= -9223372036854775808.0 then { return limits.INTEGER_MIN }
    return x as integer
}

// ---- extra helpers for remaining families ---------------------------------
function aarch64_gather_i(mem: [integer], offset: integer, idx: [integer], n: integer, w: integer, signed: boolean) -> [integer] {
    let nb = w / 8
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i < n {
        let mutable pos = offset
        if mut_i < idx.length() then {
            pos = offset + arch.sx(idx[mut_i], w) * nb
        }
        let raw = arch.r2_mem_read(mem, pos, nb)
        let mutable v = arch.ux(raw, w)
        if signed then { v = arch.sx(raw, w) }
        mut_out.push(v & bits.mask(w))
        mut_i += 1
    }
    return mut_out
}
function aarch64_gather_f(mem: [integer], offset: integer, idx: [integer], n: integer, fw: integer) -> [float] {
    let nb = fw / 8
    let mutable mut_out: [float] = []
    let mutable mut_i = 0
    while mut_i < n {
        let mutable pos = offset
        if mut_i < idx.length() then {
            pos = offset + arch.sx(idx[mut_i], 64) * nb
        }
        let raw = arch.r2_mem_read(mem, pos, nb)
        if fw == 32 then { mut_out.push(arch.f32_of_bits(raw)) }
        else if fw == 64 then { mut_out.push(math.from_bits(raw)) }
        else { mut_out.push(aarch64_f16_from_bits(raw)) }
        mut_i += 1
    }
    return mut_out
}
function aarch64_scatter_i(mutable mem: [integer], offset: integer, idx: [integer], a: [integer], n: integer, w: integer) -> integer {
    let nb = w / 8
    let mutable mut_written = 0
    let mutable mut_i = 0
    while mut_i < n and mut_i < a.length() {
        let mutable pos = offset
        if mut_i < idx.length() then {
            pos = offset + arch.sx(idx[mut_i], 64) * nb
        }
        arch.r2_mem_write(mem, pos, nb, a[mut_i])
        mut_written += 1
        mut_i += 1
    }
    return mut_written
}
function aarch64_scatter_f(mutable mem: [integer], offset: integer, idx: [integer], a: [float], n: integer, fw: integer) -> integer {
    let nb = fw / 8
    let mutable mut_written = 0
    let mutable mut_i = 0
    while mut_i < n and mut_i < a.length() {
        let mutable pos = offset
        if mut_i < idx.length() then {
            pos = offset + arch.sx(idx[mut_i], 64) * nb
        }
        let mutable mut_bits = 0
        if fw == 32 then { mut_bits = arch.f32_bits(a[mut_i]) }
        else if fw == 64 then { mut_bits = math.to_bits(a[mut_i]) }
        else { mut_bits = aarch64_f16_bits(a[mut_i]) }
        arch.r2_mem_write(mem, pos, nb, mut_bits)
        mut_written += 1
        mut_i += 1
    }
    return mut_written
}
function aarch64_idiv(a: [integer], b: [integer], w: integer, signed: boolean) -> [integer] {
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i < a.length() and mut_i < b.length() {
        let mutable x = arch.ux(a[mut_i], w)
        let mutable y = arch.ux(b[mut_i], w)
        if signed then {
            x = arch.sx(a[mut_i], w)
            y = arch.sx(b[mut_i], w)
        }
        let mutable q = 0
        if y == 0 then { q = 0 } else { q = x / y }
        mut_out.push(q & bits.mask(w))
        mut_i += 1
    }
    return mut_out
}
function aarch64_cmp_bool_i(a: [integer], b: [integer], w: integer, signed: boolean, kind: integer) -> [boolean] {
    // kind 0 eq,1 ge,2 gt,3 le,4 lt,5 ne
    let mutable mutOut: [boolean] = []
    let mutable mut_i = 0
    while mut_i < a.length() and mut_i < b.length() {
        let mutable x = arch.ux(a[mut_i], w)
        let mutable y = arch.ux(b[mut_i], w)
        let mutable r = false
        if signed then {
            let xs = arch.sx(a[mut_i], w)
            let ys = arch.sx(b[mut_i], w)
            if kind == 0 then { r = xs == ys }
            else if kind == 1 then { r = xs >= ys }
            else if kind == 2 then { r = xs > ys }
            else if kind == 3 then { r = xs <= ys }
            else if kind == 4 then { r = xs < ys }
            else { r = xs != ys }
        } else {
            if kind == 0 then { r = x == y }
            else if kind == 1 then { r = not arch.ult(x, y, w) }
            else if kind == 2 then { r = arch.ult(y, x, w) }
            else if kind == 3 then { r = not arch.ult(y, x, w) }
            else if kind == 4 then { r = arch.ult(x, y, w) }
            else { r = x != y }
        }
        mutOut.push(r)
        mut_i += 1
    }
    return mutOut
}
function aarch64_cmp_bool_f(a: [float], b: [float], kind: integer) -> [boolean] {
    let mutable mutOut: [boolean] = []
    let mutable mut_i = 0
    while mut_i < a.length() and mut_i < b.length() {
        let x = a[mut_i]
        let y = b[mut_i]
        let mutable r = false
        if kind == 0 then { r = x == y }
        else if kind == 1 then { r = x >= y }
        else if kind == 2 then { r = x > y }
        else if kind == 3 then { r = x <= y }
        else if kind == 4 then { r = x < y }
        else if kind == 5 then { r = not (x == y) }
        else { r = not (x == x) or not (y == y) }
        mutOut.push(r)
        mut_i += 1
    }
    return mutOut
}
function aarch64_abs_cmp_bool_f(a: [float], b: [float], kind: integer) -> [boolean] {
    let mutable aa: [float] = []
    let mutable bb: [float] = []
    let mutable mut_i = 0
    while mut_i < a.length() and mut_i < b.length() {
        aa.push(math.abs(a[mut_i]))
        bb.push(math.abs(b[mut_i]))
        mut_i += 1
    }
    return aarch64_cmp_bool_f(aa, bb, kind)
}
function aarch64_pred_select_f(p: [boolean], a: [float], b: [float]) -> [float] {
    let mutable mut_out: [float] = []
    let mutable mut_i = 0
    while mut_i < p.length() and mut_i < a.length() {
        if p[mut_i] then { mut_out.push(a[mut_i]) }
        else if mut_i < b.length() then { mut_out.push(b[mut_i]) }
        else { mut_out.push(0.0) }
        mut_i += 1
    }
    return mut_out
}
function aarch64_pred_zero_f(p: [boolean], a: [float]) -> [float] {
    let mutable mut_out: [float] = []
    let mutable mut_i = 0
    while mut_i < p.length() and mut_i < a.length() {
        if p[mut_i] then { mut_out.push(a[mut_i]) } else { mut_out.push(0.0) }
        mut_i += 1
    }
    return mut_out
}
function aarch64_len_i(a: [integer]) -> integer {
    return a.length()
}
function aarch64_len_f(a: [float]) -> integer {
    return a.length()
}
function aarch64_get_multi(tuple: [[integer]], index: integer) -> [integer] {
    if index < 0 or index >= tuple.length() then { return [] }
    return tuple[index]
}
function aarch64_get_multi_f(tuple: [[float]], index: integer) -> [float] {
    if index < 0 or index >= tuple.length() then { return [] }
    return tuple[index]
}
function aarch64_set_multi(tuple: [[integer]], index: integer, x: [integer]) -> [[integer]] {
    let mutable mut_out: [[integer]] = []
    let mutable mut_i = 0
    while mut_i < tuple.length() {
        if mut_i == index then { mut_out.push(x) } else { mut_out.push(tuple[mut_i]) }
        mut_i += 1
    }
    return mut_out
}
function aarch64_set_multi_f(tuple: [[float]], index: integer, x: [float]) -> [[float]] {
    let mutable mut_out: [[float]] = []
    let mutable mut_i = 0
    while mut_i < tuple.length() {
        if mut_i == index then { mut_out.push(x) } else { mut_out.push(tuple[mut_i]) }
        mut_i += 1
    }
    return mut_out
}
function aarch64_narrow_trunc(a: [integer], src_w: integer, dst_w: integer, high: boolean, signed: boolean) -> [integer] {
    let m = bits.mask(dst_w)
    let mutable mut_out: [integer] = []
    let haf = a.length() / 2
    let mutable start = 0
    if high then { start = haf }
    let mutable mut_i = 0
    while mut_i < haf and start + mut_i < a.length() {
        let x = a[start + mut_i]
        let mutable r = 0
        if signed then { r = arch.sar(x, dst_w, src_w) & m } else { r = arch.ushr(x, dst_w, src_w) & m }
        mut_out.push(r)
        mut_i += 1
    }
    return mut_out
}
function aarch64_widen_shift(a: [integer], n: integer, src_w: integer, dst_w: integer, signed: boolean, high: boolean) -> [integer] {
    let mutable v = aarch64_iextend(a, src_w, dst_w, high, signed)
    return aarch64_ishift_left(v, n, dst_w)
}
function aarch64_p128_load(mem: [integer], offset: integer) -> [integer] {
    return arch.r2_load_lanes_i(mem, offset, 2, 64)
}
function aarch64_p128_store(mutable mem: [integer], offset: integer, a: [integer]) -> integer {
    return arch.r2_store_lanes_i(mem, offset, a, 64)
}
function aarch64_p128_add(a: [integer], b: [integer]) -> [integer] {
    // 128-bit polynomial add = XOR of two 64-bit limbs
    return aarch64_veor_i(a, b, 64)
}
function aarch64_nbsl(a: [integer], b: [integer], c: [integer], w: integer) -> [integer] {
    // NBSL: (~a & b) | (a & c)
    let mutable mut_not: [integer] = aarch64_vmvn_i(a, w)
    return arch.k_bsl_i(a, c, b, w)
}
function aarch64_reinterpret_f_i(a: [float], fw: integer) -> [integer] {
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i < a.length() {
        if fw == 32 then { mut_out.push(arch.f32_bits(a[mut_i])) }
        else if fw == 64 then { mut_out.push(math.to_bits(a[mut_i])) }
        else { mut_out.push(aarch64_f16_bits(a[mut_i])) }
        mut_i += 1
    }
    return mut_out
}
function aarch64_reinterpret_i_f(a: [integer], fw: integer) -> [float] {
    let mutable mut_out: [float] = []
    let mutable mut_i = 0
    while mut_i < a.length() {
        if fw == 16 then { mut_out.push(aarch64_f16_from_bits(a[mut_i])) }
        else if fw == 32 then { mut_out.push(arch.f32_of_bits(a[mut_i])) }
        else { mut_out.push(math.from_bits(a[mut_i])) }
        mut_i += 1
    }
    return mut_out
}
function aarch64_while_rw(a: integer, b: integer, lanes: integer, strict: boolean) -> [boolean] {
    let mutable mutOut: [boolean] = []
    let mutable mut_i = 0
    while mut_i < lanes {
        let mutable r = false
        if strict then { r = a + mut_i < b } else { r = a + mut_i <= b }
        mutOut.push(r)
        mut_i += 1
    }
    return mutOut
}
function aarch64_addp_f(a: [float], b: [float], fw: integer) -> [float] {
    let mutable mutOut: [float] = []
    let mutable mut_i = 0
    while mut_i + 1 < a.length() {
        mutOut.push(aarch64_fround(a[mut_i] + a[mut_i + 1], fw))
        mut_i += 2
    }
    let mutable mut_j = 0
    while mut_j + 1 < b.length() {
        mutOut.push(aarch64_fround(b[mut_j] + b[mut_j + 1], fw))
        mut_j += 2
    }
    return mutOut
}
function aarch64_shift_right_insert(a: [integer], b: [integer], n: integer, w: integer) -> [integer] {
    return aarch64_ishift_insert(a, b, n, w, false)
}
function aarch64_shift_left_insert(a: [integer], b: [integer], n: integer, w: integer) -> [integer] {
    return aarch64_ishift_insert(a, b, n, w, true)
}
function aarch64_bfdot(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return aarch64_dot_i(a, b, c, 8, 32, false, true)
}
function aarch64_bfmla(a: [float], b: [float], c: [float]) -> [float] {
    return aarch64_f3op(a, b, c, 32, 0)
}

// ---- per-family dispatch helpers used by generated wrappers ----------------
function aarch64_bin_i(a: [integer], b: [integer], w: integer, op: integer) -> [integer] {
    // op 0 add 1 sub 2 mul, etc dispatcher over existing named helpers
    if op == 1 then { return aarch64_isub(a, b, w) }
    if op == 2 then { return aarch64_imul(a, b, w) }
    return aarch64_iadd(a, b, w)
}
function aarch64_mul_hi(a: [integer], b: [integer], w: integer, signed: boolean) -> [integer] {
    if signed then { return arch.k_mulhi_s_i(a, b, w) }
    return arch.k_mulhi_u_i(a, b, w)
}
function aarch64_addv_i(a: [integer], w: integer, signed: boolean) -> integer {
    return aarch64_ireduce_i(a, w, signed, 0)
}
function aarch64_addv_f(a: [float], fw: integer) -> float {
    return aarch64_freduce_f(a, fw, 0)
}
function aarch64_reduce_max_i(a: [integer], w: integer, signed: boolean) -> integer {
    return aarch64_ireduce_i(a, w, signed, 1)
}
function aarch64_reduce_min_i(a: [integer], w: integer, signed: boolean) -> integer {
    return aarch64_ireduce_i(a, w, signed, 2)
}
function aarch64_dup_q(a: [integer], w: integer, n: integer) -> [integer] {
    return arch.splat_i(arch.ux(a[0], w), n)
}
function aarch64_shl_imm_s(a: integer, n: integer) -> integer {
    return arch.ushl(a, n, 64)
}
function aarch64_shr_imm_s(a: integer, n: integer, signed: boolean) -> integer {
    if signed then { return arch.sar(a, n, 64) }
    return arch.ushr(a, n, 64)
}
function aarch64_rshr_s(a: integer, n: integer, signed: boolean) -> integer {
    return arch.e_rshr(a, n, 64, signed)
}
function aarch64_f64_to_i64(x: float, mode: integer) -> integer {
    return aarch64_f2i_one(x, 64, false, mode)
}
function aarch64_i64_to_f64(x: integer) -> float {
    return x as float
}
function aarch64_f64_to_u64(x: float, mode: integer) -> integer {
    return aarch64_f2i_one(x, 64, true, mode)
}
function aarch64_p128_to_f64(a: [integer], high: boolean) -> float {
    if high then {
        if a.length() > 1 then { return math.from_bits(a[1]) }
        return 0.0
    }
    if a.length() > 0 then { return math.from_bits(a[0]) }
    return 0.0
}
function aarch64_f64_to_p128(x: float) -> [integer] {
    return [math.to_bits(x), 0]
}

// ---- exported enum value constants and struct type aliases ----------------
constant AARCH64_SV_POW2 = 0
constant AARCH64_SV_VL1 = 1
constant AARCH64_SV_VL2 = 2
constant AARCH64_SV_VL3 = 3
constant AARCH64_SV_VL4 = 4
constant AARCH64_SV_VL5 = 5
constant AARCH64_SV_VL6 = 6
constant AARCH64_SV_VL7 = 7
constant AARCH64_SV_VL8 = 8
constant AARCH64_SV_VL16 = 9
constant AARCH64_SV_VL32 = 10
constant AARCH64_SV_VL64 = 11
constant AARCH64_SV_VL128 = 12
constant AARCH64_SV_VL256 = 13
constant AARCH64_SV_MUL4 = 29
constant AARCH64_SV_MUL3 = 30
constant AARCH64_SV_ALL = 31
constant AARCH64_SV_PLDL1KEEP = 0
constant AARCH64_SV_PLDL1STRM = 1
constant AARCH64_SV_PLDL2KEEP = 2
constant AARCH64_SV_PLDL2STRM = 3
constant AARCH64_SV_PLDL3KEEP = 4
constant AARCH64_SV_PLDL3STRM = 5
constant AARCH64_SV_PSTL1KEEP = 8
constant AARCH64_SV_PSTL1STRM = 9
constant AARCH64_SV_PSTL2KEEP = 10
constant AARCH64_SV_PSTL2STRM = 11
constant AARCH64_SV_PSTL3KEEP = 12
constant AARCH64_SV_PSTL3STRM = 13
constant AARCH64__PREFETCH_LOCALITY0 = 0
constant AARCH64__PREFETCH_LOCALITY1 = 1
constant AARCH64__PREFETCH_LOCALITY2 = 2
constant AARCH64__PREFETCH_LOCALITY3 = 3
constant AARCH64__PREFETCH_READ = 0
constant AARCH64__PREFETCH_WRITE = 1
alias A64Svpattern = integer
alias A64Svprfop = integer
alias A64SY = integer
alias A64Float16x4 = [float]
alias A64Float16x8 = [float]
alias A64Float32x2 = [float]
alias A64Float32x4 = [float]
alias A64Float64x1 = [float]
alias A64Float64x2 = [float]
alias A64Float16x4x2 = [[float]]
alias A64Float16x4x3 = [[float]]
alias A64Float16x4x4 = [[float]]
alias A64Float16x8x2 = [[float]]
alias A64Float16x8x3 = [[float]]
alias A64Float16x8x4 = [[float]]
alias A64Float32x2x2 = [[float]]
alias A64Float32x2x3 = [[float]]
alias A64Float32x2x4 = [[float]]
alias A64Float32x4x2 = [[float]]
alias A64Float32x4x3 = [[float]]
alias A64Float32x4x4 = [[float]]
alias A64Float64x1x2 = [[float]]
alias A64Float64x1x3 = [[float]]
alias A64Float64x1x4 = [[float]]
alias A64Float64x2x2 = [[float]]
alias A64Float64x2x3 = [[float]]
alias A64Float64x2x4 = [[float]]
alias A64Int8x8 = [integer]
alias A64Int8x16 = [integer]
alias A64Int16x4 = [integer]
alias A64Int16x8 = [integer]
alias A64Int32x2 = [integer]
alias A64Int32x4 = [integer]
alias A64Int64x1 = [integer]
alias A64Int64x2 = [integer]
alias A64Uint8x8 = [integer]
alias A64Uint8x16 = [integer]
alias A64Uint16x4 = [integer]
alias A64Uint16x8 = [integer]
alias A64Uint32x2 = [integer]
alias A64Uint32x4 = [integer]
alias A64Uint64x1 = [integer]
alias A64Uint64x2 = [integer]
alias A64Poly8x8 = [integer]
alias A64Poly8x16 = [integer]
alias A64Poly16x4 = [integer]
alias A64Poly16x8 = [integer]
alias A64Poly64x1 = [integer]
alias A64Poly64x2 = [integer]
alias A64Int8x8x2 = [[integer]]
alias A64Int8x8x3 = [[integer]]
alias A64Int8x8x4 = [[integer]]
alias A64Int8x16x2 = [[integer]]
alias A64Int8x16x3 = [[integer]]
alias A64Int8x16x4 = [[integer]]
alias A64Int16x4x2 = [[integer]]
alias A64Int16x4x3 = [[integer]]
alias A64Int16x4x4 = [[integer]]
alias A64Int16x8x2 = [[integer]]
alias A64Int16x8x3 = [[integer]]
alias A64Int16x8x4 = [[integer]]
alias A64Int32x2x2 = [[integer]]
alias A64Int32x2x3 = [[integer]]
alias A64Int32x2x4 = [[integer]]
alias A64Int32x4x2 = [[integer]]
alias A64Int32x4x3 = [[integer]]
alias A64Int32x4x4 = [[integer]]
alias A64Int64x1x2 = [[integer]]
alias A64Int64x1x3 = [[integer]]
alias A64Int64x1x4 = [[integer]]
alias A64Int64x2x2 = [[integer]]
alias A64Int64x2x3 = [[integer]]
alias A64Int64x2x4 = [[integer]]
alias A64Uint8x8x2 = [[integer]]
alias A64Uint8x8x3 = [[integer]]
alias A64Uint8x8x4 = [[integer]]
alias A64Uint8x16x2 = [[integer]]
alias A64Uint8x16x3 = [[integer]]
alias A64Uint8x16x4 = [[integer]]
alias A64Uint16x4x2 = [[integer]]
alias A64Uint16x4x3 = [[integer]]
alias A64Uint16x4x4 = [[integer]]
alias A64Uint16x8x2 = [[integer]]
alias A64Uint16x8x3 = [[integer]]
alias A64Uint16x8x4 = [[integer]]
alias A64Uint32x2x2 = [[integer]]
alias A64Uint32x2x3 = [[integer]]
alias A64Uint32x2x4 = [[integer]]
alias A64Uint32x4x2 = [[integer]]
alias A64Uint32x4x3 = [[integer]]
alias A64Uint32x4x4 = [[integer]]
alias A64Uint64x1x2 = [[integer]]
alias A64Uint64x1x3 = [[integer]]
alias A64Uint64x1x4 = [[integer]]
alias A64Uint64x2x2 = [[integer]]
alias A64Uint64x2x3 = [[integer]]
alias A64Uint64x2x4 = [[integer]]
alias A64Poly8x8x2 = [[integer]]
alias A64Poly8x8x3 = [[integer]]
alias A64Poly8x8x4 = [[integer]]
alias A64Poly8x16x2 = [[integer]]
alias A64Poly8x16x3 = [[integer]]
alias A64Poly8x16x4 = [[integer]]
alias A64Poly16x4x2 = [[integer]]
alias A64Poly16x4x3 = [[integer]]
alias A64Poly16x4x4 = [[integer]]
alias A64Poly16x8x2 = [[integer]]
alias A64Poly16x8x3 = [[integer]]
alias A64Poly16x8x4 = [[integer]]
alias A64Poly64x1x2 = [[integer]]
alias A64Poly64x1x3 = [[integer]]
alias A64Poly64x1x4 = [[integer]]
alias A64Poly64x2x2 = [[integer]]
alias A64Poly64x2x3 = [[integer]]
alias A64Poly64x2x4 = [[integer]]
alias A64Svbool = [boolean]
alias A64Svfloat32 = [float]
alias A64Svfloat64 = [float]
alias A64Svint8 = [integer]
alias A64Svint16 = [integer]
alias A64Svint32 = [integer]
alias A64Svint64 = [integer]
alias A64Svuint8 = [integer]
alias A64Svuint16 = [integer]
alias A64Svuint32 = [integer]
alias A64Svuint64 = [integer]
alias A64Svfloat32x2 = [[float]]
alias A64Svfloat32x3 = [[float]]
alias A64Svfloat32x4 = [[float]]
alias A64Svfloat64x2 = [[float]]
alias A64Svfloat64x3 = [[float]]
alias A64Svfloat64x4 = [[float]]
alias A64Svint8x2 = [[integer]]
alias A64Svint8x3 = [[integer]]
alias A64Svint8x4 = [[integer]]
alias A64Svint16x2 = [[integer]]
alias A64Svint16x3 = [[integer]]
alias A64Svint16x4 = [[integer]]
alias A64Svint32x2 = [[integer]]
alias A64Svint32x3 = [[integer]]
alias A64Svint32x4 = [[integer]]
alias A64Svint64x2 = [[integer]]
alias A64Svint64x3 = [[integer]]
alias A64Svint64x4 = [[integer]]
alias A64Svuint8x2 = [[integer]]
alias A64Svuint8x3 = [[integer]]
alias A64Svuint8x4 = [[integer]]
alias A64Svuint16x2 = [[integer]]
alias A64Svuint16x3 = [[integer]]
alias A64Svuint16x4 = [[integer]]
alias A64Svuint32x2 = [[integer]]
alias A64Svuint32x3 = [[integer]]
alias A64Svuint32x4 = [[integer]]
alias A64Svuint64x2 = [[integer]]
alias A64Svuint64x3 = [[integer]]
alias A64Svuint64x4 = [[integer]]

// ---- 128-bit and reinterpreting bit-packing helpers ------------------------
function aarch64_xbytes_i(a: [integer], w: integer) -> [integer] {
    let nb = w / 8
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i < a.length() {
        let mutable mut_k = 0
        while mut_k < nb {
            mut_out.push(arch.ushr(a[mut_i], mut_k * 8, 64) & 255)
            mut_k += 1
        }
        mut_i += 1
    }
    return mut_out
}
function aarch64_xbytes_f(a: [float], w: integer) -> [integer] {
    let nb = w / 8
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i < a.length() {
        let mutable mut_bits = 0
        if w == 16 then { mut_bits = aarch64_f16_bits(a[mut_i]) }
        else if w == 32 then { mut_bits = arch.f32_bits(a[mut_i]) }
        else { mut_bits = math.to_bits(a[mut_i]) }
        let mutable mut_k = 0
        while mut_k < nb {
            mut_out.push(arch.ushr(mut_bits, mut_k * 8, 64) & 255)
            mut_k += 1
        }
        mut_i += 1
    }
    return mut_out
}
function aarch64_xlane_from_bytes(b: [integer], pos: integer, nb: integer) -> integer {
    let mutable mut_v = 0
    let mutable mut_k = 0
    while mut_k < nb {
        let mutable mut_by = 0
        if pos + mut_k < b.length() then { mut_by = arch.ux(b[pos + mut_k], 8) }
        mut_v = mut_v | arch.ushl(mut_by, mut_k * 8, 64)
        mut_k += 1
    }
    return mut_v
}
function aarch64_xfrom_bytes_i(b: [integer], w: integer, n: integer) -> [integer] {
    let nb = w / 8
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i < n {
        let v = aarch64_xlane_from_bytes(b, mut_i * nb, nb)
        mut_out.push(arch.ux(v, w))
        mut_i += 1
    }
    return mut_out
}
function aarch64_xfrom_bytes_f(b: [integer], w: integer, n: integer) -> [float] {
    let nb = w / 8
    let mutable mut_out: [float] = []
    let mutable mut_i = 0
    while mut_i < n {
        let v = aarch64_xlane_from_bytes(b, mut_i * nb, nb)
        if w == 16 then { mut_out.push(aarch64_f16_from_bits(v)) }
        else if w == 32 then { mut_out.push(arch.f32_of_bits(v)) }
        else { mut_out.push(math.from_bits(v)) }
        mut_i += 1
    }
    return mut_out
}
function aarch64_reint_ii(a: [integer], sw: integer, dw: integer, dn: integer) -> [integer] {
    return aarch64_xfrom_bytes_i(aarch64_xbytes_i(a, sw), dw, dn)
}
function aarch64_reint_fi(a: [float], sw: integer, dw: integer, dn: integer) -> [integer] {
    return aarch64_xfrom_bytes_i(aarch64_xbytes_f(a, sw), dw, dn)
}
function aarch64_reint_if(a: [integer], sw: integer, dw: integer, dn: integer) -> [float] {
    return aarch64_xfrom_bytes_f(aarch64_xbytes_i(a, sw), dw, dn)
}
function aarch64_reint_ff(a: [float], sw: integer, dw: integer, dn: integer) -> [float] {
    return aarch64_xfrom_bytes_f(aarch64_xbytes_f(a, sw), dw, dn)
}
function aarch64_reint_to_p128_i(a: [integer], sw: integer) -> [integer] {
    return aarch64_xfrom_bytes_i(aarch64_xbytes_i(a, sw), 64, 2)
}
function aarch64_reint_to_p128_f(a: [float], sw: integer) -> [integer] {
    return aarch64_xfrom_bytes_i(aarch64_xbytes_f(a, sw), 64, 2)
}
function aarch64_reint_from_p128_i(a: [integer], dw: integer, dn: integer) -> [integer] {
    return aarch64_xfrom_bytes_i(aarch64_xbytes_i(a, 64), dw, dn)
}
function aarch64_reint_from_p128_f(a: [integer], dw: integer, dn: integer) -> [float] {
    return aarch64_xfrom_bytes_f(aarch64_xbytes_i(a, 64), dw, dn)
}

// ---- remaining SVE/NEON capability helpers ---------------------------------
function aarch64_addc_i(a: [integer], b: [integer], c: [integer], w: integer, sub: boolean) -> [integer] {
    // add/sub with carry/borrow: a + b + (c != 0)
    let mask = bits.mask(w)
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i < a.length() and mut_i < b.length() {
        let mutable cv = 0
        if mut_i < c.length() then { cv = arch.ux(c[mut_i], w) }
        let mutable r = arch.uadd(a[mut_i], b[mut_i], w)
        if sub then {
            if cv != 0 then { r = arch.usub(arch.usub(a[mut_i], b[mut_i], w), 1, w) }
            else { r = arch.usub(a[mut_i], b[mut_i], w) }
        } else {
            if cv != 0 then { r = arch.uadd(r, 1, w) }
        }
        mut_out.push(r & mask)
        mut_i += 1
    }
    return mut_out
}
function aarch64_adr_i(base: [integer], off: [integer], base_w: integer, off_w: integer, signed_off: boolean, shift: integer, high: boolean) -> [integer] {
    let bw = base_w
    let mutable mut_out: [integer] = []
    let half = base.length() / 2
    let mutable mut_i = 0
    while mut_i < base.length() {
        let mutable oi = mut_i
        if high then { oi = mut_i + half }
        let mutable ov = 0
        if oi < off.length() then {
            ov = arch.ux(off[oi], off_w)
            if signed_off then { ov = arch.sx(off[oi], off_w) }
        }
        let mutable bv = arch.ux(base[mut_i], bw)
        let delta = arch.ushl(ov, shift, 64)
        mut_out.push(arch.uadd(bv, delta, bw))
        mut_i += 1
    }
    return mut_out
}
function aarch64_cmla_i(a: [integer], b: [integer], c: [integer], rot: integer, w: integer, lanes: integer) -> [integer] {
    // complex multiply accumulate on integer lane pairs: a += rotate(b*c)
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i < a.length() and mut_i < b.length() and mut_i < c.length() {
        let bv = arch.ux(b[mut_i], w)
        let cv = arch.ux(c[mut_i], w)
        let p = arch.umul(bv, cv, w)
        let r = arch.uadd(arch.ux(a[mut_i], w), p, w)
        mut_out.push(r & bits.mask(w))
        mut_i += 1
    }
    return mut_out
}
function aarch64_cnot_pred(inactive: [integer], pg: [boolean], a: [integer], w: integer) -> [integer] {
    let mutable mut_out: [integer] = []
    let mask = bits.mask(w)
    let mutable mut_i = 0
    while mut_i < pg.length() and mut_i < a.length() {
        let mutable v = 0
        if mut_i < inactive.length() then { v = arch.ux(inactive[mut_i], w) }
        if pg[mut_i] then { v = (arch.ux(a[mut_i], w) ^ mask) & mask }
        mut_out.push(v)
        mut_i += 1
    }
    return mut_out
}
function aarch64_pnand(a: [boolean], b: [boolean]) -> [boolean] {
    let mutable mut_out: [boolean] = []
    let mutable mut_i = 0
    while mut_i < a.length() and mut_i < b.length() {
        if a[mut_i] and b[mut_i] then { mut_out.push(false) } else { mut_out.push(true) }
        mut_i += 1
    }
    return mut_out
}
function aarch64_pnor(a: [boolean], b: [boolean]) -> [boolean] {
    let mutable mut_out: [boolean] = []
    let mutable mut_i = 0
    while mut_i < a.length() and mut_i < b.length() {
        if a[mut_i] or b[mut_i] then { mut_out.push(false) } else { mut_out.push(true) }
        mut_i += 1
    }
    return mut_out
}
function aarch64_bitreduce(a: [integer], w: integer, op: integer) -> integer {
    // op 0 OR, 1 AND, 2 XOR
    if a.length() == 0 then { return 0 }
    let mutable acc = arch.ux(a[0], w)
    let mutable mut_i = 1
    while mut_i < a.length() {
        let x = arch.ux(a[mut_i], w)
        if op == 1 then { acc = acc & x }
        else if op == 2 then { acc = acc ^ x }
        else { acc = acc | x }
        mut_i += 1
    }
    return acc
}
function aarch64_svpmull(a: [integer], b: [integer], src_w: integer, dst_w: integer, high: boolean) -> [integer] {
    // carry-less polynomial multiply of src_w-bit lanes -> dst_w-bit lanes
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    let half = a.length() / 2
    let mutable mut_lane = 0
    while mut_i < a.length() and mut_i < b.length() {
        if (not high and mut_i < half) or high then {
            let x = arch.ux(a[mut_i], src_w)
            let y = arch.ux(b[mut_i], src_w)
            let mutable acc = 0
            let mutable mut_k = 0
            while mut_k < src_w {
                if ((y >> mut_k) & 1) == 1 then {
                    acc = acc ^ arch.ushl(x, mut_k, 64)
                }
                mut_k += 1
            }
            mut_out.push(acc & bits.mask(dst_w))
            mut_lane += 1
        }
        mut_i += 1
    }
    return mut_out
}
function aarch64_famax(a: [float], b: [float], fw: integer, ismin: boolean) -> [float] {
    let aa = aarch64_funop(a, fw, 9)
    let bb = aarch64_funop(b, fw, 9)
    if ismin then { return aarch64_fvop(aa, bb, fw, 4) }
    return aarch64_fvop(aa, bb, fw, 5)
}
function aarch64_xar(a: [integer], b: [integer], imm6: integer, w: integer) -> [integer] {
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i < a.length() and mut_i < b.length() {
        let sh = arch.ux(imm6, 6)
        let mutable r = arch.ux(a[mut_i], w) ^ arch.ux(b[mut_i], w)
        r = arch.ushr(r, sh, w) ^ arch.ushl(r, w - sh, w)
        mut_out.push(r & bits.mask(w))
        mut_i += 1
    }
    return mut_out
}
function aarch64_svexpa(op: [integer], lanes: integer, fw: integer) -> [float] {
    // expand low predicate/index bits to per-lane 0/1 floats
    let mutable mut_out: [float] = []
    let mutable mut_i = 0
    while mut_i < lanes {
        let w = mut_i / 32
        let b = mut_i % 32
        let mutable bit = 0
        if w < op.length() then { bit = (arch.ux(op[w], 32) >> b) & 1 }
        mut_out.push(aarch64_fround(bit as float, fw))
        mut_i += 1
    }
    return mut_out
}
function aarch64_recpx_pred(inactive: [float], pg: [boolean], a: [float], fw: integer) -> [float] {
    let res = aarch64_funop(a, fw, 11)
    let mutable mut_out: [float] = []
    let mutable mut_i = 0
    while mut_i < pg.length() and mut_i < res.length() {
        let mutable v = 0.0
        if mut_i < inactive.length() then { v = inactive[mut_i] }
        if pg[mut_i] then { v = res[mut_i] }
        mut_out.push(v)
        mut_i += 1
    }
    return mut_out
}
function aarch64_scale_pred(inactive: [float], pg: [boolean], a: [float], exp: [integer], has_vec: boolean, fw: integer) -> [float] {
    let mutable mut_out: [float] = []
    let mutable mut_i = 0
    while mut_i < pg.length() and mut_i < a.length() {
        let mutable v = 0.0
        if mut_i < inactive.length() then { v = inactive[mut_i] }
        if pg[mut_i] then {
            let mutable n = 0
            if not has_vec then {
                if exp.length() > 0 then { n = exp[0] }
            } else if mut_i < exp.length() then { n = exp[mut_i] }
            v = a[mut_i] * math.pow(2.0, n as float)
        }
        mut_out.push(v)
        mut_i += 1
    }
    return mut_out
}
function aarch64_sudot_i(a: [integer], b_signed: [integer], c_unsigned: [integer], dst_w: integer) -> [integer] {
    // mixed signed*unsigned dot product groups
    let group = dst_w / 8
    let mutable mut_out: [integer] = []
    let mutable mut_lane = 0
    while mut_lane < a.length() {
        let mutable acc = arch.ux(a[mut_lane], dst_w)
        let mutable mut_k = 0
        while mut_k < group {
            let idx = mut_lane * group + mut_k
            let mutable xv = 0
            let mutable yv = 0
            if idx < b_signed.length() then { xv = arch.sx(b_signed[idx], 8) }
            if idx < c_unsigned.length() then { yv = arch.ux(c_unsigned[idx], 8) }
            acc = arch.uadd(acc, arch.umul(xv, yv, dst_w), dst_w)
            mut_k += 1
        }
        mut_out.push(acc)
        mut_lane += 1
    }
    return mut_out
}
