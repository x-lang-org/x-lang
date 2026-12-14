// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/fmt/scan_test.go
module fmt_test

import bufio
import bytes
import errors
import fmt as .
import io
import math
import reflect
import regexp
import strings
import testing
import testing.iotest
import unicode.utf8

export struct ScanTest {
    text: string,
    in: any,
    out: any,
}

export struct ScanfTest {
    format: string,
    text: string,
    in: any,
    out: any,
}

export struct ScanfMultiTest {
    format: string,
    text: string,
    in: [any],
    out: [any],
    err: string,
}

let mutable bool_val: boolean = false

let mutable int_val: integer = 0

let mutable int8_val: int8 = 0

let mutable int16_val: int16 = 0

let mutable int32_val: int32 = 0

let mutable int64_val: int64 = 0

let mutable uint_val: uint = 0

let mutable uint8_val: uint8 = 0

let mutable uint16_val: uint16 = 0

let mutable uint32_val: uint32 = 0

let mutable uint64_val: uint64 = 0

let mutable uintptr_val: uintptr = 0

let mutable float32_val: float32 = 0.0

let mutable float64_val: float = 0.0

let mutable string_val: string = ""

let mutable bytes_val: [byte] = nil

let mutable rune_val: character = '\0'

let mutable complex64_val: complex32 = 0.0

let mutable complex128_val: complex64 = 0.0

let mutable renamed_bool_val: RenamedBool = false

let mutable renamed_int_val: RenamedInt = 0

let mutable renamed_int8_val: RenamedInt8 = 0

let mutable renamed_int16_val: RenamedInt16 = 0

let mutable renamed_int32_val: RenamedInt32 = 0

let mutable renamed_int64_val: RenamedInt64 = 0

let mutable renamed_uint_val: RenamedUint = 0

let mutable renamed_uint8_val: RenamedUint8 = 0

let mutable renamed_uint16_val: RenamedUint16 = 0

let mutable renamed_uint32_val: RenamedUint32 = 0

let mutable renamed_uint64_val: RenamedUint64 = 0

let mutable renamed_uintptr_val: RenamedUintptr = 0

let mutable renamed_string_val: RenamedString = ""

let mutable renamed_bytes_val: RenamedBytes = nil

let mutable renamed_float32_val: RenamedFloat32 = 0.0

let mutable renamed_float64_val: RenamedFloat64 = 0.0

let mutable renamed_complex64_val: RenamedComplex64 = 0.0

let mutable renamed_complex128_val: RenamedComplex128 = 0.0

// Xs accepts any non-empty run of the verb character
export type Xs = string

export function (mutable x: &Xs).scan(state: ScanState, verb: character) -> Error {
    let (tok, err) = state.token(true, function(r: character) -> boolean {
        return r == verb
    })
    if err != nil {
        return err
    }
    let s = tok as string
    if not regexp::must_compile("^" + (verb as string) + "+$").match_string(s) {
        return errors::new("syntax error for xs")
    }
    *x = s as Xs
    return nil
}

let mutable x_val: Xs = ""

// IntString accepts an integer followed immediately by a string.
// It tests the embedding of a scan within a scan.
export struct IntString {
    i: integer,
    s: string,
}

export function (mutable s: &IntString).scan(state: ScanState, verb: character) -> Error {
    {
        let (_, err) = fscan(state, &s.i)
        if err != nil {
            return err
        }
    }
    let (tok, err) = state.token(true, nil)
    if err != nil {
        return err
    }
    s.s = tok as string
    return nil
}

let mutable int_string_val = IntString {}

let scan_tests: [ScanTest] = [
    ScanTest { text: "T\n", in: &bool_val, out: true },
    ScanTest { text: "F\n", in: &bool_val, out: false },
    ScanTest { text: "21\n", in: &int_val, out: 21 },
    ScanTest { text: "2_1\n", in: &int_val, out: 21 },
    ScanTest { text: "0\n", in: &int_val, out: 0 },
    ScanTest { text: "000\n", in: &int_val, out: 0 },
    ScanTest { text: "0x10\n", in: &int_val, out: 0x10 },
    ScanTest { text: "0x_1_0\n", in: &int_val, out: 0x10 },
    ScanTest { text: "-0x10\n", in: &int_val, out: -0x10 },
    ScanTest { text: "0377\n", in: &int_val, out: 0o377 },
    ScanTest { text: "0_3_7_7\n", in: &int_val, out: 0o377 },
    ScanTest { text: "0o377\n", in: &int_val, out: 0o377 },
    ScanTest { text: "0o_3_7_7\n", in: &int_val, out: 0o377 },
    ScanTest { text: "-0377\n", in: &int_val, out: -0o377 },
    ScanTest { text: "-0o377\n", in: &int_val, out: -0o377 },
    ScanTest { text: "0\n", in: &uint_val, out: 0 as uint },
    ScanTest { text: "000\n", in: &uint_val, out: 0 as uint },
    ScanTest { text: "0x10\n", in: &uint_val, out: 0x10 as uint },
    ScanTest { text: "0377\n", in: &uint_val, out: 0o377 as uint },
    ScanTest { text: "22\n", in: &int8_val, out: 22 as int8 },
    ScanTest { text: "23\n", in: &int16_val, out: 23 as int16 },
    ScanTest { text: "24\n", in: &int32_val, out: 24 as int32 },
    ScanTest { text: "25\n", in: &int64_val, out: 25 as int64 },
    ScanTest { text: "127\n", in: &int8_val, out: 127 as int8 },
    ScanTest { text: "-21\n", in: &int_val, out: -21 },
    ScanTest { text: "-22\n", in: &int8_val, out: (-22) as int8 },
    ScanTest { text: "-23\n", in: &int16_val, out: (-23) as int16 },
    ScanTest { text: "-24\n", in: &int32_val, out: (-24) as int32 },
    ScanTest { text: "-25\n", in: &int64_val, out: (-25) as int64 },
    ScanTest { text: "-128\n", in: &int8_val, out: (-128) as int8 },
    ScanTest { text: "+21\n", in: &int_val, out: +21 },
    ScanTest { text: "+22\n", in: &int8_val, out: (+22) as int8 },
    ScanTest { text: "+23\n", in: &int16_val, out: (+23) as int16 },
    ScanTest { text: "+24\n", in: &int32_val, out: (+24) as int32 },
    ScanTest { text: "+25\n", in: &int64_val, out: (+25) as int64 },
    ScanTest { text: "+127\n", in: &int8_val, out: (+127) as int8 },
    ScanTest { text: "26\n", in: &uint_val, out: 26 as uint },
    ScanTest { text: "27\n", in: &uint8_val, out: 27 as uint8 },
    ScanTest { text: "28\n", in: &uint16_val, out: 28 as uint16 },
    ScanTest { text: "29\n", in: &uint32_val, out: 29 as uint32 },
    ScanTest { text: "30\n", in: &uint64_val, out: 30 as uint64 },
    ScanTest { text: "31\n", in: &uintptr_val, out: 31 as uintptr },
    ScanTest { text: "255\n", in: &uint8_val, out: 255 as uint8 },
    ScanTest { text: "32767\n", in: &int16_val, out: 32767 as int16 },
    ScanTest { text: "2.3\n", in: &float64_val, out: 2.3 },
    ScanTest { text: "2.3e1\n", in: &float32_val, out: 2.3e1 as float32 },
    ScanTest { text: "2.3e2\n", in: &float64_val, out: 2.3e2 },
    ScanTest { text: "2.3p2\n", in: &float64_val, out: 2.3 * 4 },
    ScanTest { text: "2.3p+2\n", in: &float64_val, out: 2.3 * 4 },
    ScanTest { text: "2.3p+66\n", in: &float64_val, out: 2.3 * (1 << 66) },
    ScanTest { text: "2.3p-66\n", in: &float64_val, out: 2.3 / (1 << 66) },
    ScanTest { text: "0x2.3p-66\n", in: &float64_val, out: (0x23 as float) / (1 << 70) },
    ScanTest { text: "2_3.4_5\n", in: &float64_val, out: 23.45 },
    ScanTest { text: "2.35\n", in: &string_val, out: "2.35" },
    ScanTest { text: "2345678\n", in: &bytes_val, out: "2345678" as [byte] },
    ScanTest { text: "(3.4e1-2i)\n", in: &complex128_val, out: 3.4e1 - 2i },
    ScanTest { text: "-3.45e1-3i\n", in: &complex64_val, out: (-3.45e1 - 3i) as complex32 },
    ScanTest { text: "-.45e1-1e2i\n", in: &complex128_val, out: (-.45e1 - 100i) as complex64 },
    ScanTest { text: "-.4_5e1-1E2i\n", in: &complex128_val, out: (-.45e1 - 100i) as complex64 },
    ScanTest { text: "0x1.0p1+0x1.0P2i\n", in: &complex128_val, out: (2 + 4i) as complex64 },
    ScanTest { text: "-0x1p1-0x1p2i\n", in: &complex128_val, out: (-2 - 4i) as complex64 },
    ScanTest { text: "-0x1ep-1-0x1p2i\n", in: &complex128_val, out: (-15 - 4i) as complex64 },
    ScanTest { text: "-0x1_Ep-1-0x1p0_2i\n", in: &complex128_val, out: (-15 - 4i) as complex64 },
    ScanTest { text: "hello\n", in: &string_val, out: "hello" },
    ScanTest { text: "hello\r\n", in: &string_val, out: "hello" },
    ScanTest { text: "27\r\n", in: &uint8_val, out: 27 as uint8 },
    ScanTest { text: "true\n", in: &renamed_bool_val, out: true as RenamedBool },
    ScanTest { text: "F\n", in: &renamed_bool_val, out: false as RenamedBool },
    ScanTest { text: "101\n", in: &renamed_int_val, out: 101 as RenamedInt },
    ScanTest { text: "102\n", in: &renamed_int_val, out: 102 as RenamedInt },
    ScanTest { text: "103\n", in: &renamed_uint_val, out: 103 as RenamedUint },
    ScanTest { text: "104\n", in: &renamed_uint_val, out: 104 as RenamedUint },
    ScanTest { text: "105\n", in: &renamed_int8_val, out: 105 as RenamedInt8 },
    ScanTest { text: "106\n", in: &renamed_int16_val, out: 106 as RenamedInt16 },
    ScanTest { text: "107\n", in: &renamed_int32_val, out: 107 as RenamedInt32 },
    ScanTest { text: "108\n", in: &renamed_int64_val, out: 108 as RenamedInt64 },
    ScanTest { text: "109\n", in: &renamed_uint8_val, out: 109 as RenamedUint8 },
    ScanTest { text: "110\n", in: &renamed_uint16_val, out: 110 as RenamedUint16 },
    ScanTest { text: "111\n", in: &renamed_uint32_val, out: 111 as RenamedUint32 },
    ScanTest { text: "112\n", in: &renamed_uint64_val, out: 112 as RenamedUint64 },
    ScanTest { text: "113\n", in: &renamed_uintptr_val, out: 113 as RenamedUintptr },
    ScanTest { text: "114\n", in: &renamed_string_val, out: "114" as RenamedString },
    ScanTest { text: "115\n", in: &renamed_bytes_val, out: "115" as [byte] as RenamedBytes },
    ScanTest { text: "  vvv ", in: &x_val, out: "vvv" as Xs },
    ScanTest { text: " 1234hello", in: &int_string_val, out: IntString { i: 1234, s: "hello" } },
    ScanTest { text: "2147483648\n", in: &int64_val, out: 2147483648 as int64 }
]

