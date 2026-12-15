// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Tests floating point arithmetic expressions

module main

import fmt
import testing

// manysub_ssa is designed to tickle bugs that depend on register
// pressure or unfriendly operand ordering in registers (and at
// least once it succeeded in this).
//
//x:noinline
function manysub_ssa(mutable a_1: float, mutable b_1: float, mutable c: float, mutable d: float) -> (float, float, float, float, float, float, float, float, float, float, float, float, float, float, float, float) {
    let mutable aa: float = 0.0
    let mutable ab: float = 0.0
    let mutable ac: float = 0.0
    let mutable ad: float = 0.0
    let mutable ba: float = 0.0
    let mutable bb: float = 0.0
    let mutable bc: float = 0.0
    let mutable bd: float = 0.0
    let mutable ca: float = 0.0
    let mutable cb: float = 0.0
    let mutable cc: float = 0.0
    let mutable cd: float = 0.0
    let mutable da: float = 0.0
    let mutable db: float = 0.0
    let mutable dc: float = 0.0
    let mutable dd: float = 0.0
    aa = (a_1 + 11.0) - a_1
    ab = a_1 - b_1
    ac = a_1 - c
    ad = a_1 - d
    ba = b_1 - a_1
    bb = (b_1 + 22.0) - b_1
    bc = b_1 - c
    bd = b_1 - d
    ca = c - a_1
    cb = c - b_1
    cc = (c + 33.0) - c
    cd = c - d
    da = d - a_1
    db = d - b_1
    dc = d - c
    dd = (d + 44.0) - d
    return (aa, ab, ac, ad, ba, bb, bc, bd, ca, cb, cc, cd, da, db, dc, dd)
}

// fpspill_ssa attempts to trigger a bug where phis with floating point values
// were stored in non-fp registers causing an error in doasm.
//
//x:noinline
function fpspill_ssa(mutable a_1: integer) -> float {
    let mutable ret = -1.0
    when a_1 is {
        0 => {
            ret = 1.0
        }
        1 => {
            ret = 1.1
        }
        2 => {
            ret = 1.2
        }
        3 => {
            ret = 1.3
        }
        4 => {
            ret = 1.4
        }
        5 => {
            ret = 1.5
        }
        6 => {
            ret = 1.6
        }
        7 => {
            ret = 1.7
        }
        8 => {
            ret = 1.8
        }
        9 => {
            ret = 1.9
        }
        10 => {
            ret = 1.10
        }
        11 => {
            ret = 1.11
        }
        12 => {
            ret = 1.12
        }
        13 => {
            ret = 1.13
        }
        14 => {
            ret = 1.14
        }
        15 => {
            ret = 1.15
        }
        16 => {
            ret = 1.16
        }
    }
    return ret
}

//x:noinline
function add64_ssa(mutable a_1: float, mutable b_1: float) -> float {
    return a_1 + b_1
}

//x:noinline
function mul64_ssa(mutable a_1: float, mutable b_1: float) -> float {
    return a_1 * b_1
}

//x:noinline
function sub64_ssa(mutable a_1: float, mutable b_1: float) -> float {
    return a_1 - b_1
}

//x:noinline
function div64_ssa(mutable a_1: float, mutable b_1: float) -> float {
    return a_1 / b_1
}

//x:noinline
function neg64_ssa(mutable a_1: float, mutable b_1: float) -> float {
    return -a_1 + (-1 * b_1)
}

//x:noinline
function add32_ssa(mutable a_1: float32, mutable b_1: float32) -> float32 {
    return a_1 + b_1
}

//x:noinline
function mul32_ssa(mutable a_1: float32, mutable b_1: float32) -> float32 {
    return a_1 * b_1
}

//x:noinline
function sub32_ssa(mutable a_1: float32, mutable b_1: float32) -> float32 {
    return a_1 - b_1
}

//x:noinline
function div32_ssa(mutable a_1: float32, mutable b_1: float32) -> float32 {
    return a_1 / b_1
}

//x:noinline
function neg32_ssa(mutable a_1: float32, mutable b_1: float32) -> float32 {
    return -a_1 + (-1 * b_1)
}

//x:noinline
function conv2_float64_ssa(mutable a_1: int8, mutable b_1: uint8, mutable c: int16, mutable d: uint16, mutable e: int32, mutable f: uint32, mutable g_1: int64, mutable h_1: uint64, mutable i: float32) -> (float, float, float, float, float, float, float, float, float) {
    let mutable aa: float = 0.0
    let mutable bb: float = 0.0
    let mutable cc: float = 0.0
    let mutable dd: float = 0.0
    let mutable ee: float = 0.0
    let mutable ff: float = 0.0
    let mutable gg: float = 0.0
    let mutable hh: float = 0.0
    let mutable ii: float = 0.0
    aa = (a_1 as float)
    bb = (b_1 as float)
    cc = (c as float)
    hh = (h_1 as float)
    dd = (d as float)
    ee = (e as float)
    ff = (f as float)
    gg = (g_1 as float)
    ii = (i as float)
    return (aa, bb, cc, dd, ee, ff, gg, hh, ii)
}

//x:noinline
function conv2_float32_ssa(mutable a_1: int8, mutable b_1: uint8, mutable c: int16, mutable d: uint16, mutable e: int32, mutable f: uint32, mutable g_1: int64, mutable h_1: uint64, mutable i: float) -> (float32, float32, float32, float32, float32, float32, float32, float32, float32) {
    let mutable aa: float32 = 0.0
    let mutable bb: float32 = 0.0
    let mutable cc: float32 = 0.0
    let mutable dd: float32 = 0.0
    let mutable ee: float32 = 0.0
    let mutable ff: float32 = 0.0
    let mutable gg: float32 = 0.0
    let mutable hh: float32 = 0.0
    let mutable ii: float32 = 0.0
    aa = (a_1 as float32)
    bb = (b_1 as float32)
    cc = (c as float32)
    dd = (d as float32)
    ee = (e as float32)
    ff = (f as float32)
    gg = (g_1 as float32)
    hh = (h_1 as float32)
    ii = (i as float32)
    return (aa, bb, cc, dd, ee, ff, gg, hh, ii)
}

