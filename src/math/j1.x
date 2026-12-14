// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/j1.go
module math

import unsafe as _

//go:linkname j1 math.J1
// j1 returns the order-one Bessel function of the first kind.
// Special cases are:
// J1(±Inf) = 0
// J1(NaN) = NaN
export function j1(mutable x: float) -> float {
    const TWO_M27 = 1.0 / (1 << 27)
    const TWO129 = 1 << 129
    // R0/S0 on [0, 2]
    const R00 = -6.25000000000000000000e-02
    const R01 = 1.40705666955189706048e-03
    const R02 = -1.59955631084035597520e-05
    const R03 = 4.96727999609584448412e-08
    const S01 = 1.91537599538363460805e-02
    const S02 = 1.85946785588630915560e-04
    const S03 = 1.17718464042623683263e-06
    const S04 = 5.04636257076217042715e-09
    const S05 = 1.23542274426137913908e-11
    when {
        is_nan(x) => {
            return x
        }
        is_inf(x, 0) or x == 0 => {
            return 0
        }
    }
    let mutable sign = false
    if x < 0 {
        x = -x
        sign = true
    }
    if x >= 2 {
        let (s, c) = sincos(x)
        let mutable ss = -s - c
        let mutable cc = s - c
        if x < MAX_FLOAT64 / 2 {
            let z = cos(x + x)
            if s * c > 0 {
                cc = z / ss
            } else {
                ss = z / cc
            }
        }
        let mutable z: float = 0.0
        if x > TWO129 {
            z = 1 / SQRT_PI * cc / sqrt(x)
        } else {
            let u = pone(x)
            let v = qone(x)
            z = 1 / SQRT_PI * (u * cc - v * ss) / sqrt(x)
        }
        if sign {
            return -z
        }
        return z
    }
    if x < TWO_M27 {
        return 0.5 * x
    }
    let mutable z = x * x
    let mutable r = z * (R00 + z * (R01 + z * (R02 + z * R03)))
    let s = 1.0 + z * (S01 + z * (S02 + z * (S03 + z * (S04 + z * S05))))
    r *= x
    z = 0.5 * x + r / s
    if sign {
        return -z
    }
    return z
}

//go:linkname y1 math.Y1
// y1 returns the order-one Bessel function of the second kind.
// Special cases are:
// Y1(+Inf) = 0
// Y1(0) = -Inf
// Y1(x < 0) = NaN
// Y1(NaN) = NaN
export function y1(x: float) -> float {
    const TWO_M54 = 1.0 / (1 << 54)
    const TWO129 = 1 << 129
    const U00 = -1.96057090646238940668e-01
    const U01 = 5.04438716639811282616e-02
    const U02 = -1.91256895875763547298e-03
    const U03 = 2.35252600561610495928e-05
    const U04 = -9.19099158039878874504e-08
    const V00 = 1.99167318236649903973e-02
    const V01 = 2.02552581025135171496e-04
    const V02 = 1.35608801097516229404e-06
    const V03 = 6.22741452364621501295e-09
    const V04 = 1.66559246207992079114e-11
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
        let mutable ss = -s - c
        let mutable cc = s - c
        if x < MAX_FLOAT64 / 2 {
            let z = cos(x + x)
            if s * c > 0 {
                cc = z / ss
            } else {
                ss = z / cc
            }
        }
        let mutable z: float = 0.0
        if x > TWO129 {
            z = 1 / SQRT_PI * ss / sqrt(x)
        } else {
            let u = pone(x)
            let v = qone(x)
            z = 1 / SQRT_PI * (u * ss + v * cc) / sqrt(x)
        }
        return z
    }
    if x <= TWO_M54 {
        return -(2 / PI) / x
    }
    let z = x * x
    let u = U00 + z * (U01 + z * (U02 + z * (U03 + z * U04)))
    let v = 1 + z * (V00 + z * (V01 + z * (V02 + z * (V03 + z * V04))))
    return x * u / v + 2 / PI * (j1(x) * log(x) - 1 / x)
}

//go:linkname p1_r8 math.p1R8
// for x in [inf, 8]=1/[0,0.125]
let mutable p1_r8 = ([float; 6]) { 0.00000000000000000000e+00, 1.17187499999988647970e-01, 1.32394806593073575129e+01, 4.12051854307378562225e+02, 3.87474538913960532227e+03, 7.91447954031891731574e+03 }

//go:linkname p1_s8 math.p1S8
let mutable p1_s8 = ([float; 5]) { 1.14207370375678408436e+02, 3.65093083420853463394e+03, 3.69562060269033463555e+04, 9.76027935934950801311e+04, 3.08042720627888811578e+04 }

//go:linkname p1_r5 math.p1R5
// for x in [8,4.5454] = 1/[0.125,0.22001]
let mutable p1_r5 = ([float; 6]) { 1.31990519556243522749e-11, 1.17187493190614097638e-01, 6.80275127868432871736e+00, 1.08308182990189109773e+02, 5.17636139533199752805e+02, 5.28715201363337541807e+02 }

//go:linkname p1_s5 math.p1S5
let mutable p1_s5 = ([float; 5]) { 5.92805987221131331921e+01, 9.91401418733614377743e+02, 5.35326695291487976647e+03, 7.84469031749551231769e+03, 1.50404688810361062679e+03 }

//go:linkname p1_r3 math.p1R3
// for x in[4.5453,2.8571] = 1/[0.2199,0.35001]
let mutable p1_r3 = ([float; 6]) { 3.02503916137373618024e-09, 1.17186865567253592491e-01, 3.93297750033315640650e+00, 3.51194035591636932736e+01, 9.10550110750781271918e+01, 4.85590685197364919645e+01 }

