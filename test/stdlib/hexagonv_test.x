import testing
import hexagonv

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
function eq_b(actual: [boolean], expected: [boolean]) {
    testing.equal(actual.length(), expected.length())
    let mutable i = 0
    while i < actual.length() {
        testing.equal(actual[i], expected[i])
        i += 1
    }
}

function main() {
    // ---- scalar capability operations ----
    testing.equal(hexagonv.add_rr(1, 2), 3)
    testing.equal(hexagonv.sub_rr(10, 4), 6)
    testing.equal(hexagonv.add_rr_sat(2147483647, 1), 2147483647)
    testing.equal(hexagonv.abs_r(-5, false), 5)
    testing.equal(hexagonv.neg_r(7, false), -7)
    testing.equal(hexagonv.min_rr(3, 9, true), 3)
    testing.equal(hexagonv.max_rr(3, 9, true), 9)
    testing.equal(hexagonv.and_rr(15, 6), 6)
    testing.equal(hexagonv.or_rr(8, 3, 32), 11)
    testing.equal(hexagonv.xor_rr(15, 6, 32), 9)
    testing.equal(hexagonv.not_r(0), -1)
    testing.equal(hexagonv.asr(16, 2, 32, false, false), 4)
    testing.equal(hexagonv.lsl(3, 4, 32), 48)
    testing.equal(hexagonv.extract_bits(0x1234, 4, 8, 32), 0x23)
    testing.equal(hexagonv.insert_bits(0, 0xab, 8, 8, 32), 0xab00)
    testing.equal(hexagonv.popcount(255, 32), 8)
    testing.equal(hexagonv.clz(1, 32), 31)
    testing.equal(hexagonv.clb(0, 32), 32)
    testing.equal(hexagonv.revbits(1, 32), 2147483648)
    testing.equal(hexagonv.mpy_r(7, 6, false, false, false, false, false, false), 42)
    testing.equal(hexagonv.mpy32_r(7, 6, false, false, false, false), 42)
    testing.equal(hexagonv.satb_r(300, 32, true), 127)
    testing.equal(hexagonv.sath_r(40000), 32767)
    testing.equal(hexagonv.satub_r(-5), 0)
    testing.equal(hexagonv.satuh_r(70000), 65535)
    testing.equal(hexagonv.bit_mod(0, 3, false, 0), 8)
    testing.equal(hexagonv.bit_mod(8, 3, false, 1), 0)
    testing.equal(hexagonv.p_and(0xff, 0x0f, false), 0x0f)
    testing.equal(hexagonv.p_or(0xf0, 0x0f, false), 0xff)
    testing.equal(hexagonv.p_not(0x0f), 0xf0)
    testing.equal(hexagonv.p_all8(0xff), 255)
    testing.equal(hexagonv.p_any8(0x01), 255)
    testing.equal(hexagonv.p_equals_r(5, false, false), 5)
    // bitsplit de-interleaves even/odd bits into the pair low/high words
    let bs = hexagonv.p_bitsplit(0x00000003, 0)
    testing.equal(bs & 0xffffffff, 1)
    testing.equal(hexagonv.p_tlbmatch(0x12345000, 0x12345000), 1)
    testing.equal(hexagonv.p_tlbmatch(0x12345000, 0x00000000), 0)
    eq_f([hexagonv.sf_to_int(2.5, false, false, 32) as float], [2.0])
    testing.equal(hexagonv.sf_to_int(3.5, false, false, 32), 4)
    testing.is_true(hexagonv.int_to_sf(5, false, 32) == 5.0)

    // ---- vector integer lane families ----
    eq_i(hexagonv.vbin([1, 2, 3], [10, 20, 30], 32, 0, false, false, false), [11, 22, 33])
    eq_i(hexagonv.vbin([10, 2], [3, 5], 16, 1, false, false, false), [7, 65533])
    eq_i(hexagonv.vbin([250, 1], [10, 2], 8, 0, true, false, true), [255, 3])
    eq_i(hexagonv.vbin([100, 20], [60, 40], 8, 2, false, true, false), [80, 30])
    eq_i(hexagonv.vbin([3, 9], [7, 2], 32, 4, false, false, true), [7, 9])
    eq_i(hexagonv.vbin([3, 9], [7, 2], 32, 5, false, false, true), [3, 2])
    eq_i(hexagonv.vabsdiff([3, 10], [7, 4], 16, false), [4, 6])
    eq_i(hexagonv.vun([1, 2], 32, 1, false), [4294967295, 4294967294])
    eq_i(hexagonv.vand([15, 240], [10, 10], 32, false, false), [10, 0])
    eq_i(hexagonv.vor([1, 2], [4, 4], 32), [5, 6])
    eq_i(hexagonv.vxor([15, 15], [10, 5], 32), [5, 10])
    eq_i(hexagonv.vnot([0, 4294967295], 32), [4294967295, 0])

    // shifts
    eq_i(hexagonv.vshl([1, 2], [3, 1], 32, false, false, false), [8, 4])
    eq_i(hexagonv.vshr([8, 16], [2, 3], 32, false, false, false), [2, 2])
    eq_i(hexagonv.vshift_n([256, 128], 2, 16, false, false, false, false), [64, 32])
    eq_i(hexagonv.vshift_narrow([0x4000, 0xffff, 0x0100, 0x7f00], [0, 0, 0, 0], 8, 16, 8, true, false, false), [64, 255, 1, 127, 0, 0, 0, 0])
    eq_i(hexagonv.vshift_acc([1, 2], 2, [10, 20], 32, false, false, false, false), [14, 28])

    // compares / predicate ops
    eq_b(hexagonv.vcmp([], [1, 2, 3, 4], [1, 0, 3, 5], 32, 0, false, 0), [true, false, true, false])
    eq_b(hexagonv.vcmp([], [5, 2], [3, 7], 8, 1, true, 0), [true, false])
    eq_b(hexagonv.q_bin([true, false], [true, true], 0, false), [true, false])
    eq_b(hexagonv.q_bin([true, false], [true, false], 1, false), [true, false])
    eq_b(hexagonv.q_not([true, false]), [false, true])
    eq_b(hexagonv.q_vsetq(2, false, 4), [true, true, false, false])
    eq_b(hexagonv.q_vand([15, 240], 15, 8, [], false), [true, false])
    eq_i(hexagonv.v_qmask([true, false, true], [11, 22, 33], 32, false, [], false), [11, 0, 33])
    eq_i(hexagonv.v_qmask_r([true, false, true], 7, 3, 32, false, [1, 2, 3], true), [7, 2, 7])
    eq_i(hexagonv.vmux([true, false], [1, 2], [3, 4], 32), [1, 4])
    eq_i(hexagonv.vcond_add([true, false], false, [10, 20], [1, 2], 32, false), [11, 20])
    eq_i(hexagonv.vprefixsum([true, false, true], 8), [1, 1, 2])

    // pack / unpack / deal / shuffle / round / sat
    eq_i(hexagonv.vpack([200, 300], [400, 500], 16, 8, true, true, false), [200, 255, 255, 255])
    let sxv = hexagonv.vsxt([0xff, 0x01], 8, 16)
    eq_i(sxv[0], [65535])
    eq_i(sxv[1], [1])
    let zxv = hexagonv.vzxt([0xff, 0x01], 8, 16)
    eq_i(zxv[0], [255])
    eq_i(zxv[1], [1])
    eq_i(hexagonv.vround([0x0100, 0x0200], [0x0080, 0x0080], 16, 8, false, false), [2, 3])
    eq_i(hexagonv.vsat([300, -300], [127, 127], 32, 8), [127, 128])
    eq_i(hexagonv.vdeal([1, 2, 3, 4], 8, 0, false), [1, 3, 2, 4])
    eq_i(hexagonv.vshuffe([1, 2, 3, 4], [5, 6, 7, 8], 16, false), [1, 3, 5, 7])
    eq_i(hexagonv.vror([1, 2, 3, 4], 4, 0), [4, 1, 2, 3])
    eq_i(hexagonv.vrotr([8, 16], [1, 1], 32), [4, 8])
    eq_i(hexagonv.vdelta([1, 2, 4, 8], [0, 0, 0, 0], false), [1, 3, 6, 12])
    eq_i(hexagonv.vinsert_w([1, 2], 99), [99, 2])
    testing.equal(hexagonv.vextract_w([10, 20, 30], 1), 20)
    eq_i(hexagonv.vzero(3), [0, 0, 0])
    eq_i(hexagonv.vsplat(7, 3, 16), [7, 7, 7])

    // widen / pair operations
    eq_i(hexagonv.w_widen_bin([200, 1], [100, 2], [], false, 8, 16, 0, false, true, true)[0], [300])
    eq_i(hexagonv.w_widen_bin([200, 1], [100, 2], [], false, 8, 16, 0, false, true, true)[1], [3])
    eq_i(hexagonv.w_bin([[1, 2], [3, 4]], [[10, 20], [30, 40]], 16, 0, false, false, false)[1], [33, 44])
    eq_i(hexagonv.vcombine([1, 2], [3, 4])[0], [1, 2])
    eq_i(hexagonv.vhalf([[1, 2], [3, 4]], true), [3, 4])
    let swapped = hexagonv.vswap([true, false], [1, 2], [9, 8], 32)
    eq_i(swapped[0], [9, 2])
    eq_i(swapped[1], [1, 8])

    // ---- vector multiply / dot product families ----
    eq_i(hexagonv.v_mpy([2, 3], [4, 5], 32, 32, 32, false, false, false, 0, false, false, false, [], false), [8, 15])
    eq_i(hexagonv.v_mpy([0x4000], [0x4000], 16, 16, 16, false, false, false, 1, true, false, true, [], false), [0x2000])
    eq_i(hexagonv.v_mpy([250, 200], [10, 10], 8, 8, 8, true, true, true, 0, false, false, true, [], false), [255, 255])
    eq_i(hexagonv.v_mpy_pair([2, 3, 4, 5], [10, 20, 30, 40], 16, 16, false, false, false, false, false, [], false)[0], [20, 60])
    eq_i(hexagonv.v_mpy_pair([2, 3, 4, 5], [10, 20, 30, 40], 16, 16, false, false, false, false, false, [], false)[1], [120, 200])
    eq_i(hexagonv.v_dmpy([1, 2, 3, 4], [5, 6, 7, 8], 8, 8, 16, 2, false, false, true, false, [], false), [17, 53])
    eq_i(hexagonv.v_rmpy([1, 2, 3, 4], [1, 1, 1, 1], 8, 8, 32, 4, false, false, false, false, [], false), [10])
    eq_i(hexagonv.v_mpa_pair([[1, 2], [3, 4]], [2, 2, 2, 2], 8, 8, 16, false, false, [], false)[0], [6])
    eq_i(hexagonv.v_tmpy_pair([[1, 2], [3, 4]], [2, 2, 2, 2], 8, 8, 16, false, false, [], false, false)[0], [6])
    eq_i(hexagonv.v_sad([[5, 8], [2, 1]], [1, 1, 1, 1], 8, true, 2, 0, false, [], false)[0], [11])
    eq_i(hexagonv.vadd_carry([2147483647], [1], [false], 32), [2147483647])
    eq_i(hexagonv.vsatdw([100, -100], [50, 50], 32), [50, 4294967246])

    // ---- floating point and conversions ----
    eq_f(hexagonv.v_fbin([1.5, 2.0], [0.5, 1.0], 32, 0), [2.0, 3.0])
    eq_f(hexagonv.v_fbin([1.5, 2.0], [0.5, 1.0], 32, 2), [0.75, 2.0])
    eq_f(hexagonv.v_fun([-4.0, 9.0], 32, 0), [4.0, 9.0])
    eq_f(hexagonv.v_fma([1.0, 2.0], [3.0, 4.0], [5.0, 6.0], 32), [8.0, 14.0])
    eq_f(hexagonv.v_fdmpy([1.0, 2.0, 3.0, 4.0], [1.0, 1.0, 1.0, 1.0], [], false, 16, 32), [3.0, 7.0])
    eq_f(hexagonv.v_fbin([1.5, 2.0], [0.5, 1.5], 16, 0), [2.0, 3.5])
    eq_i(hexagonv.v_f2i([2.6, -3.2], 32, false, 32), [3, 4294967293])
    eq_f(hexagonv.v_i2f([3, 65534], true, 16, 32), [3.0, -2.0])
    eq_i(hexagonv.v_f2i_pair([1.6], [2.4], 32, false, 16), [2, 2])
    eq_f(hexagonv.v_f2f_pair([1.5], [2.0], 32, 16), [1.5, 2.0])
    eq_f(hexagonv.v_fconvert([1.5, 2.25], 32, 16), [1.5, 2.25])
    eq_f(hexagonv.v_qfbin([1.5, 2.0], [0.5, 0.5], 32, 0), [2.0, 2.5])

    // ---- memory gather / scatter / lookup tables ----
    let mem = [0x34, 0x12, 0x78, 0x56]
    eq_i(hexagonv.vgather(mem, 0, [], [0, 2], 16, false), [0x1234, 0x5678])
    eq_i(hexagonv.vgather(mem, 0, [true, false], [0, 2], 16, false), [0x1234, 0])
    let smem = hexagonv.vscatter(0, [0, 2], [0xabcd, 0x1234], false, [0, 0, 0, 0], 16, false, [])
    eq_i(smem, [0xcd, 0xab, 0x34, 0x12])
    let smem2 = hexagonv.vscatter(0, [0], [0x00ff], true, [0x00, 0x01, 0, 0], 16, false, [])
    eq_i(smem2, [0xff, 0x01, 0, 0])
    eq_i(hexagonv.vlut32([10, 20, 30, 40], [2, 0, 3], 0, 3), [30, 10, 40])
    let lut16 = hexagonv.vlut16([100, 0, 200, 0, 44, 1, 144, 1], [1, 3], 0, 2)
    eq_i(lut16[0], [200, 400])
    // FP8 lane ops and wide product pair
    eq_i(hexagonv.v_f8op([0x80, 0x3c], [], 0), [0, 0x3c])
    eq_i(hexagonv.v_f8op([0x00], [], 1), [0x80])
    eq_i(hexagonv.v_f8op([0x3c, 0xbc], [0x38, 0xb8], 2), [0x3c, 0xb8])
    let wp = hexagonv.v_mpy_pair([2, 3], [10, 20], 32, 16, false, false, false, false, false, [], false)
    eq_i(wp[0], [20, 60])
    eq_i(wp[1], [0, 0])
}