function integer2float_conversions(mutable t: &testing::T) {
    {
        let (mutable a_1, mutable b_1, mutable c, mutable d, mutable e, mutable f, mutable g_1, mutable h_1, mutable i) = conv2_float64_ssa(0, 0, 0, 0, 0, 0, 0, 0, 0)
        expect_all64(t, "zero64", 0, a_1, b_1, c, d, e, f, g_1, h_1, i)
    }
    {
        let (mutable a_2, mutable b_2, mutable c_1, mutable d_1, mutable e_1, mutable f_1, mutable g_2, mutable h_2, mutable i_1) = conv2_float64_ssa(1, 1, 1, 1, 1, 1, 1, 1, 1)
        expect_all64(t, "one64", 1, a_2, b_2, c_1, d_1, e_1, f_1, g_2, h_2, i_1)
    }
    {
        let (mutable a_3, mutable b_3, mutable c_2, mutable d_2, mutable e_2, mutable f_2, mutable g_3, mutable h_3, mutable i_2) = conv2_float32_ssa(0, 0, 0, 0, 0, 0, 0, 0, 0)
        expect_all32(t, "zero32", 0, a_3, b_3, c_2, d_2, e_2, f_2, g_3, h_3, i_2)
    }
    {
        let (mutable a_4, mutable b_4, mutable c_3, mutable d_3, mutable e_3, mutable f_3, mutable g_4, mutable h_4, mutable i_3) = conv2_float32_ssa(1, 1, 1, 1, 1, 1, 1, 1, 1)
        expect_all32(t, "one32", 1, a_4, b_4, c_3, d_3, e_3, f_3, g_4, h_4, i_3)
    }
    {
        let (mutable a_5, mutable b_5, mutable c_4, mutable d_4, mutable e_4, mutable f_4, mutable g_5, mutable h_5, mutable i_4) = conv2_float64_ssa(127, 255, 32767, 65535, 0x7fffffff, 0xffffffff, 0x7fffFFFFffffFFFF, 0xffffFFFFffffFFFF, 3.402823e38)
        expect64(t, "a", a_5, 127)
        expect64(t, "b", b_5, 255)
        expect64(t, "c", c_4, 32767)
        expect64(t, "d", d_4, 65535)
        expect64(t, "e", e_4, ((0x7fffffff as int32) as float))
        expect64(t, "f", f_4, ((0xffffffff as uint32) as float))
        expect64(t, "g", g_5, ((0x7fffffffffffffff as int64) as float))
        expect64(t, "h", h_5, ((0xffffffffffffffff as uint64) as float))
        expect64(t, "i", i_4, ((3.402823e38 as float32) as float))
    }
    {
        let (mutable a_6, mutable b_6, mutable c_5, mutable d_5, mutable e_5, mutable f_5, mutable g_6, mutable h_6, mutable i_5) = conv2_float64_ssa(-128, 254, -32768, 65534, ~0x7fffffff, 0xfffffffe, ~0x7fffFFFFffffFFFF, 0xffffFFFFffffF401, 1.5e-45)
        expect64(t, "a", a_6, -128)
        expect64(t, "b", b_6, 254)
        expect64(t, "c", c_5, -32768)
        expect64(t, "d", d_5, 65534)
        expect64(t, "e", e_5, ((~(0x7fffffff as int32)) as float))
        expect64(t, "f", f_5, ((0xfffffffe as uint32) as float))
        expect64(t, "g", g_6, ((~(0x7fffffffffffffff as int64)) as float))
        expect64(t, "h", h_6, ((0xfffffffffffff401 as uint64) as float))
        expect64(t, "i", i_5, ((1.5e-45 as float32) as float))
    }
    {
        let (mutable a_7, mutable b_7, mutable c_6, mutable d_6, mutable e_6, mutable f_6, mutable g_7, mutable h_7, mutable i_6) = conv2_float32_ssa(127, 255, 32767, 65535, 0x7fffffff, 0xffffffff, 0x7fffFFFFffffFFFF, 0xffffFFFFffffFFFF, 3.402823e38)
        expect32(t, "a", a_7, 127)
        expect32(t, "b", b_7, 255)
        expect32(t, "c", c_6, 32767)
        expect32(t, "d", d_6, 65535)
        expect32(t, "e", e_6, ((0x7fffffff as int32) as float32))
        expect32(t, "f", f_6, ((0xffffffff as uint32) as float32))
        expect32(t, "g", g_7, ((0x7fffffffffffffff as int64) as float32))
        expect32(t, "h", h_7, ((0xffffffffffffffff as uint64) as float32))
        expect32(t, "i", i_6, ((3.402823e38 as float) as float32))
    }
    {
        let (mutable a_8, mutable b_8, mutable c_7, mutable d_7, mutable e_7, mutable f_7, mutable g_8, mutable h_8, mutable i_7) = conv2_float32_ssa(-128, 254, -32768, 65534, ~0x7fffffff, 0xfffffffe, ~0x7fffFFFFffffFFFF, 0xffffFFFFffffF401, 1.5e-45)
        expect32(t, "a", a_8, -128)
        expect32(t, "b", b_8, 254)
        expect32(t, "c", c_7, -32768)
        expect32(t, "d", d_7, 65534)
        expect32(t, "e", e_7, ((~(0x7fffffff as int32)) as float32))
        expect32(t, "f", f_7, ((0xfffffffe as uint32) as float32))
        expect32(t, "g", g_8, ((~(0x7fffffffffffffff as int64)) as float32))
        expect32(t, "h", h_8, ((0xfffffffffffff401 as uint64) as float32))
        expect32(t, "i", i_7, ((1.5e-45 as float) as float32))
    }
}

function multiply_add(mutable t: &testing::T) {
    {
        let mutable tests_1 = ([struct { x: float32, y: float32, z: float32, res: float32 }; 10]) { struct { x: float32, y: float32, z: float32, res: float32 } { x: 0.6046603, y: 0.9405091, z: 0.6645601, res: 1.2332485 }, struct { x: float32, y: float32, z: float32, res: float32 } { x: 0.67908466, y: 0.21855305, z: 0.20318687, res: 0.3516029 }, struct { x: float32, y: float32, z: float32, res: float32 } { x: 0.29311424, y: 0.29708257, z: 0.752573, res: 0.8396522 }, struct { x: float32, y: float32, z: float32, res: float32 } { x: 0.5305857, y: 0.2535405, z: 0.282081, res: 0.41660595 }, struct { x: float32, y: float32, z: float32, res: float32 } { x: 0.29711226, y: 0.89436173, z: 0.097454615, res: 0.36318043 }, struct { x: float32, y: float32, z: float32, res: float32 } { x: 0.6810783, y: 0.24151509, z: 0.31152245, res: 0.47601312 }, struct { x: float32, y: float32, z: float32, res: float32 } { x: 0.73023146, y: 0.18292491, z: 0.4283571, res: 0.5619346 }, struct { x: float32, y: float32, z: float32, res: float32 } { x: 0.89634174, y: 0.32208398, z: 0.7211478, res: 1.009845 }, struct { x: float32, y: float32, z: float32, res: float32 } { x: 0.6280982, y: 0.12675293, z: 0.2813303, res: 0.36094356 }, struct { x: float32, y: float32, z: float32, res: float32 } { x: 0.29400632, y: 0.75316125, z: 0.15096405, res: 0.3723982 } }
        let mutable check = function(mutable s_1: string, mutable got: float32, mutable expected: float32) {
            if got != expected {
                fmt::printf("multiplyAdd: %s, expected %g, got %g\n", s_1, expected, got)
            }
        }
        for t_1 in tests_1 {
            check(fmt::sprintf("float32(%v * %v) + %v", t_1.x, t_1.y, t_1.z), function(mutable x: float32, mutable y: float32, mutable z: float32) -> float32 {
                return ((x * y) as float32) + z
            }(t_1.x, t_1.y, t_1.z), t_1.res)
            check(fmt::sprintf("%v += float32(%v * %v)", t_1.z, t_1.x, t_1.y), function(mutable x_1: float32, mutable y_1: float32, mutable z_1: float32) -> float32 {
                z_1 += ((x_1 * y_1) as float32)
                return z_1
            }(t_1.x, t_1.y, t_1.z), t_1.res)
        }
    }
    {
        let mutable tests_2 = ([struct { x: float, y: float, z: float, res: float }; 10]) { struct { x: float, y: float, z: float, res: float } { x: 0.4688898449024232, y: 0.28303415118044517, z: 0.29310185733681576, res: 0.42581369658590373 }, struct { x: float, y: float, z: float, res: float } { x: 0.7886049150193449, y: 0.3618054804803169, z: 0.8805431227416171, res: 1.1658647029293308 }, struct { x: float, y: float, z: float, res: float } { x: 0.7302314772948083, y: 0.18292491645390843, z: 0.4283570818068078, res: 0.5619346137829748 }, struct { x: float, y: float, z: float, res: float } { x: 0.6908388315056789, y: 0.7109071952999951, z: 0.5637795958152644, res: 1.0549018919252924 }, struct { x: float, y: float, z: float, res: float } { x: 0.4584424785756506, y: 0.6001655953233308, z: 0.02626515060968944, res: 0.3014065536855481 }, struct { x: float, y: float, z: float, res: float } { x: 0.539210105890946, y: 0.9756748149873165, z: 0.7507630564795985, res: 1.2768567767840384 }, struct { x: float, y: float, z: float, res: float } { x: 0.7830349733960021, y: 0.3932509992288867, z: 0.1304138461737918, res: 0.4383431318929343 }, struct { x: float, y: float, z: float, res: float } { x: 0.6841751300974551, y: 0.6530402051353608, z: 0.524499759549865, res: 0.9712936268572192 }, struct { x: float, y: float, z: float, res: float } { x: 0.3691117091643448, y: 0.826454125634742, z: 0.34768170859156955, res: 0.6527356034505334 }, struct { x: float, y: float, z: float, res: float } { x: 0.16867966833433606, y: 0.33136826030698385, z: 0.8279280961505588, res: 0.8838231843956668 } }
        let mutable check_1 = function(mutable s_2: string, mutable got_1: float, mutable expected_1: float) {
            if got_1 != expected_1 {
                fmt::printf("multiplyAdd: %s, expected %g, got %g\n", s_2, expected_1, got_1)
            }
        }
        for t_2 in tests_2 {
            check_1(fmt::sprintf("float64(%v * %v) + %v", t_2.x, t_2.y, t_2.z), function(mutable x_2: float, mutable y_2: float, mutable z_2: float) -> float {
                return ((x_2 * y_2) as float) + z_2
            }(t_2.x, t_2.y, t_2.z), t_2.res)
            check_1(fmt::sprintf("%v += float64(%v * %v)", t_2.z, t_2.x, t_2.y), function(mutable x_3: float, mutable y_3: float, mutable z_3: float) -> float {
                z_3 += ((x_3 * y_3) as float)
                return z_3
            }(t_2.x, t_2.y, t_2.z), t_2.res)
        }
    }
    {
        let mutable tests_3 = ([struct { x: float, y: float, res: complex64 }; 10]) { struct { x: float, y: float, res: complex64 } { x: 0.6046602879796196, y: 0.9405090880450124, res: (2.754489951983871 + 3i) }, struct { x: float, y: float, res: complex64 } { x: 0.09696951891448456, y: 0.30091186058528707, res: (0.5918204173287407 + 3i) }, struct { x: float, y: float, res: complex64 } { x: 0.544155573000885, y: 0.27850762181610883, res: (1.910974340818764 + 3i) }, struct { x: float, y: float, res: complex64 } { x: 0.9769168685862624, y: 0.07429099894984302, res: (3.0050416047086297 + 3i) }, struct { x: float, y: float, res: complex64 } { x: 0.9269868035744142, y: 0.9549454404167818, res: (3.735905851140024 + 3i) }, struct { x: float, y: float, res: complex64 } { x: 0.7109071952999951, y: 0.5637795958152644, res: (2.69650118171525 + 3i) }, struct { x: float, y: float, res: complex64 } { x: 0.7558235074915978, y: 0.40380328579570035, res: (2.671273808270494 + 3i) }, struct { x: float, y: float, res: complex64 } { x: 0.13065111702897217, y: 0.9859647293402467, res: (1.3779180804271633 + 3i) }, struct { x: float, y: float, res: complex64 } { x: 0.8963417453962161, y: 0.3220839705208817, res: (3.0111092067095298 + 3i) }, struct { x: float, y: float, res: complex64 } { x: 0.39998376285699544, y: 0.497868113342702, res: (1.697819401913688 + 3i) } }
        let mutable check_2 = function(mutable s_3: string, mutable got_2: complex64, mutable expected_2: complex64) {
            if got_2 != expected_2 {
                fmt::printf("multiplyAdd: %s, expected %v, got %v\n", s_3, expected_2, got_2)
            }
        }
        for t_3 in tests_3 {
            check_2(fmt::sprintf("complex128(complex(%v, 1)*3) + complex(%v, 0)", t_3.x, t_3.y), function(mutable x_4: float, mutable y_4: float) -> complex64 {
                return ((complex(x_4, 1) * 3) as complex64) + complex(y_4, 0)
            }(t_3.x, t_3.y), t_3.res)
            check_2(fmt::sprintf("z := complex(%v, 1); z += complex128(complex(%v, 1) * 3)", t_3.y, t_3.x), function(mutable x_5: float, mutable y_5: float) -> complex64 {
                let mutable z_4 = complex(y_5, 0)
                z_4 += ((complex(x_5, 1) * 3) as complex64)
                return z_4
            }(t_3.x, t_3.y), t_3.res)
        }
    }
}