//go:linkname p1_s3 math.p1S3
let mutable p1_s3 = ([float; 5]) { 3.47913095001251519989e+01, 3.36762458747825746741e+02, 1.04687139975775130551e+03, 8.90811346398256432622e+02, 1.03787932439639277504e+02 }

//go:linkname p1_r2 math.p1R2
// for x in [2.8570,2] = 1/[0.3499,0.5]
let mutable p1_r2 = ([float; 6]) { 1.07710830106873743082e-07, 1.17176219462683348094e-01, 2.36851496667608785174e+00, 1.22426109148261232917e+01, 1.76939711271687727390e+01, 5.07352312588818499250e+00 }

//go:linkname p1_s2 math.p1S2
let mutable p1_s2 = ([float; 5]) { 2.14364859363821409488e+01, 1.25290227168402751090e+02, 2.32276469057162813669e+02, 1.17679373287147100768e+02, 8.36463893371618283368e+00 }

function pone(x: float) -> float {
    let mutable p: &[float; 6] = nil
    let mutable q: &[float; 5] = nil
    if x >= 8 {
        p = &p1_r8
        q = &p1_s8
    } else if x >= 4.5454 {
        p = &p1_r5
        q = &p1_s5
    } else if x >= 2.8571 {
        p = &p1_r3
        q = &p1_s3
    } else if x >= 2 {
        p = &p1_r2
        q = &p1_s2
    }
    let z = 1 / (x * x)
    let r = p[0] + z * (p[1] + z * (p[2] + z * (p[3] + z * (p[4] + z * p[5]))))
    let s = 1.0 + z * (q[0] + z * (q[1] + z * (q[2] + z * (q[3] + z * q[4]))))
    return 1 + r / s
}

//go:linkname q1_r8 math.q1R8
// for x in [inf, 8] = 1/[0,0.125]
let mutable q1_r8 = ([float; 6]) { 0.00000000000000000000e+00, -1.02539062499992714161e-01, -1.62717534544589987888e+01, -7.59601722513950107896e+02, -1.18498066702429587167e+04, -4.84385124285750353010e+04 }

//go:linkname q1_s8 math.q1S8
let mutable q1_s8 = ([float; 6]) { 1.61395369700722909556e+02, 7.82538599923348465381e+03, 1.33875336287249578163e+05, 7.19657723683240939863e+05, 6.66601232617776375264e+05, -2.94490264303834643215e+05 }

//go:linkname q1_r5 math.q1R5
// for x in [8,4.5454] = 1/[0.125,0.22001]
let mutable q1_r5 = ([float; 6]) { -2.08979931141764104297e-11, -1.02539050241375426231e-01, -8.05644828123936029840e+00, -1.83669607474888380239e+02, -1.37319376065508163265e+03, -2.61244440453215656817e+03 }

//go:linkname q1_s5 math.q1S5
let mutable q1_s5 = ([float; 6]) { 8.12765501384335777857e+01, 1.99179873460485964642e+03, 1.74684851924908907677e+04, 4.98514270910352279316e+04, 2.79480751638918118260e+04, -4.71918354795128470869e+03 }

//go:linkname q1_r3 math.q1R3
// for x in [4.5454,2.8571] = 1/[0.2199,0.35001] ???
let mutable q1_r3 = ([float; 6]) { -5.07831226461766561369e-09, -1.02537829820837089745e-01, -4.61011581139473403113e+00, -5.78472216562783643212e+01, -2.28244540737631695038e+02, -2.19210128478909325622e+02 }

//go:linkname q1_s3 math.q1S3
let mutable q1_s3 = ([float; 6]) { 4.76651550323729509273e+01, 6.73865112676699709482e+02, 3.38015286679526343505e+03, 5.54772909720722782367e+03, 1.90311919338810798763e+03, -1.35201191444307340817e+02 }

//go:linkname q1_r2 math.q1R2
// for x in [2.8570,2] = 1/[0.3499,0.5]
let mutable q1_r2 = ([float; 6]) { -1.78381727510958865572e-07, -1.02517042607985553460e-01, -2.75220568278187460720e+00, -1.96636162643703720221e+01, -4.23253133372830490089e+01, -2.13719211703704061733e+01 }

//go:linkname q1_s2 math.q1S2
let mutable q1_s2 = ([float; 6]) { 2.95333629060523854548e+01, 2.52981549982190529136e+02, 7.57502834868645436472e+02, 7.39393205320467245656e+02, 1.55949003336666123687e+02, -4.95949898822628210127e+00 }

function qone(x: float) -> float {
    let mutable p: &[float; 6] = nil
    let mutable q: &[float; 6] = nil
    if x >= 8 {
        p = &q1_r8
        q = &q1_s8
    } else if x >= 4.5454 {
        p = &q1_r5
        q = &q1_s5
    } else if x >= 2.8571 {
        p = &q1_r3
        q = &q1_s3
    } else if x >= 2 {
        p = &q1_r2
        q = &q1_s2
    }
    let z = 1 / (x * x)
    let r = p[0] + z * (p[1] + z * (p[2] + z * (p[3] + z * (p[4] + z * p[5]))))
    let s = 1 + z * (q[0] + z * (q[1] + z * (q[2] + z * (q[3] + z * (q[4] + z * q[5])))))
    return (0.375 + r / s) / x
}