let scanf_tests: [ScanfTest] = [ScanfTest { format: "%v", text: "TRUE\n", in: &bool_val, out: true }, ScanfTest { format: "%t", text: "false\n", in: &bool_val, out: false }, ScanfTest { format: "%v", text: "-71\n", in: &int_val, out: -71 }, ScanfTest { format: "%v", text: "-7_1\n", in: &int_val, out: -71 }, ScanfTest { format: "%v", text: "0b111\n", in: &int_val, out: 7 }, ScanfTest { format: "%v", text: "0b_1_1_1\n", in: &int_val, out: 7 }, ScanfTest { format: "%v", text: "0377\n", in: &int_val, out: 0o377 }, ScanfTest { format: "%v", text: "0_3_7_7\n", in: &int_val, out: 0o377 }, ScanfTest { format: "%v", text: "0o377\n", in: &int_val, out: 0o377 }, ScanfTest { format: "%v", text: "0o_3_7_7\n", in: &int_val, out: 0o377 }, ScanfTest { format: "%v", text: "0x44\n", in: &int_val, out: 0x44 }, ScanfTest { format: "%v", text: "0x_4_4\n", in: &int_val, out: 0x44 }, ScanfTest { format: "%d", text: "72\n", in: &int_val, out: 72 }, ScanfTest { format: "%c", text: "a\n", in: &rune_val, out: 'a' }, ScanfTest { format: "%c", text: "\u5072\n", in: &rune_val, out: '\u5072' }, ScanfTest { format: "%c", text: "\u1234\n", in: &rune_val, out: '\u1234' }, ScanfTest { format: "%d", text: "73\n", in: &int8_val, out: 73 as int8 }, ScanfTest { format: "%d", text: "+74\n", in: &int16_val, out: 74 as int16 }, ScanfTest { format: "%d", text: "75\n", in: &int32_val, out: 75 as int32 }, ScanfTest { format: "%d", text: "76\n", in: &int64_val, out: 76 as int64 }, ScanfTest { format: "%b", text: "1001001\n", in: &int_val, out: 73 }, ScanfTest { format: "%o", text: "075\n", in: &int_val, out: 0o75 }, ScanfTest { format: "%x", text: "a75\n", in: &int_val, out: 0xa75 }, ScanfTest { format: "%v", text: "71\n", in: &uint_val, out: 71 as uint }, ScanfTest { format: "%d", text: "72\n", in: &uint_val, out: 72 as uint }, ScanfTest { format: "%d", text: "7_2\n", in: &uint_val, out: 7 as uint }, ScanfTest { format: "%d", text: "73\n", in: &uint8_val, out: 73 as uint8 }, ScanfTest { format: "%d", text: "74\n", in: &uint16_val, out: 74 as uint16 }, ScanfTest { format: "%d", text: "75\n", in: &uint32_val, out: 75 as uint32 }, ScanfTest { format: "%d", text: "76\n", in: &uint64_val, out: 76 as uint64 }, ScanfTest { format: "%d", text: "77\n", in: &uintptr_val, out: 77 as uintptr }, ScanfTest { format: "%b", text: "1001001\n", in: &uint_val, out: 73 as uint }, ScanfTest { format: "%b", text: "100_1001\n", in: &uint_val, out: 4 as uint }, ScanfTest { format: "%o", text: "075\n", in: &uint_val, out: 0o75 as uint }, ScanfTest { format: "%o", text: "07_5\n", in: &uint_val, out: 0o7 as uint }, ScanfTest { format: "%x", text: "a75\n", in: &uint_val, out: 0xa75 as uint }, ScanfTest { format: "%x", text: "A75\n", in: &uint_val, out: 0xa75 as uint }, ScanfTest { format: "%x", text: "A7_5\n", in: &uint_val, out: 0xa7 as uint }, ScanfTest { format: "%U", text: "U+1234\n", in: &int_val, out: 0x1234 as integer }, ScanfTest { format: "%U", text: "U+4567\n", in: &uint_val, out: 0x4567 as uint }, ScanfTest { format: "%e", text: "2.3\n", in: &float64_val, out: 2.3 }, ScanfTest { format: "%E", text: "2.3e1\n", in: &float32_val, out: 2.3e1 as float32 }, ScanfTest { format: "%f", text: "2.3e2\n", in: &float64_val, out: 2.3e2 }, ScanfTest { format: "%g", text: "2.3p2\n", in: &float64_val, out: 2.3 * 4 }, ScanfTest { format: "%G", text: "2.3p+2\n", in: &float64_val, out: 2.3 * 4 }, ScanfTest { format: "%v", text: "2.3p+66\n", in: &float64_val, out: 2.3 * (1 << 66) }, ScanfTest { format: "%f", text: "2.3p-66\n", in: &float64_val, out: 2.3 / (1 << 66) }, ScanfTest { format: "%G", text: "0x2.3p-66\n", in: &float64_val, out: (0x23 as float) / (1 << 70) }, ScanfTest { format: "%E", text: "2_3.4_5\n", in: &float64_val, out: 23.45 }, ScanfTest { format: "%s", text: "using-%s\n", in: &string_val, out: "using-%s" }, ScanfTest { format: "%x", text: "7573696e672d2578\n", in: &string_val, out: "using-%x" }, ScanfTest { format: "%X", text: "7573696E672D2558\n", in: &string_val, out: "using-%X" }, ScanfTest {
    format: "%q",
    text: "\"quoted\\twith\\\\do\\u0075bl\\x65s\"" + "\n",
    in: &string_val,
    out: "quoted\twith\\doubles",
}, ScanfTest { format: "%q", text: "`quoted with backs`\n", in: &string_val, out: "quoted with backs" }, ScanfTest { format: "%s", text: "bytes-%s\n", in: &bytes_val, out: "bytes-%s" as [byte] }, ScanfTest { format: "%x", text: "62797465732d2578\n", in: &bytes_val, out: "bytes-%x" as [byte] }, ScanfTest { format: "%X", text: "62797465732D2558\n", in: &bytes_val, out: "bytes-%X" as [byte] }, ScanfTest {
    format: "%q",
    text: "\"bytes\\rwith\\vdo\\u0075bl\\x65s\"" + "\n",
    in: &bytes_val,
    out: "bytes\rwith\vdoubles" as [byte],
}, ScanfTest { format: "%q", text: "`bytes with backs`\n", in: &bytes_val, out: "bytes with backs" as [byte] }, ScanfTest { format: "%v\n", text: "true\n", in: &renamed_bool_val, out: true as RenamedBool }, ScanfTest { format: "%t\n", text: "F\n", in: &renamed_bool_val, out: false as RenamedBool }, ScanfTest { format: "%v", text: "101\n", in: &renamed_int_val, out: 101 as RenamedInt }, ScanfTest { format: "%c", text: "\u0101\n", in: &renamed_int_val, out: '\u0101' as RenamedInt }, ScanfTest { format: "%o", text: "0146\n", in: &renamed_int_val, out: 102 as RenamedInt }, ScanfTest { format: "%v", text: "103\n", in: &renamed_uint_val, out: 103 as RenamedUint }, ScanfTest { format: "%d", text: "104\n", in: &renamed_uint_val, out: 104 as RenamedUint }, ScanfTest { format: "%d", text: "105\n", in: &renamed_int8_val, out: 105 as RenamedInt8 }, ScanfTest { format: "%d", text: "106\n", in: &renamed_int16_val, out: 106 as RenamedInt16 }, ScanfTest { format: "%d", text: "107\n", in: &renamed_int32_val, out: 107 as RenamedInt32 }, ScanfTest { format: "%d", text: "108\n", in: &renamed_int64_val, out: 108 as RenamedInt64 }, ScanfTest { format: "%x", text: "6D\n", in: &renamed_uint8_val, out: 109 as RenamedUint8 }, ScanfTest { format: "%o", text: "0156\n", in: &renamed_uint16_val, out: 110 as RenamedUint16 }, ScanfTest { format: "%d", text: "111\n", in: &renamed_uint32_val, out: 111 as RenamedUint32 }, ScanfTest { format: "%d", text: "112\n", in: &renamed_uint64_val, out: 112 as RenamedUint64 }, ScanfTest { format: "%d", text: "113\n", in: &renamed_uintptr_val, out: 113 as RenamedUintptr }, ScanfTest { format: "%s", text: "114\n", in: &renamed_string_val, out: "114" as RenamedString }, ScanfTest { format: "%q", text: "\"1155\"\n", in: &renamed_bytes_val, out: "1155" as [byte] as RenamedBytes }, ScanfTest { format: "%g", text: "116e1\n", in: &renamed_float32_val, out: 116e1 as RenamedFloat32 }, ScanfTest { format: "%g", text: "-11.7e+1", in: &renamed_float64_val, out: (-11.7e+1) as RenamedFloat64 }, ScanfTest { format: "%g", text: "11+6e1i\n", in: &renamed_complex64_val, out: (11 + 6e1i) as RenamedComplex64 }, ScanfTest { format: "%g", text: "-11.+7e+1i", in: &renamed_complex128_val, out: (-11. + 7e+1i) as RenamedComplex128 }, ScanfTest { format: "here is\tthe value:%d", text: "here is   the\tvalue:118\n", in: &int_val, out: 118 }, ScanfTest { format: "%% %%:%d", text: "% %:119\n", in: &int_val, out: 119 }, ScanfTest { format: "%d%%", text: "42%", in: &int_val, out: 42 }, ScanfTest { format: "%x", text: "FFFFFFFF\n", in: &uint32_val, out: 0xFFFFFFFF as uint32 }, ScanfTest { format: "%s", text: "  sss ", in: &x_val, out: "sss" as Xs }, ScanfTest { format: "%2s", text: "sssss", in: &x_val, out: "ss" as Xs }, ScanfTest { format: "%d\n", text: "27\n", in: &int_val, out: 27 }, ScanfTest { format: "%d\n", text: "28 \n", in: &int_val, out: 28 }, ScanfTest { format: "%v", text: "0", in: &int_val, out: 0 }, ScanfTest { format: "%v", text: "0", in: &uint_val, out: 0 as uint }, ScanfTest { format: "%c", text: " ", in: &uint_val, out: ' ' as uint }, ScanfTest { format: "%c", text: "\t", in: &uint_val, out: '\t' as uint }, ScanfTest { format: "%c", text: "\n", in: &uint_val, out: '\n' as uint }, ScanfTest { format: "%d%%", text: "23%\n", in: &uint_val, out: 23 as uint }, ScanfTest { format: "%%%d", text: "%23\n", in: &uint_val, out: 23 as uint }, ScanfTest { format: "%d", text: "27", in: &int_val, out: 27 }, ScanfTest { format: "%d", text: "27 ", in: &int_val, out: 27 }, ScanfTest { format: "%d", text: " 27", in: &int_val, out: 27 }, ScanfTest { format: "%d", text: " 27 ", in: &int_val, out: 27 }, ScanfTest { format: "X%d", text: "X27", in: &int_val, out: 27 }, ScanfTest { format: "X%d", text: "X27 ", in: &int_val, out: 27 }, ScanfTest { format: "X%d", text: "X 27", in: &int_val, out: 27 }, ScanfTest { format: "X%d", text: "X 27 ", in: &int_val, out: 27 }, ScanfTest { format: "X %d", text: "X27", in: &int_val, out: nil }, ScanfTest { format: "X %d", text: "X27 ", in: &int_val, out: nil }, ScanfTest { format: "X %d", text: "X 27", in: &int_val, out: 27 }, ScanfTest { format: "X %d", text: "X 27 ", in: &int_val, out: 27 }, ScanfTest { format: "%dX", text: "27X", in: &int_val, out: 27 }, ScanfTest { format: "%dX", text: "27 X", in: &int_val, out: nil }, ScanfTest { format: "%dX", text: " 27X", in: &int_val, out: 27 }, ScanfTest { format: "%dX", text: " 27 X", in: &int_val, out: nil }, ScanfTest { format: "%d X", text: "27X", in: &int_val, out: nil }, ScanfTest { format: "%d X", text: "27 X", in: &int_val, out: 27 }, ScanfTest { format: "%d X", text: " 27X", in: &int_val, out: nil }, ScanfTest { format: "%d X", text: " 27 X", in: &int_val, out: 27 }, ScanfTest { format: "X %d X", text: "X27X", in: &int_val, out: nil }, ScanfTest { format: "X %d X", text: "X27 X", in: &int_val, out: nil }, ScanfTest { format: "X %d X", text: "X 27X", in: &int_val, out: nil }, ScanfTest { format: "X %d X", text: "X 27 X", in: &int_val, out: 27 }, ScanfTest { format: "X %s X", text: "X27X", in: &string_val, out: nil }, ScanfTest { format: "X %s X", text: "X27 X", in: &string_val, out: nil }, ScanfTest { format: "X %s X", text: "X 27X", in: &string_val, out: nil }, ScanfTest { format: "X %s X", text: "X 27 X", in: &string_val, out: "27" }, ScanfTest { format: "X%sX", text: "X27X", in: &string_val, out: nil }, ScanfTest { format: "X%sX", text: "X27 X", in: &string_val, out: nil }, ScanfTest { format: "X%sX", text: "X 27X", in: &string_val, out: nil }, ScanfTest { format: "X%sX", text: "X 27 X", in: &string_val, out: nil }, ScanfTest { format: "X%s", text: "X27", in: &string_val, out: "27" }, ScanfTest { format: "X%s", text: "X27 ", in: &string_val, out: "27" }, ScanfTest { format: "X%s", text: "X 27", in: &string_val, out: "27" }, ScanfTest { format: "X%s", text: "X 27 ", in: &string_val, out: "27" }, ScanfTest { format: "X%dX", text: "X27X", in: &int_val, out: 27 }, ScanfTest { format: "X%dX", text: "X27 X", in: &int_val, out: nil }, ScanfTest { format: "X%dX", text: "X 27X", in: &int_val, out: 27 }, ScanfTest { format: "X%dX", text: "X 27 X", in: &int_val, out: nil }, ScanfTest { format: "X%dX", text: "X27X", in: &int_val, out: 27 }, ScanfTest { format: "X%dX", text: "X27X ", in: &int_val, out: 27 }, ScanfTest { format: "X%dX", text: " X27X", in: &int_val, out: nil }, ScanfTest { format: "X%dX", text: " X27X ", in: &int_val, out: nil }, ScanfTest { format: "X%dX\n", text: "X27X", in: &int_val, out: 27 }, ScanfTest { format: "X%dX \n", text: "X27X ", in: &int_val, out: 27 }, ScanfTest { format: "X%dX\n", text: "X27X\n", in: &int_val, out: 27 }, ScanfTest { format: "X%dX\n", text: "X27X \n", in: &int_val, out: 27 }, ScanfTest { format: "X%dX \n", text: "X27X", in: &int_val, out: 27 }, ScanfTest { format: "X%dX \n", text: "X27X ", in: &int_val, out: 27 }, ScanfTest { format: "X%dX \n", text: "X27X\n", in: &int_val, out: 27 }, ScanfTest { format: "X%dX \n", text: "X27X \n", in: &int_val, out: 27 }, ScanfTest { format: "X%c", text: "X\n", in: &rune_val, out: '\n' }, ScanfTest { format: "X%c", text: "X \n", in: &rune_val, out: ' ' }, ScanfTest { format: "X %c", text: "X!", in: &rune_val, out: nil }, ScanfTest { format: "X %c", text: "X\n", in: &rune_val, out: nil }, ScanfTest { format: "X %c", text: "X !", in: &rune_val, out: '!' }, ScanfTest { format: "X %c", text: "X \n", in: &rune_val, out: '\n' }, ScanfTest { format: " X%dX", text: "X27X", in: &int_val, out: nil }, ScanfTest { format: " X%dX", text: "X27X ", in: &int_val, out: nil }, ScanfTest { format: " X%dX", text: " X27X", in: &int_val, out: 27 }, ScanfTest { format: " X%dX", text: " X27X ", in: &int_val, out: 27 }, ScanfTest { format: "X%dX ", text: "X27X", in: &int_val, out: 27 }, ScanfTest { format: "X%dX ", text: "X27X ", in: &int_val, out: 27 }, ScanfTest { format: "X%dX ", text: " X27X", in: &int_val, out: nil }, ScanfTest { format: "X%dX ", text: " X27X ", in: &int_val, out: nil }, ScanfTest { format: " X%dX ", text: "X27X", in: &int_val, out: nil }, ScanfTest { format: " X%dX ", text: "X27X ", in: &int_val, out: nil }, ScanfTest { format: " X%dX ", text: " X27X", in: &int_val, out: 27 }, ScanfTest { format: " X%dX ", text: " X27X ", in: &int_val, out: 27 }, ScanfTest { format: "%d\nX", text: "27\nX", in: &int_val, out: 27 }, ScanfTest { format: "%dX\n X", text: "27X\n X", in: &int_val, out: 27 }]

