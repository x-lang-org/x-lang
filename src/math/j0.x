// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/j0.go
module math

import unsafe as _

//go:linkname j0 math.J0
// j0 returns the order-zero Bessel function of the first kind.
// Special cases are:
// J0(±Inf) = 0
// J0(0) = 1
// J0(NaN) = NaN
export function j0(mutable x: float) -> float {
    const HUGE = 1e300
    const TWO_M27 = 1.0 / (1 << 27)
    const TWO_M13 = 1.0 / (1 << 13)
    const TWO129 = 1 << 129
    // R0/S0 on [0, 2]
    const R02 = 1.56249999999999947958e-02
    const R03 = -1.89979294238854721751e-04
    const R04 = 1.82954049532700665670e-06
    const R05 = -4.61832688532103189199e-09
    const S01 = 1.56191029464890010492e-02
    const S02 = 1.16926784663337450260e-04
    const S03 = 5.13546550207318111446e-07
    const S04 = 1.16614003333790000205e-09
    when {
        is_nan(x) => {
            return x
        }
        is_inf(x, 0) => {
            return 0
        }
        x == 0 => {
            return 1
        }
    }
    x = abs(x)
    if x >= 2 {
        let (s, c) = sincos(x)
        let mutable ss = s - c
        let mutable cc = s + c
        if x < MAX_FLOAT64 / 2 {
            let z = -cos(x + x)
            if s * c < 0 {
                cc = z / ss
            } else {
                ss = z / cc
            }
        }
        let mutable z: float = 0.0
        if x > TWO129 {
            z = 1 / SQRT_PI * cc / sqrt(x)
        } else {
            let u = pzero(x)
            let v = qzero(x)
            z = 1 / SQRT_PI * (u * cc - v * ss) / sqrt(x)
        }
        return z
    }
    if x < TWO_M13 {
        if x < TWO_M27 {
            return 1
        }
        return 1 - 0.25 * x * x
    }
    let z = x * x
    let r = z * (R02 + z * (R03 + z * (R04 + z * R05)))
    let s = 1 + z * (S01 + z * (S02 + z * (S03 + z * S04)))
    if x < 1 {
        return 1 + z * (-0.25 + r / s)
    }
    let u = 0.5 * x
    return (1 + u) * (1 - u) + z * r / s
}

//go:linkname y0 math.Y0
// y0 returns the order-zero Bessel function of the second kind.
// Special cases are:
// Y0(+Inf) = 0
// Y0(0) = -Inf
// Y0(x < 0) = NaN
// Y0(NaN) = NaN
export function y0(x: float) -> float {
    const TWO_M27 = 1.0 / (1 << 27)
    const TWO129 = 1 << 129
    const U00 = -7.38042951086872317523e-02
    const U01 = 1.76666452509181115538e-01
    const U02 = -1.38185671945596898896e-02
    const U03 = 3.47453432093683650238e-04
    const U04 = -3.81407053724364161125e-06
    const U05 = 1.95590137035022920206e-08
    const U06 = -3.98205194132103398453e-11
    const V01 = 1.27304834834123699328e-02
    const V02 = 7.60068627350353253702e-05
    const V03 = 2.59150851840457805467e-07
    const V04 = 4.41110311332675467403e-10
    when {
        x < 0 or is_nan(x) => {
            return nan()
        }
        is_inf(x, 1) => {
            return 0
        }
        x == 0 => {
            return inf(-1)
        }
    }
    if x >= 2 {
        let (s, c) = sincos(x)
        let mutable ss = s - c
        let mutable cc = s + c
        if x < MAX_FLOAT64 / 2 {
            let z = -cos(x + x)
            if s * c < 0 {
                cc = z / ss
            } else {
                ss = z / cc
            }
        }
        let mutable z: float = 0.0
        if x > TWO129 {
            z = 1 / SQRT_PI * ss / sqrt(x)
        } else {
            let u = pzero(x)
            let v = qzero(x)
            z = 1 / SQRT_PI * (u * ss + v * cc) / sqrt(x)
        }
        return z
    }
    if x <= TWO_M27 {
        return U00 + 2 / PI * log(x)
    }
    let z = x * x
    let u = U00 + z * (U01 + z * (U02 + z * (U03 + z * (U04 + z * (U05 + z * U06)))))
    let v = 1 + z * (V01 + z * (V02 + z * (V03 + z * V04)))
    return u / v + 2 / PI * j0(x) * log(x)
}

//go:linkname p0_r8 math.p0R8
// for x in [inf, 8]=1/[0,0.125]
let mutable p0_r8 = ([float; 6]) { 0.00000000000000000000e+00, -7.03124999999900357484e-02, -8.08167041275349795626e+00, -2.57063105679704847262e+02, -2.48521641009428822144e+03, -5.25304380490729545272e+03 }

//go:linkname p0_s8 math.p0S8
let mutable p0_s8 = ([float; 5]) { 1.16534364619668181717e+02, 3.83374475364121826715e+03, 4.05978572648472545552e+04, 1.16752972564375915681e+05, 4.76277284146730962675e+04 }

//go:linkname p0_r5 math.p0R5
// for x in [8,4.5454]=1/[0.125,0.22001]
let mutable p0_r5 = ([float; 6]) { -1.14125464691894502584e-11, -7.03124940873599280078e-02, -4.15961064470587782438e+00, -6.76747652265167261021e+01, -3.31231299649172967747e+02, -3.46433388365604912451e+02 }

//go:linkname p0_s5 math.p0S5
let mutable p0_s5 = ([float; 5]) { 6.07539382692300335975e+01, 1.05125230595704579173e+03, 5.97897094333855784498e+03, 9.62544514357774460223e+03, 2.40605815922939109441e+03 }