const AA = 0x1000000000000000
const AB = 0x100000000000000
const AC = 0x10000000000000
const AD = 0x1000000000000
const BA = 0x100000000000
const BB = 0x10000000000
const BC = 0x1000000000
const BD = 0x100000000
const CA = 0x10000000
const CB = 0x1000000
const CC = 0x100000
const CD = 0x10000
const DA = 0x1000
const DB = 0x100
const DC = 0x10
const DD = 0x1

//x:noinline
function compares64_ssa(mutable a_1: float, mutable b_1: float, mutable c: float, mutable d: float) -> (uint64, uint64, uint64, uint64, uint64, uint64) {
    let mutable lt_1: uint64 = 0
    let mutable le_1: uint64 = 0
    let mutable eq_1: uint64 = 0
    let mutable ne_1: uint64 = 0
    let mutable ge_1: uint64 = 0
    let mutable gt_1: uint64 = 0
    if a_1 < a_1 {
        lt_1 += AA
    }
    if a_1 < b_1 {
        lt_1 += AB
    }
    if a_1 < c {
        lt_1 += AC
    }
    if a_1 < d {
        lt_1 += AD
    }
    if b_1 < a_1 {
        lt_1 += BA
    }
    if b_1 < b_1 {
        lt_1 += BB
    }
    if b_1 < c {
        lt_1 += BC
    }
    if b_1 < d {
        lt_1 += BD
    }
    if c < a_1 {
        lt_1 += CA
    }
    if c < b_1 {
        lt_1 += CB
    }
    if c < c {
        lt_1 += CC
    }
    if c < d {
        lt_1 += CD
    }
    if d < a_1 {
        lt_1 += DA
    }
    if d < b_1 {
        lt_1 += DB
    }
    if d < c {
        lt_1 += DC
    }
    if d < d {
        lt_1 += DD
    }
    if a_1 <= a_1 {
        le_1 += AA
    }
    if a_1 <= b_1 {
        le_1 += AB
    }
    if a_1 <= c {
        le_1 += AC
    }
    if a_1 <= d {
        le_1 += AD
    }
    if b_1 <= a_1 {
        le_1 += BA
    }
    if b_1 <= b_1 {
        le_1 += BB
    }
    if b_1 <= c {
        le_1 += BC
    }
    if b_1 <= d {
        le_1 += BD
    }
    if c <= a_1 {
        le_1 += CA
    }
    if c <= b_1 {
        le_1 += CB
    }
    if c <= c {
        le_1 += CC
    }
    if c <= d {
        le_1 += CD
    }
    if d <= a_1 {
        le_1 += DA
    }
    if d <= b_1 {
        le_1 += DB
    }
    if d <= c {
        le_1 += DC
    }
    if d <= d {
        le_1 += DD
    }
    if a_1 == a_1 {
        eq_1 += AA
    }
    if a_1 == b_1 {
        eq_1 += AB
    }
    if a_1 == c {
        eq_1 += AC
    }
    if a_1 == d {
        eq_1 += AD
    }
    if b_1 == a_1 {
        eq_1 += BA
    }
    if b_1 == b_1 {
        eq_1 += BB
    }
    if b_1 == c {
        eq_1 += BC
    }
    if b_1 == d {
        eq_1 += BD
    }
    if c == a_1 {
        eq_1 += CA
    }
    if c == b_1 {
        eq_1 += CB
    }
    if c == c {
        eq_1 += CC
    }
    if c == d {
        eq_1 += CD
    }
    if d == a_1 {
        eq_1 += DA
    }
    if d == b_1 {
        eq_1 += DB
    }
    if d == c {
        eq_1 += DC
    }
    if d == d {
        eq_1 += DD
    }
    if a_1 != a_1 {
        ne_1 += AA
    }
    if a_1 != b_1 {
        ne_1 += AB
    }
    if a_1 != c {
        ne_1 += AC
    }
    if a_1 != d {
        ne_1 += AD
    }
    if b_1 != a_1 {
        ne_1 += BA
    }
    if b_1 != b_1 {
        ne_1 += BB
    }
    if b_1 != c {
        ne_1 += BC
    }
    if b_1 != d {
        ne_1 += BD
    }
    if c != a_1 {
        ne_1 += CA
    }
    if c != b_1 {
        ne_1 += CB
    }
    if c != c {
        ne_1 += CC
    }
    if c != d {
        ne_1 += CD
    }
    if d != a_1 {
        ne_1 += DA
    }
    if d != b_1 {
        ne_1 += DB
    }
    if d != c {
        ne_1 += DC
    }
    if d != d {
        ne_1 += DD
    }
    if a_1 >= a_1 {
        ge_1 += AA
    }
    if a_1 >= b_1 {
        ge_1 += AB
    }
    if a_1 >= c {
        ge_1 += AC
    }
    if a_1 >= d {
        ge_1 += AD
    }
    if b_1 >= a_1 {
        ge_1 += BA
    }
    if b_1 >= b_1 {
        ge_1 += BB
    }
    if b_1 >= c {
        ge_1 += BC
    }
    if b_1 >= d {
        ge_1 += BD
    }
    if c >= a_1 {
        ge_1 += CA
    }
    if c >= b_1 {
        ge_1 += CB
    }
    if c >= c {
        ge_1 += CC
    }
    if c >= d {
        ge_1 += CD
    }
    if d >= a_1 {
        ge_1 += DA
    }
    if d >= b_1 {
        ge_1 += DB
    }
    if d >= c {
        ge_1 += DC
    }
    if d >= d {
        ge_1 += DD
    }
    if a_1 > a_1 {
        gt_1 += AA
    }
    if a_1 > b_1 {
        gt_1 += AB
    }
    if a_1 > c {
        gt_1 += AC
    }
    if a_1 > d {
        gt_1 += AD
    }
    if b_1 > a_1 {
        gt_1 += BA
    }
    if b_1 > b_1 {
        gt_1 += BB
    }
    if b_1 > c {
        gt_1 += BC
    }
    if b_1 > d {
        gt_1 += BD
    }
    if c > a_1 {
        gt_1 += CA
    }
    if c > b_1 {
        gt_1 += CB
    }
    if c > c {
        gt_1 += CC
    }
    if c > d {
        gt_1 += CD
    }
    if d > a_1 {
        gt_1 += DA
    }
    if d > b_1 {
        gt_1 += DB
    }
    if d > c {
        gt_1 += DC
    }
    if d > d {
        gt_1 += DD
    }
    return (lt_1, le_1, eq_1, ne_1, ge_1, gt_1)
}