let overflow_tests: [ScanTest] = [
    ScanTest { text: "128", in: &int8_val, out: 0 },
    ScanTest { text: "32768", in: &int16_val, out: 0 },
    ScanTest { text: "-129", in: &int8_val, out: 0 },
    ScanTest { text: "-32769", in: &int16_val, out: 0 },
    ScanTest { text: "256", in: &uint8_val, out: 0 },
    ScanTest { text: "65536", in: &uint16_val, out: 0 },
    ScanTest { text: "1e100", in: &float32_val, out: 0 },
    ScanTest { text: "1e500", in: &float64_val, out: 0 },
    ScanTest { text: "(1e100+0i)", in: &complex64_val, out: 0 },
    ScanTest { text: "(1+1e100i)", in: &complex64_val, out: 0 },
    ScanTest { text: "(1-1e500i)", in: &complex128_val, out: 0 }
]

let mutable truth: boolean = false

let mutable i: integer = 0

let mutable j: integer = 0

let mutable k: integer = 0

let mutable f: float = 0.0

let mutable s: string = ""

let mutable t: string = ""

let mutable c: complex64 = 0.0

let mutable x: Xs = ""

let mutable y: Xs = ""

let mutable z = IntString {}

let mutable r1: character = '\0'

let mutable r2: character = '\0'