//go:linkname p0_r3 math.p0R3
// for x in [4.547,2.8571]=1/[0.2199,0.35001]
let mutable p0_r3 = ([float; 6]) { -2.54704601771951915620e-09, -7.03119616381481654654e-02, -2.40903221549529611423e+00, -2.19659774734883086467e+01, -5.80791704701737572236e+01, -3.14479470594888503854e+01 }

//go:linkname p0_s3 math.p0S3
let mutable p0_s3 = ([float; 5]) { 3.58560338055209726349e+01, 3.61513983050303863820e+02, 1.19360783792111533330e+03, 1.12799679856907414432e+03, 1.73580930813335754692e+02 }

//go:linkname p0_r2 math.p0R2
// for x in [2.8570,2]=1/[0.3499,0.5]
let mutable p0_r2 = ([float; 6]) { -8.87534333032526411254e-08, -7.03030995483624743247e-02, -1.45073846780952986357e+00, -7.63569613823527770791e+00, -1.11931668860356747786e+01, -3.23364579351335335033e+00 }

//go:linkname p0_s2 math.p0S2
let mutable p0_s2 = ([float; 5]) { 2.22202997532088808441e+01, 1.36206794218215208048e+02, 2.70470278658083486789e+02, 1.53875394208320329881e+02, 1.46576176948256193810e+01 }

function pzero(x: float) -> float {
    let mutable p: &[float; 6] = nil
    let mutable q: &[float; 5] = nil
    if x >= 8 {
        p = &p0_r8
        q = &p0_s8
    } else if x >= 4.5454 {
        p = &p0_r5
        q = &p0_s5
    } else if x >= 2.8571 {
        p = &p0_r3
        q = &p0_s3
    } else if x >= 2 {
        p = &p0_r2
        q = &p0_s2
    }
    let z = 1 / (x * x)
    let r = p[0] + z * (p[1] + z * (p[2] + z * (p[3] + z * (p[4] + z * p[5]))))
    let s = 1 + z * (q[0] + z * (q[1] + z * (q[2] + z * (q[3] + z * q[4]))))
    return 1 + r / s
}

//go:linkname q0_r8 math.q0R8
// for x in [inf, 8]=1/[0,0.125]
let mutable q0_r8 = ([float; 6]) { 0.00000000000000000000e+00, 7.32421874999935051953e-02, 1.17682064682252693899e+01, 5.57673380256401856059e+02, 8.85919720756468632317e+03, 3.70146267776887834771e+04 }

//go:linkname q0_s8 math.q0S8
let mutable q0_s8 = ([float; 6]) { 1.63776026895689824414e+02, 8.09834494656449805916e+03, 1.42538291419120476348e+05, 8.03309257119514397345e+05, 8.40501579819060512818e+05, -3.43899293537866615225e+05 }

//go:linkname q0_r5 math.q0R5
// for x in [8,4.5454]=1/[0.125,0.22001]
let mutable q0_r5 = ([float; 6]) { 1.84085963594515531381e-11, 7.32421766612684765896e-02, 5.83563508962056953777e+00, 1.35111577286449829671e+02, 1.02724376596164097464e+03, 1.98997785864605384631e+03 }

//go:linkname q0_s5 math.q0S5
let mutable q0_s5 = ([float; 6]) { 8.27766102236537761883e+01, 2.07781416421392987104e+03, 1.88472887785718085070e+04, 5.67511122894947329769e+04, 3.59767538425114471465e+04, -5.35434275601944773371e+03 }

//go:linkname q0_r3 math.q0R3
// for x in [4.547,2.8571]=1/[0.2199,0.35001]
let mutable q0_r3 = ([float; 6]) { 4.37741014089738620906e-09, 7.32411180042911447163e-02, 3.34423137516170720929e+00, 4.26218440745412650017e+01, 1.70808091340565596283e+02, 1.66733948696651168575e+02 }

//go:linkname q0_s3 math.q0S3
let mutable q0_s3 = ([float; 6]) { 4.87588729724587182091e+01, 7.09689221056606015736e+02, 3.70414822620111362994e+03, 6.46042516752568917582e+03, 2.51633368920368957333e+03, -1.49247451836156386662e+02 }

//go:linkname q0_r2 math.q0R2
// for x in [2.8570,2]=1/[0.3499,0.5]
let mutable q0_r2 = ([float; 6]) { 1.50444444886983272379e-07, 7.32234265963079278272e-02, 1.99819174093815998816e+00, 1.44956029347885735348e+01, 3.16662317504781540833e+01, 1.62527075710929267416e+01 }

//go:linkname q0_s2 math.q0S2
let mutable q0_s2 = ([float; 6]) { 3.03655848355219184498e+01, 2.69348118608049844624e+02, 8.44783757595320139444e+02, 8.82935845112488550512e+02, 2.12666388511798828631e+02, -5.31095493882666946917e+00 }

function qzero(x: float) -> float {
    let mutable p: &[float; 6] = nil
    let mutable q: &[float; 6] = nil
    if x >= 8 {
        p = &q0_r8
        q = &q0_s8
    } else if x >= 4.5454 {
        p = &q0_r5
        q = &q0_s5
    } else if x >= 2.8571 {
        p = &q0_r3
        q = &q0_s3
    } else if x >= 2 {
        p = &q0_r2
        q = &q0_s2
    }
    let z = 1 / (x * x)
    let r = p[0] + z * (p[1] + z * (p[2] + z * (p[3] + z * (p[4] + z * p[5]))))
    let s = 1 + z * (q[0] + z * (q[1] + z * (q[2] + z * (q[3] + z * (q[4] + z * q[5])))))
    return (-0.125 + r / s) / x
}