//x:noinline
function compares32_ssa(mutable a_1: float32, mutable b_1: float32, mutable c: float32, mutable d: float32) -> (uint64, uint64, uint64, uint64, uint64, uint64) {
    let mutable lt_1: uint64 = 0
    let mutable le_1: uint64 = 0
    let mutable eq_1: uint64 = 0
    let mutable ne_1: uint64 = 0
    let mutable ge_1: uint64 = 0
    let mutable gt_1: uint64 = 0
    if a_1 < a_1 {
        lt_1 += AA
    }
    if a_1 < b_1 {
        lt_1 += AB
    }
    if a_1 < c {
        lt_1 += AC
    }
    if a_1 < d {
        lt_1 += AD
    }
    if b_1 < a_1 {
        lt_1 += BA
    }
    if b_1 < b_1 {
        lt_1 += BB
    }
    if b_1 < c {
        lt_1 += BC
    }
    if b_1 < d {
        lt_1 += BD
    }
    if c < a_1 {
        lt_1 += CA
    }
    if c < b_1 {
        lt_1 += CB
    }
    if c < c {
        lt_1 += CC
    }
    if c < d {
        lt_1 += CD
    }
    if d < a_1 {
        lt_1 += DA
    }
    if d < b_1 {
        lt_1 += DB
    }
    if d < c {
        lt_1 += DC
    }
    if d < d {
        lt_1 += DD
    }
    if a_1 <= a_1 {
        le_1 += AA
    }
    if a_1 <= b_1 {
        le_1 += AB
    }
    if a_1 <= c {
        le_1 += AC
    }
    if a_1 <= d {
        le_1 += AD
    }
    if b_1 <= a_1 {
        le_1 += BA
    }
    if b_1 <= b_1 {
        le_1 += BB
    }
    if b_1 <= c {
        le_1 += BC
    }
    if b_1 <= d {
        le_1 += BD
    }
    if c <= a_1 {
        le_1 += CA
    }
    if c <= b_1 {
        le_1 += CB
    }
    if c <= c {
        le_1 += CC
    }
    if c <= d {
        le_1 += CD
    }
    if d <= a_1 {
        le_1 += DA
    }
    if d <= b_1 {
        le_1 += DB
    }
    if d <= c {
        le_1 += DC
    }
    if d <= d {
        le_1 += DD
    }
    if a_1 == a_1 {
        eq_1 += AA
    }
    if a_1 == b_1 {
        eq_1 += AB
    }
    if a_1 == c {
        eq_1 += AC
    }
    if a_1 == d {
        eq_1 += AD
    }
    if b_1 == a_1 {
        eq_1 += BA
    }
    if b_1 == b_1 {
        eq_1 += BB
    }
    if b_1 == c {
        eq_1 += BC
    }
    if b_1 == d {
        eq_1 += BD
    }
    if c == a_1 {
        eq_1 += CA
    }
    if c == b_1 {
        eq_1 += CB
    }
    if c == c {
        eq_1 += CC
    }
    if c == d {
        eq_1 += CD
    }
    if d == a_1 {
        eq_1 += DA
    }
    if d == b_1 {
        eq_1 += DB
    }
    if d == c {
        eq_1 += DC
    }
    if d == d {
        eq_1 += DD
    }
    if a_1 != a_1 {
        ne_1 += AA
    }
    if a_1 != b_1 {
        ne_1 += AB
    }
    if a_1 != c {
        ne_1 += AC
    }
    if a_1 != d {
        ne_1 += AD
    }
    if b_1 != a_1 {
        ne_1 += BA
    }
    if b_1 != b_1 {
        ne_1 += BB
    }
    if b_1 != c {
        ne_1 += BC
    }
    if b_1 != d {
        ne_1 += BD
    }
    if c != a_1 {
        ne_1 += CA
    }
    if c != b_1 {
        ne_1 += CB
    }
    if c != c {
        ne_1 += CC
    }
    if c != d {
        ne_1 += CD
    }
    if d != a_1 {
        ne_1 += DA
    }
    if d != b_1 {
        ne_1 += DB
    }
    if d != c {
        ne_1 += DC
    }
    if d != d {
        ne_1 += DD
    }
    if a_1 >= a_1 {
        ge_1 += AA
    }
    if a_1 >= b_1 {
        ge_1 += AB
    }
    if a_1 >= c {
        ge_1 += AC
    }
    if a_1 >= d {
        ge_1 += AD
    }
    if b_1 >= a_1 {
        ge_1 += BA
    }
    if b_1 >= b_1 {
        ge_1 += BB
    }
    if b_1 >= c {
        ge_1 += BC
    }
    if b_1 >= d {
        ge_1 += BD
    }
    if c >= a_1 {
        ge_1 += CA
    }
    if c >= b_1 {
        ge_1 += CB
    }
    if c >= c {
        ge_1 += CC
    }
    if c >= d {
        ge_1 += CD
    }
    if d >= a_1 {
        ge_1 += DA
    }
    if d >= b_1 {
        ge_1 += DB
    }
    if d >= c {
        ge_1 += DC
    }
    if d >= d {
        ge_1 += DD
    }
    if a_1 > a_1 {
        gt_1 += AA
    }
    if a_1 > b_1 {
        gt_1 += AB
    }
    if a_1 > c {
        gt_1 += AC
    }
    if a_1 > d {
        gt_1 += AD
    }
    if b_1 > a_1 {
        gt_1 += BA
    }
    if b_1 > b_1 {
        gt_1 += BB
    }
    if b_1 > c {
        gt_1 += BC
    }
    if b_1 > d {
        gt_1 += BD
    }
    if c > a_1 {
        gt_1 += CA
    }
    if c > b_1 {
        gt_1 += CB
    }
    if c > c {
        gt_1 += CC
    }
    if c > d {
        gt_1 += CD
    }
    if d > a_1 {
        gt_1 += DA
    }
    if d > b_1 {
        gt_1 += DB
    }
    if d > c {
        gt_1 += DC
    }
    if d > d {
        gt_1 += DD
    }
    return (lt_1, le_1, eq_1, ne_1, ge_1, gt_1)
}