let mutable r3: character = '\0'

let multi_tests: [ScanfMultiTest] = [ScanfMultiTest { format: "", text: "", in: [], out: [], err: "" }, ScanfMultiTest { format: "%d", text: "23", in: args(&i), out: args(23), err: "" }, ScanfMultiTest { format: "%2s%3s", text: "22333", in: args(&s, &t), out: args("22", "333"), err: "" }, ScanfMultiTest { format: "%2d%3d", text: "44555", in: args(&i, &j), out: args(44, 555), err: "" }, ScanfMultiTest { format: "%2d.%3d", text: "66.777", in: args(&i, &j), out: args(66, 777), err: "" }, ScanfMultiTest { format: "%d, %d", text: "23, 18", in: args(&i, &j), out: args(23, 18), err: "" }, ScanfMultiTest { format: "%3d22%3d", text: "33322333", in: args(&i, &j), out: args(333, 333), err: "" }, ScanfMultiTest { format: "%6vX=%3fY", text: "3+2iX=2.5Y", in: args(&c, &f), out: args(3 + 2i, 2.5), err: "" }, ScanfMultiTest { format: "%d%s", text: "123abc", in: args(&i, &s), out: args(123, "abc"), err: "" }, ScanfMultiTest { format: "%c%c%c", text: "2\u50c2X", in: args(&r1, &r2, &r3), out: args('2', '\u50c2', 'X'), err: "" }, ScanfMultiTest { format: "%5s%d", text: " 1234567 ", in: args(&s, &i), out: args("12345", 67), err: "" }, ScanfMultiTest { format: "%5s%d", text: " 12 34 567 ", in: args(&s, &i), out: args("12", 34), err: "" }, ScanfMultiTest { format: "%e%f", text: "eefffff", in: args(&x, &y), out: args("ee" as Xs, "fffff" as Xs), err: "" }, ScanfMultiTest {
    format: "%4v%s",
    text: "12abcd",
    in: args(&z, &s),
    out: args(IntString { i: 12, s: "ab" }, "cd"),
    err: "",
}, ScanfMultiTest { format: "%t", text: "23 18", in: args(&i), out: nil, err: "bad verb" }, ScanfMultiTest { format: "%d %d %d", text: "23 18", in: args(&i, &j), out: args(23, 18), err: "too few operands" }, ScanfMultiTest { format: "%d %d", text: "23 18 27", in: args(&i, &j, &k), out: args(23, 18), err: "too many operands" }, ScanfMultiTest { format: "%c", text: "\u0100", in: args(&int8_val), out: nil, err: "overflow" }, ScanfMultiTest { format: "X%d", text: "10X", in: args(&int_val), out: nil, err: "input does not match format" }, ScanfMultiTest {
    format: "%d%",
    text: "42%",
    in: args(&int_val),
    out: args(42),
    err: "missing verb: % at end of format string",
}, ScanfMultiTest {
    format: "%d% ",
    text: "42%",
    in: args(&int_val),
    out: args(42),
    err: "too few operands for format '% '",
}, ScanfMultiTest { format: "%%%d", text: "xxx 42", in: args(&int_val), out: args(42), err: "missing literal %" }, ScanfMultiTest { format: "%%%d", text: "x42", in: args(&int_val), out: args(42), err: "missing literal %" }, ScanfMultiTest { format: "%%%d", text: "42", in: args(&int_val), out: args(42), err: "missing literal %" }, ScanfMultiTest {
    format: "%c%c%c",
    text: "\xc2X\xc2",
    in: args(&r1, &r2, &r3),
    out: args(utf8::RUNE_ERROR, 'X', utf8::RUNE_ERROR),
    err: "",
}, ScanfMultiTest { format: "%v%v", text: "FALSE23", in: args(&truth, &i), out: args(false, 23), err: "" }]

let readers: [struct { name: string, f: (string) -> io::Reader }] = [struct { name: string, f: (string) -> io::Reader } { name: "StringReader", f: function(s: string) -> io::Reader {
    return strings::new_reader(s)
} }, struct { name: string, f: (string) -> io::Reader } { name: "ReaderOnly", f: function(s: string) -> io::Reader {
    return struct { export reader: io::Reader } { reader: strings::new_reader(s) }
} }, struct { name: string, f: (string) -> io::Reader } { name: "OneByteReader", f: function(s: string) -> io::Reader {
    return iotest::one_byte_reader(strings::new_reader(s))
} }, struct { name: string, f: (string) -> io::Reader } { name: "DataErrReader", f: function(s: string) -> io::Reader {
    return iotest::data_err_reader(strings::new_reader(s))
} }]

function test_scan_inner(mutable t: &testing::T, f: (string) -> io::Reader, scan: (io::Reader, [any]) -> (integer, Error)) {
    for test in scan_tests {
        let r = f(test.text)
        let (n, err) = scan(r, test.in)
        if err != nil {
            let mutable m = ""
            if n > 0 {
                m = sprintf(" (%d fields ok)", n)
            }
            t.common.errorf("got error scanning %q: %s%s", test.text, err, m)
            continue
        }
        if n != 1 {
            t.common.errorf("count error on entry %q: got %d", test.text, n)
            continue
        }
        let mutable v = reflect::value_of(test.in)
        {
            let p = v
            if p.kind() == reflect::POINTER {
                v = p.elem()
            }
        }
        let val = v.interface()
        if not reflect::deep_equal(val, test.out) {
            t.common.errorf("scanning %q: expected %#v got %#v, type %T", test.text, test.out, val, val)
        }
    }
}

