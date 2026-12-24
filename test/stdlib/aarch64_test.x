import testing
import aarch64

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
    // h16 IEEE binary16 round trip
    testing.equal(aarch64.f16_bits(1.5), 15872)
    testing.equal(aarch64.f16_bits(-2.0), 49152)
    testing.equal(aarch64.f16_bits(0.0), 0)
    testing.equal(aarch64.f16_from_bits(16384), 2.0)
    testing.is_true(aarch64.f16_from_bits(16640) == 2.5)
    testing.is_true(aarch64.f16_from_bits(18432) == 8.0)

    // integer lane add/sub/mul/saturating
    eq_i(aarch64.iadd([1, 2, 3, 4], [10, 20, 30, 40], 32), [11, 22, 33, 44])
    eq_i(aarch64.isub([10, 2], [3, 5], 16), [7, 65533])
    eq_i(aarch64.imul([3, 4], [5, 6], 32), [15, 24])
    eq_i(aarch64.iadd_sat([250, 1], [10, 2], 8, false), [255, 3])
    eq_i(aarch64.isub_sat([1], [2], 8, false), [0])
    eq_i(aarch64.iadd_sat([120], [20], 8, true), [127])
    eq_i(aarch64.iabs_diff([3, 10], [7, 4], 16, true), [4, 6])
    eq_i(aarch64.imin([3, 9], [7, 2], 32, true), [3, 2])
    eq_i(aarch64.imax([3, 9], [7, 2], 32, true), [7, 9])
    eq_i(aarch64.ineg([1, 2], 32), [4294967295, 4294967294])
    eq_i(aarch64.iabs([4294967295, 2], 32, true), [1, 2])

    // widening/narrowing/saturating narrowing
    eq_i(aarch64.imull([200, 100], [2, 3], 8, 16, false), [400, 300])
    eq_i(aarch64.iaddl_hi([200], [100], 8, 16, false, false, false), [300])
    eq_i(aarch64.iqmovn([200, 50, 300, 1], 16, 8, true, false), [127, 50, 127, 1])
    eq_i(aarch64.iqmovn([200, 50, 300, 1], 16, 8, true, true), [200, 50, 255, 1])
    eq_i(aarch64.ishrn([256, 128, 64, 1], 2, 16, 8, false, false, false), [64, 32, 16, 0])
    eq_i(aarch64.iaddhn([255, 1], [1, 255], 16, 8, false, false, false, false), [1, 1])

    // shifts and inserts
    eq_i(aarch64.ishift_left([1, 2], 3, 16), [8, 16])
    eq_i(aarch64.ishift_right([8, 16], 2, 16, false), [2, 4])
    eq_i(aarch64.ishift_insert([240, 255], [255, 15], 4, 8, false), [255, 240])
    eq_i(aarch64.ivshl([1, 2], [3, 1], 32, true), [8, 4])
    eq_i(aarch64.ivshl_round([1], [2], 16, true, true, false), [4])

    // bitwise
    eq_i(aarch64.vand_i([15, 240], [10, 10], 32), [10, 0])
    eq_i(aarch64.vorr_i([1, 2], [4, 4], 32), [5, 6])
    eq_i(aarch64.veor_i([15, 15], [10, 5], 32), [5, 10])
    eq_i(aarch64.vbic_i([15, 15], [10, 5], 32), [5, 10])
    eq_i(aarch64.vmvn_i([0, 4294967295], 32), [4294967295, 0])
    eq_i(aarch64.veor3([1, 2], [3, 4], [5, 6], 32), [7, 0])

    // comparisons produce lane masks
    eq_i(aarch64.icmp([1, 2, 3, 4], [1, 0, 3, 5], 32, true, 0), [4294967295, 0, 4294967295, 0])
    eq_i(aarch64.icmp([5, 2], [3, 7], 8, true, 2), [255, 0])
    eq_i(aarch64.icmpz([0, 1, 4294967295], 32, true, 2), [0, 4294967295, 0])

    // float ops with binary32 rounding
    eq_f(aarch64.fvop([1.5, 2.0], [0.5, 1.0], 32, 0), [2.0, 3.0])
    eq_f(aarch64.fvop([1.5, 2.0], [0.5, 1.0], 32, 2), [0.75, 2.0])
    eq_f(aarch64.funop([4.0, 9.0], 32, 8), [2.0, 3.0])
    eq_f(aarch64.fmla([1.0, 2.0], [3.0, 4.0], [5.0, 6.0], 32), [16.0, 26.0])
    eq_f(aarch64.fabd([1.0, 5.0], [3.0, 2.0], 32), [2.0, 3.0])
    testing.equal(aarch64.faddv([1.0, 2.0, 3.0, 4.0], 32), 10.0)
    testing.equal(aarch64.fmaxv([1.0, 9.0, 3.0], 32), 9.0)

    // rounding modes: ties even, floor, ceil, trunc
    eq_f(aarch64.frint([2.5, -2.5, 3.5], 32, 0), [2.0, -2.0, 4.0])
    eq_f(aarch64.frint([2.5, -2.5], 32, 1), [2.0, -3.0])
    eq_f(aarch64.frint([2.5, -2.5], 32, 2), [3.0, -2.0])
    eq_f(aarch64.frint([2.5, -2.5], 32, 3), [2.0, -2.0])

    // conversions
    eq_i(aarch64.f2i([2.5, -2.5, 1.5], 32, false, 32, 0), [2, 4294967294, 2])
    eq_f(aarch64.i2f([1, 2, 3], 32, 32, true), [1.0, 2.0, 3.0])
    eq_f(aarch64.cvt_f2f([1.5, 2.25], 32, 64), [1.5, 2.25])

    // saturating doubling mul high (QDMULH / QRDMULH)
    eq_i(aarch64.qdmulh([100, 32767], [100, 1], 16, false), [0, 0])
    eq_i(aarch64.qdmulh([16384], [16384], 16, false), [8192])
    eq_i(aarch64.qdmulh([16384], [16384], 16, true), [8192])
    eq_i(aarch64.qabs([4294967295, 3], 32), [1, 3])
    eq_i(aarch64.qneg([4294967295, 3], 32), [1, 4294967293])

    // count/leading-zero/popcount/reverse/bits
    eq_i(aarch64.clz([16], 8), [3])
    eq_i(aarch64.cnt([0, 255, 15], 8), [0, 8, 4])
    eq_i(aarch64.vrbit_i([1, 128], 8), [128, 1])
    testing.equal(aarch64.rev_bits([1], 8)[0], 128)

    // lane/shuffle/table/permute
    testing.equal(aarch64.vgetq_lane_i([10, 20, 30, 40], 2, 32), 30)
    eq_i(aarch64.vsetq_lane_i(99, [10, 20, 30, 40], 1, 32), [10, 99, 30, 40])
    eq_i(aarch64.vget_low_i([1, 2, 3, 4, 5, 6, 7, 8], 8), [1, 2, 3, 4])
    eq_i(aarch64.vget_high_i([1, 2, 3, 4, 5, 6, 7, 8], 8), [5, 6, 7, 8])
    eq_i(aarch64.vcombine_i([1, 2], [3, 4], 32), [1, 2, 3, 4])
    eq_i(aarch64.vext_i([1, 2, 3, 4], [5, 6, 7, 8], 2, 32), [3, 4, 5, 6])
    eq_i(aarch64.vzip1_i([1, 2, 3, 4], [5, 6, 7, 8], 32), [1, 5, 2, 6])
    eq_i(aarch64.vzip2_i([1, 2, 3, 4], [5, 6, 7, 8], 32), [3, 7, 4, 8])
    eq_i(aarch64.vuzp1_i([1, 2, 3, 4], [5, 6, 7, 8], 32), [1, 5, 3, 7])
    eq_i(aarch64.vuzp2_i([1, 2, 3, 4], [5, 6, 7, 8], 32), [2, 6, 4, 8])
    eq_i(aarch64.vtrn1_i([1, 2, 3, 4], [5, 6, 7, 8], 32), [1, 5, 3, 7])
    eq_i(aarch64.vtrn2_i([1, 2, 3, 4], [5, 6, 7, 8], 32), [2, 6, 4, 8])
    eq_i(aarch64.vtbl([10, 20, 30, 40], [0, 2, 1], 1), [10, 30, 20])
    eq_i(aarch64.vtbx([99, 99, 99], [10, 20, 30, 40], [0, 200, 1], 1), [10, 99, 20])

    // memory load/store with bytes list
    let mutable mem: [integer] = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    let n = aarch64.store_lanes(mem, 0, [1, 2, 3, 4], 32)
    testing.equal(n, 4)
    eq_i(aarch64.load_lanes(mem, 0, 4, 32), [1, 2, 3, 4])
    eq_i(aarch64.load_lanes(mem, 4, 2, 32), [2, 3])
    eq_i(aarch64.load_single_lane(mem, 4, [7, 8, 9, 10], 1, 32), [7, 2, 9, 10])
    let sf = aarch64.store_flanes(mem, 0, [1.5, 2.5], 32)
    testing.equal(sf, 2)
    eq_f(aarch64.load_flanes(mem, 0, 2, 32), [1.5, 2.5])

    // crypto: CRC32 and SHA1/SHA256 step
    testing.equal(aarch64.crc32b(0, 1) == aarch64.crc32b(0, 1), true)
    testing.is_true(aarch64.crc32b(0, 0x01) != 0)
    testing.equal(aarch64.sha1h(1), 1073741824)
    eq_i(aarch64.aesmix_op([1, 2], [3, 1], 0), [2, 3])
    eq_i(aarch64.sm4_round([1, 2], [3, 1], 0), [2, 3])

    // pairwise / dot / complex / histogram
    eq_i(aarch64.ipadd([1, 2, 3, 4], [10, 20], 16), [3, 7, 30])
    eq_i(aarch64.ipmax([1, 9, 3, 2], [5, 1], 16, true), [9, 3, 5])
    eq_i(aarch64.ipmin([1, 9, 3, 2], [5, 1], 16, true), [1, 2, 1])
    eq_i(aarch64.ipaddl([1, 2, 3, 4], 8, 16, false), [3, 7])
    eq_i(aarch64.dot_i([0, 0], [1, 2, 3, 4, 5, 6, 7, 8], [1, 1, 1, 1, 1, 1, 1, 1], 8, 32, true, true), [10, 26])
    eq_i(aarch64.histcnt([1, 2, 1], [1, 1, 3], 8), [2, 0, 2])
    eq_i(aarch64.histseg([1, 2, 5], [2, 9]), [0, 255, 0])

    // SVE predicates and structural ops
    let p = aarch64.while_lt(0, 2, 4)
    testing.equal(p[0], true)
    testing.equal(p[1], true)
    testing.equal(p[2], false)
    testing.equal(p[3], false)
    testing.equal(aarch64.cntp(p), 2)
    testing.equal(aarch64.ptest(p, true), true)
    eq_i(aarch64.pred_select(p, [1, 2], [9, 9]), [1, 2])
    eq_i(aarch64.pred_zero(p, [1, 2, 3, 4]), [1, 2, 0, 0])
    eq_i(aarch64.compact(p, [5, 6, 7, 8], 32), [5, 6])
    eq_i(aarch64.index(10, 2, 4), [10, 12, 14, 16])
    eq_i(aarch64.sve_tbl([10, 20, 30, 40], [0, 3, 2]), [10, 40, 30])
    testing.equal(aarch64.bitreduce([1, 2, 4], 8, 0), 7)
    eq_i(aarch64.sudot_i([0, 0], [1, 2, 3, 4, 5, 6, 7, 8], [1, 1, 1, 1, 1, 1, 1, 1], 32), [10, 26])
    eq_i(aarch64.addc_i([1, 2], [3, 1], [1, 0], 32, false), [5, 3])

    // reinterpreting lane bit patterns
    eq_f(aarch64.reint_ff([1.5], 32, 32, 1), [1.5])
    eq_i(aarch64.reint_ii([1, 2, 3, 4], 8, 16, 2), [513, 1027])
    eq_i(aarch64.reint_fi([1.0], 32, 32, 1), [1065353216])
    eq_f(aarch64.reint_if([1065353216], 32, 32, 1), [1.0])

    // prefetch prefetch constants and MTE tag helpers
    testing.equal(aarch64.prefetch([1, 2], 0, 0, 1), 1)
    testing.equal(aarch64.mte_get_tag(aarch64.mte_tag(1234, 5)), 5)
    testing.equal(aarch64.mte_tag(1234, 5) & 0x00FFFFFFFFFFFFFF, 1234)
}