//x:noinline
function le64_ssa(mutable x: float, mutable y: float) -> boolean {
    return x <= y
}

//x:noinline
function ge64_ssa(mutable x: float, mutable y: float) -> boolean {
    return x >= y
}

//x:noinline
function lt64_ssa(mutable x: float, mutable y: float) -> boolean {
    return x < y
}

//x:noinline
function gt64_ssa(mutable x: float, mutable y: float) -> boolean {
    return x > y
}

//x:noinline
function eq64_ssa(mutable x: float, mutable y: float) -> boolean {
    return x == y
}

//x:noinline
function ne64_ssa(mutable x: float, mutable y: float) -> boolean {
    return x != y
}

//x:noinline
function eqbr64_ssa(mutable x: float, mutable y: float) -> float {
    if x == y {
        return 17
    }
    return 42
}

//x:noinline
function nebr64_ssa(mutable x: float, mutable y: float) -> float {
    if x != y {
        return 17
    }
    return 42
}

//x:noinline
function gebr64_ssa(mutable x: float, mutable y: float) -> float {
    if x >= y {
        return 17
    }
    return 42
}

//x:noinline
function lebr64_ssa(mutable x: float, mutable y: float) -> float {
    if x <= y {
        return 17
    }
    return 42
}

//x:noinline
function ltbr64_ssa(mutable x: float, mutable y: float) -> float {
    if x < y {
        return 17
    }
    return 42
}

//x:noinline
function gtbr64_ssa(mutable x: float, mutable y: float) -> float {
    if x > y {
        return 17
    }
    return 42
}

//x:noinline
function le32_ssa(mutable x: float32, mutable y: float32) -> boolean {
    return x <= y
}

//x:noinline
function ge32_ssa(mutable x: float32, mutable y: float32) -> boolean {
    return x >= y
}

//x:noinline
function lt32_ssa(mutable x: float32, mutable y: float32) -> boolean {
    return x < y
}

//x:noinline
function gt32_ssa(mutable x: float32, mutable y: float32) -> boolean {
    return x > y
}

//x:noinline
function eq32_ssa(mutable x: float32, mutable y: float32) -> boolean {
    return x == y
}

//x:noinline
function ne32_ssa(mutable x: float32, mutable y: float32) -> boolean {
    return x != y
}

//x:noinline
function eqbr32_ssa(mutable x: float32, mutable y: float32) -> float32 {
    if x == y {
        return 17
    }
    return 42
}

//x:noinline
function nebr32_ssa(mutable x: float32, mutable y: float32) -> float32 {
    if x != y {
        return 17
    }
    return 42
}

//x:noinline
function gebr32_ssa(mutable x: float32, mutable y: float32) -> float32 {
    if x >= y {
        return 17
    }
    return 42
}

//x:noinline
function lebr32_ssa(mutable x: float32, mutable y: float32) -> float32 {
    if x <= y {
        return 17
    }
    return 42
}

//x:noinline
function ltbr32_ssa(mutable x: float32, mutable y: float32) -> float32 {
    if x < y {
        return 17
    }
    return 42
}

//x:noinline
function gtbr32_ssa(mutable x: float32, mutable y: float32) -> float32 {
    if x > y {
        return 17
    }
    return 42
}

//x:noinline
export function f32tou8_ssa(mutable x: float32) -> uint8 {
    return (x as uint8)
}

//x:noinline
export function f32toi8_ssa(mutable x: float32) -> int8 {
    return (x as int8)
}

//x:noinline
export function f32tou16_ssa(mutable x: float32) -> uint16 {
    return (x as uint16)
}

//x:noinline
export function f32toi16_ssa(mutable x: float32) -> int16 {
    return (x as int16)
}

//x:noinline
export function f32tou32_ssa(mutable x: float32) -> uint32 {
    return (x as uint32)
}

//x:noinline
export function f32toi32_ssa(mutable x: float32) -> int32 {
    return (x as int32)
}

//x:noinline
export function f32tou64_ssa(mutable x: float32) -> uint64 {
    return (x as uint64)
}

//x:noinline
export function f32toi64_ssa(mutable x: float32) -> int64 {
    return (x as int64)
}

//x:noinline
export function f64tou8_ssa(mutable x: float) -> uint8 {
    return (x as uint8)
}

//x:noinline
export function f64toi8_ssa(mutable x: float) -> int8 {
    return (x as int8)
}

//x:noinline
export function f64tou16_ssa(mutable x: float) -> uint16 {
    return (x as uint16)
}

//x:noinline
export function f64toi16_ssa(mutable x: float) -> int16 {
    return (x as int16)
}

//x:noinline
export function f64tou32_ssa(mutable x: float) -> uint32 {
    return (x as uint32)
}

//x:noinline
export function f64toi32_ssa(mutable x: float) -> int32 {
    return (x as int32)
}

//x:noinline
export function f64tou64_ssa(mutable x: float) -> uint64 {
    return (x as uint64)
}

//x:noinline
export function f64toi64_ssa(mutable x: float) -> int64 {
    return (x as int64)
}

function floats_to_ints(mutable t: &testing::T, mutable x: float, mutable expected: int64) {
    let mutable y = (x as float32)
    expect_int64(t, "F64toI8", (f64toi8_ssa(x) as int64), expected)
    expect_int64(t, "F64toI16", (f64toi16_ssa(x) as int64), expected)
    expect_int64(t, "F64toI32", (f64toi32_ssa(x) as int64), expected)
    expect_int64(t, "F64toI64", (f64toi64_ssa(x) as int64), expected)
    expect_int64(t, "F32toI8", (f32toi8_ssa(y) as int64), expected)
    expect_int64(t, "F32toI16", (f32toi16_ssa(y) as int64), expected)
    expect_int64(t, "F32toI32", (f32toi32_ssa(y) as int64), expected)
    expect_int64(t, "F32toI64", (f32toi64_ssa(y) as int64), expected)
}

function floats_to_uints(mutable t: &testing::T, mutable x: float, mutable expected: uint64) {
    let mutable y = (x as float32)
    expect_uint64(t, "F64toU8", (f64tou8_ssa(x) as uint64), expected)
    expect_uint64(t, "F64toU16", (f64tou16_ssa(x) as uint64), expected)
    expect_uint64(t, "F64toU32", (f64tou32_ssa(x) as uint64), expected)
    expect_uint64(t, "F64toU64", (f64tou64_ssa(x) as uint64), expected)
    expect_uint64(t, "F32toU8", (f32tou8_ssa(y) as uint64), expected)
    expect_uint64(t, "F32toU16", (f32tou16_ssa(y) as uint64), expected)
    expect_uint64(t, "F32toU32", (f32tou32_ssa(y) as uint64), expected)
    expect_uint64(t, "F32toU64", (f32tou64_ssa(y) as uint64), expected)
}