export function test_scan(mutable t: &testing::T) {
    for r in readers {
        t.run(r.name, function(t: &testing::T) {
            test_scan_inner(t, r.f, fscan)
        })
    }
}

export function test_scanln(mutable t: &testing::T) {
    for r in readers {
        t.run(r.name, function(t: &testing::T) {
            test_scan_inner(t, r.f, fscanln)
        })
    }
}

export function test_scanf(mutable t: &testing::T) {
    for test in scanf_tests {
        let (n, err) = sscanf(test.text, test.format, test.in)
        if err != nil {
            if test.out != nil {
                t.common.errorf("Sscanf(%q, %q): unexpected error: %v", test.text, test.format, err)
            }
            continue
        }
        if test.out == nil {
            t.common.errorf("Sscanf(%q, %q): unexpected success", test.text, test.format)
            continue
        }
        if n != 1 {
            t.common.errorf("Sscanf(%q, %q): parsed %d field, want 1", test.text, test.format, n)
            continue
        }
        let mutable v = reflect::value_of(test.in)
        {
            let p = v
            if p.kind() == reflect::POINTER {
                v = p.elem()
            }
        }
        let val = v.interface()
        if not reflect::deep_equal(val, test.out) {
            t.common.errorf("Sscanf(%q, %q): parsed value %T(%#v), want %T(%#v)", test.text, test.format, val, val, test.out, test.out)
        }
    }
}

export function test_scan_overflow(mutable t: &testing::T) {
    let mutable re = regexp::must_compile("overflow|too large|out of range|not representable")
    for test in overflow_tests {
        let (_, err) = sscan(test.text, test.in)
        if err == nil {
            t.common.errorf("expected overflow scanning %q", test.text)
            continue
        }
        if not re.match_string(err.error()) {
            t.common.errorf("expected overflow error scanning %q: %s", test.text, err)
        }
    }
}

function verify_nan(str: string, mutable t: &testing::T) {
    let mutable f: float = 0.0
    let mutable f32: float32 = 0.0
    let mutable f64: float = 0.0
    let text = str + " " + str + " " + str
    let (n, err) = fscan(strings::new_reader(text), &f, &f32, &f64)
    if err != nil {
        t.common.errorf("got error scanning %q: %s", text, err)
    }
    if n != 3 {
        t.common.errorf("count error scanning %q: got %d", text, n)
    }
    if not math::is_nan(f as float) or not math::is_nan(f32 as float) or not math::is_nan(f64) {
        t.common.errorf("didn't get NaNs scanning %q: got %g %g %g", text, f, f32, f64)
    }
}

export function test_nan(t: &testing::T) {
    for s in ["nan", "NAN", "NaN"] {
        verify_nan(s, t)
    }
}

function verify_inf(str: string, mutable t: &testing::T) {
    let mutable f: float = 0.0
    let mutable f32: float32 = 0.0
    let mutable f64: float = 0.0
    let text = str + " " + str + " " + str
    let (n, err) = fscan(strings::new_reader(text), &f, &f32, &f64)
    if err != nil {
        t.common.errorf("got error scanning %q: %s", text, err)
    }
    if n != 3 {
        t.common.errorf("count error scanning %q: got %d", text, n)
    }
    let mutable sign = 1
    if str[0] == '-' {
        sign = -1
    }
    if not math::is_inf(f as float, sign) or not math::is_inf(f32 as float, sign) or not math::is_inf(f64, sign) {
        t.common.errorf("didn't get right Infs scanning %q: got %g %g %g", text, f, f32, f64)
    }
}

export function test_inf(t: &testing::T) {
    for s in ["inf", "+inf", "-inf", "INF", "-INF", "+INF", "Inf", "-Inf", "+Inf"] {
        verify_inf(s, t)
    }
}

function test_scanf_multi_inner(mutable t: &testing::T, f: (string) -> io::Reader) {
    let slice_type = reflect::type_of(([any])::with_length(1))
    for test in multi_tests {
        let r = f(test.text)
        let (n, err) = fscanf(r, test.format, test.in...)
        if err != nil {
            if test.err == "" {
                t.common.errorf("got error scanning (%q, %q): %q", test.format, test.text, err)
            } else if not strings::contains(err.error(), test.err) {
                t.common.errorf("got wrong error scanning (%q, %q): %q; expected %q", test.format, test.text, err, test.err)
            }
            continue
        }
        if test.err != "" {
            t.common.errorf("expected error %q error scanning (%q, %q)", test.err, test.format, test.text)
        }
        if n != test.out.length() {
            t.common.errorf("count error on entry (%q, %q): expected %d got %d", test.format, test.text, test.out.length(), n)
            continue
        }
        let result_val = reflect::make_slice(slice_type, n, n)
        {
            let mutable i = 0
            while i < n {
                let v = reflect::value_of(test.in[i]).elem()
                result_val.index(i).set(v)
                i += 1
            }
        }
        let result = result_val.interface()
        if not reflect::deep_equal(result, test.out) {
            t.common.errorf("scanning (%q, %q): expected %#v got %#v", test.format, test.text, test.out, result)
        }
    }
}

export function test_scanf_multi(mutable t: &testing::T) {
    for r in readers {
        t.run(r.name, function(t: &testing::T) {
            test_scanf_multi_inner(t, r.f)
        })
    }
}

export function test_scan_multiple(mutable t: &testing::T) {
    let mutable a: integer = 0
    let mutable s: string = ""
    let (mutable n, mutable err) = sscan("123abc", &a, &s)
    if n != 2 {
        t.common.errorf("Sscan count error: expected 2: got %d", n)
    }
    if err != nil {
        t.common.errorf("Sscan expected no error; got %s", err)
    }
    if a != 123 or s != "abc" {
        t.common.errorf("Sscan wrong values: got (%d %q) expected (123 \"abc\")", a, s)
    }
    (n, err) = sscan("asdf", &s, &a)
    if n != 1 {
        t.common.errorf("Sscan count error: expected 1: got %d", n)
    }
    if err == nil {
        t.common.errorf("Sscan expected error; got none: %s", err)
    }
    if s != "asdf" {
        t.common.errorf("Sscan wrong values: got %q expected \"asdf\"", s)
    }
}

// Empty strings are not valid input when scanning a string.
export function test_scan_empty(mutable t: &testing::T) {
    let mutable s1: string = ""
    let mutable s2: string = ""
    let (mutable n, mutable err) = sscan("abc", &s1, &s2)
    if n != 1 {
        t.common.errorf("Sscan count error: expected 1: got %d", n)
    }
    if err == nil {
        t.common.error("Sscan <one item> expected error; got none")
    }
    if s1 != "abc" {
        t.common.errorf("Sscan wrong values: got %q expected \"abc\"", s1)
    }
    (n, err) = sscan("", &s1, &s2)
    if n != 0 {
        t.common.errorf("Sscan count error: expected 0: got %d", n)
    }
    if err == nil {
        t.common.error("Sscan <empty> expected error; got none")
    }
    (n, err) = sscanf("\"\"", "%q", &s1)
    if n != 1 {
        t.common.errorf("Sscanf count error: expected 1: got %d", n)
    }
    if err != nil {
        t.common.errorf("Sscanf <empty> expected no error with quoted string; got %s", err)
    }
}

export function test_scan_not_pointer(mutable t: &testing::T) {
    let r = strings::new_reader("1")
    let a: integer = 0
    let (_, err) = fscan(r, a)
    if err == nil {
        t.common.error("expected error scanning non-pointer")
    } else if not strings::contains(err.error(), "pointer") {
        t.common.errorf("expected pointer error scanning non-pointer, got: %s", err)
    }
}

export function test_scanln_no_newline(mutable t: &testing::T) {
    let mutable a: integer = 0
    let (_, err) = sscanln("1 x\n", &a)
    if err == nil {
        t.common.error("expected error scanning string missing newline")
    } else if not strings::contains(err.error(), "newline") {
        t.common.errorf("expected newline error scanning string missing newline, got: %s", err)
    }
}

export function test_scanln_with_middle_newline(mutable t: &testing::T) {
    let r = strings::new_reader("123\n456\n")
    let mutable a: integer = 0
    let mutable b: integer = 0
    let (_, err) = fscanln(r, &a, &b)
    if err == nil {
        t.common.error("expected error scanning string with extra newline")
    } else if not strings::contains(err.error(), "newline") {
        t.common.errorf("expected newline error scanning string with extra newline, got: %s", err)
    }
}

// EofCounter is a special Reader that counts reads at end of file.
struct EofCounter {
    reader: &strings::Reader,
    eof_count: integer,
}

export function (mutable ec: &EofCounter).read(b: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    (n, err) = ec.reader.read(b)
    if n == 0 {
        ec.eof_count += 1
    }
    return (n, err)
}

