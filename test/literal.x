// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test literal syntax for basic types.

// X 0.0.1 — test/literal.x
module main

let mutable nbad: integer

function assert(cond: boolean, msg: string) {
    if not cond {
        if nbad == 0 {
            print("BUG")
        }
        nbad += 1
        print(" ", msg)
    }
}

function equal(a: float32, b: float32) -> boolean {
    return a == b
}

function main() {
    let t: boolean = true
    let f: boolean = false
    assert(t == not f, "bool")
    let i00: int8 = 0
    let i01: int8 = 1
    let i02: int8 = -1
    let i03: int8 = 127
    let i04: int8 = -127
    let i05: int8 = -128
    let i06: int8 = +127
    assert(i01 == i00 + 1, "i01")
    assert(i02 == -i01, "i02")
    assert(i03 == -i04, "i03")
    assert(-(i05 + 1) == i06, "i05")
    let i10: int16 = 0
    let i11: int16 = 1
    let i12: int16 = -1
    let i13: int16 = 32767
    let i14: int16 = -32767
    let i15: int16 = -32768
    let i16: int16 = +32767
    assert(i11 == i10 + 1, "i11")
    assert(i12 == -i11, "i12")
    assert(i13 == -i14, "i13")
    assert(-(i15 + 1) == i16, "i15")
    let i20: int32 = 0
    let i21: int32 = 1
    let i22: int32 = -1
    let i23: int32 = 2147483647
    let i24: int32 = -2147483647
    let i25: int32 = -2147483648
    let i26: int32 = +2147483647
    assert(i21 == i20 + 1, "i21")
    assert(i22 == -i21, "i22")
    assert(i23 == -i24, "i23")
    assert(-(i25 + 1) == i26, "i25")
    assert(i23 == (1 << 31) - 1, "i23 size")
    let i30: int64 = 0
    let i31: int64 = 1
    let i32: int64 = -1
    let i33: int64 = 9223372036854775807
    let i34: int64 = -9223372036854775807
    let i35: int64 = -9223372036854775808
    let i36: int64 = +9223372036854775807
    assert(i31 == i30 + 1, "i31")
    assert(i32 == -i31, "i32")
    assert(i33 == -i34, "i33")
    assert(-(i35 + 1) == i36, "i35")
    assert(i33 == (1 << 63) - 1, "i33 size")
    let u00: uint8 = 0
    let u01: uint8 = 1
    let u02: uint8 = 255
    let u03: uint8 = +255
    assert(u01 == u00 + 1, "u01")
    assert(u02 == u03, "u02")
    assert(u03 == (1 << 8) - 1, "u03 size")
    let u10: uint16 = 0
    let u11: uint16 = 1
    let u12: uint16 = 65535
    let u13: uint16 = +65535
    assert(u11 == u10 + 1, "u11")
    assert(u12 == u13, "u12")
    let u20: uint32 = 0
    let u21: uint32 = 1
    let u22: uint32 = 4294967295
    let u23: uint32 = +4294967295
    assert(u21 == u20 + 1, "u21")
    assert(u22 == u23, "u22")
    let u30: uint64 = 0
    let u31: uint64 = 1
    let u32: uint64 = 18446744073709551615
    let u33: uint64 = +18446744073709551615
    (_, _, _, _) = (u30, u31, u32, u33)
    let f00: float32 = 3.14159
    let f01: float32 = -3.14159
    let f02: float32 = +3.14159
    let f03: float32 = 0.0
    let f04: float32 = .0
    let f05: float32 = 0.
    let f06: float32 = -0.0
    let f07: float32 = 1e10
    let f08: float32 = -1e10
    let f09: float32 = 1e-10
    let f10: float32 = 1e+10
    let f11: float32 = 1.e-10
    let f12: float32 = 1.e+10
    let f13: float32 = .1e-10
    let f14: float32 = .1e+10
    let f15: float32 = 1.1e-10
    let f16: float32 = 1.1e+10
    assert(f01 == -f00, "f01")
    assert(f02 == -f01, "f02")
    assert(f03 == f04, "f03")
    assert(f04 == f05, "f04")
    assert(f05 == f06, "f05")
    assert(f07 == -f08, "f07")
    assert(equal(f09, 1 / f10), "f09")
    assert(f11 == f09, "f11")
    assert(f12 == f10, "f12")
    assert(equal(f13, f09 / 10.0), "f13")
    assert(equal(f14, f12 / 10.0), "f14")
    assert(equal(f15, f16 / 1e20), "f15")
    let c0: uint8 = 'a'
    let c1: uint8 = 'ä'
    let c2: uint8 = '\a'
    let c3: uint8 = '\b'
    let c4: uint8 = '\f'
    let c5: uint8 = '\n'
    let c6: uint8 = '\r'
    let c7: uint8 = '\t'
    let c8: uint8 = '\v'
    let c9: uint16 = '本'
    assert(c0 == 0x61, "c0")
    assert(c1 == 0xe4, "c1")
    assert(c2 == 0x07, "c2")
    assert(c3 == 0x08, "c3")
    assert(c4 == 0x0c, "c4")
    assert(c5 == 0x0a, "c4")
    assert(c6 == 0x0d, "c6")
    assert(c7 == 0x09, "c7")
    assert(c8 == 0x0b, "c8")
    assert(c9 == 0x672c, "c9")
    let c00: uint8 = '\000'
    let c01: uint8 = '\007'
    let c02: uint8 = '\177'
    let c03: uint8 = '\377'
    assert(c00 == 0, "c00")
    assert(c01 == 7, "c01")
    assert(c02 == 127, "c02")
    assert(c03 == 255, "c03")
    let cx0: uint8 = '\x00'
    let cx1: uint8 = '\x0f'
    let cx2: uint8 = '\xff'
    assert(cx0 == 0, "cx0")
    assert(cx1 == 15, "cx1")
    assert(cx2 == 255, "cx2")
    let cu0: uint16 = '\u1234'
    let cu1: uint32 = '\U00101234'
    assert(cu0 == 0x1234, "cu0")
    assert(cu1 == 0x101234, "cu1")
    let s0: string = ""
    let s1: string = "hellô"
    assert(s1[0] == 'h', "s1-0")
    assert(s1[4] == 0xc3, "s1-4")
    assert(s1[5] == 0xb4, "s1-5")
    let s2: string = "\a\b\f\n\r\t\v"
    (_, _) = (s0, s2)
    let s00: string = "\000"
    let s01: string = "\007"
    let s02: string = "\377"
    assert(s00[0] == 0, "s00")
    assert(s01[0] == 7, "s01")
    assert(s02[0] == 255, "s02")
    let x00: string = "\x00"
    let x01: string = "\x0f"
    let x02: string = "\xff"
    assert(x00[0] == 0, "x00")
    assert(x01[0] == 15, "x01")
    assert(x02[0] == 255, "x02")
    let sj0: string = "日本語"
    let sj1: string = "\u65e5\u672c\u8a9e"
    let sj2: string = "\U000065e5\U0000672c\U00008a9e"
    let sj3: string = "\xe6\x97\xa5\xe6\x9c\xac\xe8\xaa\x9e"
    assert(sj0 == sj1, "sj1")
    assert(sj0 == sj2, "sj2")
    assert(sj0 == sj3, "sj3")
    if nbad > 0 {
        panic("literal failed")
    }
}