function floating_to_integer_conversions_test(mutable t: &testing::T) {
    floats_to_ints(t, 0.0, 0)
    floats_to_ints(t, 0.5, 0)
    floats_to_ints(t, 0.9, 0)
    floats_to_ints(t, 1.0, 1)
    floats_to_ints(t, 1.5, 1)
    floats_to_ints(t, 127.0, 127)
    floats_to_ints(t, -1.0, -1)
    floats_to_ints(t, -128.0, -128)
    floats_to_uints(t, 0.0, 0)
    floats_to_uints(t, 1.0, 1)
    floats_to_uints(t, 255.0, 255)
    {
        let mutable j = (0 as uint)
        while j < 24 {
            let mutable v = ((1 << 62) as int64) | ((1 << (62 - j)) as int64)
            let mutable w = (v as uint64)
            let mutable f = (v as float32)
            let mutable d = (v as float)
            expect_uint64(t, "2**62...", f32tou64_ssa(f), w)
            expect_uint64(t, "2**62...", f64tou64_ssa(d), w)
            expect_int64(t, "2**62...", f32toi64_ssa(f), v)
            expect_int64(t, "2**62...", f64toi64_ssa(d), v)
            expect_int64(t, "2**62...", f32toi64_ssa(-f), -v)
            expect_int64(t, "2**62...", f64toi64_ssa(-d), -v)
            w += w
            f += f
            d += d
            expect_uint64(t, "2**63...", f32tou64_ssa(f), w)
            expect_uint64(t, "2**63...", f64tou64_ssa(d), w)
            j += 1
        }
    }
    {
        let mutable j_1 = (0 as uint)
        while j_1 < 16 {
            let mutable v_1 = ((1 << 30) as int32) | ((1 << (30 - j_1)) as int32)
            let mutable w_1 = (v_1 as uint32)
            let mutable f_1 = (v_1 as float32)
            let mutable d_1 = (v_1 as float)
            expect_uint32(t, "2**30...", f32tou32_ssa(f_1), w_1)
            expect_uint32(t, "2**30...", f64tou32_ssa(d_1), w_1)
            expect_int32(t, "2**30...", f32toi32_ssa(f_1), v_1)
            expect_int32(t, "2**30...", f64toi32_ssa(d_1), v_1)
            expect_int32(t, "2**30...", f32toi32_ssa(-f_1), -v_1)
            expect_int32(t, "2**30...", f64toi32_ssa(-d_1), -v_1)
            w_1 += w_1
            f_1 += f_1
            d_1 += d_1
            expect_uint32(t, "2**31...", f32tou32_ssa(f_1), w_1)
            expect_uint32(t, "2**31...", f64tou32_ssa(d_1), w_1)
            j_1 += 1
        }
    }
    {
        let mutable j_2 = (0 as uint)
        while j_2 < 15 {
            let mutable v_2 = ((1 << 14) as int16) | ((1 << (14 - j_2)) as int16)
            let mutable w_2 = (v_2 as uint16)
            let mutable f_2 = (v_2 as float32)
            let mutable d_2 = (v_2 as float)
            expect_uint16(t, "2**14...", f32tou16_ssa(f_2), w_2)
            expect_uint16(t, "2**14...", f64tou16_ssa(d_2), w_2)
            expect_int16(t, "2**14...", f32toi16_ssa(f_2), v_2)
            expect_int16(t, "2**14...", f64toi16_ssa(d_2), v_2)
            expect_int16(t, "2**14...", f32toi16_ssa(-f_2), -v_2)
            expect_int16(t, "2**14...", f64toi16_ssa(-d_2), -v_2)
            w_2 += w_2
            f_2 += f_2
            d_2 += d_2
            expect_uint16(t, "2**15...", f32tou16_ssa(f_2), w_2)
            expect_uint16(t, "2**15...", f64tou16_ssa(d_2), w_2)
            j_2 += 1
        }
    }
    expect_int32(t, "-2147483648", f32toi32_ssa(-2147483648), -2147483648)
    expect_int32(t, "-2147483648", f64toi32_ssa(-2147483648), -2147483648)
    expect_int32(t, "-2147483647", f64toi32_ssa(-2147483647), -2147483647)
    expect_uint32(t, "4294967295", f64tou32_ssa(4294967295), 4294967295)
    expect_int16(t, "-32768", f64toi16_ssa(-32768), -32768)
    expect_int16(t, "-32768", f32toi16_ssa(-32768), -32768)
    expect_int16(t, "32767", f64toi16_ssa(32767), 32767)
    expect_int16(t, "32767", f32toi16_ssa(32767), 32767)
    expect_uint16(t, "32767", f64tou16_ssa(32767), 32767)
    expect_uint16(t, "32767", f32tou16_ssa(32767), 32767)
    expect_uint16(t, "65535", f64tou16_ssa(65535), 65535)
    expect_uint16(t, "65535", f32tou16_ssa(65535), 65535)
}

function fail64(mutable s_1: string, mutable f: (a: float, b: float) -> float, mutable a_1: float, mutable b_1: float, mutable e: float) {
    let mutable d = f(a_1, b_1)
    if d != e {
        fmt::printf("For (float64) %v %v %v, expected %v, got %v\n", a_1, s_1, b_1, e, d)
    }
}

function fail64bool(mutable s_1: string, mutable f: (a: float, b: float) -> boolean, mutable a_1: float, mutable b_1: float, mutable e: boolean) {
    let mutable d = f(a_1, b_1)
    if d != e {
        fmt::printf("For (float64) %v %v %v, expected %v, got %v\n", a_1, s_1, b_1, e, d)
    }
}

function fail32(mutable s_1: string, mutable f: (a: float32, b: float32) -> float32, mutable a_1: float32, mutable b_1: float32, mutable e: float32) {
    let mutable d = f(a_1, b_1)
    if d != e {
        fmt::printf("For (float32) %v %v %v, expected %v, got %v\n", a_1, s_1, b_1, e, d)
    }
}

function fail32bool(mutable s_1: string, mutable f: (a: float32, b: float32) -> boolean, mutable a_1: float32, mutable b_1: float32, mutable e: boolean) {
    let mutable d = f(a_1, b_1)
    if d != e {
        fmt::printf("For (float32) %v %v %v, expected %v, got %v\n", a_1, s_1, b_1, e, d)
    }
}

function expect64(mutable t: &testing::T, mutable s_1: string, mutable x: float, mutable expected: float) {
    if x != expected {
        println("F64 Expected", expected, "for", s_1, ", got", x)
    }
}

function expect32(mutable t: &testing::T, mutable s_1: string, mutable x: float32, mutable expected: float32) {
    if x != expected {
        println("F32 Expected", expected, "for", s_1, ", got", x)
    }
}

function expect_uint64(mutable t: &testing::T, mutable s_1: string, mutable x: uint64, mutable expected: uint64) {
    if x != expected {
        fmt::printf("U64 Expected 0x%016x for %s, got 0x%016x\n", expected, s_1, x)
    }
}

function expect_int64(mutable t: &testing::T, mutable s_1: string, mutable x: int64, mutable expected: int64) {
    if x != expected {
        fmt::printf("%s: Expected 0x%016x, got 0x%016x\n", s_1, expected, x)
    }
}

function expect_uint32(mutable t: &testing::T, mutable s_1: string, mutable x: uint32, mutable expected: uint32) {
    if x != expected {
        fmt::printf("U32 %s: Expected 0x%08x, got 0x%08x\n", s_1, expected, x)
    }
}

function expect_int32(mutable t: &testing::T, mutable s_1: string, mutable x: int32, mutable expected: int32) {
    if x != expected {
        fmt::printf("I32 %s: Expected 0x%08x, got 0x%08x\n", s_1, expected, x)
    }
}

function expect_uint16(mutable t: &testing::T, mutable s_1: string, mutable x: uint16, mutable expected: uint16) {
    if x != expected {
        fmt::printf("U16 %s: Expected 0x%04x, got 0x%04x\n", s_1, expected, x)
    }
}

function expect_int16(mutable t: &testing::T, mutable s_1: string, mutable x: int16, mutable expected: int16) {
    if x != expected {
        fmt::printf("I16 %s: Expected 0x%04x, got 0x%04x\n", s_1, expected, x)
    }
}

