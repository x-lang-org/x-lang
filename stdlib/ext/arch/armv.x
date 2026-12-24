// X standard library: Rust core::arch::arm capability layer (module armv)
//
// 32-bit ARM NEON / DSP / saturating intrinsics represented with the same
// vector conventions as arch.x and aarch64.x:
//   * integer vectors are X lane lists of unsigned bit patterns for 8/16/32
//     bits and two's-complement signed 64-bit values for 64-bit lanes;
//   * float vectors are X float lists rounded to IEEE half/single/double;
//   * multi-vector structs (x2/x3/x4) are lists of vectors;
//   * memory is a byte list ([integer] 0..255) plus a byte offset;
//   * Rust const generics are trailing integer parameters.
//
// Functions are prefixed armv_. Shared capability operations are implemented
// once per operation family and reused by the variant table in b_arch_arm.json.

module armv

import aarch64
import arch
import bits
import limits
import math

alias ArmvSY = integer
alias ArmvFloat16x4 = [float]
alias ArmvFloat16x8 = [float]
alias ArmvFloat16x4x2 = [[float]]
alias ArmvFloat16x4x3 = [[float]]
alias ArmvFloat16x4x4 = [[float]]
alias ArmvFloat16x8x2 = [[float]]
alias ArmvFloat16x8x3 = [[float]]
alias ArmvFloat16x8x4 = [[float]]

// ---- scalar / basic helpers ------------------------------------------------
function armv_f16_round(x: float) -> float {
    return aarch64.f16_round(x)
}
function armv_f16_bits(x: float) -> integer {
    return aarch64.f16_bits(x)
}
function armv_f16_from_bits(h: integer) -> float {
    return aarch64.f16_from_bits(h)
}
function armv_ux(v: integer, w: integer) -> integer {
    return arch.ux(v, w)
}
function armv_sx(v: integer, w: integer) -> integer {
    return arch.sx(v, w)
}
function armv_f32(x: float) -> float {
    return arch.f32(x)
}

// ---- integer arithmetic / saturating --------------------------------------
function armv_add_i(a: [integer], b: [integer], w: integer) -> [integer] {
    return arch.k_add_i(a, b, w)
}
function armv_sub_i(a: [integer], b: [integer], w: integer) -> [integer] {
    return arch.k_sub_i(a, b, w)
}
function armv_mul_i(a: [integer], b: [integer], w: integer) -> [integer] {
    return arch.k_mul_i(a, b, w)
}
function armv_mla_i(a: [integer], b: [integer], c: [integer], w: integer) -> [integer] {
    return arch.k_mla_i(a, b, c, w)
}
function armv_mls_i(a: [integer], b: [integer], c: [integer], w: integer) -> [integer] {
    return arch.k_mls_i(a, b, c, w)
}
function armv_abd_i(a: [integer], b: [integer], w: integer, signed: boolean) -> [integer] {
    return arch.k_abd_i(a, b, w, signed)
}
function armv_aba_i(a: [integer], b: [integer], c: [integer], w: integer, signed: boolean) -> [integer] {
    return arch.k_add_i(a, arch.k_abd_i(b, c, w, signed), w)
}
function armv_abs_i(a: [integer], w: integer) -> [integer] {
    return arch.ku_abs_s_i(a, w)
}
function armv_neg_i(a: [integer], w: integer) -> [integer] {
    return arch.ku_neg_i(a, w)
}
function armv_min_i(a: [integer], b: [integer], w: integer, signed: boolean) -> [integer] {
    if signed then { return arch.k_min_s_i(a, b, w) }
    return arch.k_min_u_i(a, b, w)
}
function armv_max_i(a: [integer], b: [integer], w: integer, signed: boolean) -> [integer] {
    if signed then { return arch.k_max_s_i(a, b, w) }
    return arch.k_max_u_i(a, b, w)
}
function armv_qadd_i(a: [integer], b: [integer], w: integer, signed: boolean) -> [integer] {
    if signed then { return arch.k_qadd_s_i(a, b, w) }
    return arch.k_qadd_u_i(a, b, w)
}
function armv_qsub_i(a: [integer], b: [integer], w: integer, signed: boolean) -> [integer] {
    if signed then { return arch.k_qsub_s_i(a, b, w) }
    return arch.k_qsub_u_i(a, b, w)
}
function armv_hadd_i(a: [integer], b: [integer], w: integer, signed: boolean) -> [integer] {
    return arch.k_hadd_i(a, b, w, signed)
}
function armv_rhadd_i(a: [integer], b: [integer], w: integer, signed: boolean) -> [integer] {
    return arch.k_rhadd_i(a, b, w, signed)
}
function armv_hsub_i(a: [integer], b: [integer], w: integer, signed: boolean) -> [integer] {
    return aarch64.ihsub(a, b, w, signed)
}
function armv_qabs_i(a: [integer], w: integer) -> [integer] {
    return aarch64.qabs(a, w)
}
function armv_qneg_i(a: [integer], w: integer) -> [integer] {
    return aarch64.qneg(a, w)
}

