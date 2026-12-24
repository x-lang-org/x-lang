import testing
import math
import loongv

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
    // Basic integer vector arithmetic, wrapping and q lanes
    eq_i(loongv.lsx_vadd_b([1, 255, 10, 20], [2, 2, 5, 7]), [3, 1, 15, 27])
    eq_i(loongv.lasx_xvadd_w([1, 2, 3, 4, 5, 6, 7, 8], [1, 1, 1, 1, 1, 1, 1, 1]),
         [2, 3, 4, 5, 6, 7, 8, 9])
    eq_i(loongv.lsx_vadd_q([-1, 0], [1, 0]), [0, 1])
    eq_i(loongv.lsx_vsub_q([0, 1], [1, 0]), [-1, 0])
    eq_i(loongv.lsx_vabsd_bu([5, 1, 0, 255], [3, 9, 0, 0]), [2, 8, 0, 255])
    eq_i(loongv.lsx_vabsd_b([251, 1], [3, 9]), [8, 8])
    eq_i(loongv.lsx_vsadd_b([127, 200, 10], [1, 100, 5]), [127, 44, 15])
    eq_i(loongv.lsx_vsadd_bu([250, 10, 1], [10, 20, 2]), [255, 30, 3])
    eq_i(loongv.lsx_vssub_b([128, 10], [1, 20]), [128, 246])
    eq_i(loongv.lsx_vssub_bu([5, 10], [10, 3]), [0, 7])
    eq_i(loongv.lsx_vavg_bu([1, 255, 0, 2], [2, 255, 1, 3]), [1, 255, 0, 2])
    eq_i(loongv.lsx_vavgr_bu([1, 255, 0, 2], [2, 255, 1, 3]), [2, 255, 1, 3])
    eq_i(loongv.lsx_vmuh_bu([200, 100, 0, 255], [2, 3, 0, 255]), [1, 1, 0, 254])
    eq_i(loongv.lsx_vdiv_b([7, 15, 100, 9], [2, 4, 10, 3]), [3, 3, 10, 3])
    eq_i(loongv.lsx_vmod_b([7, 15, 100, 9], [2, 4, 10, 3]), [1, 3, 0, 0])
    eq_i(loongv.lsx_vdiv_bu([250, 255], [10, 16]), [25, 15])
    eq_i(loongv.lsx_vmod_bu([250, 255], [10, 16]), [0, 15])
    eq_i(loongv.lsx_vmax_b([251, 5, 100, 0], [3, 10, 20, 0]), [3, 10, 100, 0])
    eq_i(loongv.lsx_vmin_bu([251, 5, 100, 0], [3, 10, 20, 0]), [3, 5, 20, 0])
    eq_i(loongv.lsx_vmadd_b([1, 2, 3, 4], [10, 20, 30, 40], [2, 2, 2, 2]), [21, 42, 63, 84])
    eq_i(loongv.lsx_vmsub_b([1, 2, 3, 4], [10, 20, 30, 40], [2, 2, 2, 2]), [237, 218, 199, 180])

    // Bitwise and masks
    let a16 = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15]
    let b16 = [15, 14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1, 0]
    let zeros16 = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    let fifteens16 = [15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15]
    eq_i(loongv.lsx_vand_v(a16, b16), zeros16)
    eq_i(loongv.lsx_vxor_v(a16, b16), fifteens16)
    eq_i(loongv.lsx_vor_v(a16, b16), fifteens16)
    eq_i(loongv.lsx_vandn_v(a16, b16), b16)
    eq_i(loongv.lsx_vbitsel_v([15, 240], [0, 255], [0, 255]), [15, 255])
    eq_i(loongv.lsx_vbitseli_b([0, 255, 65, 130], [0, 0, 255, 255], 65), [0, 65, 255, 125])
    eq_i(loongv.lsx_vbitclr_b([255, 1, 255, 1], [0, 0, 1, 1]), [254, 0, 253, 1])
    eq_i(loongv.lsx_vbitset_b([0, 1, 0, 1], [0, 0, 1, 1]), [1, 1, 2, 3])
    eq_i(loongv.lsx_vbitrev_b([255, 1, 255, 1], [0, 0, 1, 1]), [254, 0, 253, 3])
    eq_i(loongv.lsx_vbitclri_b([255], 0), [254])
    eq_i(loongv.lsx_vbitseti_b([0], 3), [8])
    eq_i(loongv.lsx_vbitrevi_b([1], 0), [0])
    eq_i(loongv.lsx_vandi_b([255, 170], 15), [15, 10])
    eq_i(loongv.lsx_vori_b([0, 1], 16), [16, 17])
    eq_i(loongv.lsx_vxori_b([255, 0], 15), [240, 15])
    eq_i(loongv.lsx_vnori_b([0, 255], 0), [255, 0])

    // Shifts, rotates, bit counts
    eq_i(loongv.lsx_vclz_b([0, 1, 255, 128]), [8, 7, 0, 0])
    eq_i(loongv.lsx_vclo_b([0, 255, 128, 127]), [0, 8, 1, 0])
    eq_i(loongv.lsx_vpcnt_b([0, 1, 255, 128]), [0, 1, 8, 1])
    eq_i(loongv.lsx_vneg_b([1, 255, 128, 0]), [255, 1, 128, 0])
    eq_i(loongv.lsx_vslli_b([1, 2, 3, 4], 3), [8, 16, 24, 32])
    eq_i(loongv.lsx_vsrli_b([128], 1), [64])
    eq_i(loongv.lsx_vsrai_b([128, 127], 1), [192, 63])
    eq_i(loongv.lsx_vsll_b([1, 2, 3, 4], [3, 1, 2, 1]), [8, 4, 12, 8])
    eq_i(loongv.lsx_vsrl_b([128, 64], [1, 2]), [64, 16])
    eq_i(loongv.lsx_vsra_b([128, 64], [1, 2]), [192, 16])
    eq_i(loongv.lsx_vrotri_b([1], 1), [128])
    eq_i(loongv.lsx_vsrari_b([5], 2), [1])
    eq_i(loongv.lsx_vsrlri_b([251], 2), [63])
    eq_i(loongv.lsx_vsrari_b([251], 2), [255])
    eq_i(loongv.lsx_vslli_w([1], 31), [2147483648])

    // Comparisons and immediate forms
    eq_i(loongv.lsx_vseq_b([1, 2], [1, 3]), [255, 0])
    eq_i(loongv.lsx_vseqi_b([1, 2], 1), [255, 0])
    eq_i(loongv.lsx_vslt_b([1, 200], [2, 100]), [255, 255])
    eq_i(loongv.lsx_vslt_bu([1, 200], [2, 100]), [255, 0])
    eq_i(loongv.lsx_vslti_b([1, 5], 3), [255, 0])
    eq_i(loongv.lsx_vslei_b([1, 3], 3), [255, 255])
    eq_i(loongv.lsx_vaddi_bu([250], 10), [4])
    eq_i(loongv.lsx_vaddi_bu([250], -1), [25])
    eq_i(loongv.lsx_vsubi_bu([2], 5), [253])
    eq_i(loongv.lsx_vmaxi_b([1, 5], 3), [3, 5])
    eq_i(loongv.lsx_vmini_b([1, 5], 3), [1, 3])
    eq_i(loongv.lsx_vmaxi_bu([1, 5], 3), [3, 5])
    eq_i(loongv.lsx_vsat_b([100, 156], 4), [15, 240])
    eq_i(loongv.lsx_vsat_bu([100, 200], 4), [31, 31])
    eq_i(loongv.lsx_vsigncov_b([1, 255, 0, 2], [10, 10, 10, 10]), [10, 246, 0, 10])

    // Widening even/odd and horizontal widening
    let wb = [1, -2, 3, -4, 5, -6, 7, -8, 9, 10, 11, 12, 13, 14, 15, 16]
    let wc = [10, 20, 30, 40, 50, 60, 70, 80, 90, 91, 92, 93, 94, 95, 96, 97]
    eq_i(loongv.lsx_vaddwev_h_b(wb, wc), [11, 33, 55, 77, 99, 103, 107, 111])
    eq_i(loongv.lsx_vmulwev_h_b(wb, wc), [10, 90, 250, 490, 810, 1012, 1222, 1440])
    let swa = [10, 0, 20, 0, 30, 0, 40, 0, 50, 0, 60, 0, 70, 0, 80, 0]
    let swb = [1, 0, 2, 0, 3, 0, 4, 0, 5, 0, 6, 0, 7, 0, 8, 0]
    eq_i(loongv.lsx_vsubwev_h_b(swa, swb), [9, 18, 27, 36, 45, 54, 63, 72])
    let odd_a = [0, 1, 0, 2, 0, 3, 0, 4, 0, 5, 0, 6, 0, 7, 0, 8]
    let odd_b = [0, 10, 0, 20, 0, 30, 0, 40, 0, 50, 0, 60, 0, 70, 0, 80]
    eq_i(loongv.lsx_vaddwod_h_b(odd_a, odd_b), [11, 22, 33, 44, 55, 66, 77, 88])
    eq_i(loongv.lsx_vhaddw_h_b(odd_a, [10, 0, 20, 0, 30, 0, 40, 0, 50, 0, 60, 0, 70, 0, 80, 0]),
         [11, 22, 33, 44, 55, 66, 77, 88])
    eq_i(loongv.lsx_vhsubw_h_b(odd_a, [10, 0, 20, 0, 30, 0, 40, 0, 50, 0, 60, 0, 70, 0, 80, 0]),
         [65527, 65518, 65509, 65500, 65491, 65482, 65473, 65464])
    let mb = [2, 0, 3, 0, 4, 0, 5, 0, 6, 0, 7, 0, 8, 0, 9, 0]
    let mc = [10, 0, 20, 0, 30, 0, 40, 0, 50, 0, 60, 0, 70, 0, 80, 0]
    eq_i(loongv.lsx_vmaddwev_h_b([1, 1, 1, 1, 1, 1, 1, 1], mb, mc), [21, 61, 121, 201, 301, 421, 561, 721])
    eq_i(loongv.lsx_vmaddwod_h_b([1, 1, 1, 1, 1, 1, 1, 1], mb, mc), [1, 1, 1, 1, 1, 1, 1, 1])

    // q-lane widening / horizontal operations
    eq_i(loongv.lsx_vaddwev_q_d([5, 100], [3, 200]), [8, 0])
    eq_i(loongv.lsx_vaddwod_q_d([5, 100], [3, 200]), [300, 0])
    eq_i(loongv.lsx_vaddwev_q_d([-2, 0], [-3, 0]), [-5, -1])
    eq_i(loongv.lsx_vmulwev_q_d([4294967296, 0], [4294967296, 0]), [0, 1])
    eq_i(loongv.lsx_vmulwod_q_d([0, -2], [0, 3]), [-6, -1])
    eq_i(loongv.lsx_vmaddwev_q_d([1, 0], [5, 0], [6, 0]), [31, 0])
    eq_i(loongv.lsx_vhaddw_q_d([0, 5], [3, 0]), [8, 0])
    eq_i(loongv.lsx_vhsubw_q_d([0, 5], [3, 0]), [2, 0])

    // Widening extracts and narrows
    let seq8 = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16]
    eq_i(loongv.lsx_vexth_h_b(seq8), [9, 10, 11, 12, 13, 14, 15, 16])
    eq_i(loongv.lsx_vsllwil_h_b(seq8, 0), [1, 2, 3, 4, 5, 6, 7, 8])
    eq_i(loongv.lsx_vsllwil_h_b(seq8, 2), [4, 8, 12, 16, 20, 24, 28, 32])
    eq_i(loongv.lsx_vexth_q_d([-2, 5]), [5, 0])
    eq_i(loongv.lsx_vextl_q_d([-2, 5]), [-2, -1])
    eq_i(loongv.lsx_vsran_b_h([256, 65280, 16, 65520, 15, 65521, 0, 0],
                               [4, 4, 4, 4, 4, 4, 4, 4]),
         [16, 240, 1, 255, 0, 255, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
    eq_i(loongv.lsx_vssran_b_h([300, 65236, 10, 0, 0, 0, 0, 0],
                               [1, 1, 1, 1, 1, 1, 1, 1]),
         [127, 128, 5, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
    eq_i(loongv.lsx_vssrln_bu_h([600, 255, 0, 0, 0, 0, 0, 0],
                                [1, 1, 1, 1, 1, 1, 1, 1]),
         [255, 127, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
    eq_i(loongv.lsx_vsrani_b_h([10, 10, 10, 10, 10, 10, 10, 10],
                               [20, 20, 20, 20, 20, 20, 20, 20], 1),
         [10, 10, 10, 10, 10, 10, 10, 10, 5, 5, 5, 5, 5, 5, 5, 5])
    eq_i(loongv.lsx_vssrlni_d_q([1024, 0], [2048, 0], 5), [64, 32])

    // Permutations and shuffles
    let pa = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15]
    let pb = [100, 101, 102, 103, 104, 105, 106, 107, 108, 109, 110, 111, 112, 113, 114, 115]
    eq_i(loongv.lsx_vpickev_b(pa, pb),
         [100, 102, 104, 106, 108, 110, 112, 114, 0, 2, 4, 6, 8, 10, 12, 14])
    eq_i(loongv.lsx_vpickod_b(pa, pb),
         [101, 103, 105, 107, 109, 111, 113, 115, 1, 3, 5, 7, 9, 11, 13, 15])
    eq_i(loongv.lsx_vpackev_b(pa, pb),
         [100, 0, 102, 2, 104, 4, 106, 6, 108, 8, 110, 10, 112, 12, 114, 14])
    eq_i(loongv.lsx_vpackod_b(pa, pb),
         [101, 1, 103, 3, 105, 5, 107, 7, 109, 9, 111, 11, 113, 13, 115, 15])
    eq_i(loongv.lsx_vilvl_b(pa, pb),
         [100, 0, 101, 1, 102, 2, 103, 3, 104, 4, 105, 5, 106, 6, 107, 7])
    eq_i(loongv.lsx_vilvh_b(pa, pb),
         [108, 8, 109, 9, 110, 10, 111, 11, 112, 12, 113, 13, 114, 14, 115, 15])
    let shuf_a = [10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25]
    let shuf_b = [100, 101, 102, 103, 104, 105, 106, 107, 108, 109, 110, 111, 112, 113, 114, 115]
    let shuf_c = [0, 16, 1, 17, 2, 18, 3, 19, 4, 20, 5, 21, 6, 22, 7, 23]
    eq_i(loongv.lsx_vshuf_b(shuf_a, shuf_b, shuf_c),
         [100, 10, 101, 11, 102, 12, 103, 13, 104, 14, 105, 15, 106, 16, 107, 17])
    eq_i(loongv.lsx_vshuf_h([0, 8, 1, 9, 2, 10, 3, 11], shuf_a, shuf_b),
         [100, 10, 101, 11, 102, 12, 103, 13])
    eq_i(loongv.lsx_vshuf_w([0, 4, 1, 5], [10, 11, 12, 13], [100, 101, 102, 103]),
         [100, 10, 101, 11])
    eq_i(loongv.lsx_vshuf_d([0, 2], [10, 11], [100, 101]), [100, 10])
    eq_i(loongv.lsx_vshuf4i_b(pa, 228), pa)
    eq_i(loongv.lsx_vshuf4i_d([10, 11], [20, 21], 153), [11, 20])
    eq_i(loongv.lsx_vpermi_w([10, 11, 12, 13], [20, 21, 22, 23], 228), [20, 21, 12, 13])
    eq_i(loongv.lasx_xvpermi_d([1, 2, 3, 4], 228), [1, 2, 3, 4])
    eq_i(loongv.lasx_xvpermi_q([1, 2, 3, 4], [5, 6, 7, 8], 50), [1, 2, 3, 4])
    eq_i(loongv.lasx_xvperm_w([10, 11, 12, 13, 14, 15, 16, 17],
                              [7, 6, 5, 4, 3, 2, 1, 0]),
         [17, 16, 15, 14, 13, 12, 11, 10])
    eq_i(loongv.lsx_vextrins_b(pa, pb, 1), [101, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15])

    // Replication, insert and extract
    eq_i(loongv.lsx_vreplve_b(pa, 5), [5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5])
    eq_i(loongv.lsx_vreplvei_b(pa, 3), [3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3])
    let pa32 = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15,
                16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31]
    eq_i(loongv.lasx_xvrepl128vei_b(pa32, 1),
         [1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
          17, 17, 17, 17, 17, 17, 17, 17, 17, 17, 17, 17, 17, 17, 17, 17])
    eq_i(loongv.lasx_xvreplve0_q([7, 8, 9, 10]), [7, 8, 7, 8])
    eq_i(loongv.lsx_vreplgr2vr_b(9), [9, 9, 9, 9, 9, 9, 9, 9, 9, 9, 9, 9, 9, 9, 9, 9])
    eq_i(loongv.lsx_vrepli_h(-3), [65533, 65533, 65533, 65533, 65533, 65533, 65533, 65533])
    eq_i(loongv.lasx_xvpickve_w([10, 11, 12, 13, 14, 15, 16, 17], 3),
         [13, 0, 0, 0, 0, 0, 0, 0])
    testing.equal(loongv.lsx_vpickve2gr_b([255, 1], 0), -1)
    testing.equal(loongv.lsx_vpickve2gr_bu([255, 1], 0), 255)
    eq_i(loongv.lsx_vinsgr2vr_b([1, 2, 3, 4], 99, 1), [1, 99, 3, 4])
    eq_i(loongv.lasx_xvinsve0_w([1, 2, 3, 4, 5, 6, 7, 8], [99, 0, 0, 0, 0, 0, 0, 0], 2),
         [1, 2, 99, 4, 5, 6, 7, 8])
    eq_i(loongv.lasx_vext2xv_w_b([255, 2, 253, 4, 5, 6, 7, 8]),
         [4294967295, 2, 4294967293, 4, 5, 6, 7, 8])

    // Mask generation and branch predicates
    let msk_in = [255, 0, 1, 254, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    eq_i(loongv.lsx_vmskltz_b(msk_in), [9, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
    eq_i(loongv.lsx_vmskgez_b(msk_in), [246, 255, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
    eq_i(loongv.lsx_vmsknz_b(msk_in), [13, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
    let mask32 = [255, 0, 1, 254, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                  0, 254, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    let mask_r = loongv.lasx_xvmskltz_b(mask32)
    testing.equal(mask_r[0], 9)
    testing.equal(mask_r[16], 2)
    testing.equal(loongv.lsx_bnz_b([1, 2, 3, 4]), 1)
    testing.equal(loongv.lsx_bnz_b([1, 0, 3, 4]), 0)
    testing.equal(loongv.lsx_bz_b([1, 0, 3, 4]), 1)
    testing.equal(loongv.lsx_bz_b([1, 2, 3, 4]), 0)
    testing.equal(loongv.lsx_bnz_v([0, 0, 0, 1]), 1)
    testing.equal(loongv.lsx_bz_v([0, 0, 0, 0]), 1)
    testing.equal(loongv.lsx_bz_v([0, 0, 0, 1]), 0)

    // Branch-first / shuffle byte shifts
    eq_i(loongv.lsx_vbsll_v([1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16], 1),
         [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15])
    eq_i(loongv.lsx_vbsrl_v([1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16], 1),
         [2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 0])
    let fr_a = [116, 124, 21, 48, 24, 119, 108, 103, 77, 95, 68, 76, 67, 82, 96, 17]
    let fr_b = [-124, 52, 31, 108, 33, 71, 22, 0, 38, 20, 6, 90, 41, 58, 51, 51]
    let fr_r = loongv.lsx_vfrstpi_b(fr_a, fr_b, 28)
    testing.equal(fr_r[12], 0)
    testing.equal(fr_r[1], 124)
    let fr2_r = loongv.lsx_vfrstp_h([10, 20, 30, 40, 50, 60, 70, 80],
                                    [5, 65500, 7, 8, 9, 10, 11, 12],
                                    [3, 0, 0, 0, 0, 0, 0, 0])
    testing.equal(fr2_r[3], 1)
    testing.equal(fr2_r[0], 10)

    // Floating point arithmetic and comparisons
    eq_f(loongv.lsx_vfadd_s([1.5, 2.0, 3.0, 4.0], [0.5, 1.0, 2.0, 3.0]), [2.0, 3.0, 5.0, 7.0])
    eq_f(loongv.lsx_vfsub_d([5.0, 6.0], [2.0, 1.5]), [3.0, 4.5])
    eq_f(loongv.lsx_vfmul_s([2.0, 3.0, 4.0, 5.0], [3.0, 4.0, 5.0, 2.0]), [6.0, 12.0, 20.0, 10.0])
    eq_f(loongv.lsx_vfdiv_d([8.0, 9.0], [2.0, 3.0]), [4.0, 3.0])
    eq_f(loongv.lsx_vfmax_s([1.0, 5.0, 3.0, 2.0], [4.0, 2.0, 3.0, 1.0]), [4.0, 5.0, 3.0, 2.0])
    eq_f(loongv.lsx_vfmin_d([1.0, 5.0], [4.0, 2.0]), [1.0, 2.0])
    let nan_res = loongv.lsx_vfmax_s([math.NAN, 1.0, math.NAN, 2.0], [5.0, math.NAN, math.NAN, 1.0])
    testing.equal(nan_res[0], 5.0)
    testing.equal(nan_res[1], 1.0)
    testing.is_true(nan_res[2] != nan_res[2])
    testing.equal(nan_res[3], 2.0)
    eq_f(loongv.lsx_vfmaxa_s([-5.0, 3.0, -2.0, 1.0], [4.0, -3.0, 2.0, -1.0]), [-5.0, 3.0, 2.0, 1.0])
    eq_f(loongv.lsx_vfmina_d([-5.0, 3.0], [4.0, -2.0]), [4.0, -2.0])
    eq_f(loongv.lsx_vfmadd_s([2.0, 1.0, 2.0, 2.0], [3.0, 2.0, 3.0, 3.0], [4.0, 5.0, 6.0, 7.0]),
         [10.0, 7.0, 12.0, 13.0])
    eq_f(loongv.lsx_vfmsub_s([2.0, 1.0, 2.0, 2.0], [3.0, 2.0, 3.0, 3.0], [4.0, 5.0, 6.0, 7.0]),
         [2.0, -3.0, 0.0, -1.0])
    eq_f(loongv.lsx_vfnmadd_s([2.0, 1.0, 2.0, 2.0], [3.0, 2.0, 3.0, 3.0], [4.0, 5.0, 6.0, 7.0]),
         [-10.0, -7.0, -12.0, -13.0])
    eq_f(loongv.lsx_vfnmsub_s([2.0, 1.0, 2.0, 2.0], [3.0, 2.0, 3.0, 3.0], [4.0, 5.0, 6.0, 7.0]),
         [-2.0, 3.0, 0.0, 1.0])
    eq_f(loongv.lsx_vfsqrt_s([4.0, 9.0, 16.0, 25.0]), [2.0, 3.0, 4.0, 5.0])
    eq_f(loongv.lsx_vfrecip_s([2.0, 4.0, 0.5, 0.25]), [0.5, 0.25, 2.0, 4.0])
    eq_f(loongv.lsx_vfrsqrt_s([4.0, 16.0, 64.0, 256.0]), [0.5, 0.25, 0.125, 0.0625])
    eq_f(loongv.lsx_vflogb_s([1.0, 2.0, 3.0, 0.5]), [0.0, 1.0, 1.0, -1.0])
    let logb0 = loongv.lsx_vflogb_s([0.0])
    testing.equal(logb0[0], -math.INFINITY)
    eq_f(loongv.lsx_vfrint_s([1.5, 2.5, -1.5, 2.4]), [2.0, 2.0, -2.0, 2.0])
    eq_f(loongv.lsx_vfrintrm_s([1.5, 2.5, -1.5, 2.4]), [1.0, 2.0, -2.0, 2.0])
    eq_f(loongv.lsx_vfrintrp_s([1.5, 2.5, -1.5, 2.4]), [2.0, 3.0, -1.0, 3.0])
    eq_f(loongv.lsx_vfrintrz_s([1.5, 2.5, -1.5, 2.4]), [1.0, 2.0, -1.0, 2.0])
    eq_i(loongv.lsx_vfclass_s([1.0, -0.0, 0.0, math.INFINITY]), [128, 32, 512, 64])
    eq_i(loongv.lsx_vfclass_s([-math.INFINITY, math.NAN, 0.0, 1.0]), [4, 2, 512, 128])
    eq_i(loongv.lsx_vfcmp_ceq_d([1.0, math.NAN], [1.0, math.NAN]), [-1, 0])
    eq_i(loongv.lsx_vfcmp_cult_s([math.NAN, 1.0], [5.0, 0.5]), [4294967295, 0])
    eq_i(loongv.lsx_vfcmp_cun_s([math.NAN, 1.0], [5.0, 0.5]), [4294967295, 0])

    // Conversions
    eq_f(loongv.lsx_vffint_s_w([1, 4294967294, 3, 4294967292]), [1.0, -2.0, 3.0, -4.0])
    eq_f(loongv.lsx_vffint_d_l([1, -2]), [1.0, -2.0])
    eq_f(loongv.lsx_vffint_d_lu([1, 2]), [1.0, 2.0])
    eq_f(loongv.lsx_vffint_s_l([10, 20], [30, 40]), [30.0, 40.0, 10.0, 20.0])
    eq_f(loongv.lsx_vffintl_d_w([1, 2, 3, 4]), [1.0, 2.0])
    eq_f(loongv.lsx_vffinth_d_w([1, 2, 3, 4]), [3.0, 4.0])
    eq_i(loongv.lsx_vfcvt_h_s([1.0, 2.0, 3.0, 4.0], [0.5, 1.5, 2.5, 3.5]),
         [14336, 15872, 16640, 17152, 15360, 16384, 16896, 17408])
    eq_f(loongv.lsx_vfcvt_s_d([1.0, 2.0], [0.5, 1.5]), [0.5, 1.5, 1.0, 2.0])
    eq_f(loongv.lsx_vfcvtl_s_h([15360, 16384, 16896, 17408, 14336, 15872, 16640, 17152]),
         [1.0, 2.0, 3.0, 4.0])
    eq_f(loongv.lsx_vfcvth_s_h([15360, 16384, 16896, 17408, 14336, 15872, 16640, 17152]),
         [0.5, 1.5, 2.5, 3.5])
    eq_f(loongv.lsx_vfcvtl_d_s([1.0, 2.0, 3.0, 4.0]), [1.0, 2.0])
    eq_f(loongv.lsx_vfcvth_d_s([1.0, 2.0, 3.0, 4.0]), [3.0, 4.0])
    eq_f(loongv.lasx_xvfcvt_s_d([1.0, 2.0, 3.0, 4.0], [0.5, 0.25, 0.125, 0.0625]),
         [0.5, 0.25, 1.0, 2.0, 0.125, 0.0625, 3.0, 4.0])
    eq_f(loongv.lasx_xvffinth_d_w([1, 2, 3, 4, 5, 6, 7, 8]), [3.0, 4.0, 7.0, 8.0])
    eq_f(loongv.lasx_xvffintl_d_w([1, 2, 3, 4, 5, 6, 7, 8]), [1.0, 2.0, 5.0, 6.0])
    eq_f(loongv.lasx_xvffint_s_l([1, 2, 3, 4], [10, 20, 30, 40]), [10.0, 20.0, 1.0, 2.0, 30.0, 40.0, 3.0, 4.0])
    eq_i(loongv.lsx_vftint_w_s([1.6, 2.4, -1.6, -2.4]), [2, 2, 4294967294, 4294967294])
    eq_i(loongv.lsx_vftintrz_w_s([1.6, 2.4, -1.6, -2.4]), [1, 2, 4294967295, 4294967294])
    eq_i(loongv.lsx_vftintrm_w_s([1.6, 2.4, -1.6, -2.4]), [1, 2, 4294967294, 4294967293])
    eq_i(loongv.lsx_vftintrp_w_s([1.6, 2.4, -1.6, -2.4]), [2, 3, 4294967295, 4294967294])
    eq_i(loongv.lsx_vftint_w_d([0.6, 0.2], [1.7, 2.2]), [2, 2, 1, 0])
    eq_i(loongv.lasx_xvftint_w_d([0.6, 0.2, 1.7, 2.2], [0.4, 0.1, 3.8, 1.2]), [0, 0, 1, 0, 4, 1, 2, 2])
    eq_i(loongv.lsx_vftintl_l_s([1.2, 2.7, 3.1, 4.9]), [1, 3])
    eq_i(loongv.lsx_vftinth_l_s([1.2, 2.7, 3.1, 4.9]), [3, 5])
    eq_i(loongv.lsx_vftint_l_d([1.5, 2.5]), [2, 2])

    // 128-bit casts, concat, extract and insert
    eq_f(loongv.lasx_cast_128_s([1.0, 2.0, 3.0, 4.0]), [1.0, 2.0, 3.0, 4.0, 0.0, 0.0, 0.0, 0.0])
    eq_f(loongv.lasx_concat_128_s([0.5, 1.5, 2.5, 3.5], [4.5, 5.5, 6.5, 7.5]),
         [0.5, 1.5, 2.5, 3.5, 4.5, 5.5, 6.5, 7.5])
    eq_f(loongv.lasx_extract_128_lo_s([0.5, 1.5, 2.5, 3.5, 4.5, 5.5, 6.5, 7.5]),
         [0.5, 1.5, 2.5, 3.5])
    eq_f(loongv.lasx_extract_128_hi_s([0.5, 1.5, 2.5, 3.5, 4.5, 5.5, 6.5, 7.5]),
         [4.5, 5.5, 6.5, 7.5])
    eq_f(loongv.lasx_insert_128_lo_s([1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0], [9.0, 10.0, 11.0, 12.0]),
         [9.0, 10.0, 11.0, 12.0, 5.0, 6.0, 7.0, 8.0])
    eq_f(loongv.lasx_insert_128_hi_s([1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0], [9.0, 10.0, 11.0, 12.0]),
         [1.0, 2.0, 3.0, 4.0, 9.0, 10.0, 11.0, 12.0])
    let cast_i = loongv.lasx_cast_128([1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16])
    testing.equal(cast_i.length(), 32)
    testing.equal(cast_i[0], 1)
    testing.equal(cast_i[15], 16)
    testing.equal(cast_i[16], 0)
    let cat_i = loongv.lasx_concat_128([1, 2], [3, 4])
    eq_i(cat_i, [1, 2, 3, 4])
    eq_i(loongv.lasx_extract_128_lo([1, 2, 3, 4]), [1, 2])
    eq_i(loongv.lasx_extract_128_hi([1, 2, 3, 4]), [3, 4])
    eq_i(loongv.lasx_insert_128_lo([1, 2, 3, 4], [9, 8]), [9, 8, 3, 4])
    eq_i(loongv.lasx_insert_128_hi([1, 2, 3, 4], [9, 8]), [1, 2, 9, 8])

    // vldi, memory loads/stores and load-replicate
    let v0 = loongv.lsx_vldi(0)
    testing.equal(v0.length(), 16)
    testing.equal(v0[0], 0)
    let vff = loongv.lsx_vldi(255)
    testing.equal(vff[0], 255)
    testing.equal(vff[15], 255)
    eq_i(loongv.lsx_vldi(1536),
         [0, 254, 0, 254, 0, 254, 0, 254, 0, 254, 0, 254, 0, 254, 0, 254])
    eq_i(loongv.lsx_vldi(2560),
         [0, 254, 255, 255, 0, 254, 255, 255, 0, 254, 255, 255, 0, 254, 255, 255])
    let vexp = loongv.lsx_vldi(6655)
    testing.equal(vexp[0], 255)
    testing.equal(vexp[15], 255)
    let mem = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15,
               16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31]
    eq_i(loongv.lsx_vld(mem, 8), [8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23])
    let mutable outmem = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                          0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    loongv.lsx_vst([1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16], outmem, 4)
    testing.equal(outmem[4], 1)
    testing.equal(outmem[5], 2)
    testing.equal(outmem[6], 3)
    testing.equal(outmem[7], 4)
    testing.equal(outmem[8], 5)
    testing.equal(outmem[19], 16)
    testing.equal(outmem[20], 0)
    eq_i(loongv.lsx_vldrepl_w(mem, 0), [50462976, 50462976, 50462976, 50462976])
    let mem2 = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    loongv.lsx_vstelm_w([10, 20, 30, 40], mem2, 4, 2)
    testing.equal(mem2[4], 30)
    testing.equal(mem2[5], 0)

    // Scalar operations
    testing.equal(loongv.crc_w_b_w(-1, -1), 16777215)
    testing.equal(loongv.crc_w_h_w(-1, -1), 65535)
    testing.equal(loongv.crc_w_w_w(-1, -1), 0)
    testing.equal(loongv.crc_w_d_w(-1, -1), 3736805603)
    testing.equal(loongv.crcc_w_b_w(-1, -1), 16777215)
    testing.equal(loongv.crcc_w_h_w(-1, -1), 65535)
    testing.equal(loongv.crcc_w_w_w(-1, -1), 0)
    testing.equal(loongv.crcc_w_d_w(-1, -1), 3080238136)
    testing.equal(loongv.frecipe_s(2.0), 0.5)
    testing.equal(loongv.frecipe_d(4.0), 0.25)
    testing.equal(loongv.frsqrte_s(4.0), 0.5)
    testing.equal(loongv.frsqrte_d(16.0), 0.25)
    testing.equal(loongv.cpucfg(0), 1)
    testing.equal(loongv.csrrd(0), 0)
    testing.equal(loongv.csrwr(5, 0), 0)
    testing.equal(loongv.csrrd(0), 5)
    testing.equal(loongv.csrxchg(15, 3, 0), 5)
    testing.equal(loongv.csrrd(0), 7)
    testing.equal(loongv.iocsrrd_b(0), 0)
    testing.equal(loongv.iocsrrd_h(0), 0)
    testing.equal(loongv.iocsrrd_w(0), 0)
    testing.equal(loongv.iocsrrd_d(0), 0)
    loongv.iocsrwr_w(0x12345678, 4)
    testing.equal(loongv.iocsrrd_w(4), 0x12345678)
    testing.equal(loongv.iocsrrd_b(4), 0x78)
    testing.equal(loongv.lddir(0, 0), 1)
    testing.equal(loongv.movfcsr2gr(0), 0)
    let (tl, tid) = loongv.rdtimel_w()
    testing.is_true(tl != 0 or tid == 0)
    testing.equal(tid, 0)
    let (th, tid2) = loongv.rdtimeh_w()
    testing.equal(tid2, 0)
    let (td, tid3) = loongv.rdtime_d()
    testing.is_true(td >= 0)
    testing.equal(tid3, 0)
    loongv.dbar(0)
    loongv.ibar(0)
    loongv.syscall(3)
    loongv.syscall(4)
    testing.equal(loongv.syscall_count(), 2)
    testing.equal(loongv.syscall_last(), 4)
    testing.equal(loongv.barrier_count(2), 1)
    testing.equal(loongv.barrier_count(3), 1)
    loongv.cacop(0, 0, 0)
    loongv.asrtle(0, 1)
    loongv.asrtgt(1, 0)
    loongv.ldpte(0, 0)
    loongv.iocsrwr_b(0, 0)
    loongv.iocsrwr_h(0, 0)
    loongv.iocsrwr_w(0, 0)
    loongv.iocsrwr_d(0, 0)
    loongv.movgr2fcsr(0, 0)

    write_string("loongv_test ok\n")
}
