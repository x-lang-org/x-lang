import x86half
import int128
import math
import testing

function eq_i(actual: [integer], expected: [integer]) {
    if actual.length() != expected.length() then {
        _runtime_fail("integer lane length mismatch: expected {string(expected)}, got {string(actual)}")
    }
    let mutable i = 0
    while i < actual.length() {
        if actual[i] != expected[i] then {
            _runtime_fail("integer lane mismatch at {string(i)}: expected {string(expected)}, got {string(actual)}")
        }
        i += 1
    }
}

function eq_f(actual: [float], expected: [float], tol: float) {
    if actual.length() != expected.length() then {
        _runtime_fail("float lane length mismatch: expected {string(expected)}, got {string(actual)}")
    }
    let mutable i = 0
    while i < actual.length() {
        let d = math.abs(actual[i] - expected[i])
        if d > tol then {
            _runtime_fail("float lane mismatch at {string(i)}: expected {string(expected)}, got {string(actual)}")
        }
        i += 1
    }
}

function hb(x: float) -> integer {
    return x86half.f2h_bits(x, 0)
}

function bb(x: float) -> integer {
    return x86half.f32_to_bf16_bits(x, 0)
}

function h1(x: integer) -> [integer] {
    return [x, 0, 0, 0, 0, 0, 0, 0]
}