// ---- shifts ---------------------------------------------------------------
function armv_shl_n(a: [integer], n: integer, w: integer) -> [integer] {
    return arch.w_shl_i(a, n, w)
}
function armv_shr_n(a: [integer], n: integer, w: integer, signed: boolean) -> [integer] {
    if signed then { return arch.w_sar_i(a, n, w) }
    return arch.w_shr_i(a, n, w)
}
function armv_rshr_n(a: [integer], n: integer, w: integer, signed: boolean) -> [integer] {
    return arch.k_rshr_i(a, n, w, signed)
}
function armv_shl_v(a: [integer], counts: [integer], w: integer, signed_a: boolean) -> [integer] {
    return arch.k_vshl_i(a, counts, w, signed_a)
}
function armv_shl_q(a: [integer], counts: [integer], w: integer, signed_a: boolean, sat: boolean, rounding: boolean) -> [integer] {
    // aarch64.ivshl_round handles saturating/rounding variable and immediate shifts
    if sat then {
        return aarch64.ivshl_round(a, counts, w, signed_a, true, rounding)
    }
    return aarch64.ivshl_round(a, counts, w, signed_a, false, rounding)
}
function armv_shl_n_q(a: [integer], n: integer, w: integer, signed_a: boolean, sat: boolean, rounding: boolean, unsigned_dst: boolean) -> [integer] {
    let mutable mut_counts = arch.splat_i(n, a.length())
    if unsigned_dst and not sat then {
        // vqshlu: saturating left shift to unsigned from signed input
        return aarch64.ivshl_round(a, mut_counts, w, true, true, false)
    }
    return aarch64.ivshl_round(a, mut_counts, w, signed_a, sat, rounding)
}
function armv_shrn(a: [integer], n: integer, sw: integer, dw: integer, signed: boolean, rounding: boolean, high: boolean) -> [integer] {
    return aarch64.ishrn(a, n, sw, dw, signed, rounding, high)
}
function armv_qshrn(a: [integer], n: integer, sw: integer, dw: integer, signed: boolean, rounding: boolean, unsigned_dst: boolean, high: boolean) -> [integer] {
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i < a.length() {
        let x = a[mut_i]
        let mutable v = 0
        if rounding then { v = arch.e_rshr(x, n, sw, signed) }
        else if signed then { v = arch.sar(x, n, sw) }
        else { v = arch.ushr(x, n, sw) }
        if signed then { v = arch.sx(v, sw) } else { v = arch.ux(v, sw) }
        if unsigned_dst then { mut_out.push(arch.sat_u(v, dw)) }
        else { mut_out.push(arch.sat_s(v, dw)) }
        mut_i += 1
    }
    return mut_out
}
function armv_shl_insert(a: [integer], b: [integer], n: integer, w: integer, left: boolean) -> [integer] {
    return aarch64.ishift_insert(a, b, n, w, left)
}
function armv_sra_n(a: [integer], b: [integer], n: integer, w: integer, signed: boolean, rounding: boolean) -> [integer] {
    return arch.k_sra_n_i(a, b, n, w, signed, rounding)
}

// ---- widening / narrowing --------------------------------------------------
function armv_widen_i(a: [integer], sw: integer, dw: integer, signed: boolean) -> [integer] {
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i < a.length() {
        let raw = a[mut_i]
        let mutable v = arch.ux(raw, sw)
        if signed then { v = arch.sx(raw, sw) }
        mut_out.push(v & bits.mask(dw))
        mut_i += 1
    }
    return mut_out
}
function armv_widen_high_i(a: [integer], sw: integer, dw: integer, signed: boolean, high: boolean) -> [integer] {
    let half = a.length() / 2
    let mutable start = 0
    if high then { start = half }
    let mutable mut_sub: [integer] = []
    let mutable mut_i = 0
    while mut_i < half and start + mut_i < a.length() {
        mut_sub.push(a[start + mut_i])
        mut_i += 1
    }
    return armv_widen_i(mut_sub, sw, dw, signed)
}
function armv_narrow_i(a: [integer], sw: integer, dw: integer, high: boolean) -> [integer] {
    // truncate lanes to low dw bits; vmovn takes low half of 2N source
    let half = a.length() / 2
    let mutable start = 0
    if high then { start = half }
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i < half and start + mut_i < a.length() {
        mut_out.push(arch.ux(a[start + mut_i], dw))
        mut_i += 1
    }
    return mut_out
}
function armv_qmovn_i(a: [integer], sw: integer, dw: integer, signed_src: boolean, unsigned_dst: boolean) -> [integer] {
    return arch.k_qmovn_i(a, sw, dw, signed_src, unsigned_dst)
}
function armv_qmovn_high_i(a_hi: [integer], b: [integer], sw: integer, dw: integer, signed_src: boolean, unsigned_dst: boolean) -> [integer] {
    let lo = arch.k_qmovn_i(b, sw, dw, signed_src, unsigned_dst)
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i < a_hi.length() {
        mut_out.push(a_hi[mut_i])
        mut_i += 1
    }
    let mutable mut_j = 0
    while mut_j < lo.length() {
        mut_out.push(lo[mut_j])
        mut_j += 1
    }
    return mut_out
}
function armv_addl_i(a: [integer], b: [integer], sw: integer, dw: integer, signed: boolean, high_a: boolean, high_b: boolean) -> [integer] {
    let av = armv_widen_high_i(a, sw, dw, signed, high_a)
    let bv = armv_widen_high_i(b, sw, dw, signed, high_b)
    return arch.k_add_i(av, bv, dw)
}
function armv_subl_i(a: [integer], b: [integer], sw: integer, dw: integer, signed: boolean, high_a: boolean, high_b: boolean) -> [integer] {
    let av = armv_widen_high_i(a, sw, dw, signed, high_a)
    let bv = armv_widen_high_i(b, sw, dw, signed, high_b)
    return arch.k_sub_i(av, bv, dw)
}
function armv_addw_i(a: [integer], b: [integer], sw: integer, dw: integer, signed: boolean, high_b: boolean) -> [integer] {
    let bv = armv_widen_high_i(b, sw, dw, signed, high_b)
    return arch.k_add_i(a, bv, dw)
}
function armv_subw_i(a: [integer], b: [integer], sw: integer, dw: integer, signed: boolean, high_b: boolean) -> [integer] {
    let bv = armv_widen_high_i(b, sw, dw, signed, high_b)
    return arch.k_sub_i(a, bv, dw)
}
function armv_mull_i(a: [integer], b: [integer], sw: integer, dw: integer, signed: boolean, high_a: boolean, high_b: boolean) -> [integer] {
    let av = armv_widen_high_i(a, sw, dw, signed, high_a)
    let bv = armv_widen_high_i(b, sw, dw, signed, high_b)
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i < av.length() and mut_i < bv.length() {
        let mutable xv = arch.ux(av[mut_i], dw)
        let mutable yv = arch.ux(bv[mut_i], dw)
        if signed then {
            xv = arch.sx(av[mut_i], dw)
            yv = arch.sx(bv[mut_i], dw)
        }
        mut_out.push((xv * yv) & bits.mask(dw))
        mut_i += 1
    }
    return mut_out
}
function armv_mlal_i(a: [integer], b: [integer], c: [integer], sw: integer, dw: integer, signed: boolean, high_b: boolean, high_c: boolean, subtract: boolean) -> [integer] {
    let p = armv_mull_i(b, c, sw, dw, signed, high_b, high_c)
    if subtract then { return arch.k_sub_i(a, p, dw) }
    return arch.k_add_i(a, p, dw)
}
function armv_addhn_i(a: [integer], b: [integer], sw: integer, dw: integer, signed: boolean, rounding: boolean, high_a: boolean, high_b: boolean) -> [integer] {
    return aarch64.iaddhn(a, b, sw, dw, signed, rounding, high_a, high_b)
}
function armv_subhn_i(a: [integer], b: [integer], sw: integer, dw: integer, signed: boolean, rounding: boolean, high_a: boolean, high_b: boolean) -> [integer] {
    return aarch64.isubhn(a, b, sw, dw, signed, rounding, high_a, high_b)
}
function armv_narrow_high_i(a_hi: [integer], b: [integer], sw: integer, dw: integer, signed: boolean) -> [integer] {
    return aarch64.inarrow_high(a_hi, b, sw, dw, signed)
}