function expect_all64(mutable t: &testing::T, mutable s_1: string, mutable expected: float, mutable a_1: float, mutable b_1: float, mutable c: float, mutable d: float, mutable e: float, mutable f: float, mutable g_1: float, mutable h_1: float, mutable i: float) {
    expect64(t, s_1 + ":a", a_1, expected)
    expect64(t, s_1 + ":b", b_1, expected)
    expect64(t, s_1 + ":c", c, expected)
    expect64(t, s_1 + ":d", d, expected)
    expect64(t, s_1 + ":e", e, expected)
    expect64(t, s_1 + ":f", f, expected)
    expect64(t, s_1 + ":g", g_1, expected)
}

function expect_all32(mutable t: &testing::T, mutable s_1: string, mutable expected: float32, mutable a_1: float32, mutable b_1: float32, mutable c: float32, mutable d: float32, mutable e: float32, mutable f: float32, mutable g_1: float32, mutable h_1: float32, mutable i: float32) {
    expect32(t, s_1 + ":a", a_1, expected)
    expect32(t, s_1 + ":b", b_1, expected)
    expect32(t, s_1 + ":c", c, expected)
    expect32(t, s_1 + ":d", d, expected)
    expect32(t, s_1 + ":e", e, expected)
    expect32(t, s_1 + ":f", f, expected)
    expect32(t, s_1 + ":g", g_1, expected)
}

let ev64: [float; 2] = ([float; 2]) { 42.0, 17.0 }

let ev32: [float32; 2] = ([float32; 2]) { 42.0, 17.0 }

function cmp_op_test(mutable t: &testing::T, mutable s_1: string, mutable f: (a: float, b: float) -> boolean, mutable g_1: (a: float, b: float) -> float, mutable ff: (a: float32, b: float32) -> boolean, mutable gg: (a: float32, b: float32) -> float32, mutable zero: float, mutable one: float, mutable inf: float, mutable nan: float, mutable result: uint) {
    fail64bool(s_1, f, zero, zero, ((result >> 16) & 1) == 1)
    fail64bool(s_1, f, zero, one, ((result >> 12) & 1) == 1)
    fail64bool(s_1, f, zero, inf, ((result >> 8) & 1) == 1)
    fail64bool(s_1, f, zero, nan, ((result >> 4) & 1) == 1)
    fail64bool(s_1, f, nan, nan, (result & 1) == 1)
    fail64(s_1, g_1, zero, zero, ev64[(result >> 16) & 1])
    fail64(s_1, g_1, zero, one, ev64[(result >> 12) & 1])
    fail64(s_1, g_1, zero, inf, ev64[(result >> 8) & 1])
    fail64(s_1, g_1, zero, nan, ev64[(result >> 4) & 1])
    fail64(s_1, g_1, nan, nan, ev64[(result >> 0) & 1])
    {
        let mutable zero_1 = (zero as float32)
        let mutable one_1 = (one as float32)
        let mutable inf_1 = (inf as float32)
        let mutable nan_1 = (nan as float32)
        fail32bool(s_1, ff, zero_1, zero_1, ((result >> 16) & 1) == 1)
        fail32bool(s_1, ff, zero_1, one_1, ((result >> 12) & 1) == 1)
        fail32bool(s_1, ff, zero_1, inf_1, ((result >> 8) & 1) == 1)
        fail32bool(s_1, ff, zero_1, nan_1, ((result >> 4) & 1) == 1)
        fail32bool(s_1, ff, nan_1, nan_1, (result & 1) == 1)
        fail32(s_1, gg, zero_1, zero_1, ev32[(result >> 16) & 1])
        fail32(s_1, gg, zero_1, one_1, ev32[(result >> 12) & 1])
        fail32(s_1, gg, zero_1, inf_1, ev32[(result >> 8) & 1])
        fail32(s_1, gg, zero_1, nan_1, ev32[(result >> 4) & 1])
        fail32(s_1, gg, nan_1, nan_1, ev32[(result >> 0) & 1])
    }
}

function expect_cx128(mutable t: &testing::T, mutable s_1: string, mutable x: complex64, mutable expected: complex64) {
    if x != expected {
        t.errorf("Cx 128 Expected %f for %s, got %f", expected, s_1, x)
    }
}

function expect_cx64(mutable t: &testing::T, mutable s_1: string, mutable x: complex32, mutable expected: complex32) {
    if x != expected {
        t.errorf("Cx 64 Expected %f for %s, got %f", expected, s_1, x)
    }
}

//x:noinline
function cx128sum_ssa(mutable a_1: complex64, mutable b_1: complex64) -> complex64 {
    return a_1 + b_1
}

//x:noinline
function cx128diff_ssa(mutable a_1: complex64, mutable b_1: complex64) -> complex64 {
    return a_1 - b_1
}

//x:noinline
function cx128prod_ssa(mutable a_1: complex64, mutable b_1: complex64) -> complex64 {
    return a_1 * b_1
}

//x:noinline
function cx128quot_ssa(mutable a_1: complex64, mutable b_1: complex64) -> complex64 {
    return a_1 / b_1
}

//x:noinline
function cx128neg_ssa(mutable a_1: complex64) -> complex64 {
    return -a_1
}

//x:noinline
function cx128real_ssa(mutable a_1: complex64) -> float {
    return real(a_1)
}

//x:noinline
function cx128imag_ssa(mutable a_1: complex64) -> float {
    return imag(a_1)
}

//x:noinline
function cx128cnst_ssa(mutable a_1: complex64) -> complex64 {
    let mutable b_1 = 2 + 3i
    return a_1 * b_1
}

//x:noinline
function cx64sum_ssa(mutable a_1: complex32, mutable b_1: complex32) -> complex32 {
    return a_1 + b_1
}

//x:noinline
function cx64diff_ssa(mutable a_1: complex32, mutable b_1: complex32) -> complex32 {
    return a_1 - b_1
}

//x:noinline
function cx64prod_ssa(mutable a_1: complex32, mutable b_1: complex32) -> complex32 {
    return a_1 * b_1
}

//x:noinline
function cx64quot_ssa(mutable a_1: complex32, mutable b_1: complex32) -> complex32 {
    return a_1 / b_1
}

//x:noinline
function cx64neg_ssa(mutable a_1: complex32) -> complex32 {
    return -a_1
}

//x:noinline
function cx64real_ssa(mutable a_1: complex32) -> float32 {
    return real(a_1)
}

//x:noinline
function cx64imag_ssa(mutable a_1: complex32) -> float32 {
    return imag(a_1)
}

//x:noinline
function cx128eq_ssa(mutable a_1: complex64, mutable b_1: complex64) -> boolean {
    return a_1 == b_1
}

//x:noinline
function cx128ne_ssa(mutable a_1: complex64, mutable b_1: complex64) -> boolean {
    return a_1 != b_1
}

//x:noinline
function cx64eq_ssa(mutable a_1: complex32, mutable b_1: complex32) -> boolean {
    return a_1 == b_1
}

//x:noinline
function cx64ne_ssa(mutable a_1: complex32, mutable b_1: complex32) -> boolean {
    return a_1 != b_1
}

function expect_true(mutable t: &testing::T, mutable s_1: string, mutable b_1: boolean) {
    if not b_1 {
        t.errorf("expected true for %s, got false", s_1)
    }
}

function expect_false(mutable t: &testing::T, mutable s_1: string, mutable b_1: boolean) {
    if b_1 {
        t.errorf("expected false for %s, got true", s_1)
    }
}

