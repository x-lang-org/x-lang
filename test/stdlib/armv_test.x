import testing
import armv

function eq_i(actual: [integer], expected: [integer]) {
    testing.equal(actual.length(), expected.length())
    let mutable i = 0
    while i < actual.length() {
        testing.equal(actual[i], expected[i])
        i += 1
    }
}

function eq_f(actual: [float], expected: [float]) {
    testing.equal(actual.length(), expected.length())
    let mutable i = 0
    while i < actual.length() {
        testing.equal(actual[i], expected[i])
        i += 1
    }
}

function main() {
    // integer lane ops and saturating arithmetic
    eq_i(armv.add_i([1, 2, 3], [10, 20, 30], 16), [11, 22, 33])
    eq_i(armv.sub_i([10, 2], [3, 5], 8), [7, 253])
    eq_i(armv.mul_i([3, 4], [5, 6], 32), [15, 24])
    eq_i(armv.qadd_i([250, 1], [10, 2], 8, false), [255, 3])
    eq_i(armv.qsub_i([1], [2], 8, false), [0])
    eq_i(armv.qadd_i([120], [20], 8, true), [127])
    eq_i(armv.abd_i([3, 10], [7, 4], 16, true), [4, 6])
    eq_i(armv.aba_i([5, 5], [1, 9], [4, 4], 16, true), [8, 10])
    eq_i(armv.qabs_i([4294967295, 3], 32), [1, 3])
    eq_i(armv.qneg_i([4294967295, 3], 32), [1, 4294967293])

    // widening / narrowing / saturating narrowing
    eq_i(armv.widen_i([200, 100], 8, 16, false), [200, 100])
    eq_i(armv.mull_i([200, 100], [2, 3], 8, 16, false, false, false), [400])
    eq_i(armv.qmovn_i([200, 50, 300, 1], 16, 8, true, false), [127, 50, 127, 1])
    eq_i(armv.qmovn_i([200, 50, 300, 1], 16, 8, true, true), [200, 50, 255, 1])
    eq_i(armv.narrow_i([256, 257, 258, 259], 16, 8, false), [0, 1])
    eq_i(armv.addhn_i([255, 1, 0, 0], [1, 255, 0, 0], 16, 8, false, false, false, false), [1, 1, 0, 0])
    eq_i(armv.shrn([256, 128, 64, 1], 2, 16, 8, false, false, false), [64, 32, 16, 0])
    eq_i(armv.qshrn([200, 100, 50, 1], 1, 16, 8, true, false, false, false), [100, 50, 25, 0])

    // shifts and inserts
    eq_i(armv.shl_n([1, 2], 3, 16), [8, 16])
    eq_i(armv.shr_n([8, 16], 2, 16, false), [2, 4])
    eq_i(armv.shl_v([1, 2], [3, 1], 32, true), [8, 4])
    eq_i(armv.shl_insert([240, 255], [255, 15], 4, 8, false), [255, 240])
    eq_i(armv.sra_n([1, 1], [8, 16], 2, 16, false, false), [3, 5])

    // bitwise / comparisons
    eq_i(armv.and_i([15, 240], [10, 10], 16), [10, 0])
    eq_i(armv.orr_i([1, 2], [4, 4], 16), [5, 6])
    eq_i(armv.eor_i([15, 15], [10, 5], 16), [5, 10])
    eq_i(armv.bic_i([15, 15], [10, 5], 16), [5, 10])
    eq_i(armv.mvn_i([0, 65535], 16), [65535, 0])
    eq_i(armv.tst_i([1, 2], [1, 1], 8), [255, 0])
    eq_i(armv.cmp_i([1, 2, 3, 4], [1, 0, 3, 5], 16, true, 0), [65535, 0, 65535, 0])
    eq_i(armv.cmp_i([5, 2], [3, 7], 8, true, 2), [255, 0])
    eq_i(armv.cmpz_i([0, 1, 4294967295], 32, true, 2), [0, 4294967295, 0])
    eq_i(armv.bsl_i([15, 0], [170, 170], [85, 85], 8), [90, 85])

    // float ops with binary16 / binary32 rounding
    eq_f(armv.fvop([1.5, 2.0], [0.5, 1.0], 32, 0), [2.0, 3.0])
    eq_f(armv.fvop([1.5, 2.0], [0.5, 1.0], 32, 2), [0.75, 2.0])
    eq_f(armv.funop([4.0, 9.0], 32, 8), [2.0, 3.0])
    eq_f(armv.f3op([1.0, 2.0], [3.0, 4.0], [5.0, 6.0], 32, 0), [16.0, 26.0])
    eq_f(armv.frint([2.5, -2.5, 3.5], 32, 0), [2.0, -2.0, 4.0])
    eq_f(armv.fvop([1.0, 2.0], [0.5, 0.5], 16, 0), [1.5, 2.5])
    eq_f(armv.funop([-1.5, 2.0], 16, 9), [1.5, 2.0])
    testing.equal(armv.f2scalar(1.5, 2.0, 16, 0), 3.5)
    testing.equal(armv.fun_scalar(-2.0, 16, 9), 2.0)

    // conversions
    eq_f(armv.cvt_i2f([1, 2, 3], 32, 32, true), [1.0, 2.0, 3.0])
    eq_i(armv.cvt_f2i([2.5, -2.5, 1.5], 32, false, 32), [2, 4294967294, 1])
    eq_f(armv.cvt_f2f([1.5, 2.25], 32, 64), [1.5, 2.25])
    eq_f(armv.cvt_fixed_i2f([8, 4], 16, 32, true, 2), [2.0, 1.0])
    eq_i(armv.cvt_fixed_f2i([2.0, 1.0], 16, false, 32, 2), [8, 4])

    // lanes / permutations / tables
    testing.equal(armv.get_lane_i([10, 20, 30, 40], 2, 32), 30)
    eq_i(armv.set_lane_i(99, [10, 20, 30, 40], 1, 32), [10, 99, 30, 40])
    eq_i(armv.dup_i(5, 4, 16), [5, 5, 5, 5])
    eq_i(armv.dup_lane_i([1, 2, 3, 4], 2, 4, 16), [3, 3, 3, 3])
    eq_f(armv.dup_f(1.5, 2, 32), [1.5, 1.5])
    eq_i(armv.half_i([1, 2, 3, 4], false, 32), [1, 2])
    eq_i(armv.half_i([1, 2, 3, 4], true, 32), [3, 4])
    eq_i(armv.combine_i([1, 2], [3, 4], 32), [1, 2, 3, 4])
    eq_i(armv.ext_i([1, 2, 3, 4], [5, 6, 7, 8], 2, 32), [3, 4, 5, 6])
    eq_i(armv.rev_i([1, 2, 3, 4, 5, 6, 7, 8], 8, 8), [8, 7, 6, 5, 4, 3, 2, 1])
    eq_i(armv.rev_i([1, 2, 3, 4], 8, 4), [4, 3, 2, 1])
    eq_i(armv.create_i(67305985, 8, 4), [1, 2, 3, 4])
    eq_i(armv.zip_i([1, 2, 3, 4], [5, 6, 7, 8], 16, 1)[0], [1, 5, 2, 6])
    eq_i(armv.uzp_i([1, 2, 3, 4], [5, 6, 7, 8], 16)[0], [1, 5, 3, 7])
    eq_i(armv.trn_i([1, 2, 3, 4], [5, 6, 7, 8], 16)[1], [2, 6, 4, 8])

    // memory load/store
    let mutable mem: [integer] = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    testing.equal(armv.store_i(mem, 0, [1, 2, 3, 4], 32), 4)
    eq_i(armv.load_i(mem, 0, 4, 32), [1, 2, 3, 4])
    eq_i(armv.load_i(mem, 4, 2, 32), [2, 3])
    eq_i(armv.load_lane_i(mem, 4, [7, 8, 9, 10], 1, 32), [7, 2, 9, 10])
    testing.equal(armv.store_i(mem, 0, [1, 2, 3, 4], 32), 4)
    let lx = armv.load_x_i(mem, 0, 2, 2, 32)
    eq_i(lx[0], [1, 2])
    eq_i(lx[1], [3, 4])
    let de = armv.load_deint_i(mem, 0, 2, 2, 32)
    eq_i(de[0], [1, 3])
    eq_i(de[1], [2, 4])
    testing.equal(armv.store_f(mem, 0, [1.5, 2.5], 32), 2)
    eq_f(armv.load_f(mem, 0, 2, 32), [1.5, 2.5])

    // crypto and DSP scalar ops
    testing.is_true(armv.crc32(0, 1, 8, false) != 0)
    testing.equal(armv.crc32(0, 1, 8, false) == armv.crc32(0, 1, 8, false), true)
    testing.equal(armv.sha1h(1), 1073741824)
    eq_i(armv.aes([1, 2], [3, 1], 0), [2, 3])
    testing.equal(armv.dsp_qadd(2147483647, 1), 2147483647)
    testing.equal(armv.dsp_qsub(-2147483648, 1), -2147483648)
    testing.equal(armv.dsp_qdbl(2147483647), 2147483647)
    eq_i(armv.dsp_qadd16([32767, 100], [1, 2], true, false, false), [32767, 102])
    eq_i(armv.dsp_qadd16([5, 10], [1, 2], true, false, true), [7, 11])
    eq_i(armv.dsp_qadd8([200, 1, 0, 0], [100, 2, 0, 0], false), [44, 3, 0, 0])
    testing.equal(armv.dsp_ssat(200, 8, false), 127)
    testing.equal(armv.dsp_ssat(-5, 8, true), 0)
    testing.equal(armv.dsp_usad8([1, 2, 3, 4], [2, 0, 3, 7], 0, false), 1 + 2 + 0 + 3)
    eq_i(armv.dsp_usub8([5, 1, 255, 0], [3, 2, 255, 0]), [2, 0, 0, 0])
    eq_i(armv.dsp_sel([0, 255], [170, 170]), [170, 255])

    // reinterpretation
    eq_i(armv.reint_ii([1, 2, 3, 4], 8, 16, 2), [513, 1027])
    eq_i(armv.reint_fi([1.0], 32, 32, 1), [1065353216])
    eq_f(armv.reint_if([1065353216], 32, 32, 1), [1.0])
    eq_f(armv.reint_ff([1.5], 32, 32, 1), [1.5])
    eq_i(armv.p128_add([1, 2], [3, 4]), [2, 6])
}