// ---- pairwise / reductions ------------------------------------------------
function armv_padd_i(a: [integer], b: [integer], w: integer) -> [integer] {
    return arch.k_padd_i(a, b, w)
}
function armv_paddl_i(a: [integer], sw: integer, dw: integer, signed: boolean) -> [integer] {
    return arch.w_extadd_pairwise_i(a, sw, dw, signed)
}
function armv_padal_i(a: [integer], b: [integer], sw: integer, dw: integer, signed: boolean) -> [integer] {
    return arch.k_add_i(a, arch.w_extadd_pairwise_i(b, sw, dw, signed), dw)
}
function armv_pmax_i(a: [integer], b: [integer], w: integer, signed: boolean) -> [integer] {
    return arch.k_pmax_i(a, b, w, signed)
}
function armv_pmin_i(a: [integer], b: [integer], w: integer, signed: boolean) -> [integer] {
    return arch.k_pmin_i(a, b, w, signed)
}

// ---- bit counting / class --------------------------------------------------
function armv_clz_i(a: [integer], w: integer) -> [integer] {
    return aarch64.clz(a, w)
}
function armv_cls_i(a: [integer], w: integer, signed: boolean) -> [integer] {
    return aarch64.cls(a, w, signed)
}
function armv_cnt_i(a: [integer], w: integer) -> [integer] {
    return aarch64.cnt(a, w)
}
function armv_rbit_i(a: [integer], w: integer) -> [integer] {
    return aarch64.vrbit_i(a, w)
}

// ---- float arithmetic ------------------------------------------------------
function armv_fvop(a: [float], b: [float], fw: integer, op: integer) -> [float] {
    return aarch64.fvop(a, b, fw, op)
}
function armv_funop(a: [float], fw: integer, op: integer) -> [float] {
    return aarch64.funop(a, fw, op)
}
function armv_f3op(a: [float], b: [float], c: [float], fw: integer, op: integer) -> [float] {
    return aarch64.f3op(a, b, c, fw, op)
}
function armv_frint(a: [float], fw: integer, mode: integer) -> [float] {
    return aarch64.frint(a, fw, mode)
}
function armv_frecpe(a: [float], fw: integer) -> [float] {
    return aarch64.funop(a, fw, 11)
}
function armv_frsqrte(a: [float], fw: integer) -> [float] {
    return aarch64.funop(a, fw, 12)
}
function armv_frecps(a: [float], b: [float], fw: integer) -> [float] {
    return aarch64.frecps(a, b, fw)
}
function armv_frsqrts(a: [float], b: [float], fw: integer) -> [float] {
    return aarch64.frsqrts(a, b, fw)
}
function armv_f2scalar(a: float, b: float, fw: integer, op: integer) -> float {
    // scalar b/h variants (vabsh, vaddh, ...)
    return aarch64.fbinop(a, b, fw, op)
}
function armv_fun_scalar(a: float, fw: integer, op: integer) -> float {
    if op == 9 then { return aarch64.fround(math.abs(a), fw) }
    if op == 10 then { return aarch64.fround(-a, fw) }
    if op == 8 then { return aarch64.fround(math.sqrt(a), fw) }
    return aarch64.fround(a, fw)
}

// ---- comparisons / select / bitwise ---------------------------------------
function armv_cmp_i(a: [integer], b: [integer], w: integer, signed: boolean, kind: integer) -> [integer] {
    // kind 0 eq,1 ge,2 gt,3 le,4 lt,5 ne,6 tst
    if kind == 6 then { return arch.k_tst_i(a, b, w) }
    return aarch64.icmp(a, b, w, signed, kind)
}
function armv_cmpz_i(a: [integer], w: integer, signed: boolean, kind: integer) -> [integer] {
    return aarch64.icmpz(a, w, signed, kind)
}
function armv_cmp_f(a: [float], b: [float], w: integer, code: integer) -> [integer] {
    return aarch64.icmp_f(a, b, w, code)
}
function armv_abscmp_f(a: [float], b: [float], w: integer, code: integer) -> [integer] {
    let aa = aarch64.funop(a, 32, 9)
    let bb = aarch64.funop(b, 32, 9)
    // adjust fw for f16/f64 based on profile: caller passes lane width w
    let aaa = aarch64.funop(a, w, 9)
    let bbb = aarch64.funop(b, w, 9)
    return aarch64.icmp_f(aaa, bbb, w, code)
}
function armv_tst_i(a: [integer], b: [integer], w: integer) -> [integer] {
    return arch.k_tst_i(a, b, w)
}
function armv_and_i(a: [integer], b: [integer], w: integer) -> [integer] {
    return arch.k_and_i(a, b, w)
}
function armv_orr_i(a: [integer], b: [integer], w: integer) -> [integer] {
    return arch.k_or_i(a, b, w)
}
function armv_eor_i(a: [integer], b: [integer], w: integer) -> [integer] {
    return arch.k_xor_i(a, b, w)
}
function armv_bic_i(a: [integer], b: [integer], w: integer) -> [integer] {
    return arch.k_vbic_i(a, b, w)
}
function armv_orn_i(a: [integer], b: [integer], w: integer) -> [integer] {
    return arch.k_vorn_i(a, b, w)
}
function armv_mvn_i(a: [integer], w: integer) -> [integer] {
    return aarch64.vmvn_i(a, w)
}
function armv_bsl_i(mask: [integer], b: [integer], c: [integer], w: integer) -> [integer] {
    return arch.k_bsl_i(mask, b, c, w)
}
function armv_bsl_f(mask: [integer], b: [float], c: [float], fw: integer) -> [float] {
    return aarch64.vbsl_f(mask, b, c, fw)
}

