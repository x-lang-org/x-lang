// compile -c=2
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue48191.x
module main

export interface I1 = int8 | int16 | int32 | int64 | integer | uint

export interface I2 = float32 | float

export interface I3 = string

export function f<G1: I1, G2: I2, G3: I3>() {
    let m0: {G2: character} = nil
    let ch0: Channel<boolean> = nil
    let ch1: Channel<boolean> = nil
    let mutable ast0: [struct { s0: G3 }] = nil
    let ast1: [struct { s0: G3 }] = nil
    let mutable ai64_2: [int64] = nil
    let mutable m1: {boolean: {integer: struct { m0: {G2: byte}, s1: G3 }}} = nil
    let mutable m2: {boolean: {integer: struct { m0: {G2: byte}, s1: G3 }}} = nil
    let m3: {boolean: {integer: struct { m0: {G2: byte}, s1: G3 }}} = nil
    let i8_0: G1 = G1::zero()
    let mutable i8_1: G1 = G1::zero()
    let mutable i16_0: int16 = 0
    let mutable am3: [{float: {G2: &(&byte, {uint: int64}, G3, struct {}) -> G2}}] = nil
    let mutable am4: [{float: {G2: &(&byte, {uint: int64}, G3, struct {}) -> G2}}] = nil
    let mutable pi64_0: &int64 = nil
    let mutable pi64_1: &int64 = nil
    let mutable i: integer = 0
    let mutable i1: integer = 0
    let mutable i2: integer = 0
    let mutable as5: [G3] = nil
    let as6: [G3] = nil
    let mutable as7: [G3] = nil
    let ch2: Channel<uint> = nil
    let ch3: Channel<uint> = nil
    let ch4: Channel<uint> = nil
    let mutable m4: {G1: Channel<boolean>} = nil
    let mutable m5: {G1: Channel<boolean>} = nil
    let mutable m6: {G1: Channel<boolean>} = nil
    if function(_: G2, _: int32) -> byte {
        return m1[false][30].m0[28.6 as G2] * m3[function(_: boolean, _: uint) -> boolean {
            return false
        }(false, 94 as uint)][31].m0[185.0 as G2] * m1[(true or true) and false and false][51 - i2].m0[278.6 as G2]
    }(672.5 as G2, 35 as int32) < m3[m5[function(_: int64, _: int64) -> G1 {
        return i8_1
    }(*pi64_0, 50 as int64)].receive()][(15 & i1) ^ i2 ^ i2].m0[895.3 as G2] or (((function(_: int64, _: uint) -> uint {
        return 94 as uint
    }(30 as int64, 95 as uint) & ~(ch2.receive())) ^ ch4.receive()) & ch2.receive()) ^ ch4.receive() == ch2.receive() {
        let f0: float = 0.0
        let mutable pf2: &float = nil
        let ch5: Channel<int16> = nil
        let ch6: Channel<int16> = nil
        let fnc0: (&int64, G2, struct { i8_0: G1, m1: {float: boolean}, i64_2: int64 }, {byte: (G2, float, &uint, float) -> struct {}}) -> complex64 = function(mutable p0: &int64, p1: G2, p2: struct { i8_0: G1, m1: {float: boolean}, i64_2: int64 }, p3: {byte: (G2, float, &uint, float) -> struct {}}) -> complex64 {
            p0 = pi64_1
            m5 = { ((p2.i8_0 + i8_1 + i8_1) ^ i8_1) * p2.i8_0 / p2.i8_0: m4[p2.i8_0 >> ch2.receive()] }
            return (2.65i - 31.18i) * function(_: byte, _: byte) -> complex64 {
                return 13.12i - 32.90i + 44.15i - 70.53i - (87.16i * 92.67i + 24.18i - 9.13i) + function(_: G1, _: int16) -> complex64 {
                    return 55.80i
                }(30 as G1, 80 as int16) + 8.48i * 79.18i + 37.30i * 73.81i + 21.01i - 76.30i + function(_: G3, _: G2) -> complex64 {
                    return 35.58i
                }("2JYizeFiEMvXLkUR" as G3, p1) * (81.59i - 21.76i)
            }(m1[m5[(((37 as G1) * i8_1) << i8_1) % p2.i8_0].receive()][i2].m0[p1], m1[ch0.receive()][((55 & i2) / i2) ^ i].m0[function(_: G3, _: float) -> G2 {
                return 619.2 as G2
            }("" as G3, 954.0)])
        }
        let m7: {G2: int64} = nil
        let ch7: Channel<byte> = nil
        let fnc1: (boolean, (Channel<G2>, struct { h0: G2 }, int64) -> &&character, integer) -> {complex64: int32} = function(p0: boolean, p1: (Channel<G2>, struct { h0: G2 }, int64) -> &&character, p2: integer) -> {complex64: int32} {
            pf2 = pf2
            as7 = as7
            return { (94.02i - 22.19i) * (fnc0(pi64_0, (554.1 as G2) * (i1 as G2), struct { i8_0: G1, m1: {float: boolean}, i64_2: int64 } { i8_0: ((68 as G1) * i8_0) ^ i8_0, m1: { f0: m6[33 as G1].receive() }, i64_2: ((40 as int64) ^ ai64_2[77]) % *pi64_1 }, { function(_: float, _: float) -> byte {
                return 32 as byte
            }(878.2, 984.4) + m3[true][12].m0[594.0 as G2]: nil }) - (fnc0(pi64_0, (241.1 as G2) + (i2 as G2), struct { i8_0: G1, m1: {float: boolean}, i64_2: int64 } { i8_0: i8_0, m1: { 904.1: false }, i64_2: (83 as int64) + m7[357.7 as G2] }, { (85 as byte) | m1[true][99].m0[372.7 as G2]: nil }) - (fnc0(pi64_0, 239.9 as G2, struct { i8_0: G1, m1: {float: boolean}, i64_2: int64 } { i8_0: 68 as G1, m1: { 555.6: false }, i64_2: 0 as int64 }, { (18 as byte) & ch7.receive(): nil }) + 88.17i - 0.55i))): (73 as int32) % (i as int32) }
        }
        as5[54] = as6[((function(_: boolean, _: G2) -> G3 {
            return "" as G3
        }(false, 190.8 as G2).length() | i1) ^ i1) % i1 - i1] + m2[68 != i or (('M' & '\xf4') | ('H' & '\u1311') >= ('4' & '\uab3e') >> (83 as uint) and m6[(24 as G1) % i8_0].receive() and ch1.receive())][i].s1
        i = [ast1[2].s0].length()
        i16_0 = (ch6.receive() / i16_0) & ch6.receive()
        i = ((i1 ^ i) | i2 | i2) / i + i
        m6 = m4
        am3 = am3
        m1[869.6 as G2 == i2 as G2] = m2[function(_: float, _: character) -> byte {
            return function(_: G3, _: byte) -> byte {
                return 42 as byte
            }("8iDnlygG194xl" as G3, 89 as byte)
        }(*pf2, '\u9cf4') / m1[function(_: G3, _: float) -> boolean {
            return false
        }("6MbwBSHYzr9t0zD" as G3, 774.4)][76].m0[508.0 as G2] / m2[m4[i8_0].receive()][92 & ~i2].m0[807.0 as G2] > m3[((39 as int32) | (i2 as int32)) & ~(i2 as int32) < i2 as int32][(89 * i1) & i2].m0[327.5 as G2]]
        m2[(m4[function(_: G1, _: complex64) -> G1 {
            return i8_1
        }(i8_0, 35.01i)].receive() and m4[((function(_: integer, _: G1) -> G1 {
            return 0 as G1
        }(10, 70 as G1) * i8_1) & i8_1) >> ch2.receive()].receive()) or fnc0(pi64_0, 689.5 as G2, struct { i8_0: G1, m1: {float: boolean}, i64_2: int64 } { i8_0: ((78 as G1) * i8_1 - i8_1) / i8_1, m1: { 499.2: m6[(88 as G1) ^ i8_0].receive() }, i64_2: ((83 as int64) & ~ai64_2[33] & *pi64_1) * ai64_2[i1] }, { m1[(("bNIJZq" as G3) + ("Fri5pn1MsZzYtsaV7b" as G3)).length() >= i][i ^ i1].m0[691.7 as G2]: nil }) != 71.77i - 34.84i] = { ((((18 + i2) & ~i2) % i2) ^ i) / i: m3[((267.1 as G2) * (i1 as G2) > i2 as G2 or false or true or true or false) and function(_: int32, _: int64) -> boolean {
            return ch0.receive()
        }(63 as int32, ai64_2[61 & ~i1 & i2])][(i | i) ^ i1] }
        i2 = 90 - i1
        (_, _, _, _, _, _, _, _) = (f0, pf2, ch5, ch6, fnc0, m7, ch7, fnc1)
    } else {
        let m7: {G1: Channel<uint>} = nil
        let ch5: Channel<G3> = nil
        let ch6: Channel<G3> = nil
        let ch7: Channel<G3> = nil
        let i32_0: int32 = 0
        let mutable i32_1: int32 = 0
        let mutable m8: {boolean: struct {}} = nil
        let m9: {boolean: struct {}} = nil
        let m10: {boolean: struct {}} = nil
        pi64_1 = pi64_0
        m6[function(_: G3, _: G2) -> G1 {
            return (((((35 as G1) | i8_0) << i8_1) / i8_1) & ~i8_1) / i8_1
        }("YBiKg" as G3, 122.6 as G2)] = Channel<boolean>::new()
        ast0 = ast0
        i8_1 = ((((((10 as G1) + i8_1) & i8_0) + i8_0) & i8_0 & i8_1) ^ i8_1) & i8_1
        am4 = am3
        i32_1 = (10 as int32) & ~i32_0
        m8[function(_: float, _: G3) -> boolean {
            return function(_: character, _: int16) -> boolean {
                return ((267.0 as G2) * (i2 as G2) == i as G2 or function(_: G2, _: G3) -> boolean {
                    return ch0.receive()
                }(53.3 as G2, ch5.receive())) and function(_: G2, _: G1) -> int32 {
                    return 63 as int32
                }(804.8 as G2, 2 as G1) - i32_0 < i32_1
            }('\xbd', i16_0)
        }(370.9, ast0[(nil as [complex64]).length() + i - i2].s0) and ((245.0 as G2) - (i1 as G2) == i1 as G2 or (17 as byte) & m2[false][26].m0[628.5 as G2] > m3[false][55].m0[608.8 as G2] or function(_: G1, _: G1) -> boolean {
            return true
        }(24 as G1, 2 as G1) or ((m5[38 as G1].receive() or ch1.receive()) and function(_: int32, _: integer) -> boolean {
            return false and true
        }(6 as int32, i1) and ('\x26' & '\x27') | function(_: G2, _: G3) -> character {
            return '\x13'
        }(229.6 as G2, "ys1msVeg61uSImCDkRG3C" as G3) <= ('V' >> (88 as uint)) - ('\xbe' + '\uafd4'))) == (53.04i == 37.22i)] = m8[function(_: byte, _: int64) -> boolean {
            return ch1.receive()
        }(m3[false and false][96].m0[147.6 as G2], *pi64_0) and 643.5 > i1 as float and ch0.receive() and ch1.receive()]
        i8_1 = function(_: byte, _: uint) -> G1 {
            return 68 as G1
        }(m2[ch1.receive() or m5[(96 as G1) + i8_0].receive() or function(_: boolean, _: int32) -> boolean {
            return function(_: integer, _: byte) -> boolean {
                return m1[true][89].s1 <= "2ZMnHGOMQnyHSbJ" as G3
            }(i2, m2[m6[47 as G1].receive()][94].m0[981.3 as G2])
        }(m4[(0 as G1) & ~i8_0 & i8_0].receive(), i32_0)][(i2 % i) & ~i].m0[function(_: complex64, _: character) -> G2 {
            return (93.1 as G2) * (i2 as G2)
        }(4.63i, m0[975.8 as G2])], 21 as uint)
        (_, _, _, _, _, _, _, _, _) = (m7, ch5, ch6, ch7, i32_0, i32_1, m8, m9, m10)
    }
    if *pi64_0 >> ch3.receive() <= *pi64_0 or function(_: boolean, _: int32) -> int32 {
        return (((69 as int32) & ~(i2 as int32)) + (i2 as int32)) * (i2 as int32)
    }(true, 49 as int32) ^ (i2 as int32) >= i as int32 {
        let mutable ai8_8: [G1] = nil
        let ai8_9: [G1] = nil
        let mutable pi2: &integer = nil
        let mutable pi3: &integer = nil
        let pi4: &integer = nil
        let pi8_5: &G1 = nil
        let pi8_6: &G1 = nil
        let i64_0: int64 = 0
        let i64_1: int64 = 0
        m1[754.8 * (i2 as float) != i as float and 6.26i == 69.99i] = { ([(935.9 as G2) / (i2 as G2), function(_: int64, _: G2) -> G2 {
            return 720.5 as G2
        }(36 as int64, 349.7 as G2)].length() & *pi2) + i2 - i1: m1[(29 as uint >= ch4.receive() or (45 as int64) + ai64_2[18] >= *pi64_1) == (function(_: G2, _: G2) -> boolean {
            return m5[25 as G1].receive()
        }(447.2 as G2, 946.6 as G2) or (function(_: integer, _: int16) -> boolean {
            return true
        }(40, 41 as int16) and 51 as byte >= m2[true][13].m0[6.6 as G2]))][*pi3] }
        am4 = [am4[i2 % *pi3]]
        pi2 = &i2
        pi64_0 = pi64_1
        ai8_8[*pi3] = (*pi8_5 & ai8_9[(*pi4 + *pi3) % *pi3]) ^ ai8_8[(90 + i2) | *pi4]
        ai64_2 = []
        m4 = m4
        pi2 = &i1
        pi3 = &i2
        (_, _, _, _, _, _, _, _, _) = (ai8_8, ai8_9, pi2, pi3, pi4, pi8_5, pi8_6, i64_0, i64_1)
    }
    if ((true or false or 68 as int32 > i1 as int32 or (m5[(11 as G1) - i8_0].receive() and true)) and function(_: integer, _: float) -> boolean {
        return m5[((83 as G1) - i8_1) & ~i8_1].receive()
    }(i1, 886.6)) or function(_: byte, _: integer) -> boolean {
        return 401.0 / (i1 as float) / (i1 as float) - (i as float) == i2 as float
    }(m1[((85 as G1) ^ i8_1) & ~i8_1 <= i8_1][72].m0[617.4 as G2], i1) or m6[((((3 as G1) | i8_0) >> ch2.receive()) % i8_0) | i8_0].receive() or ch0.receive() {
        let ch5: Channel<{byte: complex64}> = nil
        let fnc0: (int32, &{character: complex64}) -> complex64 = nil
        let c0: complex64 = 0.0
        let st0 = struct {}
        let mutable st1 = struct {}
        let mutable st2 = struct {}
        let au8: [uint] = nil
        let st3: struct { ph0: &G2, st1: struct { m0: {character: complex64}, pch1: &Channel<int64>, m2: {boolean: byte}, st3: struct { ch0: Channel<({G1: &struct { pm0: &{boolean: int64}, h1: G2 }}, struct { u0: uint }, uint, float) -> &struct { ch0: Channel<{int16: G2}> }>, i1: integer, ch2: Channel<complex64> } }, pm2: &{int64: struct { s0: G3, pi1: &integer, st2: struct { m0: {integer: {character: int64}}, r1: character } }} } = struct { ph0: &G2, st1: struct { m0: {int32: complex64}, pch1: &Channel<int64>, m2: {boolean: byte}, st3: struct { ch0: Channel<({G1: &struct { pm0: &{boolean: int64}, h1: G2 }}, struct { u0: uint }, uint, float) -> &struct { ch0: Channel<{int16: G2}> }>, i1: integer, ch2: Channel<complex64> } }, pm2: &{int64: struct { s0: G3, pi1: &integer, st2: struct { m0: {integer: {int32: int64}}, r1: int32 } }} } {}
        let st4: struct { ph0: &G2, st1: struct { m0: {character: complex64}, pch1: &Channel<int64>, m2: {boolean: byte}, st3: struct { ch0: Channel<({G1: &struct { pm0: &{boolean: int64}, h1: G2 }}, struct { u0: uint }, uint, float) -> &struct { ch0: Channel<{int16: G2}> }>, i1: integer, ch2: Channel<complex64> } }, pm2: &{int64: struct { s0: G3, pi1: &integer, st2: struct { m0: {integer: {character: int64}}, r1: character } }} } = struct { ph0: &G2, st1: struct { m0: {int32: complex64}, pch1: &Channel<int64>, m2: {boolean: byte}, st3: struct { ch0: Channel<({G1: &struct { pm0: &{boolean: int64}, h1: G2 }}, struct { u0: uint }, uint, float) -> &struct { ch0: Channel<{int16: G2}> }>, i1: integer, ch2: Channel<complex64> } }, pm2: &{int64: struct { s0: G3, pi1: &integer, st2: struct { m0: {integer: {int32: int64}}, r1: int32 } }} } {}
        let st5: struct { ph0: &G2, st1: struct { m0: {character: complex64}, pch1: &Channel<int64>, m2: {boolean: byte}, st3: struct { ch0: Channel<({G1: &struct { pm0: &{boolean: int64}, h1: G2 }}, struct { u0: uint }, uint, float) -> &struct { ch0: Channel<{int16: G2}> }>, i1: integer, ch2: Channel<complex64> } }, pm2: &{int64: struct { s0: G3, pi1: &integer, st2: struct { m0: {integer: {character: int64}}, r1: character } }} } = struct { ph0: &G2, st1: struct { m0: {int32: complex64}, pch1: &Channel<int64>, m2: {boolean: byte}, st3: struct { ch0: Channel<({G1: &struct { pm0: &{boolean: int64}, h1: G2 }}, struct { u0: uint }, uint, float) -> &struct { ch0: Channel<{int16: G2}> }>, i1: integer, ch2: Channel<complex64> } }, pm2: &{int64: struct { s0: G3, pi1: &integer, st2: struct { m0: {integer: {int32: int64}}, r1: int32 } }} } {}
        let am9: [{uint: int64}] = nil
        let mutable am10: [{uint: int64}] = nil
        let am11: [{uint: int64}] = nil
        m1[("E" as G3) + (*st4.pm2)[*pi64_0 + (*st3.st1.pch1).receive()].s0 < (*st4.pm2)[46 as int64].s0 + ("4Jsp3pv0x" as G3) + ("MTKt98c" as G3) + ("E6Nxqpl70" as G3) + ("eXhhxb" as G3) + ("siISQNeBXoQIHwGB" as G3) + ("CzocwLRWIUD" as G3) + ("cDWy3E3qpeJOmw1wP9wZ" as G3) + ("S3ZRONdtB7K1LBC" as G3) + function(_: G1, _: uint) -> G3 {
            return m2[false][74].s1
        }(9 as G1, 26 as uint) + function(_: G2, _: integer) -> G3 {
            return "WzncXvaqK4zPn" as G3
        }(291.6 as G2, i) + ast1[((40 ^ i1) + i1) & ~st4.st1.st3.i1].s0 + function(_: byte, _: int64) -> G3 {
            return m2[207.7 == i2 as float and (false or false)][i2].s1
        }(34 as byte, am11[25][function(_: int32, _: float) -> uint {
            return 77 as uint
        }(29 as int32, 403.1)])] = { st3.st1.st3.i1: m2[m4[i8_1].receive()][st5.st1.st3.i1 - st3.st1.st3.i1 - i2] }
        st1 = struct {}
        pi64_0 = pi64_1
        m4 = m6
        as7 = as7
        m6[(i8_0 + i8_0) & ~i8_1 & ~i8_1] = m5[(96 as G1) ^ i8_1]
        st2 = struct {}
        st1 = struct {}
        am10 = [am9[(*st4.pm2)[65 as int64].s0.length() + i], am11[(st4.st1.st3.i1 % st4.st1.st3.i1) ^ i1]]
        i2 = st5.st1.st3.i1 * i - st5.st1.st3.i1
        (_, _, _, _, _, _, _, _, _, _, _, _, _) = (ch5, fnc0, c0, st0, st1, st2, au8, st3, st4, st5, am9, am10, am11)
    }
}

function main() {
    f<int16, float32, string>()
}