function main() {
    // ---------- scalar binary16 ----------
    testing.equal(x86half.f2h_bits(1.0, 0), 15360)
    testing.equal(x86half.f2h_bits(0.5, 0), 14336)
    testing.equal(x86half.f2h_bits(-2.0, 0), 49152)
    testing.equal(x86half.f2h_bits(65504.0, 0), 31743)
    testing.equal(x86half.f2h_bits(65536.0, 0), 31744)
    testing.equal(x86half.f2h_bits(5.960464477539063e-08, 0), 1)
    testing.equal(x86half.h2f(15360), 1.0)
    testing.equal(x86half.h2f(31744), math.inf(0))
    // directed rounding: 1 + 2^-11 is exactly halfway between 1.0 and next half
    let half_up = 1.0 + 0.00048828125
    testing.equal(x86half.f2h_bits(half_up, 0), 15360)
    testing.equal(x86half.f2h_bits(half_up, 2), 15361)
    testing.equal(x86half.f2h_bits(half_up, 1), 15360)
    testing.equal(x86half.f2h_bits(half_up, 3), 15360)

    // ---------- scalar bfloat16 ----------
    testing.equal(bb(1.0), 16256)
    testing.equal(x86half.bf16_to_f32(16256), 1.0)
    testing.equal(x86half.bf16_to_bits(x86half.bf16_from_bits(0x3f80)), 16256)

    // ---------- packed add/sub/mul/div/min/max ----------
    let one = 15360
    let two = 16384
    let three = 16896
    let four = 17408
    let a = [one, two, three, four, one, two, three, four]
    let b = [four, three, two, one, two, two, one, one]
    eq_i(x86half.mm_add_ph(a, b), [hb(5.0), hb(5.0), hb(5.0), hb(5.0), hb(3.0), hb(4.0), hb(4.0), hb(5.0)])
    eq_i(x86half.mm_sub_ph(a, b), [hb(-3.0), hb(-1.0), hb(1.0), hb(3.0), hb(-1.0), hb(0.0), hb(2.0), hb(3.0)])
    eq_i(x86half.mm_mul_ph(a, b), [hb(4.0), hb(6.0), hb(6.0), hb(4.0), hb(2.0), hb(4.0), hb(3.0), hb(4.0)])
    eq_i(x86half.mm_div_ph(a, b), [hb(0.25), hb(2.0 / 3.0), hb(1.5), hb(4.0), hb(0.5), hb(1.0), hb(3.0), hb(4.0)])
    eq_i(x86half.mm_min_ph(a, b), [one, two, two, one, one, two, one, one])
    eq_i(x86half.mm_max_ph(a, b), [four, three, three, four, two, two, three, four])
    // masked merge / zero-mask
    eq_i(x86half.mm_mask_add_ph([one, one, one, one, one, one, one, one], 0x0f, a, b), [hb(5.0), hb(5.0), hb(5.0), hb(5.0), one, one, one, one])
    eq_i(x86half.mm_maskz_add_ph(0x03, a, b), [hb(5.0), hb(5.0), 0, 0, 0, 0, 0, 0])
    // scalar add and maskz preserves upper lanes of a
    eq_i(x86half.mm_add_sh(a, b), [hb(5.0), two, three, four, one, two, three, four])
    eq_i(x86half.mm_maskz_add_sh(0, a, b), [0, two, three, four, one, two, three, four])
    eq_i(x86half.mm_mask_add_sh([one, one, one, one, one, one, one, one], 0, a, b), [one, two, three, four, one, two, three, four])

    // ---------- FMA variants ----------
    let c = [one, one, one, one, one, one, one, one]
    eq_i(x86half.mm_fmadd_ph(a, b, c), [hb(5.0), hb(7.0), hb(7.0), hb(5.0), hb(3.0), hb(5.0), hb(4.0), hb(5.0)])
    eq_i(x86half.mm_fmsub_ph(a, b, c), [hb(3.0), hb(5.0), hb(5.0), hb(3.0), hb(1.0), hb(3.0), hb(2.0), hb(3.0)])
    eq_i(x86half.mm_fnmadd_ph(a, b, c), [hb(-3.0), hb(-5.0), hb(-5.0), hb(-3.0), hb(-1.0), hb(-3.0), hb(-2.0), hb(-3.0)])
    eq_i(x86half.mm_fnmsub_ph(a, b, c), [hb(-5.0), hb(-7.0), hb(-7.0), hb(-5.0), hb(-3.0), hb(-5.0), hb(-4.0), hb(-5.0)])
    // fmaddsub: even a*b+c, odd a*b-c
    eq_i(x86half.mm_fmaddsub_ph(a, b, c), [hb(5.0), hb(5.0), hb(7.0), hb(3.0), hb(3.0), hb(3.0), hb(4.0), hb(3.0)])
    eq_i(x86half.mm_fmsubadd_ph(a, b, c), [hb(3.0), hb(7.0), hb(5.0), hb(5.0), hb(1.0), hb(5.0), hb(2.0), hb(5.0)])
    eq_i(x86half.mm_mask3_fmadd_ph(a, b, c, 0x01), [hb(5.0), one, one, one, one, one, one, one])
    eq_i(x86half.mm_maskz_fmadd_ph(0x10, a, b, c), [0, 0, 0, 0, hb(3.0), 0, 0, 0])

    // ---------- unary ops ----------
    let sq = [hb(4.0), hb(9.0), hb(16.0), hb(0.25), one, one, one, one]
    eq_i(x86half.mm_sqrt_ph(sq), [two, three, four, hb(0.5), one, one, one, one])
    eq_i(x86half.mm_abs_ph([hb(-3.0), hb(2.0), one, one, one, one, one, one]), [three, two, one, one, one, one, one, one])
    eq_i(x86half.mm_getexp_ph(sq), [two, hb(3.0), four, hb(-2.0), hb(0.0), hb(0.0), hb(0.0), hb(0.0)])
    eq_i(x86half.mm_roundscale_ph([hb(1.5), hb(-1.5), one, one, one, one, one, one], 0), [two, hb(-2.0), one, one, one, one, one, one])
    eq_i(x86half.mm_reduce_ph([hb(1.5), hb(1.5), one, one, one, one, one, one], 0), [hb(-0.5), hb(-0.5), hb(0.0), hb(0.0), hb(0.0), hb(0.0), hb(0.0), hb(0.0)])
    eq_i(x86half.mm_maskz_sqrt_ph(0x01, sq), [two, 0, 0, 0, 0, 0, 0, 0])
    // horizontal reduce
    testing.equal(x86half.mm_reduce_add_ph([one, two, three, four, one, one, one, one]).bits, hb(14.0))
    testing.equal(x86half.mm_reduce_max_ph([one, two, three, four, one, one, one, one]).bits, four)

    // ---------- compare / class ----------
    let cmp_a = [one, two, three, one, one, one, one, one]
    let cmp_b = [two, two, one, four, one, one, one, one]
    testing.equal(x86half.mm_cmp_ph_mask(cmp_a, cmp_b, 1), 0x09)
    testing.equal(x86half.mm_cmp_ph_mask(cmp_a, cmp_b, 0), 0xf2)
    testing.equal(x86half.mm_mask_cmp_ph_mask(0x03, cmp_a, cmp_b, 0), 0x02)
    testing.equal(x86half.mm_cmp_sh_mask(h1(one), h1(two), 1), 1)
    testing.equal(x86half.mm_cmp_sh_mask(h1(two), h1(one), 1), 0)
    testing.equal(x86half.mm_fpclass_ph_mask([0, one, hb(-0.0), one, two, three, four, one], 2), 0x01)
    testing.equal(x86half.mm_fpclass_sh_mask(h1(0), 2), 1)
    testing.equal(x86half.mm_comieq_sh(a, [one, two, three, four, one, two, three, four]), 1)
    testing.equal(x86half.mm_comilt_sh(h1(one), h1(two)), 1)
    testing.equal(x86half.mm_ucomigt_sh(h1(two), h1(one)), 1)

    // ---------- set / blend / permute ----------
    let f1 = x86half.mkf16(one)
    let f2 = x86half.mkf16(two)
    let f3 = x86half.mkf16(three)
    let f4 = x86half.mkf16(four)
    eq_i(x86half.mm_set_ph(f1, f2, f3, f4, f1, f2, f3, f4), [four, three, two, one, four, three, two, one])
    eq_i(x86half.mm_setr_ph(f1, f2, f3, f4, f1, f2, f3, f4), [one, two, three, four, one, two, three, four])
    eq_i(x86half.mm_set1_ph(f2), [two, two, two, two, two, two, two, two])
    eq_i(x86half.mm_setzero_ph(), [0, 0, 0, 0, 0, 0, 0, 0])
    eq_i(x86half.mm_undefined_ph(), [0, 0, 0, 0, 0, 0, 0, 0])
    eq_i(x86half.mm_set_sh(f3), [three, 0, 0, 0, 0, 0, 0, 0])
    eq_i(x86half.mm_mask_blend_ph(0x0f, a, b), [four, three, two, one, one, two, three, four])
    eq_i(x86half.mm_permutexvar_ph([0, 2, 1, 3, 4, 5, 6, 7], a), [one, three, two, four, one, two, three, four])
    eq_i(x86half.mm_permutex2var_ph(a, [0, 1, 2, 3, 8, 9, 10, 11], b), [one, two, three, four, four, three, two, one])
    // move_sh
    eq_i(x86half.mm_move_sh(a, b), [four, two, three, four, one, two, three, four])
    eq_i(x86half.mm_maskz_move_sh(0, a, b), [0, two, three, four, one, two, three, four])

    // ---------- memory load/store ----------
    let mutable mem = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    x86half.mm_store_ph(mem, 0, a)
    eq_i(x86half.mm_load_ph(mem, 0), a)
    let sh_loaded = x86half.mm_load_sh(mem, 0)
    eq_i(sh_loaded, [one, 0, 0, 0, 0, 0, 0, 0])
    x86half.mm_store_ph(mem, 0, [0, 0, 0, 0, 0, 0, 0, 0])
    x86half.mm_store_sh(mem, 0, [two, 0, 0, 0, 0, 0, 0, 0])
    eq_i(x86half.mm_load_sh(mem, 0), [two, 0, 0, 0, 0, 0, 0, 0])
    x86half.mm_store_ph(mem, 0, [two, 0, 0, 0, 0, 0, 0, 0])
    eq_i(x86half.mm_mask_load_sh([one, two, three, four, one, two, three, four], 0, mem, 0), [one, two, three, four, one, two, three, four])
    eq_i(x86half.mm_maskz_load_sh(0, mem, 0), [0, 0, 0, 0, 0, 0, 0, 0])
    eq_i(x86half.mm_maskz_load_sh(1, mem, 0), [two, 0, 0, 0, 0, 0, 0, 0])

    // ---------- conversions ----------
    let hvec = [one, two, three, four, one, two, three, four]
    eq_f(x86half.mm_cvtph_ps(hvec), [1.0, 2.0, 3.0, 4.0], 1.0e-6)
    eq_i(x86half.mm_cvtps_ph([1.0, 2.0, 3.0, 4.0], 0), [one, two, three, four, 0, 0, 0, 0])
    eq_i(x86half.mm_mask_cvtps_ph([hb(9.0), hb(9.0), hb(9.0), hb(9.0), hb(9.0), hb(9.0), hb(9.0), hb(9.0)], 0x01, [1.0, 2.0, 3.0, 4.0], 0),
          [one, hb(9.0), hb(9.0), hb(9.0), hb(9.0), hb(9.0), hb(9.0), hb(9.0)])
    eq_f(x86half.mm_cvtph_pd(hvec), [1.0, 2.0], 1.0e-6)
    eq_i(x86half.mm_cvtpd_ph([1.0, 2.0]), [one, two, 0, 0, 0, 0, 0, 0])
    eq_i(x86half.mm_cvtepi32_ph([1, 2, 3, 4]), [one, two, three, four, 0, 0, 0, 0])
    eq_i(x86half.mm_cvtepu32_ph([1, 2, 3, 4]), [one, two, three, four, 0, 0, 0, 0])
    eq_i(x86half.mm_cvtph_epi32([one, hb(2.5), hb(-3.0), hb(4.0), 0, 0, 0, 0]), [1, 2, 4294967293, 4])
    eq_i(x86half.mm_cvttph_epi32([hb(2.5), hb(-2.5), hb(3.9), hb(-3.9), 0, 0, 0, 0]), [2, 4294967294, 3, 4294967293])
    eq_i(x86half.mm_cvtph_epu32([hb(2.5), hb(3.0), 0, 0, 0, 0, 0, 0]), [2, 3, 0, 0])
    // scalar conversions
    eq_i(x86half.mm_cvtss_sh([one, two, three, four, one, two, three, four], [1.5]), [hb(1.5), two, three, four, one, two, three, four])
    eq_f(x86half.mm_cvtsh_ss([0.0, 2.0, 3.0, 4.0], [hb(2.0), 0, 0, 0, 0, 0, 0, 0]), [2.0, 2.0, 3.0, 4.0], 1.0e-6)
    eq_i(x86half.mm_cvti32_sh([one, two, three, four, one, two, three, four], 7), [hb(7.0), two, three, four, one, two, three, four])
    testing.equal(x86half.mm_cvtsh_i32([hb(-3.0), 0, 0, 0, 0, 0, 0, 0]), -3)
    testing.equal(x86half.mm_cvttsh_i32([hb(3.9), 0, 0, 0, 0, 0, 0, 0]), 3)
    testing.equal(x86half.mm_cvtsh_u32([hb(3.0), 0, 0, 0, 0, 0, 0, 0]), 3)
    testing.equal(x86half.mm_cvtness_sbh(1.0).bits, 16256)
    testing.equal(x86half.mm_cvtsbh_ss(x86half.bf16_from_bits(16256)), 1.0)

    // ---------- complex FP16 ----------
    // a pair = (1+2i), (3+4i); b pair = (5+6i), (0+0i)
    let ca = [one, two, three, four, 0, 0, 0, 0]
    let cb = [hb(5.0), hb(6.0), 0, 0, 0, 0, 0, 0]
    eq_i(x86half.mm_mul_pch(ca, cb), [hb(-7.0), hb(16.0), 0, 0, 0, 0, 0, 0])
    eq_i(x86half.mm_cmul_pch(ca, cb), [hb(17.0), hb(4.0), 0, 0, 0, 0, 0, 0])
    eq_i(x86half.mm_conj_pch(ca), [one, hb(-2.0), three, hb(-4.0), 0, 32768, 0, 32768])
    eq_i(x86half.mm_maskz_conj_pch(0x01, ca), [one, hb(-2.0), 0, 0, 0, 0, 0, 0])
    // fmadd: a*b + c with c=(1+1i)
    let cc = [one, one, 0, 0, 0, 0, 0, 0]
    eq_i(x86half.mm_fmadd_pch(ca, cb, cc), [hb(-6.0), hb(17.0), 0, 0, 0, 0, 0, 0])
    eq_i(x86half.mm_fcmadd_pch(ca, cb, cc), [hb(18.0), hb(5.0), 0, 0, 0, 0, 0, 0])
    // scalar complex preserves upper lanes from a
    eq_i(x86half.mm_mul_sch(ca, cb), [hb(-7.0), hb(16.0), three, four, 0, 0, 0, 0])
    eq_i(x86half.mm_maskz_mul_sch(0, ca, cb), [0, 0, three, four, 0, 0, 0, 0])

    // ---------- bf16 packed ----------
    let bfa = [bb(1.0), bb(2.0), bb(3.0), bb(4.0), bb(1.0), bb(2.0), bb(3.0), bb(4.0)]
    let bfb = [bb(2.0), bb(3.0), bb(4.0), bb(5.0), bb(2.0), bb(3.0), bb(2.0), bb(1.0)]
    eq_f(x86half.mm_dpbf16_ps([0.0, 0.0, 0.0, 0.0], bfa, bfb), [8.0, 32.0, 8.0, 10.0], 1.0e-4)
    eq_f(x86half.mm_maskz_dpbf16_ps(0x05, [10.0, 10.0, 10.0, 10.0], bfa, bfb), [18.0, 0.0, 18.0, 0.0], 1.0e-4)
    eq_i(x86half.mm_cvtne2ps_pbh([1.0, 2.0, 3.0, 4.0], [5.0, 6.0, 7.0, 8.0]),
         [bb(5.0), bb(6.0), bb(7.0), bb(8.0), bb(1.0), bb(2.0), bb(3.0), bb(4.0)])
    eq_i(x86half.mm_cvtneps_pbh([1.0, 2.0, 3.0, 4.0]), [bb(1.0), bb(2.0), bb(3.0), bb(4.0), 0, 0, 0, 0])
    eq_f(x86half.mm_cvtpbh_ps(bfa), [1.0, 2.0, 3.0, 4.0], 1.0e-6)
    let mutable eb = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    let b1 = bb(1.0)
    let b2 = bb(2.0)
    let b3 = bb(3.0)
    let b4 = bb(4.0)
    eb[0] = b1 & 255; eb[1] = (b1 >> 8) & 255
    eb[2] = b2 & 255; eb[3] = (b2 >> 8) & 255
    eb[4] = b3 & 255; eb[5] = (b3 >> 8) & 255
    eb[6] = b4 & 255; eb[7] = (b4 >> 8) & 255
    eq_f(x86half.mm_cvtneebf16_ps(eb, 0), [1.0, 3.0, 0.0, 0.0], 1.0e-6)
    eq_f(x86half.mm_cvtneobf16_ps(eb, 0), [2.0, 4.0, 0.0, 0.0], 1.0e-6)
    eq_f(x86half.mm_bcstnebf16_ps(eb, 0), [1.0, 1.0, 1.0, 1.0], 1.0e-6)

    // ---------- fixupimm ----------
    // b = 2.0 is positive finite token 7; nibble 10 (1.0) at bits 28..31
    let tbl1 = 10 << 28
    let fa = [1.5, 1.5, 1.5, 1.5]
    let fb = [2.0, 2.0, 2.0, 2.0]
    eq_f(x86half.mm_fixupimm_ps(fa, fb, [tbl1, tbl1, tbl1, tbl1], 0), [1.0, 1.0, 1.0, 1.0], 1.0e-6)
    eq_f(x86half.mm_maskz_fixupimm_ps(0x05, fa, fb, [tbl1, tbl1, tbl1, tbl1], 0), [1.0, 0.0, 1.0, 0.0], 1.0e-6)
    // scalar fixup throws away upper lanes of a and keeps upper lanes of b
    eq_f(x86half.mm_fixupimm_ss([1.5, 9.0, 9.0, 9.0], [2.0, 5.0, 6.0, 7.0], [tbl1, 0, 0, 0], 0),
         [1.0, 5.0, 6.0, 7.0], 1.0e-6)

    // ---------- GF(2^8) affine ----------
    let mat = [128, 64, 32, 16, 8, 4, 2, 1, 128, 64, 32, 16, 8, 4, 2, 1]
    let gx = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15]
    eq_i(x86half.mm_gf2p8affine_epi64_epi8(gx, mat, 0), gx)
    let gi = x86half.mm_gf2p8affineinv_epi64_epi8(gx, mat, 0)
    testing.equal(gi[0], 0)
    testing.equal(gi[1], 1)
    testing.equal(gi[2], 141)
    let gmask = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    eq_i(x86half.mm_maskz_gf2p8affine_epi64_epi8(0x0003, gx, mat, 0), [0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])

    // ---------- DBSAD ----------
    let da = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15]
    let db = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16]
    eq_i(x86half.mm_dbsad_epu8(da, db, 4), [4, 8, 4, 0, 28, 28, 44, 44])

    // ---------- PCMPSTR ----------
    let needle = [13, 10, 9, 32, 105, 103, 110, 111, 114, 101, 32, 116, 104, 105, 115, 32]
    let hay = [83, 112, 108, 105, 116, 32, 13, 10, 9, 32, 108, 105, 110, 101, 32, 32]
    let imm_ord = 12
    testing.equal(x86half.mm_cmpestri(needle, 3, hay, 15, imm_ord), 6)
    testing.equal(x86half.mm_cmpestrc(needle, 3, hay, 15, imm_ord), 1)
    testing.equal(x86half.mm_cmpestro(needle, 3, hay, 15, imm_ord), 0)
    testing.equal(x86half.mm_cmpestrs(needle, 3, hay, 15, imm_ord), 1)
    testing.equal(x86half.mm_cmpestrz(needle, 3, hay, 15, imm_ord), 1)
    testing.equal(x86half.mm_cmpestrs(needle, 16, hay, 15, imm_ord), 0)
    let noa = [1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1]
    let nob = [2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2]
    testing.equal(x86half.mm_cmpestra(noa, 16, nob, 16, imm_ord), 1)
    let mmask = x86half.mm_cmpestrm(needle, 3, hay, 15, imm_ord)
    testing.equal(mmask[0], 64)

    // ---------- AES keygen assist / key locker ----------
    eq_i(x86half.mm_aeskeygenassist_si128([0, 0, 0, 0], 1), [0x63636363, 0x63636362, 0x63636363, 0x63636362])
    // FIPS-197 AES-128 vector
    let key = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15]
    let plain = [0x00, 0x11, 0x22, 0x33, 0x44, 0x55, 0x66, 0x77, 0x88, 0x99, 0xaa, 0xbb, 0xcc, 0xdd, 0xee, 0xff]
    let cipher = [0x69, 0xc4, 0xe0, 0xd8, 0x6a, 0x7b, 0x04, 0x30, 0xd8, 0xcd, 0xb7, 0x80, 0x70, 0xb4, 0xc5, 0x5a]
    let mutable hmem = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    let status_enc = x86half.mm_encodekey128_u32(0x12345678, key, hmem, 0)
    testing.equal(status_enc, 0x12345678)
    let mutable outmem = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    let st1 = x86half.mm_aesenc128kl_u8(outmem, 0, plain, hmem, 0)
    testing.equal(st1, 0)
    eq_i(outmem, cipher)
    let mutable decmem = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    let st2 = x86half.mm_aesdec128kl_u8(decmem, 0, outmem, hmem, 0)
    testing.equal(st2, 0)
    eq_i(decmem, plain)
    // invalid handle status
    let mutable badmem = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    testing.equal(x86half.mm_aesenc128kl_u8(badmem, 0, plain, hmem, 1000), 1)

    // ---------- AMX tiles ----------
    let mutable cfg = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    cfg[0] = 1
    // tile 0,1,2: colsb=8, rows=2
    cfg[16] = 8; cfg[18] = 8; cfg[20] = 8
    cfg[48] = 2; cfg[49] = 2; cfg[50] = 2
    x86half.tile_loadconfig(cfg, 0)
    let mut_b = bb(1.0)
    let mut_lo = mut_b & 255
    let mut_hi = (mut_b >> 8) & 255
    let mut_base = [mut_lo, mut_hi, mut_lo, mut_hi, mut_lo, mut_hi, mut_lo, mut_hi,
                    mut_lo, mut_hi, mut_lo, mut_hi, mut_lo, mut_hi, mut_lo, mut_hi]
    x86half.tile_loadd(mut_base, 0, 8, 1)
    x86half.tile_loadd(mut_base, 0, 8, 2)
    x86half.tile_zero(0)
    x86half.tile_dpbf16ps(0, 1, 2)
    let mutable tout = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    x86half.tile_stored(tout, 0, 8, 0)
    // each row has two dwords of 4.0f = 0x40800000 little endian
    eq_i([tout[0], tout[1], tout[2], tout[3], tout[4], tout[5], tout[6], tout[7]],
         [0, 0, 128, 64, 0, 0, 128, 64])
    eq_i([tout[8], tout[9], tout[10], tout[11], tout[12], tout[13], tout[14], tout[15]],
         [0, 0, 128, 64, 0, 0, 128, 64])
    x86half.tile_release()

    // ---------- system / control ----------
    testing.equal(x86half.MM_GET_ROUNDING_MODE(), 0)
    x86half.MM_SET_ROUNDING_MODE(0x4000)
    testing.equal(x86half.MM_GET_ROUNDING_MODE(), 0x4000)
    x86half.MM_SET_ROUNDING_MODE(0)
    testing.equal(x86half.MM_GET_FLUSH_ZERO_MODE(), 0)
    x86half.MM_SET_FLUSH_ZERO_MODE(0x8000)
    testing.equal(x86half.MM_GET_FLUSH_ZERO_MODE(), 0x8000)
    x86half.MM_SET_FLUSH_ZERO_MODE(0)
    testing.equal(x86half.mm_getcsr() & 0x1f80, 0x1f80)
    x86half.mm_setcsr(0x1f80)
    x86half.mm_sfence()
    x86half.mm_lfence()
    x86half.mm_mfence()
    x86half.mm_clflush(cfg, 0)
    x86half.mm_clflushopt(cfg, 0)
    // Real CPUID (never a canned model)
    let cp = x86half._cpuid(0)
    testing.is_true(cp.eax >= 1)
    let (mx, mvendor) = x86half._get_cpuid_max(0)
    testing.equal(mx, cp.eax)
    testing.equal(mvendor, cp.ebx)
    let c1 = x86half._cpuid_count(1, 0)
    let c7 = x86half._cpuid_count(7, 0)
    if cp.eax >= 7 then {
        testing.equal(x86half._cpuid_count(7, 0).eax, c7.eax)
        testing.equal(x86half._cpuid_count(7, 0).edx, c7.edx)
    }
    // XGETBV/XSETBV: xsetbv is privileged; guarded call must not fault.
    let osxsave = ((c1.ecx >> 26) & 1) == 1 and ((c1.ecx >> 27) & 1) == 1
    if osxsave then {
        let xcr0 = x86half.xgetbv(0)
        testing.is_true((xcr0 & 3) == 3)
        if cp.eax >= 13 then {
            let supported = x86half._cpuid_count(13, 0).eax
            testing.is_true((xcr0 & (4294967295 - supported)) == 0)
            x86half.xsetbv(0, 3)
            x86half.xsetbv(0, xcr0 & 4294967295)
            testing.is_true((x86half.xgetbv(0) & 3) == 3)
        }
    } else {
        testing.equal(x86half.xgetbv(0), 7)
    }
    let tsc1 = x86half.w_rdtsc()
    let tsc2 = x86half.w_rdtsc()
    if tsc2 < tsc1 then { _runtime_fail("rdtsc not monotonic") }
    let mutable aux = [0, 0, 0, 0]
    let tsc3 = x86half._rdtscp(aux, 0)
    if tsc3 < tsc1 then { _runtime_fail("rdtscp not monotonic") }
    // RTM: hardware when CPUID enumerates RTM; deterministic status model
    // (software fallback) only when the CPU reports RTM unavailable.
    let rtm = cp.eax >= 7 and ((c7.ebx >> 11) & 1) == 1
    if rtm then {
        let st = x86half.w_xbegin()
        if st == 4294967295 then {
            testing.equal(x86half.w_xtest(), 1)
            x86half.w_xend()
            testing.equal(x86half.w_xtest(), 0)
        }
    } else {
        testing.equal(x86half.w_xbegin(), 4294967295)
        testing.equal(x86half.w_xtest(), 1)
        x86half.w_xend()
        testing.equal(x86half.w_xtest(), 0)
        testing.equal(x86half.w_xbegin(), 4294967295)
        x86half.w_xabort(42)
        let abort_status = x86half.w_xbegin()
        testing.equal(abort_status, 704643073)
        testing.equal(x86half.w_xabort_code(abort_status), 42)
    }
    // RDRAND/RDSEED hardware steps write memory when supported
    let mutable rmem = [0, 0, 0, 0, 0, 0, 0, 0]
    if ((c1.ecx >> 30) & 1) == 1 then {
        testing.equal(x86half.rdrand32_step(rmem, 0), 1)
    }
    if cp.eax >= 7 and ((c7.ebx >> 18) & 1) == 1 then {
        testing.equal(x86half.rdseed16_step(rmem, 4), 1)
    }
    // fxsave / fxrstor / xsave / xrstor
    let mutable smem = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    x86half.w_fxsave(smem, 0)
    x86half.w_fxrstor(smem, 0)
    x86half.xsave(smem, 0, 3)
    x86half.xrstor(smem, 0, 3)
    // real FXSAVE/XSAVE state round-trips the MXCSR control bits
    x86half.mm_setcsr(0x7f80)
    x86half.w_fxsave(smem, 0)
    x86half.mm_setcsr(0x1f80)
    x86half.w_fxrstor(smem, 0)
    testing.equal(x86half.mm_getcsr() & 0x7f80, 0x7f80)
    x86half.mm_setcsr(0x7f80)
    x86half.xsave(smem, 0, 3)
    x86half.mm_setcsr(0x1f80)
    x86half.xrstor(smem, 0, 3)
    testing.equal(x86half.mm_getcsr() & 0x7f80, 0x7f80)
    x86half.mm_setcsr(0x1f80)
    // cmpxchg16b: fail returns current 0; success writes new limbs
    let mutable cmem = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    let old0 = int128.make(0, 0, 0, 0)
    let bad = int128.make(1, 0, 0, 0)
    let newv = int128.make(5, 6, 7, 8)
    let r0 = x86half.w_cmpxchg16b(cmem, 0, bad, newv, 0, 0)
    testing.equal(r0.l0, 0)
    testing.equal(cmem[0], 0)
    let r1 = x86half.w_cmpxchg16b(cmem, 0, old0, newv, 0, 0)
    testing.equal(r1.l0, 0)
    testing.equal(cmem[0], 5)
    testing.equal(cmem[4], 6)
    testing.equal(cmem[8], 7)
    testing.equal(cmem[12], 8)
    // extract / insert si64
    eq_i(x86half.mm_extract_si64([11, 0, 0, 0], [4, 0, 0, 0]), [11, 0, 0, 0])
    eq_i(x86half.mm_insert_si64([0, 0, 0, 0], [2, 0, 4, 0]), [2, 0, 0, 0])

    print("x86half test ok")
}