// ---- lanes / splat / permutes ---------------------------------------------
function armv_dup_i(v: integer, n: integer, w: integer) -> [integer] {
    return arch.splat_i(arch.ux(v, w), n)
}
function armv_dup_f(v: float, n: integer, fw: integer) -> [float] {
    return arch.splat_f(aarch64.fround(v, fw), n)
}
function armv_dup_lane_i(a: [integer], lane: integer, n: integer, w: integer) -> [integer] {
    return arch.splat_i(arch.ux(a[lane], w), n)
}
function armv_dup_lane_f(a: [float], lane: integer, n: integer, fw: integer) -> [float] {
    return arch.splat_f(aarch64.fround(a[lane], fw), n)
}
function armv_get_lane_i(a: [integer], lane: integer, w: integer) -> integer {
    return arch.ux(a[lane], w)
}
function armv_get_lane_f(a: [float], lane: integer) -> float {
    return a[lane]
}
function armv_set_lane_i(v: integer, a: [integer], lane: integer, w: integer) -> [integer] {
    return arch.k_insert_i(a, v, lane, w)
}
function armv_set_lane_f(v: float, a: [float], lane: integer, fw: integer) -> [float] {
    let mutable mut_out: [float] = []
    let mutable mut_i = 0
    while mut_i < a.length() {
        if mut_i == lane then { mut_out.push(aarch64.fround(v, fw)) }
        else { mut_out.push(a[mut_i]) }
        mut_i += 1
    }
    return mut_out
}
function armv_half_i(a: [integer], high: boolean, w: integer) -> [integer] {
    return arch.w_half_i(a, high, w)
}
function armv_half_f(a: [float], high: boolean) -> [float] {
    return arch.w_half_f(a, high)
}
function armv_combine_i(a: [integer], b: [integer], w: integer) -> [integer] {
    return arch.w_concat_i(a, b, w)
}
function armv_combine_f(a: [float], b: [float]) -> [float] {
    return arch.w_concat_f(a, b)
}
function armv_create_i(scalar: integer, w: integer, n: integer) -> [integer] {
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i < n {
        mut_out.push(arch.ushr(scalar, mut_i * w, 64) & bits.mask(w))
        mut_i += 1
    }
    return mut_out
}
function armv_create_f(scalar: integer, fw: integer, n: integer) -> [float] {
    let mutable mut_out: [float] = []
    let mutable mut_i = 0
    while mut_i < n {
        let raw = arch.ushr(scalar, mut_i * fw, 64)
        if fw == 16 then { mut_out.push(aarch64.f16_from_bits(raw)) }
        else if fw == 32 then { mut_out.push(arch.f32_of_bits(raw)) }
        else { mut_out.push(math.from_bits(raw)) }
        mut_i += 1
    }
    return mut_out
}
function armv_ext_i(a: [integer], b: [integer], n: integer, w: integer) -> [integer] {
    return arch.w_vext_i(a, b, n, w)
}
function armv_ext_f(a: [float], b: [float], n: integer) -> [float] {
    return arch.w_vext_f(a, b, n, a.length())
}
function armv_rev_i(a: [integer], w: integer, group: integer) -> [integer] {
    return arch.w_rev_groups_i(a, w, group)
}
function armv_rev_f(a: [float], fw: integer, group: integer) -> [float] {
    // reverse groups of `group` float lanes (rev16/32/64)
    let mutable mut_out: [float] = []
    let lanes = a.length()
    let g = group
    let mutable base = 0
    while base < lanes {
        let mutable k = 0
        while k < g and base + k < lanes {
            let src = base + (g - 1 - k)
            if src < lanes and src >= 0 then { mut_out.push(a[src]) } else { mut_out.push(0.0) }
            k += 1
        }
        base += g
    }
    return mut_out
}
function armv_zip_i(a: [integer], b: [integer], w: integer, pick: integer) -> [[integer]] {
    // pick 1 => low halves interleaved, 2 => high halves
    if pick == 1 then { return [aarch64.vzip1_i(a, b, w), aarch64.vzip2_i(a, b, w)] }
    let lo = aarch64.vzip1_i(a, b, w)
    let hi = aarch64.vzip2_i(a, b, w)
    let mutable mut_res: [[integer]] = []
    mut_res.push(lo)
    mut_res.push(hi)
    return mut_res
}
function armv_zip_f(a: [float], b: [float], pick: integer) -> [[float]] {
    let lo = aarch64.vzip1_f(a, b)
    let hi = aarch64.vzip2_f(a, b)
    let mutable mut_res: [[float]] = []
    mut_res.push(lo)
    mut_res.push(hi)
    return mut_res
}
function armv_uzp_i(a: [integer], b: [integer], w: integer) -> [[integer]] {
    let lo = aarch64.vuzp1_i(a, b, w)
    let hi = aarch64.vuzp2_i(a, b, w)
    let mutable mut_res: [[integer]] = []
    mut_res.push(lo)
    mut_res.push(hi)
    return mut_res
}
function armv_uzp_f(a: [float], b: [float]) -> [[float]] {
    let lo = aarch64.vuzp1_f(a, b)
    let hi = aarch64.vuzp2_f(a, b)
    let mutable mut_res: [[float]] = []
    mut_res.push(lo)
    mut_res.push(hi)
    return mut_res
}
function armv_trn_i(a: [integer], b: [integer], w: integer) -> [[integer]] {
    let lo = aarch64.vtrn1_i(a, b, w)
    let hi = aarch64.vtrn2_i(a, b, w)
    let mutable mut_res: [[integer]] = []
    mut_res.push(lo)
    mut_res.push(hi)
    return mut_res
}
function armv_trn_f(a: [float], b: [float]) -> [[float]] {
    let lo = aarch64.vtrn1_f(a, b)
    let hi = aarch64.vtrn2_f(a, b)
    let mutable mut_res: [[float]] = []
    mut_res.push(lo)
    mut_res.push(hi)
    return mut_res
}
function armv_tbl(tables: [integer], idx: [integer], ntab: integer, tbx: boolean) -> [integer] {
    if tbx then {
        return aarch64.vtbx(idx, tables, [], ntab)
    }
    return aarch64.vtbl(tables, idx, ntab)
}