// test_eof verifies that when we scan, we see at most EOF once per call to a
// Scan function, and then only when it's really an EOF.
export function test_eof(mutable t: &testing::T) {
    let mutable ec = &EofCounter { reader: strings::new_reader("123\n"), eof_count: 0 }
    let mutable a: integer = 0
    let (mutable n, mutable err) = fscanln(ec, &a)
    if err != nil {
        t.common.error("unexpected error", err)
    }
    if n != 1 {
        t.common.error("expected to scan one item, got", n)
    }
    if ec.eof_count != 0 {
        t.common.error("expected zero EOFs", ec.eof_count)
        ec.eof_count = 0
    }
    (n, err) = fscanln(ec, &a)
    if err == nil {
        t.common.error("expected error scanning empty string")
    }
    if n != 0 {
        t.common.error("expected to scan zero items, got", n)
    }
    if ec.eof_count != 1 {
        t.common.error("expected one EOF, got", ec.eof_count)
    }
}

// test_eof_at_end_of_input verifies that we see an EOF error if we run out of input.
// This was a buglet: we used to get "expected integer".
export function test_eof_at_end_of_input(mutable t: &testing::T) {
    let mutable i: integer = 0
    let mutable j: integer = 0
    let (mutable n, mutable err) = sscanf("23", "%d %d", &i, &j)
    if n != 1 or i != 23 {
        t.common.errorf("Sscanf expected one value of 23; got %d %d", n, i)
    }
    if err != io::eof {
        t.common.errorf("Sscanf expected EOF; got %q", err)
    }
    (n, err) = sscan("234", &i, &j)
    if n != 1 or i != 234 {
        t.common.errorf("Sscan expected one value of 234; got %d %d", n, i)
    }
    if err != io::eof {
        t.common.errorf("Sscan expected EOF; got %q", err)
    }
    (n, err) = sscan("234 ", &i, &j)
    if n != 1 or i != 234 {
        t.common.errorf("Sscan expected one value of 234; got %d %d", n, i)
    }
    if err != io::eof {
        t.common.errorf("Sscan expected EOF; got %q", err)
    }
}

let eof_tests: [struct { format: string, v: any }] = [
    struct { format: string, v: any } { format: "%s", v: &string_val },
    struct { format: string, v: any } { format: "%q", v: &string_val },
    struct { format: string, v: any } { format: "%x", v: &string_val },
    struct { format: string, v: any } { format: "%v", v: &string_val },
    struct { format: string, v: any } { format: "%v", v: &bytes_val },
    struct { format: string, v: any } { format: "%v", v: &int_val },
    struct { format: string, v: any } { format: "%v", v: &uint_val },
    struct { format: string, v: any } { format: "%v", v: &bool_val },
    struct { format: string, v: any } { format: "%v", v: &float32_val },
    struct { format: string, v: any } { format: "%v", v: &complex64_val },
    struct { format: string, v: any } { format: "%v", v: &renamed_string_val },
    struct { format: string, v: any } { format: "%v", v: &renamed_bytes_val },
    struct { format: string, v: any } { format: "%v", v: &renamed_int_val },
    struct { format: string, v: any } { format: "%v", v: &renamed_uint_val },
    struct { format: string, v: any } { format: "%v", v: &renamed_bool_val },
    struct { format: string, v: any } { format: "%v", v: &renamed_float32_val },
    struct { format: string, v: any } { format: "%v", v: &renamed_complex64_val }
]

export function test_eof_all_types(mutable t: &testing::T) {
    for (i, test) in eof_tests {
        {
            let (_, err) = sscanf("", test.format, test.v)
            if err != io::eof {
                t.common.errorf("#%d: %s %T not eof on empty string: %s", i, test.format, test.v, err)
            }
        }
        {
            let (_, err) = sscanf("   ", test.format, test.v)
            if err != io::eof {
                t.common.errorf("#%d: %s %T not eof on trailing blanks: %s", i, test.format, test.v, err)
            }
        }
    }
}

// test_unread_rune_with_bufio verifies that, at least when using bufio, successive
// calls to Fscan do not lose characters.
export function test_unread_rune_with_bufio(mutable t: &testing::T) {
    let r = bufio::new_reader(strings::new_reader("123αb"))
    let mutable i: integer = 0
    let mutable a: string = ""
    let (mutable n, mutable err) = fscanf(r, "%d", &i)
    if n != 1 or err != nil {
        t.common.errorf("reading int expected one item, no errors; got %d %q", n, err)
    }
    if i != 123 {
        t.common.errorf("expected 123; got %d", i)
    }
    (n, err) = fscanf(r, "%s", &a)
    if n != 1 or err != nil {
        t.common.errorf("reading string expected one item, no errors; got %d %q", n, err)
    }
    if a != "αb" {
        t.common.errorf("expected αb; got %q", a)
    }
}

export type TwoLines = string

// TwoLines.scan attempts to read two lines into the object. Scanln should prevent this
// because it stops at newline; Scan and Scanf should be fine.
export function (mutable t: &TwoLines).scan(state: ScanState, verb: character) -> Error {
    let mutable chars = ([character])::with_capacity(100)
    {
        let mutable nl_count = 0
        while nl_count < 2 {
            let (c, _, err) = state.read_rune()
            if err != nil {
                return err
            }
            chars = chars.appending(c)
            if c == '\n' {
                nl_count += 1
            }
        }
    }
    *t = chars as string as TwoLines
    return nil
}

export function test_multi_line(mutable t: &testing::T) {
    let input = "abc\ndef\n"
    let mutable tscan: TwoLines = ""
    let (mutable n, mutable err) = sscan(input, &tscan)
    if n != 1 {
        t.common.errorf("Sscan: expected 1 item; got %d", n)
    }
    if err != nil {
        t.common.errorf("Sscan: expected no error; got %s", err)
    }
    if tscan as string != input {
        t.common.errorf("Sscan: expected %q; got %q", input, tscan)
    }
    let mutable tscanf: TwoLines = ""
    (n, err) = sscanf(input, "%s", &tscanf)
    if n != 1 {
        t.common.errorf("Sscanf: expected 1 item; got %d", n)
    }
    if err != nil {
        t.common.errorf("Sscanf: expected no error; got %s", err)
    }
    if tscanf as string != input {
        t.common.errorf("Sscanf: expected %q; got %q", input, tscanf)
    }
    let mutable tscanln: TwoLines = ""
    (n, err) = sscanln(input, &tscanln)
    if n != 0 {
        t.common.errorf("Sscanln: expected 0 items; got %d: %q", n, tscanln)
    }
    if err == nil {
        t.common.error("Sscanln: expected error; got none")
    } else if err != io::err_unexpected_eof {
        t.common.errorf("Sscanln: expected io.ErrUnexpectedEOF (ha!); got %s", err)
    }
}

// test_line_by_line_fscanf tests that Fscanf does not read past newline. Issue
// 3481.
export function test_line_by_line_fscanf(mutable t: &testing::T) {
    let r = struct { export reader: io::Reader } { reader: strings::new_reader("1\n2\n") }
    let mutable i: integer = 0
    let mutable j: integer = 0
    let (mutable n, mutable err) = fscanf(r, "%v\n", &i)
    if n != 1 or err != nil {
        t.common.fatalf("first read: %d %q", n, err)
    }
    (n, err) = fscanf(r, "%v\n", &j)
    if n != 1 or err != nil {
        t.common.fatalf("second read: %d %q", n, err)
    }
    if i != 1 or j != 2 {
        t.common.errorf("wrong values; wanted 1 2 got %d %d", i, j)
    }
}

// RuneScanner implements the Scanner interface for TestScanStateCount.
struct RuneScanner {
    rune: character,
    size: integer,
}

export function (mutable rs: &RuneScanner).scan(state: ScanState, verb: character) -> Error {
    let (r, size, err) = state.read_rune()
    rs.rune = r
    rs.size = size
    return err
}

export function test_scan_state_count(mutable t: &testing::T) {
    let mutable a = RuneScanner {}
    let mutable b = RuneScanner {}
    let mutable c = RuneScanner {}
    let (n, err) = sscanf("12➂", "%c%c%c", &a, &b, &c)
    if err != nil {
        t.common.fatal(err)
    }
    if n != 3 {
        t.common.fatalf("expected 3 items consumed, got %d", n)
    }
    if a.rune != '1' or b.rune != '2' or c.rune != '➂' {
        t.common.errorf("bad scan rune: %q %q %q should be '1' '2' '➂'", a.rune, b.rune, c.rune)
    }
    if a.size != 1 or b.size != 1 or c.size != 3 {
        t.common.errorf("bad scan size: %d %d %d should be 1 1 3", a.size, b.size, c.size)
    }
}

// RecursiveInt accepts a string matching %d.%d.%d....
// and parses it into a linked list.
// It allows us to benchmark recursive descent style scanners.
export struct RecursiveInt {
    i: integer,
    next: &RecursiveInt,
}