function complex_test128(mutable t: &testing::T) {
    let mutable a_1: complex64 = 1 + 2i
    let mutable b_1: complex64 = 3 + 6i
    let mutable sum = cx128sum_ssa(b_1, a_1)
    let mutable diff = cx128diff_ssa(b_1, a_1)
    let mutable prod = cx128prod_ssa(b_1, a_1)
    let mutable quot = cx128quot_ssa(b_1, a_1)
    let mutable neg = cx128neg_ssa(a_1)
    let mutable r = cx128real_ssa(a_1)
    let mutable i = cx128imag_ssa(a_1)
    let mutable cnst = cx128cnst_ssa(a_1)
    let mutable c1 = cx128eq_ssa(a_1, a_1)
    let mutable c2 = cx128eq_ssa(a_1, b_1)
    let mutable c3 = cx128ne_ssa(a_1, a_1)
    let mutable c4 = cx128ne_ssa(a_1, b_1)
    expect_cx128(t, "sum", sum, 4 + 8i)
    expect_cx128(t, "diff", diff, 2 + 4i)
    expect_cx128(t, "prod", prod, -9 + 12i)
    expect_cx128(t, "quot", quot, 3 + 0i)
    expect_cx128(t, "neg", neg, -1 - 2i)
    expect64(t, "real", r, 1)
    expect64(t, "imag", i, 2)
    expect_cx128(t, "cnst", cnst, -4 + 7i)
    expect_true(t, fmt::sprintf("%v==%v", a_1, a_1), c1)
    expect_false(t, fmt::sprintf("%v==%v", a_1, b_1), c2)
    expect_false(t, fmt::sprintf("%v!=%v", a_1, a_1), c3)
    expect_true(t, fmt::sprintf("%v!=%v", a_1, b_1), c4)
}

function complex_test64(mutable t: &testing::T) {
    let mutable a_1: complex32 = 1 + 2i
    let mutable b_1: complex32 = 3 + 6i
    let mutable sum = cx64sum_ssa(b_1, a_1)
    let mutable diff = cx64diff_ssa(b_1, a_1)
    let mutable prod = cx64prod_ssa(b_1, a_1)
    let mutable quot = cx64quot_ssa(b_1, a_1)
    let mutable neg = cx64neg_ssa(a_1)
    let mutable r = cx64real_ssa(a_1)
    let mutable i = cx64imag_ssa(a_1)
    let mutable c1 = cx64eq_ssa(a_1, a_1)
    let mutable c2 = cx64eq_ssa(a_1, b_1)
    let mutable c3 = cx64ne_ssa(a_1, a_1)
    let mutable c4 = cx64ne_ssa(a_1, b_1)
    expect_cx64(t, "sum", sum, 4 + 8i)
    expect_cx64(t, "diff", diff, 2 + 4i)
    expect_cx64(t, "prod", prod, -9 + 12i)
    expect_cx64(t, "quot", quot, 3 + 0i)
    expect_cx64(t, "neg", neg, -1 - 2i)
    expect32(t, "real", r, 1)
    expect32(t, "imag", i, 2)
    expect_true(t, fmt::sprintf("%v==%v", a_1, a_1), c1)
    expect_false(t, fmt::sprintf("%v==%v", a_1, b_1), c2)
    expect_false(t, fmt::sprintf("%v!=%v", a_1, a_1), c3)
    expect_true(t, fmt::sprintf("%v!=%v", a_1, b_1), c4)
}

// TestFP tests that we get the right answer for floating point expressions.
export function test_fp(mutable t: &testing::T) {
    let mutable a_1 = 3.0
    let mutable b_1 = 4.0
    let mutable c = (3.0 as float32)
    let mutable d = (4.0 as float32)
    let mutable tiny = (1.5e-45 as float32)
    let mutable dtiny = (tiny as float)
    fail64("+", add64_ssa, a_1, b_1, 7.0)
    fail64("*", mul64_ssa, a_1, b_1, 12.0)
    fail64("-", sub64_ssa, a_1, b_1, -1.0)
    fail64("/", div64_ssa, a_1, b_1, 0.75)
    fail64("neg", neg64_ssa, a_1, b_1, -7)
    fail32("+", add32_ssa, c, d, 7.0)
    fail32("*", mul32_ssa, c, d, 12.0)
    fail32("-", sub32_ssa, c, d, -1.0)
    fail32("/", div32_ssa, c, d, 0.75)
    fail32("neg", neg32_ssa, c, d, -7)
    fail32("*", mul32_ssa, tiny, tiny, 0)
    fail64("*", mul64_ssa, dtiny, dtiny, 1.9636373861190906e-90)
    let (mutable aa, mutable ab, mutable ac, mutable ad, mutable ba, mutable bb, mutable bc, mutable bd, mutable ca, mutable cb, mutable cc, mutable cd, mutable da, mutable db, mutable dc, mutable dd) = manysub_ssa(1000.0, 100.0, 10.0, 1.0)
    expect64(t, "aa", aa, 11.0)
    expect64(t, "ab", ab, 900.0)
    expect64(t, "ac", ac, 990.0)
    expect64(t, "ad", ad, 999.0)
    expect64(t, "ba", ba, -900.0)
    expect64(t, "bb", bb, 22.0)
    expect64(t, "bc", bc, 90.0)
    expect64(t, "bd", bd, 99.0)
    expect64(t, "ca", ca, -990.0)
    expect64(t, "cb", cb, -90.0)
    expect64(t, "cc", cc, 33.0)
    expect64(t, "cd", cd, 9.0)
    expect64(t, "da", da, -999.0)
    expect64(t, "db", db, -99.0)
    expect64(t, "dc", dc, -9.0)
    expect64(t, "dd", dd, 44.0)
    integer2float_conversions(t)
    multiply_add(t)
    let mutable zero64: float = 0.0
    let mutable one64: float = 1.0
    let mutable inf64: float = 1.0 / zero64
    let mutable nan64: float = sub64_ssa(inf64, inf64)
    cmp_op_test(t, "!=", ne64_ssa, nebr64_ssa, ne32_ssa, nebr32_ssa, zero64, one64, inf64, nan64, 0x01111)
    cmp_op_test(t, "==", eq64_ssa, eqbr64_ssa, eq32_ssa, eqbr32_ssa, zero64, one64, inf64, nan64, 0x10000)
    cmp_op_test(t, "<=", le64_ssa, lebr64_ssa, le32_ssa, lebr32_ssa, zero64, one64, inf64, nan64, 0x11100)
    cmp_op_test(t, "<", lt64_ssa, ltbr64_ssa, lt32_ssa, ltbr32_ssa, zero64, one64, inf64, nan64, 0x01100)
    cmp_op_test(t, ">", gt64_ssa, gtbr64_ssa, gt32_ssa, gtbr32_ssa, zero64, one64, inf64, nan64, 0x00000)
    cmp_op_test(t, ">=", ge64_ssa, gebr64_ssa, ge32_ssa, gebr32_ssa, zero64, one64, inf64, nan64, 0x10000)
    {
        let (mutable lt_1, mutable le_1, mutable eq_1, mutable ne_1, mutable ge_1, mutable gt_1) = compares64_ssa(0.0, 1.0, inf64, nan64)
        expect_uint64(t, "lt", lt_1, 0x0110001000000000)
        expect_uint64(t, "le", le_1, 0x1110011000100000)
        expect_uint64(t, "eq", eq_1, 0x1000010000100000)
        expect_uint64(t, "ne", ne_1, 0x0111101111011111)
        expect_uint64(t, "ge", ge_1, 0x1000110011100000)
        expect_uint64(t, "gt", gt_1, 0x0000100011000000)
    }
    {
        let (mutable lt_2, mutable le_2, mutable eq_2, mutable ne_2, mutable ge_2, mutable gt_2) = compares32_ssa(0.0, 1.0, (inf64 as float32), (nan64 as float32))
        expect_uint64(t, "lt", lt_2, 0x0110001000000000)
        expect_uint64(t, "le", le_2, 0x1110011000100000)
        expect_uint64(t, "eq", eq_2, 0x1000010000100000)
        expect_uint64(t, "ne", ne_2, 0x0111101111011111)
        expect_uint64(t, "ge", ge_2, 0x1000110011100000)
        expect_uint64(t, "gt", gt_2, 0x0000100011000000)
    }
    floating_to_integer_conversions_test(t)
    complex_test128(t)
    complex_test64(t)
}