// ---- loads and stores ------------------------------------------------------
function armv_load_i(mem: [integer], offset: integer, n: integer, w: integer) -> [integer] {
    return arch.r2_load_lanes_i(mem, offset, n, w)
}
function armv_load_f(mem: [integer], offset: integer, n: integer, fw: integer) -> [float] {
    let mutable mut_out: [float] = []
    let nb = fw / 8
    let mutable mut_i = 0
    while mut_i < n {
        let raw = arch.r2_mem_read(mem, offset + mut_i * nb, nb)
        if fw == 16 then { mut_out.push(aarch64.f16_from_bits(raw)) }
        else if fw == 32 then { mut_out.push(arch.f32_of_bits(raw)) }
        else { mut_out.push(math.from_bits(raw)) }
        mut_i += 1
    }
    return mut_out
}
function armv_store_i(mutable mem: [integer], offset: integer, a: [integer], w: integer) -> integer {
    return arch.r2_store_lanes_i(mem, offset, a, w)
}
function armv_store_f(mutable mem: [integer], offset: integer, a: [float], fw: integer) -> integer {
    let nb = fw / 8
    let mutable mut_i = 0
    while mut_i < a.length() {
        let mutable bitsv = 0
        if fw == 16 then { bitsv = aarch64.f16_bits(a[mut_i]) }
        else if fw == 32 then { bitsv = arch.f32_bits(a[mut_i]) }
        else { bitsv = math.to_bits(a[mut_i]) }
        arch.r2_mem_write(mem, offset + mut_i * nb, nb, bitsv)
        mut_i += 1
    }
    return mut_i
}
function armv_load_x_i(mem: [integer], offset: integer, n: integer, nvec: integer, w: integer) -> [[integer]] {
    // sequential register list load (vld1_x2/x3/x4)
    let nb = w / 8
    let mutable mut_res: [[integer]] = []
    let mutable mut_v = 0
    while mut_v < nvec {
        let mutable mut_vec: [integer] = []
        let mutable mut_i = 0
        while mut_i < n {
            mut_vec.push(arch.r2_mem_read(mem, offset + (mut_v * n + mut_i) * nb, nb) & bits.mask(w))
            mut_i += 1
        }
        mut_res.push(mut_vec)
        mut_v += 1
    }
    return mut_res
}
function armv_load_x_f(mem: [integer], offset: integer, n: integer, nvec: integer, fw: integer) -> [[float]] {
    let nb = fw / 8
    let mutable mut_res: [[float]] = []
    let mutable mut_v = 0
    while mut_v < nvec {
        let mutable mut_vec: [float] = []
        let mutable mut_i = 0
        while mut_i < n {
            let raw = arch.r2_mem_read(mem, offset + (mut_v * n + mut_i) * nb, nb)
            if fw == 16 then { mut_vec.push(aarch64.f16_from_bits(raw)) }
            else if fw == 32 then { mut_vec.push(arch.f32_of_bits(raw)) }
            else { mut_vec.push(math.from_bits(raw)) }
            mut_i += 1
        }
        mut_res.push(mut_vec)
        mut_v += 1
    }
    return mut_res
}
function armv_store_x_i(mutable mem: [integer], offset: integer, vecs: [[integer]], nvec: integer, w: integer) -> integer {
    let nb = w / 8
    let mutable mut_written = 0
    let mutable mut_v = 0
    while mut_v < nvec and mut_v < vecs.length() {
        let mutable mut_i = 0
        while mut_i < vecs[mut_v].length() {
            arch.r2_mem_write(mem, offset + mut_written * nb, nb, vecs[mut_v][mut_i])
            mut_written += 1
            mut_i += 1
        }
        mut_v += 1
    }
    return mut_written
}
function armv_store_x_f(mutable mem: [integer], offset: integer, vecs: [[float]], nvec: integer, fw: integer) -> integer {
    let nb = fw / 8
    let mutable mut_written = 0
    let mutable mut_v = 0
    while mut_v < nvec and mut_v < vecs.length() {
        let mutable mut_i = 0
        while mut_i < vecs[mut_v].length() {
            let mutable bitsv = 0
            if fw == 16 then { bitsv = aarch64.f16_bits(vecs[mut_v][mut_i]) }
            else if fw == 32 then { bitsv = arch.f32_bits(vecs[mut_v][mut_i]) }
            else { bitsv = math.to_bits(vecs[mut_v][mut_i]) }
            arch.r2_mem_write(mem, offset + mut_written * nb, nb, bitsv)
            mut_written += 1
            mut_i += 1
        }
        mut_v += 1
    }
    return mut_written
}
function armv_load_deint_i(mem: [integer], offset: integer, n: integer, nvec: integer, w: integer) -> [[integer]] {
    let nb = w / 8
    let mutable mut_res: [[integer]] = []
    let mutable mut_v = 0
    while mut_v < nvec {
        let mutable mut_vec: [integer] = []
        let mutable mut_i = 0
        while mut_i < n {
            mut_vec.push(arch.r2_mem_read(mem, offset + (mut_i * nvec + mut_v) * nb, nb) & bits.mask(w))
            mut_i += 1
        }
        mut_res.push(mut_vec)
        mut_v += 1
    }
    return mut_res
}
function armv_load_deint_f(mem: [integer], offset: integer, n: integer, nvec: integer, fw: integer) -> [[float]] {
    let lanes = armv_load_deint_i(mem, offset, n, nvec, fw)
    let mutable mut_res: [[float]] = []
    let mutable mut_v = 0
    while mut_v < nvec {
        let iv = lanes[mut_v]
        let mutable mut_fv: [float] = []
        let mutable mut_i = 0
        while mut_i < iv.length() {
            if fw == 16 then { mut_fv.push(aarch64.f16_from_bits(iv[mut_i])) }
            else if fw == 32 then { mut_fv.push(arch.f32_of_bits(iv[mut_i])) }
            else { mut_fv.push(math.from_bits(iv[mut_i])) }
            mut_i += 1
        }
        mut_res.push(mut_fv)
        mut_v += 1
    }
    return mut_res
}
function armv_store_deint_i(mutable mem: [integer], offset: integer, vecs: [[integer]], nvec: integer, w: integer) -> integer {
    let nb = w / 8
    let mutable mut_written = 0
    if nvec > 0 and vecs.length() > 0 then {
        let lanes = vecs[0].length()
        let mutable mut_i = 0
        while mut_i < lanes {
            let mutable mut_v = 0
            while mut_v < nvec and mut_v < vecs.length() {
                arch.r2_mem_write(mem, offset + (mut_i * nvec + mut_v) * nb, nb, vecs[mut_v][mut_i])
                mut_written += 1
                mut_v += 1
            }
            mut_i += 1
        }
    }
    return mut_written
}
function armv_store_deint_f(mutable mem: [integer], offset: integer, vecs: [[float]], nvec: integer, fw: integer) -> integer {
    let nb = fw / 8
    let mutable mut_written = 0
    if nvec > 0 and vecs.length() > 0 then {
        let lanes = vecs[0].length()
        let mutable mut_i = 0
        while mut_i < lanes {
            let mutable mut_v = 0
            while mut_v < nvec and mut_v < vecs.length() {
                let mutable bitsv = 0
                if fw == 16 then { bitsv = aarch64.f16_bits(vecs[mut_v][mut_i]) }
                else if fw == 32 then { bitsv = arch.f32_bits(vecs[mut_v][mut_i]) }
                else { bitsv = math.to_bits(vecs[mut_v][mut_i]) }
                arch.r2_mem_write(mem, offset + (mut_i * nvec + mut_v) * nb, nb, bitsv)
                mut_written += 1
                mut_v += 1
            }
            mut_i += 1
        }
    }
    return mut_written
}
function armv_load_dup_i(mem: [integer], offset: integer, n: integer, w: integer) -> [integer] {
    let nb = w / 8
    let v = arch.r2_mem_read(mem, offset, nb) & bits.mask(w)
    return arch.splat_i(v, n)
}
function armv_load_dup_f(mem: [integer], offset: integer, n: integer, fw: integer) -> [float] {
    let nb = fw / 8
    let raw = arch.r2_mem_read(mem, offset, nb)
    let mutable fv = 0.0
    if fw == 16 then { fv = aarch64.f16_from_bits(raw) }
    else if fw == 32 then { fv = arch.f32_of_bits(raw) }
    else { fv = math.from_bits(raw) }
    return arch.splat_f(fv, n)
}
function armv_load_lane_i(mem: [integer], offset: integer, src: [integer], lane: integer, w: integer) -> [integer] {
    let nb = w / 8
    let v = arch.r2_mem_read(mem, offset, nb) & bits.mask(w)
    return arch.k_insert_i(src, v, lane, w)
}
function armv_load_lane_f(mem: [integer], offset: integer, src: [float], lane: integer, fw: integer) -> [float] {
    let nb = fw / 8
    let raw = arch.r2_mem_read(mem, offset, nb)
    let mutable mut_out: [float] = []
    let mutable mut_i = 0
    while mut_i < src.length() {
        if mut_i == lane then {
            if fw == 16 then { mut_out.push(aarch64.f16_from_bits(raw)) }
            else if fw == 32 then { mut_out.push(arch.f32_of_bits(raw)) }
            else { mut_out.push(math.from_bits(raw)) }
        } else {
            mut_out.push(src[mut_i])
        }
        mut_i += 1
    }
    return mut_out
}
function armv_store_lane_i(mutable mem: [integer], offset: integer, src: [integer], lane: integer, w: integer) -> integer {
    let nb = w / 8
    if lane < 0 or lane >= src.length() then { return 0 }
    return arch.r2_mem_write(mem, offset, nb, src[lane])
}
function armv_store_lane_f(mutable mem: [integer], offset: integer, src: [float], lane: integer, fw: integer) -> integer {
    let nb = fw / 8
    if lane < 0 or lane >= src.length() then { return 0 }
    let mutable bitsv = 0
    if fw == 16 then { bitsv = aarch64.f16_bits(src[lane]) }
    else if fw == 32 then { bitsv = arch.f32_bits(src[lane]) }
    else { bitsv = math.to_bits(src[lane]) }
    return arch.r2_mem_write(mem, offset, nb, bitsv)
}
function armv_load_lane_multi_i(mem: [integer], offset: integer, src: [[integer]], lane: integer, w: integer) -> [[integer]] {
    // vld2/3/4_lane: load one element per vector register from consecutive memory
    let nb = w / 8
    let mutable mut_res: [[integer]] = []
    let mutable mut_v = 0
    while mut_v < src.length() {
        let raw = arch.r2_mem_read(mem, offset + mut_v * nb, nb) & bits.mask(w)
        let mutable mut_vec = src[mut_v]
        mut_vec = arch.k_insert_i(mut_vec, raw, lane, w)
        mut_res.push(mut_vec)
        mut_v += 1
    }
    return mut_res
}
function armv_store_lane_multi_i(mutable mem: [integer], offset: integer, vecs: [[integer]], lane: integer, w: integer) -> integer {
    let nb = w / 8
    let mutable mut_written = 0
    let mutable mut_v = 0
    while mut_v < vecs.length() {
        if lane >= 0 and lane < vecs[mut_v].length() then {
            arch.r2_mem_write(mem, offset + mut_v * nb, nb, vecs[mut_v][lane])
            mut_written += 1
        }
        mut_v += 1
    }
    return mut_written
}
function armv_p128_load(mem: [integer], offset: integer) -> [integer] {
    return arch.r2_load_lanes_i(mem, offset, 2, 64)
}
function armv_p128_store(mutable mem: [integer], offset: integer, a: [integer]) -> integer {
    return arch.r2_store_lanes_i(mem, offset, a, 64)
}
function armv_p128_add(a: [integer], b: [integer]) -> [integer] {
    return aarch64.veor_i(a, b, 64)
}