export function (mutable r: &RecursiveInt).scan(state: ScanState, verb: character) -> Error {
    let mutable err: Error = nil
    (_, err) = fscan(state, &r.i)
    if err != nil {
        return err
    }
    let next = &RecursiveInt {}
    (_, err) = fscanf(state, ".%v", next)
    if err != nil {
        if err == io::err_unexpected_eof {
            err = nil
        }
        return err
    }
    r.next = next
    return err
}

// scan_ints performs the same scanning task as RecursiveInt.Scan
// but without recurring through scanner, so we can compare
// performance more directly.
function scan_ints(mutable r: &RecursiveInt, mutable b: &bytes::Buffer) -> Error {
    let mutable err: Error = nil
    r.next = nil
    (_, err) = fscan(b, &r.i)
    if err != nil {
        return err
    }
    let mutable c: int32 = '\0'
    (c, _, err) = b.read_rune()
    if err != nil {
        if err == io::eof {
            err = nil
        }
        return err
    }
    if c != '.' {
        return err
    }
    let next = &RecursiveInt {}
    err = scan_ints(next, b)
    if err == nil {
        r.next = next
    }
    return err
}

function make_ints(n: integer) -> [byte] {
    let mutable buf = bytes::Buffer {}
    fprintf(&buf, "1")
    {
        let mutable i = 1
        while i < n {
            fprintf(&buf, ".%d", i + 1)
            i += 1
        }
    }
    return buf.bytes()
}

export function test_scan_ints(t: &testing::T) {
    test_scan_ints_inner(t, scan_ints)
    test_scan_ints_inner(t, function(r: &RecursiveInt, b: &bytes::Buffer) -> Error {
        let mutable err: Error = nil
        (_, err) = fscan(b, r)
        return err
    })
}

// 800 is small enough to not overflow the stack when using gccgo on a
// platform that does not support split stack.
const INT_COUNT = 800

function test_scan_ints_inner(mutable t: &testing::T, scan: (&RecursiveInt, &bytes::Buffer) -> Error) {
    let mutable r = &RecursiveInt {}
    let ints = make_ints(INT_COUNT)
    let buf = bytes::new_buffer(ints)
    let err = scan(r, buf)
    if err != nil {
        t.common.error("unexpected error", err)
    }
    let mutable i = 1
    while r != nil {
        if r.i != i {
            t.common.fatalf("bad scan: expected %d got %d", i, r.i)
        }
        i += 1
        r = r.next
    }
    if i - 1 != INT_COUNT {
        t.common.fatalf("bad scan count: expected %d got %d", INT_COUNT, i - 1)
    }
}

export function benchmark_scan_ints(mutable b: &testing::B) {
    b.stop_timer()
    let ints = make_ints(INT_COUNT)
    let mutable r = RecursiveInt {}
    {
        let mutable i = 0
        while i < b.n {
            let buf = bytes::new_buffer(ints)
            b.start_timer()
            scan_ints(&r, buf)
            b.stop_timer()
            i += 1
        }
    }
}

export function benchmark_scan_recursive_int(mutable b: &testing::B) {
    b.stop_timer()
    let ints = make_ints(INT_COUNT)
    let mutable r = RecursiveInt {}
    {
        let mutable i = 0
        while i < b.n {
            let buf = bytes::new_buffer(ints)
            b.start_timer()
            fscan(buf, &r)
            b.stop_timer()
            i += 1
        }
    }
}

export function benchmark_scan_recursive_int_reader_wrapper(mutable b: &testing::B) {
    b.stop_timer()
    let ints = make_ints(INT_COUNT)
    let mutable r = RecursiveInt {}
    {
        let mutable i = 0
        while i < b.n {
            let buf = struct { export reader: io::Reader } { reader: strings::new_reader(ints as string) }
            b.start_timer()
            fscan(buf, &r)
            b.stop_timer()
            i += 1
        }
    }
}

// Issue 9124.
// %x on bytes couldn't handle non-space bytes terminating the scan.
export function test_hex_bytes(mutable t: &testing::T) {
    let mutable a: [byte] = nil
    let mutable b: [byte] = nil
    let (mutable n, mutable err) = sscanf("00010203", "%x", &a)
    if n != 1 or err != nil {
        t.common.errorf("simple: got count, err = %d, %v; expected 1, nil", n, err)
    }
    let check = function(msg: string, x: [byte]) {
        if x.length() != 4 {
            t.common.errorf("%s: bad length %d", msg, x.length())
        }
        for (i, b) in x {
            if b as integer != i {
                t.common.errorf("%s: bad x[%d] = %x", msg, i, x[i])
            }
        }
    }
    check("simple", a)
    a = nil
    (n, err) = sscanf("00010203 00010203", "%x %x", &a, &b)
    if n != 2 or err != nil {
        t.common.errorf("simple pair: got count, err = %d, %v; expected 2, nil", n, err)
    }
    check("simple pair a", a)
    check("simple pair b", b)
    a = nil
    b = nil
    (n, err) = sscanf("00010203:", "%x", &a)
    if n != 1 or err != nil {
        t.common.errorf("colon: got count, err = %d, %v; expected 1, nil", n, err)
    }
    check("colon", a)
    a = nil
    (n, err) = sscanf("00010203:00010203", "%x:%x", &a, &b)
    if n != 2 or err != nil {
        t.common.errorf("colon pair: got count, err = %d, %v; expected 2, nil", n, err)
    }
    check("colon pair a", a)
    check("colon pair b", b)
    a = nil
    b = nil
    (n, err) = sscanf("000102034:", "%x", &a)
    if n != 0 or err == nil {
        t.common.errorf("odd count: got count, err = %d, %v; expected 0, error", n, err)
    }
}

export function test_scan_newlines_are_spaces(mutable t: &testing::T) {
    let mutable a: integer = 0
    let mutable b: integer = 0
    let tests: [struct { name: string, text: string, count: integer }] = [struct { name: string, text: string, count: integer } { name: "newlines", text: "1\n2\n", count: 2 }, struct { name: string, text: string, count: integer } { name: "no final newline", text: "1\n2", count: 2 }, struct { name: string, text: string, count: integer } { name: "newlines with spaces ", text: "1  \n  2  \n", count: 2 }, struct { name: string, text: string, count: integer } { name: "no final newline with spaces", text: "1  \n  2", count: 2 }]
    for test in tests {
        let (n, err) = sscan(test.text, &a, &b)
        if n != test.count {
            t.common.errorf("%s: expected to scan %d item(s), scanned %d", test.name, test.count, n)
        }
        if err != nil {
            t.common.errorf("%s: unexpected error: %s", test.name, err)
        }
    }
}

export function test_scanln_newlines_terminate(mutable t: &testing::T) {
    let mutable a: integer = 0
    let mutable b: integer = 0
    let tests: [struct { name: string, text: string, count: integer, ok: boolean }] = [struct { name: string, text: string, count: integer, ok: boolean } {
        name: "one line one item",
        text: "1\n",
        count: 1,
        ok: false,
    }, struct { name: string, text: string, count: integer, ok: boolean } {
        name: "one line two items with spaces ",
        text: "   1 2    \n",
        count: 2,
        ok: true,
    }, struct { name: string, text: string, count: integer, ok: boolean } {
        name: "one line two items no newline",
        text: "   1 2",
        count: 2,
        ok: true,
    }, struct { name: string, text: string, count: integer, ok: boolean } {
        name: "two lines two items",
        text: "1\n2\n",
        count: 1,
        ok: false,
    }]
    for test in tests {
        let (n, err) = sscanln(test.text, &a, &b)
        if n != test.count {
            t.common.errorf("%s: expected to scan %d item(s), scanned %d", test.name, test.count, n)
        }
        if test.ok and err != nil {
            t.common.errorf("%s: unexpected error: %s", test.name, err)
        }
        if not test.ok and err == nil {
            t.common.errorf("%s: expected error; got none", test.name)
        }
    }
}

