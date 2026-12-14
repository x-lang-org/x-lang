// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test integer division and modulus.

// X 0.0.1 — test/ken/divmod.x
module main

// example from the spec
const N1 = +5

const N2 = -5

const D1 = +3

const D2 = -3

const Q1 = +1

const Q2 = -1

const Q3 = -1

const Q4 = +1

const R1 = +2

const R2 = -2

const R3 = +2

const R4 = -2

function main() {
    if N1 / D1 != Q1 or N1 % D1 != R1 {
        println("ideal-1", N1, D1, N1 / D1, N1 % D1)
        panic("fail")
    }
    if N2 / D1 != Q2 or N2 % D1 != R2 {
        println("ideal-2", N2, D1, N2 / D1, N2 % D1)
        panic("fail")
    }
    if N1 / D2 != Q3 or N1 % D2 != R3 {
        println("ideal-3", N1, D2, N1 / D2, N1 % D2)
        panic("fail")
    }
    if N2 / D2 != Q4 or N2 % D2 != R4 {
        println("ideal-4", N2, D2, N2 / D2, N2 % D2)
        panic("fail")
    }
    let in1: integer = +5
    let in2: integer = -5
    let id1: integer = +3
    let id2: integer = -3
    if in1 / id1 != Q1 or in1 % id1 != R1 {
        println("int-1", in1, id1, in1 / id1, in1 % id1)
        panic("fail")
    }
    if in2 / id1 != Q2 or in2 % id1 != R2 {
        println("int-2", in2, id1, in2 / id1, in2 % id1)
        panic("fail")
    }
    if in1 / id2 != Q3 or in1 % id2 != R3 {
        println("int-3", in1, id2, in1 / id2, in1 % id2)
        panic("fail")
    }
    if in2 / id2 != Q4 or in2 % id2 != R4 {
        println("int-4", in2, id2, in2 / id2, in2 % id2)
        panic("fail")
    }
    let bn1: int8 = +5
    let bn2: int8 = -5
    let bd1: int8 = +3
    let bd2: int8 = -3
    if bn1 / bd1 != Q1 or bn1 % bd1 != R1 {
        println("int8-1", bn1, bd1, bn1 / bd1, bn1 % bd1)
        panic("fail")
    }
    if bn2 / bd1 != Q2 or bn2 % bd1 != R2 {
        println("int8-2", bn2, bd1, bn2 / bd1, bn2 % bd1)
        panic("fail")
    }
    if bn1 / bd2 != Q3 or bn1 % bd2 != R3 {
        println("int8-3", bn1, bd2, bn1 / bd2, bn1 % bd2)
        panic("fail")
    }
    if bn2 / bd2 != Q4 or bn2 % bd2 != R4 {
        println("int8-4", bn2, bd2, bn2 / bd2, bn2 % bd2)
        panic("fail")
    }
    let sn1: int16 = +5
    let sn2: int16 = -5
    let sd1: int16 = +3
    let sd2: int16 = -3
    if sn1 / sd1 != Q1 or sn1 % sd1 != R1 {
        println("int16-1", sn1, sd1, sn1 / sd1, sn1 % sd1)
        panic("fail")
    }
    if sn2 / sd1 != Q2 or sn2 % sd1 != R2 {
        println("int16-2", sn2, sd1, sn2 / sd1, sn2 % sd1)
        panic("fail")
    }
    if sn1 / sd2 != Q3 or sn1 % sd2 != R3 {
        println("int16-3", sn1, sd2, sn1 / sd2, sn1 % sd2)
        panic("fail")
    }
    if sn2 / sd2 != Q4 or sn2 % sd2 != R4 {
        println("int16-4", sn2, sd2, sn2 / sd2, sn2 % sd2)
        panic("fail")
    }
    let ln1: int32 = +5
    let ln2: int32 = -5
    let ld1: int32 = +3
    let ld2: int32 = -3
    if ln1 / ld1 != Q1 or ln1 % ld1 != R1 {
        println("int32-1", ln1, ld1, ln1 / ld1, ln1 % ld1)
        panic("fail")
    }
    if ln2 / ld1 != Q2 or ln2 % ld1 != R2 {
        println("int32-2", ln2, ld1, ln2 / ld1, ln2 % ld1)
        panic("fail")
    }
    if ln1 / ld2 != Q3 or ln1 % ld2 != R3 {
        println("int32-3", ln1, ld2, ln1 / ld2, ln1 % ld2)
        panic("fail")
    }
    if ln2 / ld2 != Q4 or ln2 % ld2 != R4 {
        println("int32-4", ln2, ld2, ln2 / ld2, ln2 % ld2)
        panic("fail")
    }
    let qn1: int64 = +5
    let qn2: int64 = -5
    let qd1: int64 = +3
    let qd2: int64 = -3
    if qn1 / qd1 != Q1 or qn1 % qd1 != R1 {
        println("int64-1", qn1, qd1, qn1 / qd1, qn1 % qd1)
        panic("fail")
    }
    if qn2 / qd1 != Q2 or qn2 % qd1 != R2 {
        println("int64-2", qn2, qd1, qn2 / qd1, qn2 % qd1)
        panic("fail")
    }
    if qn1 / qd2 != Q3 or qn1 % qd2 != R3 {
        println("int64-3", qn1, qd2, qn1 / qd2, qn1 % qd2)
        panic("fail")
    }
    if qn2 / qd2 != Q4 or qn2 % qd2 != R4 {
        println("int64-4", qn2, qd2, qn2 / qd2, qn2 % qd2)
        panic("fail")
    }
    if N1 / qd1 != Q1 or N1 % qd1 != R1 {
        println("mixed int64-1", N1, qd1, N1 / qd1, N1 % qd1)
        panic("fail")
    }
    if N2 / qd1 != Q2 or N2 % qd1 != R2 {
        println("mixed int64-2", N2, qd1, N2 / qd1, N2 % qd1)
        panic("fail")
    }
    if N1 / qd2 != Q3 or N1 % qd2 != R3 {
        println("mixed int64-3", N1, qd2, N1 / qd2, N1 % qd2)
        panic("fail")
    }
    if N2 / qd2 != Q4 or N2 % qd2 != R4 {
        println("mixed int64-4", N2, qd2, N2 / qd2, N2 % qd2)
        panic("fail")
    }
    if qn1 / D1 != Q1 or qn1 % D1 != R1 {
        println("mixed int64-5", qn1, D1, qn1 / D1, qn1 % D1)
        panic("fail")
    }
    if qn2 / D1 != Q2 or qn2 % D1 != R2 {
        println("mixed int64-6", qn2, D1, qn2 / D1, qn2 % D1)
        panic("fail")
    }
    if qn1 / D2 != Q3 or qn1 % D2 != R3 {
        println("mixed int64-7", qn1, D2, qn1 / D2, qn1 % D2)
        panic("fail")
    }
    if qn2 / D2 != Q4 or qn2 % D2 != R4 {
        println("mixed int64-8", qn2, D2, qn2 / D2, qn2 % D2)
        panic("fail")
    }
    let uin1: uint = +5
    let uid1: uint = +3
    if uin1 / uid1 != Q1 or uin1 % uid1 != R1 {
        println("uint", uin1, uid1, uin1 / uid1, uin1 % uid1)
        panic("fail")
    }
    let ubn1: uint8 = +5
    let ubd1: uint8 = +3
    if ubn1 / ubd1 != Q1 or ubn1 % ubd1 != R1 {
        println("uint8", ubn1, ubd1, ubn1 / ubd1, ubn1 % ubd1)
        panic("fail")
    }
    let usn1: uint16 = +5
    let usd1: uint16 = +3
    if usn1 / usd1 != Q1 or usn1 % usd1 != R1 {
        println("uint16", usn1, usd1, usn1 / usd1, usn1 % usd1)
        panic("fail")
    }
    let uln1: uint32 = +5
    let uld1: uint32 = +3
    if uln1 / uld1 != Q1 or uln1 % uld1 != R1 {
        println("uint32", uln1, uld1, uln1 / uld1, uln1 % uld1)
        panic("fail")
    }
    let uqn1: uint64 = +5
    let uqd1: uint64 = +3
    if uqn1 / uqd1 != Q1 or uqn1 % uqd1 != R1 {
        println("uint64", uqn1, uqd1, uqn1 / uqd1, uqn1 % uqd1)
        panic("fail")
    }
    if N1 / uqd1 != Q1 or N1 % uqd1 != R1 {
        println("mixed uint64-1", N1, uqd1, N1 / uqd1, N1 % uqd1)
        panic("fail")
    }
    if uqn1 / D1 != Q1 or uqn1 % D1 != R1 {
        println("mixed uint64-2", uqn1, D1, uqn1 / D1, uqn1 % D1)
        panic("fail")
    }
}