// ---- conversions -----------------------------------------------------------
function armv_cvt_f2f(a: [float], sw: integer, dw: integer) -> [float] {
    return aarch64.cvt_f2f(a, sw, dw)
}
function armv_cvt_i2f(a: [integer], sw: integer, dw: integer, signed: boolean) -> [float] {
    return aarch64.i2f(a, sw, dw, signed)
}
function armv_cvt_f2i(a: [float], dw: integer, unsigned: boolean, fw: integer) -> [integer] {
    return aarch64.f2i(a, dw, unsigned, fw, 3)
}
function armv_cvt_fixed_i2f(a: [integer], sw: integer, dw: integer, signed: boolean, frac: integer) -> [float] {
    return aarch64.cvt_fixed_i2f(a, sw, dw, signed, frac)
}
function armv_cvt_fixed_f2i(a: [float], dw: integer, unsigned: boolean, fw: integer, frac: integer) -> [integer] {
    return aarch64.cvt_fixed_f2i(a, dw, unsigned, fw, frac, 3)
}

// ---- dot / matrix / crypto -------------------------------------------------
function armv_dot_i(a: [integer], b: [integer], c: [integer], dw: integer, sa: boolean, sb: boolean) -> [integer] {
    return aarch64.dot_i(a, b, c, 8, dw, sa, sb)
}
function armv_mmla_i(a: [integer], b: [integer], c: [integer]) -> [integer] {
    return aarch64.mmla_i(a, b, c)
}
function armv_sudot_i(a: [integer], b: [integer], c: [integer], dw: integer) -> [integer] {
    return aarch64.sudot_i(a, b, c, dw)
}
function armv_crc32(crc: integer, data: integer, w: integer, castagnoli: boolean) -> integer {
    let mutable poly = 1306128632
    if castagnoli then { poly = 2197175160 }
    return aarch64.crc32_step(crc, data, w, poly)
}
function armv_aes(data: [integer], key: [integer], mode: integer) -> [integer] {
    return aarch64.aesmix_op(data, key, mode)
}
function armv_sha1h(e: integer) -> integer {
    return aarch64.sha1h(e)
}
function armv_sha1_round(abcd: [integer], e: integer, wk: [integer], sel: integer) -> [integer] {
    return aarch64.sha1_round(abcd, e, wk, sel)
}
function armv_sha1_su0(a: [integer], b: [integer]) -> [integer] {
    return aarch64.sha1_su0(a, b)
}
function armv_sha1_su1(a: [integer]) -> [integer] {
    return aarch64.sha1_su1(a)
}
function armv_sha256_round(abcd: [integer], efgh: [integer], wk: [integer], variant: integer) -> [integer] {
    let r = aarch64.sha256h(abcd, efgh, wk, 0)
    if variant == 1 then { return r[1] }
    return r[0]
}
function armv_sha256_su(a: [integer], sel: integer) -> [integer] {
    return aarch64.sha256_su(a, sel)
}