export function test_scanf_newline_match_format(mutable t: &testing::T) {
    let mutable a: integer = 0
    let mutable b: integer = 0
    let tests: [struct { name: string, text: string, format: string, count: integer, ok: boolean }] = [struct { name: string, text: string, format: string, count: integer, ok: boolean } {
        name: "newline in both",
        text: "1\n2",
        format: "%d\n%d\n",
        count: 2,
        ok: true,
    }, struct { name: string, text: string, format: string, count: integer, ok: boolean } {
        name: "newline in input",
        text: "1\n2",
        format: "%d %d",
        count: 1,
        ok: false,
    }, struct { name: string, text: string, format: string, count: integer, ok: boolean } {
        name: "space-newline in input",
        text: "1 \n2",
        format: "%d %d",
        count: 1,
        ok: false,
    }, struct { name: string, text: string, format: string, count: integer, ok: boolean } {
        name: "newline in format",
        text: "1 2",
        format: "%d\n%d",
        count: 1,
        ok: false,
    }, struct { name: string, text: string, format: string, count: integer, ok: boolean } {
        name: "space-newline in format",
        text: "1 2",
        format: "%d \n%d",
        count: 1,
        ok: false,
    }, struct { name: string, text: string, format: string, count: integer, ok: boolean } {
        name: "space-newline in both",
        text: "1 \n2",
        format: "%d \n%d",
        count: 2,
        ok: true,
    }, struct { name: string, text: string, format: string, count: integer, ok: boolean } {
        name: "extra space in format",
        text: "1\n2",
        format: "%d\n %d",
        count: 2,
        ok: true,
    }, struct { name: string, text: string, format: string, count: integer, ok: boolean } {
        name: "two extra spaces in format",
        text: "1\n2",
        format: "%d \n %d",
        count: 2,
        ok: true,
    }, struct { name: string, text: string, format: string, count: integer, ok: boolean } {
        name: "space vs newline 0000",
        text: "1\n2",
        format: "%d\n%d",
        count: 2,
        ok: true,
    }, struct { name: string, text: string, format: string, count: integer, ok: boolean } {
        name: "space vs newline 0001",
        text: "1\n2",
        format: "%d\n %d",
        count: 2,
        ok: true,
    }, struct { name: string, text: string, format: string, count: integer, ok: boolean } {
        name: "space vs newline 0010",
        text: "1\n2",
        format: "%d \n%d",
        count: 2,
        ok: true,
    }, struct { name: string, text: string, format: string, count: integer, ok: boolean } {
        name: "space vs newline 0011",
        text: "1\n2",
        format: "%d \n %d",
        count: 2,
        ok: true,
    }, struct { name: string, text: string, format: string, count: integer, ok: boolean } {
        name: "space vs newline 0100",
        text: "1\n 2",
        format: "%d\n%d",
        count: 2,
        ok: true,
    }, struct { name: string, text: string, format: string, count: integer, ok: boolean } {
        name: "space vs newline 0101",
        text: "1\n 2",
        format: "%d\n%d ",
        count: 2,
        ok: true,
    }, struct { name: string, text: string, format: string, count: integer, ok: boolean } {
        name: "space vs newline 0110",
        text: "1\n 2",
        format: "%d \n%d",
        count: 2,
        ok: true,
    }, struct { name: string, text: string, format: string, count: integer, ok: boolean } {
        name: "space vs newline 0111",
        text: "1\n 2",
        format: "%d \n %d",
        count: 2,
        ok: true,
    }, struct { name: string, text: string, format: string, count: integer, ok: boolean } {
        name: "space vs newline 1000",
        text: "1 \n2",
        format: "%d\n%d",
        count: 2,
        ok: true,
    }, struct { name: string, text: string, format: string, count: integer, ok: boolean } {
        name: "space vs newline 1001",
        text: "1 \n2",
        format: "%d\n %d",
        count: 2,
        ok: true,
    }, struct { name: string, text: string, format: string, count: integer, ok: boolean } {
        name: "space vs newline 1010",
        text: "1 \n2",
        format: "%d \n%d",
        count: 2,
        ok: true,
    }, struct { name: string, text: string, format: string, count: integer, ok: boolean } {
        name: "space vs newline 1011",
        text: "1 \n2",
        format: "%d \n %d",
        count: 2,
        ok: true,
    }, struct { name: string, text: string, format: string, count: integer, ok: boolean } {
        name: "space vs newline 1100",
        text: "1 \n 2",
        format: "%d\n%d",
        count: 2,
        ok: true,
    }, struct { name: string, text: string, format: string, count: integer, ok: boolean } {
        name: "space vs newline 1101",
        text: "1 \n 2",
        format: "%d\n %d",
        count: 2,
        ok: true,
    }, struct { name: string, text: string, format: string, count: integer, ok: boolean } {
        name: "space vs newline 1110",
        text: "1 \n 2",
        format: "%d \n%d",
        count: 2,
        ok: true,
    }, struct { name: string, text: string, format: string, count: integer, ok: boolean } {
        name: "space vs newline 1111",
        text: "1 \n 2",
        format: "%d \n %d",
        count: 2,
        ok: true,
    }, struct { name: string, text: string, format: string, count: integer, ok: boolean } {
        name: "space vs newline no-percent 0000",
        text: "1\n2",
        format: "1\n2",
        count: 0,
        ok: true,
    }, struct { name: string, text: string, format: string, count: integer, ok: boolean } {
        name: "space vs newline no-percent 0001",
        text: "1\n2",
        format: "1\n 2",
        count: 0,
        ok: true,
    }, struct { name: string, text: string, format: string, count: integer, ok: boolean } {
        name: "space vs newline no-percent 0010",
        text: "1\n2",
        format: "1 \n2",
        count: 0,
        ok: true,
    }, struct { name: string, text: string, format: string, count: integer, ok: boolean } {
        name: "space vs newline no-percent 0011",
        text: "1\n2",
        format: "1 \n 2",
        count: 0,
        ok: true,
    }, struct { name: string, text: string, format: string, count: integer, ok: boolean } {
        name: "space vs newline no-percent 0100",
        text: "1\n 2",
        format: "1\n2",
        count: 0,
        ok: false,
    }, struct { name: string, text: string, format: string, count: integer, ok: boolean } {
        name: "space vs newline no-percent 0101",
        text: "1\n 2",
        format: "1\n2 ",
        count: 0,
        ok: false,
    }, struct { name: string, text: string, format: string, count: integer, ok: boolean } {
        name: "space vs newline no-percent 0110",
        text: "1\n 2",
        format: "1 \n2",
        count: 0,
        ok: false,
    }, struct { name: string, text: string, format: string, count: integer, ok: boolean } {
        name: "space vs newline no-percent 0111",
        text: "1\n 2",
        format: "1 \n 2",
        count: 0,
        ok: true,
    }, struct { name: string, text: string, format: string, count: integer, ok: boolean } {
        name: "space vs newline no-percent 1000",
        text: "1 \n2",
        format: "1\n2",
        count: 0,
        ok: true,
    }, struct { name: string, text: string, format: string, count: integer, ok: boolean } {
        name: "space vs newline no-percent 1001",
        text: "1 \n2",
        format: "1\n 2",
        count: 0,
        ok: true,
    }, struct { name: string, text: string, format: string, count: integer, ok: boolean } {
        name: "space vs newline no-percent 1010",
        text: "1 \n2",
        format: "1 \n2",
        count: 0,
        ok: true,
    }, struct { name: string, text: string, format: string, count: integer, ok: boolean } {
        name: "space vs newline no-percent 1011",
        text: "1 \n2",
        format: "1 \n 2",
        count: 0,
        ok: true,
    }, struct { name: string, text: string, format: string, count: integer, ok: boolean } {
        name: "space vs newline no-percent 1100",
        text: "1 \n 2",
        format: "1\n2",
        count: 0,
        ok: false,
    }, struct { name: string, text: string, format: string, count: integer, ok: boolean } {
        name: "space vs newline no-percent 1101",
        text: "1 \n 2",
        format: "1\n 2",
        count: 0,
        ok: true,
    }, struct { name: string, text: string, format: string, count: integer, ok: boolean } {
        name: "space vs newline no-percent 1110",
        text: "1 \n 2",
        format: "1 \n2",
        count: 0,
        ok: false,
    }, struct { name: string, text: string, format: string, count: integer, ok: boolean } {
        name: "space vs newline no-percent 1111",
        text: "1 \n 2",
        format: "1 \n 2",
        count: 0,
        ok: true,
    }]
    for test in tests {
        let mutable n: integer = 0
        let mutable err: Error = nil
        if strings::contains(test.format, "%") {
            (n, err) = sscanf(test.text, test.format, &a, &b)
        } else {
            (n, err) = sscanf(test.text, test.format)
        }
        if n != test.count {
            t.common.errorf("%s: expected to scan %d item(s), scanned %d", test.name, test.count, n)
        }
        if test.ok and err != nil {
            t.common.errorf("%s: unexpected error: %s", test.name, err)
        }
        if not test.ok and err == nil {
            t.common.errorf("%s: expected error; got none", test.name)
        }
    }
}

type HexBytes = [byte; 2]

export function (h: &HexBytes).scan(ss: ScanState, verb: character) -> Error {
    let mutable b: [byte] = nil
    let (_, err) = fscanf(ss, "%4x", &b)
    if err != nil {
        panic(err)
    }
    (*h)[..].copy_from(b)
    return err
}

export function test_hex_byte(mutable t: &testing::T) {
    let mutable h: HexBytes = HexBytes::zero()
    let (n, err) = sscanln("0123\n", &h)
    if err != nil {
        t.common.fatal(err)
    }
    if n != 1 {
        t.common.fatalf("expected 1 item; scanned %d", n)
    }
    if h[0] != 0x01 or h[1] != 0x23 {
        t.common.fatalf("expected 0123 got %x", h)
    }
}