// ---- bit reinterpretation ---------------------------------------------------
function armv_reint_ii(a: [integer], sw: integer, dw: integer, dn: integer) -> [integer] {
    return aarch64.reint_ii(a, sw, dw, dn)
}
function armv_reint_fi(a: [float], sw: integer, dw: integer, dn: integer) -> [integer] {
    return aarch64.reint_fi(a, sw, dw, dn)
}
function armv_reint_if(a: [integer], sw: integer, dw: integer, dn: integer) -> [float] {
    return aarch64.reint_if(a, sw, dw, dn)
}
function armv_reint_ff(a: [float], sw: integer, dw: integer, dn: integer) -> [float] {
    return aarch64.reint_ff(a, sw, dw, dn)
}
function armv_reint_to_p128_i(a: [integer], sw: integer) -> [integer] {
    return aarch64.reint_to_p128_i(a, sw)
}
function armv_reint_to_p128_f(a: [float], sw: integer) -> [integer] {
    return aarch64.reint_to_p128_f(a, sw)
}
function armv_reint_from_p128_i(a: [integer], dw: integer, dn: integer) -> [integer] {
    return aarch64.reint_from_p128_i(a, dw, dn)
}
function armv_reint_from_p128_f(a: [integer], dw: integer, dn: integer) -> [float] {
    return aarch64.reint_from_p128_f(a, dw, dn)
}

// ---- ARM DSP and SIMD32 scalar/small-vector intrinsics ---------------------
function armv_dsp_qadd(a: integer, b: integer) -> integer {
    return arch.sx(arch.sat_s(arch.sx(a, 32) + arch.sx(b, 32), 32), 32)
}
function armv_dsp_qsub(a: integer, b: integer) -> integer {
    return arch.sx(arch.sat_s(arch.sx(a, 32) - arch.sx(b, 32), 32), 32)
}
function armv_dsp_qdbl(a: integer) -> integer {
    return arch.sx(arch.sat_s(arch.sx(a, 32) + arch.sx(a, 32), 32), 32)
}
function armv_dsp_qadd16(a: [integer], b: [integer], halfword: boolean, sub: boolean, exchange: boolean) -> [integer] {
    // 2 lanes of 16-bit signed saturating add/sub; exchange swaps halves of b
    let a0 = arch.sx(a[0], 16)
    let a1 = arch.sx(a[1], 16)
    let mutable b0 = arch.sx(b[0], 16)
    let mutable b1 = arch.sx(b[1], 16)
    if exchange then {
        let t = b0
        b0 = b1
        b1 = t
    }
    let mutable mut_out: [integer] = []
    if sub then {
        mut_out.push(arch.sat_s(a0 - b0, 16))
        mut_out.push(arch.sat_s(a1 - b1, 16))
    } else {
        mut_out.push(arch.sat_s(a0 + b0, 16))
        mut_out.push(arch.sat_s(a1 + b1, 16))
    }
    return mut_out
}
function armv_dsp_qadd8(a: [integer], b: [integer], sub: boolean) -> [integer] {
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i < 4 and mut_i < a.length() and mut_i < b.length() {
        let x = arch.sx(a[mut_i], 8)
        let y = arch.sx(b[mut_i], 8)
        if sub then { mut_out.push(arch.sat_s(x - y, 8)) }
        else { mut_out.push(arch.sat_s(x + y, 8)) }
        mut_i += 1
    }
    return mut_out
}
function armv_dsp_sadd16(a: [integer], b: [integer], halfword: boolean, sub: boolean, exchange: boolean, round: boolean) -> [integer] {
    let a0 = arch.sx(a[0], 16)
    let a1 = arch.sx(a[1], 16)
    let mutable b0 = arch.sx(b[0], 16)
    let mutable b1 = arch.sx(b[1], 16)
    if exchange then {
        let t = b0
        b0 = b1
        b1 = t
    }
    let mutable mut_out: [integer] = []
    if sub then {
        if round then {
            mut_out.push(((a0 - b0 + 32768) >> 16) & 65535)
            mut_out.push(((a1 - b1 + 32768) >> 16) & 65535)
        } else {
            mut_out.push(((a0 - b0) >> 1) & 65535)
            mut_out.push(((a1 - b1) >> 1) & 65535)
        }
    } else {
        if round then {
            mut_out.push(((a0 + b0 + 32768) >> 16) & 65535)
            mut_out.push(((a1 + b1 + 32768) >> 16) & 65535)
        } else {
            mut_out.push(((a0 + b0) >> 1) & 65535)
            mut_out.push(((a1 + b1) >> 1) & 65535)
        }
    }
    return mut_out
}
function armv_dsp_sadd8(a: [integer], b: [integer], sub: boolean) -> [integer] {
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i < 4 and mut_i < a.length() and mut_i < b.length() {
        let x = arch.sx(a[mut_i], 8)
        let y = arch.sx(b[mut_i], 8)
        let mutable r = ((x + y) >> 1) & 255
        if sub then { r = ((x - y) >> 1) & 255 }
        mut_out.push(r)
        mut_i += 1
    }
    return mut_out
}
function armv_dsp_sel(a: [integer], b: [integer]) -> [integer] {
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i < a.length() and mut_i < b.length() {
        let x = arch.ux(a[mut_i], 8)
        let y = arch.ux(b[mut_i], 8)
        let mutable r = 0
        let mutable k = 0
        while k < 8 {
            let bit = k % 2
            if ((x >> k) & 1) == 0 then {
                if ((y >> k) & 1) == 1 then { r = r | (1 << k) }
            } else {
                r = r | (1 << k)
            }
            k += 1
        }
        mut_out.push(r & 255)
        mut_i += 1
    }
    return mut_out
}
function armv_dsp_smul(a: integer, b: integer, mode: integer) -> integer {
    // mode: 0=bb 1=bt 2=tb 3=tt, 4=wb 5=wt
    let mutable x = 0
    let mutable y = 0
    if mode == 0 then { x = arch.sx(a, 16); y = arch.sx(b, 16) }
    else if mode == 1 then { x = arch.sx(a, 16); y = arch.sx(arch.ushr(b, 16, 32), 16) }
    else if mode == 2 then { x = arch.sx(arch.ushr(a, 16, 32), 16); y = arch.sx(b, 16) }
    else if mode == 3 then { x = arch.sx(arch.ushr(a, 16, 32), 16); y = arch.sx(arch.ushr(b, 16, 32), 16) }
    else if mode == 4 then { x = arch.sx(a, 32); y = arch.sx(b, 16) }
    else { x = arch.sx(a, 32); y = arch.sx(arch.ushr(b, 16, 32), 16) }
    let mutable p = x * y
    if mode >= 4 then { p = (p >> 16) & 4294967295 }
    return p & 4294967295
}
function armv_dsp_smla(a: integer, b: integer, c: integer, mode: integer) -> integer {
    let acc = arch.sx(c, 32)
    let p = arch.sx(armv_dsp_smul(a, b, mode), 32)
    return (acc + p) & 4294967295
}
function armv_dsp_smuad(a: [integer], b: [integer], mode: integer) -> integer {
    // dual multiply add: low/high 16-bit products summed; mode 0 normal, 1 exchange
    let a0 = arch.sx(a[0], 16)
    let a1 = arch.sx(a[1], 16)
    let mutable b0 = arch.sx(b[0], 16)
    let mutable b1 = arch.sx(b[1], 16)
    if mode == 1 then {
        let t = b0
        b0 = b1
        b1 = t
    }
    return (a0 * b0 + a1 * b1) & 4294967295
}
function armv_dsp_smusd(a: [integer], b: [integer], mode: integer, acc: integer, accumulate: boolean) -> integer {
    let a0 = arch.sx(a[0], 16)
    let a1 = arch.sx(a[1], 16)
    let mutable b0 = arch.sx(b[0], 16)
    let mutable b1 = arch.sx(b[1], 16)
    if mode == 1 then {
        let t = b0
        b0 = b1
        b1 = t
    }
    let mutable r = a0 * b0 - a1 * b1
    if accumulate then { r = r + arch.sx(acc, 32) }
    return r & 4294967295
}
function armv_dsp_usad8(a: [integer], b: [integer], acc: integer, accumulate: boolean) -> integer {
    let mutable sum = 0
    if accumulate then { sum = arch.ux(acc, 32) }
    let mutable mut_i = 0
    while mut_i < 4 and mut_i < a.length() and mut_i < b.length() {
        let x = arch.ux(a[mut_i], 8)
        let y = arch.ux(b[mut_i], 8)
        let mutable d = x - y
        if d < 0 then { d = -d }
        sum = sum + d
        mut_i += 1
    }
    return sum & 4294967295
}
function armv_dsp_usub8(a: [integer], b: [integer]) -> [integer] {
    let mutable mut_out: [integer] = []
    let mutable mut_i = 0
    while mut_i < 4 and mut_i < a.length() and mut_i < b.length() {
        let x = arch.ux(a[mut_i], 8)
        let y = arch.ux(b[mut_i], 8)
        if x > y then { mut_out.push((x - y) & 255) } else { mut_out.push(0) }
        mut_i += 1
    }
    return mut_out
}
function armv_dsp_ssat(x: integer, width: integer, unsigned: boolean) -> integer {
    let sx = arch.sx(x, 32)
    if unsigned then {
        if sx < 0 then { return 0 }
        return arch.sat_u(sx, width)
    }
    return arch.sat_s(sx, width)
}
