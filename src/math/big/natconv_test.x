// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/math/big/natconv_test.x
module big

import bytes
import fmt
import io
import math.bits
import strings
import testing
import unsafe as _

//x:linkname test_max_base math/big.TestMaxBase
export function test_max_base(mutable t: &testing::T) {
    if MAX_BASE != DIGITS.length() {
        t.fatalf("%d != %d", MAX_BASE, DIGITS.length())
    }
}

// log2 computes the integer binary logarithm of x.
// The result is the integer n for which 2^n <= x < 2^(n+1).
// If x == 0, the result is -1.
function log2(x: Word) -> integer {
    return bits::len(x as uint) - 1
}

function itoa(x: Nat, base: integer) -> [byte] {
    when {
        base < 2 => {
            panic("illegal base")
        }
        x.length() == 0 => {
            return "0" as [byte]
        }
    }
    let mutable i = x.bit_len() / log2(base as Word) + 1
    let mutable s = ([byte])::with_length(i)
    let mutable q = (nil as Nat).set(x)
    while q.length() > 0 {
        i -= 1
        let mutable r: Word = 0
        (q, r) = q.div_w(q, base as Word)
        s[i] = DIGITS[r]
    }
    return s[i..]
}

//x:linkname str_tests math/big.strTests
let str_tests: [struct { x: Nat, b: integer, s: string }] = [
    struct { x: Nat, b: integer, s: string } { x: nil, b: 2, s: "0" },
    struct { x: Nat, b: integer, s: string } { x: Nat { 1 }, b: 2, s: "1" },
    struct { x: Nat, b: integer, s: string } { x: Nat { 0xc5 }, b: 2, s: "11000101" },
    struct { x: Nat, b: integer, s: string } { x: Nat { 0o3271 }, b: 8, s: "3271" },
    struct { x: Nat, b: integer, s: string } { x: Nat { 10 }, b: 10, s: "10" },
    struct { x: Nat, b: integer, s: string } { x: Nat { 1234567890 }, b: 10, s: "1234567890" },
    struct { x: Nat, b: integer, s: string } { x: Nat { 0xdeadbeef }, b: 16, s: "deadbeef" },
    struct { x: Nat, b: integer, s: string } { x: Nat { 0x229be7 }, b: 17, s: "1a2b3c" },
    struct { x: Nat, b: integer, s: string } { x: Nat { 0x309663e6 }, b: 32, s: "o9cov6" },
    struct { x: Nat, b: integer, s: string } { x: Nat { 0x309663e6 }, b: 62, s: "TakXI" }
]

//x:linkname test_string math/big.TestString
export function test_string(mutable t: &testing::T) {
    let mutable panic_str: string = ""
    function() {
        defer function() {
            panic_str = assert_as<string>(recover())
        }()
        nat_one.utoa(1)
    }()
    if panic_str != "invalid base" {
        t.errorf("expected panic for invalid base")
    }
    for a in str_tests {
        let s = a.x.utoa(a.b) as string
        if s != a.s {
            t.errorf("string%+v\n\tgot s = %s; want %s", a, s, a.s)
        }
        let (x, b, _, err) = (nil as Nat).scan_inner(strings::new_reader(a.s), a.b, false)
        if x.cmp(a.x) != 0 {
            t.errorf("scan%+v\n\tgot z = %v; want %v", a, x, a.x)
        }
        if b != a.b {
            t.errorf("scan%+v\n\tgot b = %d; want %d", a, b, a.b)
        }
        if err != nil {
            t.errorf("scan%+v\n\tgot error = %s", a, err)
        }
    }
}

//x:linkname nat_scan_tests math/big.natScanTests
let nat_scan_tests: [struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: character }] = [struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "",
    base: 0,
    frac: false,
    x: nil,
    b: 10,
    count: 0,
    err: err_no_digits,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "_",
    base: 0,
    frac: false,
    x: nil,
    b: 10,
    count: 0,
    err: err_no_digits,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "?",
    base: 0,
    frac: false,
    x: nil,
    b: 10,
    count: 0,
    err: err_no_digits,
    next: '?',
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "?",
    base: 10,
    frac: false,
    x: nil,
    b: 10,
    count: 0,
    err: err_no_digits,
    next: '?',
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "",
    base: 10,
    frac: false,
    x: nil,
    b: 10,
    count: 0,
    err: err_no_digits,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "",
    base: 36,
    frac: false,
    x: nil,
    b: 36,
    count: 0,
    err: err_no_digits,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "",
    base: 62,
    frac: false,
    x: nil,
    b: 62,
    count: 0,
    err: err_no_digits,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "0b",
    base: 0,
    frac: false,
    x: nil,
    b: 2,
    count: 0,
    err: err_no_digits,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "0o",
    base: 0,
    frac: false,
    x: nil,
    b: 8,
    count: 0,
    err: err_no_digits,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "0x",
    base: 0,
    frac: false,
    x: nil,
    b: 16,
    count: 0,
    err: err_no_digits,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "0x_",
    base: 0,
    frac: false,
    x: nil,
    b: 16,
    count: 0,
    err: err_no_digits,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "0b2",
    base: 0,
    frac: false,
    x: nil,
    b: 2,
    count: 0,
    err: err_no_digits,
    next: '2',
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "0B2",
    base: 0,
    frac: false,
    x: nil,
    b: 2,
    count: 0,
    err: err_no_digits,
    next: '2',
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "0o8",
    base: 0,
    frac: false,
    x: nil,
    b: 8,
    count: 0,
    err: err_no_digits,
    next: '8',
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "0O8",
    base: 0,
    frac: false,
    x: nil,
    b: 8,
    count: 0,
    err: err_no_digits,
    next: '8',
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "0xg",
    base: 0,
    frac: false,
    x: nil,
    b: 16,
    count: 0,
    err: err_no_digits,
    next: 'g',
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "0Xg",
    base: 0,
    frac: false,
    x: nil,
    b: 16,
    count: 0,
    err: err_no_digits,
    next: 'g',
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "345",
    base: 2,
    frac: false,
    x: nil,
    b: 2,
    count: 0,
    err: err_no_digits,
    next: '3',
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "._",
    base: 0,
    frac: true,
    x: nil,
    b: 10,
    count: 0,
    err: err_no_digits,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: ".0",
    base: 0,
    frac: false,
    x: nil,
    b: 10,
    count: 0,
    err: err_no_digits,
    next: '.',
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: ".0",
    base: 10,
    frac: false,
    x: nil,
    b: 10,
    count: 0,
    err: err_no_digits,
    next: '.',
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: ".",
    base: 0,
    frac: true,
    x: nil,
    b: 10,
    count: 0,
    err: err_no_digits,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "0x.",
    base: 0,
    frac: true,
    x: nil,
    b: 16,
    count: 0,
    err: err_no_digits,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "0x.g",
    base: 0,
    frac: true,
    x: nil,
    b: 16,
    count: 0,
    err: err_no_digits,
    next: 'g',
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "0x.0",
    base: 0,
    frac: false,
    x: nil,
    b: 16,
    count: 0,
    err: err_no_digits,
    next: '.',
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "_0",
    base: 0,
    frac: false,
    x: nil,
    b: 10,
    count: 1,
    err: err_inval_sep,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "0_",
    base: 0,
    frac: false,
    x: nil,
    b: 10,
    count: 1,
    err: err_inval_sep,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "0__0",
    base: 0,
    frac: false,
    x: nil,
    b: 8,
    count: 1,
    err: err_inval_sep,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "0x___0",
    base: 0,
    frac: false,
    x: nil,
    b: 16,
    count: 1,
    err: err_inval_sep,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "0_x",
    base: 0,
    frac: false,
    x: nil,
    b: 10,
    count: 1,
    err: err_inval_sep,
    next: 'x',
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "0_8",
    base: 0,
    frac: false,
    x: nil,
    b: 10,
    count: 1,
    err: err_inval_sep,
    next: '8',
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "123_.",
    base: 0,
    frac: true,
    x: Nat { 123 },
    b: 10,
    count: 0,
    err: err_inval_sep,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "._123",
    base: 0,
    frac: true,
    x: Nat { 123 },
    b: 10,
    count: -3,
    err: err_inval_sep,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "0b__1000",
    base: 0,
    frac: false,
    x: Nat { 0x8 },
    b: 2,
    count: 4,
    err: err_inval_sep,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "0o60___0",
    base: 0,
    frac: false,
    x: Nat { 0o600 },
    b: 8,
    count: 3,
    err: err_inval_sep,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "0466_",
    base: 0,
    frac: false,
    x: Nat { 0o466 },
    b: 8,
    count: 3,
    err: err_inval_sep,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "01234567_8",
    base: 0,
    frac: false,
    x: Nat { 0o1234567 },
    b: 8,
    count: 7,
    err: err_inval_sep,
    next: '8',
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "1_.",
    base: 0,
    frac: true,
    x: Nat { 1 },
    b: 10,
    count: 0,
    err: err_inval_sep,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "0._1",
    base: 0,
    frac: true,
    x: Nat { 1 },
    b: 10,
    count: -1,
    err: err_inval_sep,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "2.7_",
    base: 0,
    frac: true,
    x: Nat { 27 },
    b: 10,
    count: -1,
    err: err_inval_sep,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "0x1.0_",
    base: 0,
    frac: true,
    x: Nat { 0x10 },
    b: 16,
    count: -1,
    err: err_inval_sep,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "0_",
    base: 10,
    frac: false,
    x: nil,
    b: 10,
    count: 1,
    err: nil,
    next: '_',
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "1__0",
    base: 10,
    frac: false,
    x: Nat { 1 },
    b: 10,
    count: 1,
    err: nil,
    next: '_',
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "0__8",
    base: 10,
    frac: false,
    x: nil,
    b: 10,
    count: 1,
    err: nil,
    next: '_',
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "xy_z_",
    base: 36,
    frac: false,
    x: Nat { 33 * 36 + 34 },
    b: 36,
    count: 2,
    err: nil,
    next: '_',
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "0",
    base: 0,
    frac: false,
    x: nil,
    b: 10,
    count: 1,
    err: nil,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "0",
    base: 36,
    frac: false,
    x: nil,
    b: 36,
    count: 1,
    err: nil,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "0",
    base: 62,
    frac: false,
    x: nil,
    b: 62,
    count: 1,
    err: nil,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "1",
    base: 0,
    frac: false,
    x: Nat { 1 },
    b: 10,
    count: 1,
    err: nil,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "1",
    base: 10,
    frac: false,
    x: Nat { 1 },
    b: 10,
    count: 1,
    err: nil,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "0 ",
    base: 0,
    frac: false,
    x: nil,
    b: 10,
    count: 1,
    err: nil,
    next: ' ',
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "00 ",
    base: 0,
    frac: false,
    x: nil,
    b: 8,
    count: 1,
    err: nil,
    next: ' ',
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "0b1",
    base: 0,
    frac: false,
    x: Nat { 1 },
    b: 2,
    count: 1,
    err: nil,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "0B11000101",
    base: 0,
    frac: false,
    x: Nat { 0xc5 },
    b: 2,
    count: 8,
    err: nil,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "0B110001012",
    base: 0,
    frac: false,
    x: Nat { 0xc5 },
    b: 2,
    count: 8,
    err: nil,
    next: '2',
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "07",
    base: 0,
    frac: false,
    x: Nat { 7 },
    b: 8,
    count: 1,
    err: nil,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "08",
    base: 0,
    frac: false,
    x: nil,
    b: 10,
    count: 1,
    err: nil,
    next: '8',
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "08",
    base: 10,
    frac: false,
    x: Nat { 8 },
    b: 10,
    count: 2,
    err: nil,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "018",
    base: 0,
    frac: false,
    x: Nat { 1 },
    b: 8,
    count: 1,
    err: nil,
    next: '8',
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "0o7",
    base: 0,
    frac: false,
    x: Nat { 7 },
    b: 8,
    count: 1,
    err: nil,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "0o18",
    base: 0,
    frac: false,
    x: Nat { 1 },
    b: 8,
    count: 1,
    err: nil,
    next: '8',
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "0O17",
    base: 0,
    frac: false,
    x: Nat { 0o17 },
    b: 8,
    count: 2,
    err: nil,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "03271",
    base: 0,
    frac: false,
    x: Nat { 0o3271 },
    b: 8,
    count: 4,
    err: nil,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "10ab",
    base: 0,
    frac: false,
    x: Nat { 10 },
    b: 10,
    count: 2,
    err: nil,
    next: 'a',
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "1234567890",
    base: 0,
    frac: false,
    x: Nat { 1234567890 },
    b: 10,
    count: 10,
    err: nil,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "A",
    base: 36,
    frac: false,
    x: Nat { 10 },
    b: 36,
    count: 1,
    err: nil,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "A",
    base: 37,
    frac: false,
    x: Nat { 36 },
    b: 37,
    count: 1,
    err: nil,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "xyz",
    base: 36,
    frac: false,
    x: Nat { (33 * 36 + 34) * 36 + 35 },
    b: 36,
    count: 3,
    err: nil,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "XYZ?",
    base: 36,
    frac: false,
    x: Nat { (33 * 36 + 34) * 36 + 35 },
    b: 36,
    count: 3,
    err: nil,
    next: '?',
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "XYZ?",
    base: 62,
    frac: false,
    x: Nat { (59 * 62 + 60) * 62 + 61 },
    b: 62,
    count: 3,
    err: nil,
    next: '?',
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "0x",
    base: 16,
    frac: false,
    x: nil,
    b: 16,
    count: 1,
    err: nil,
    next: 'x',
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "0xdeadbeef",
    base: 0,
    frac: false,
    x: Nat { 0xdeadbeef },
    b: 16,
    count: 8,
    err: nil,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "0XDEADBEEF",
    base: 0,
    frac: false,
    x: Nat { 0xdeadbeef },
    b: 16,
    count: 8,
    err: nil,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "0.",
    base: 0,
    frac: false,
    x: nil,
    b: 10,
    count: 1,
    err: nil,
    next: '.',
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "0.",
    base: 10,
    frac: true,
    x: nil,
    b: 10,
    count: 0,
    err: nil,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "0.1.2",
    base: 10,
    frac: true,
    x: Nat { 1 },
    b: 10,
    count: -1,
    err: nil,
    next: '.',
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: ".000",
    base: 10,
    frac: true,
    x: nil,
    b: 10,
    count: -3,
    err: nil,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "12.3",
    base: 10,
    frac: true,
    x: Nat { 123 },
    b: 10,
    count: -1,
    err: nil,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "012.345",
    base: 10,
    frac: true,
    x: Nat { 12345 },
    b: 10,
    count: -3,
    err: nil,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "0.1",
    base: 0,
    frac: true,
    x: Nat { 1 },
    b: 10,
    count: -1,
    err: nil,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "0.1",
    base: 2,
    frac: true,
    x: Nat { 1 },
    b: 2,
    count: -1,
    err: nil,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "0.12",
    base: 2,
    frac: true,
    x: Nat { 1 },
    b: 2,
    count: -1,
    err: nil,
    next: '2',
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "0b0.1",
    base: 0,
    frac: true,
    x: Nat { 1 },
    b: 2,
    count: -1,
    err: nil,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "0B0.12",
    base: 0,
    frac: true,
    x: Nat { 1 },
    b: 2,
    count: -1,
    err: nil,
    next: '2',
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "0o0.7",
    base: 0,
    frac: true,
    x: Nat { 7 },
    b: 8,
    count: -1,
    err: nil,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "0O0.78",
    base: 0,
    frac: true,
    x: Nat { 7 },
    b: 8,
    count: -1,
    err: nil,
    next: '8',
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "0xdead.beef",
    base: 0,
    frac: true,
    x: Nat { 0xdeadbeef },
    b: 16,
    count: -4,
    err: nil,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "1_000",
    base: 0,
    frac: false,
    x: Nat { 1000 },
    b: 10,
    count: 4,
    err: nil,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "0_466",
    base: 0,
    frac: false,
    x: Nat { 0o466 },
    b: 8,
    count: 3,
    err: nil,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "0o_600",
    base: 0,
    frac: false,
    x: Nat { 0o600 },
    b: 8,
    count: 3,
    err: nil,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "0x_f0_0d",
    base: 0,
    frac: false,
    x: Nat { 0xf00d },
    b: 16,
    count: 4,
    err: nil,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "0b1000_0001",
    base: 0,
    frac: false,
    x: Nat { 0x81 },
    b: 2,
    count: 8,
    err: nil,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "1_000.000_1",
    base: 0,
    frac: true,
    x: Nat { 10000001 },
    b: 10,
    count: -4,
    err: nil,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "0x_f00d.1e",
    base: 0,
    frac: true,
    x: Nat { 0xf00d1e },
    b: 16,
    count: -2,
    err: nil,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "0x_f00d.1E2",
    base: 0,
    frac: true,
    x: Nat { 0xf00d1e2 },
    b: 16,
    count: -3,
    err: nil,
    next: 0,
}, struct { s: string, base: integer, frac: boolean, x: Nat, b: integer, count: integer, err: Error, next: int32 } {
    s: "0x_f00d.1eg",
    base: 0,
    frac: true,
    x: Nat { 0xf00d1e },
    b: 16,
    count: -2,
    err: nil,
    next: 'g',
}]

//x:linkname test_scan_base math/big.TestScanBase
export function test_scan_base(mutable t: &testing::T) {
    for a in nat_scan_tests {
        let mutable r = strings::new_reader(a.s)
        let (x, b, count, mutable err) = (nil as Nat).scan_inner(r, a.base, a.frac)
        if err != a.err {
            t.errorf("scan%+v\n\tgot error = %v; want %v", a, err, a.err)
        }
        if x.cmp(a.x) != 0 {
            t.errorf("scan%+v\n\tgot z = %v; want %v", a, x, a.x)
        }
        if b != a.b {
            t.errorf("scan%+v\n\tgot b = %d; want %d", a, b, a.base)
        }
        if count != a.count {
            t.errorf("scan%+v\n\tgot count = %d; want %d", a, count, a.count)
        }
        let (mutable next, _, _re_0_2) = r.read_rune()
        err = _re_0_2
        if err == io::eof {
            next = 0
            err = nil
        }
        if err == nil and next != a.next {
            t.errorf("scan%+v\n\tgot next = %q; want %q", a, next, a.next)
        }
    }
}

let pi = "3" + "14159265358979323846264338327950288419716939937510582097494459230781640628620899862803482534211706798214808651" + "32823066470938446095505822317253594081284811174502841027019385211055596446229489549303819644288109756659334461" + "28475648233786783165271201909145648566923460348610454326648213393607260249141273724587006606315588174881520920" + "96282925409171536436789259036001133053054882046652138414695194151160943305727036575959195309218611738193261179" + "31051185480744623799627495673518857527248912279381830119491298336733624406566430860213949463952247371907021798" + "60943702770539217176293176752384674818467669405132000568127145263560827785771342757789609173637178721468440901" + "22495343014654958537105079227968925892354201995611212902196086403441815981362977477130996051870721134999999837" + "29780499510597317328160963185950244594553469083026425223082533446850352619311881710100031378387528865875332083" + "81420617177669147303598253490428755468731159562863882353787593751957781857780532171226806613001927876611195909" + "21642019893809525720106548586327886593615338182796823030195203530185296899577362259941389124972177528347913151" + "55748572424541506959508295331168617278558890750983817546374649393192550604009277016711390098488240128583616035" + "63707660104710181942955596198946767837449448255379774726847104047534646208046684259069491293313677028989152104" + "75216205696602405803815019351125338243003558764024749647326391419927260426992279678235478163600934172164121992" + "45863150302861829745557067498385054945885869269956909272107975093029553211653449872027559602364806654991198818" + "34797753566369807426542527862551818417574672890977772793800081647060016145249192173217214772350141441973568548" + "16136115735255213347574184946843852332390739414333454776241686251898356948556209921922218427255025425688767179" + "04946016534668049886272327917860857843838279679766814541009538837863609506800642251252051173929848960841284886" + "26945604241965285022210661186306744278622039194945047123713786960956364371917287467764657573962413890865832645" + "99581339047802759009946576407895126946839835259570982582262052248940772671947826848260147699090264013639443745" + "53050682034962524517493996514314298091906592509372216964615157098583874105978859597729754989301617539284681382" + "68683868942774155991855925245953959431049972524680845987273644695848653836736222626099124608051243884390451244" + "13654976278079771569143599770012961608944169486855584840635342207222582848864815845602850601684273945226746767" + "88952521385225499546667278239864565961163548862305774564980355936345681743241125150760694794510965960940252288" + "79710893145669136867228748940560101503308617928680920874760917824938589009714909675985261365549781893129784821" + "68299894872265880485756401427047755513237964145152374623436454285844479526586782105114135473573952311342716610" + "21359695362314429524849371871101457654035902799344037420073105785390621983874478084784896833214457138687519435" + "06430218453191048481005370614680674919278191197939952061419663428754440643745123718192179998391015919561814675" + "14269123974894090718649423196156794520809514655022523160388193014209376213785595663893778708303906979207734672" + "21825625996615014215030680384477345492026054146659252014974428507325186660021324340881907104863317346496514539" + "05796268561005508106658796998163574736384052571459102897064140110971206280439039759515677157700420337869936007" + "23055876317635942187312514712053292819182618612586732157919841484882916447060957527069572209175671167229109816" + "90915280173506712748583222871835209353965725121083579151369882091444210067510334671103141267111369908658516398" + "31501970165151168517143765761835155650884909989859982387345528331635507647918535893226185489632132933089857064" + "20467525907091548141654985946163718027098199430992448895757128289059232332609729971208443357326548938239119325" + "97463667305836041428138830320382490375898524374417029132765618093773444030707469211201913020330380197621101100" + "44929321516084244485963766983895228684783123552658213144957685726243344189303968642624341077322697802807318915" + "44110104468232527162010526522721116603966655730925471105578537634668206531098965269186205647693125705863566201" + "85581007293606598764861179104533488503461136576867532494416680396265797877185560845529654126654085306143444318" + "58676975145661406800700237877659134401712749470420562230538994561314071127000407854733269939081454664645880797" + "27082668306343285878569830523580893306575740679545716377525420211495576158140025012622859413021647155097925923" + "09907965473761255176567513575178296664547791745011299614890304639947132962107340437518957359614589019389713111" + "79042978285647503203198691514028708085990480109412147221317947647772622414254854540332157185306142288137585043" + "06332175182979866223717215916077166925474873898665494945011465406284336639379003976926567214638530673609657120" + "91807638327166416274888800786925602902284721040317211860820419000422966171196377921337575114959501566049631862" + "94726547364252308177036751590673502350728354056704038674351362222477158915049530984448933309634087807693259939" + "78054193414473774418426312986080998886874132604721569516239658645730216315981931951673538129741677294786724229" + "24654366800980676928238280689964004824354037014163149658979409243237896907069779422362508221688957383798623001" + "59377647165122893578601588161755782973523344604281512627203734314653197777416031990665541876397929334419521541" + "34189948544473456738316249934191318148092777710386387734317720754565453220777092120190516609628049092636019759" + "88281613323166636528619326686336062735676303544776280350450777235547105859548702790814356240145171806246436267" + "94561275318134078330336254232783944975382437205835311477119926063813346776879695970309833913077109870408591337"

//x:linkname test_scan_pi math/big.TestScanPi
// Test case for BenchmarkScanPi.
export function test_scan_pi(mutable t: &testing::T) {
    let x: Nat = nil
    let (z, _, _, err) = x.scan_inner(strings::new_reader(pi), 10, false)
    if err != nil {
        t.errorf("scanning pi: %s", err)
    }
    {
        let s = z.utoa(10) as string
        if s != pi {
            t.errorf("scanning pi: got %s", s)
        }
    }
}

//x:linkname test_scan_pi_parallel math/big.TestScanPiParallel
export function test_scan_pi_parallel(t: &testing::T) {
    const N = 2
    let c = Channel<integer>::new()
    {
        let mutable i = 0
        while i < N {
            concurrently { function() {
                test_scan_pi(t)
                c.send(0)
            }() }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < N {
            c.receive()
            i += 1
        }
    }
}

//x:linkname benchmark_scan_pi math/big.BenchmarkScanPi
export function benchmark_scan_pi(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            let x: Nat = nil
            x.scan_inner(strings::new_reader(pi), 10, false)
            i += 1
        }
    }
}

//x:linkname benchmark_string_pi_parallel math/big.BenchmarkStringPiParallel
export function benchmark_string_pi_parallel(mutable b: &testing::B) {
    let mutable x: Nat = nil
    (x, _, _, _) = x.scan_inner(strings::new_reader(pi), 0, false)
    if x.utoa(10) as string != pi {
        panic("benchmark incorrect: conversion failed")
    }
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            x.utoa(10)
        }
    })
}

//x:linkname benchmark_scan math/big.BenchmarkScan
export function benchmark_scan(mutable b: &testing::B) {
    let mutable stk = get_stack()
    defer stk.free()
    const X = 9
    for base in (([integer]) { 2, 8, 10, 16 }) {
        for y in (([Word]) { 10, 100, 1000, 10000, 100000 }) {
            if is_race_builder and y > 1000 {
                continue
            }
            b.run(fmt::sprintf("%d/Base%d", y, base), function(mutable b: &testing::B) {
                b.stop_timer()
                let mutable z: Nat = nil
                z = z.exp_ww(stk, X, y)
                let s = z.utoa(base)
                {
                    let t = itoa(z, base)
                    if not bytes::equal(s, t) {
                        b.fatalf("scanning: got %s; want %s", s, t)
                    }
                }
                b.start_timer()
                {
                    let mutable i = 0
                    while i < b.n {
                        z.scan_inner(bytes::new_reader(s), base, false)
                        i += 1
                    }
                }
            })
        }
    }
}

//x:linkname benchmark_string math/big.BenchmarkString
export function benchmark_string(mutable b: &testing::B) {
    let mutable stk = get_stack()
    defer stk.free()
    const X = 10
    for base in (([integer]) { 2, 8, 10, 16 }) {
        for y in (([Word]) { 10, 100, 1000, 10000, 100000 }) {
            if is_race_builder and y > 1000 {
                continue
            }
            b.run(fmt::sprintf("%d/Base%d", y, base), function(mutable b: &testing::B) {
                b.stop_timer()
                let mutable z: Nat = nil
                z = z.exp_ww(stk, X, y)
                z.utoa(base)
                b.start_timer()
                {
                    let mutable i = 0
                    while i < b.n {
                        _ = z.utoa(base)
                        i += 1
                    }
                }
            })
        }
    }
}

//x:linkname benchmark_leaf_size math/big.BenchmarkLeafSize
export function benchmark_leaf_size(mutable b: &testing::B) {
    {
        let mutable n_iter_1 = 0
        while n_iter_1 <= 16 {
            let mutable n = n_iter_1
            b.run(fmt::sprint(n), function(b: &testing::B) {
                leaf_size_helper(b, 10, n)
            })
            n_iter_1 += 1
        }
    }
    for n in (([integer]) { 32, 64 }) {
        b.run(fmt::sprint(n), function(b: &testing::B) {
            leaf_size_helper(b, 10, n)
        })
    }
}

//x:linkname leaf_size_helper math/big.LeafSizeHelper
export function leaf_size_helper(mutable b: &testing::B, base: integer, size: integer) {
    b.stop_timer()
    let original_leaf_size = leaf_size
    reset_table(cache_base10.table[..])
    leaf_size = size
    b.start_timer()
    {
        let mutable d = 1
        while d <= 10000 {
            b.stop_timer()
            let mutable stk = get_stack()
            let mutable z: Nat = nil
            z = z.exp_ww(stk, base as Word, d as Word)
            _ = z.utoa(base)
            stk.free()
            b.start_timer()
            {
                let mutable i = 0
                while i < b.n {
                    _ = z.utoa(base)
                    i += 1
                }
            }
            d *= 10
        }
    }
    b.stop_timer()
    reset_table(cache_base10.table[..])
    leaf_size = original_leaf_size
    b.start_timer()
}

//x:linkname reset_table math/big.resetTable
function reset_table(mutable table: [Divisor]) {
    if table != nil and table[0].bbb != nil {
        {
            let mutable i = 0
            while i < table.length() {
                table[i].bbb = nil
                table[i].nbits = 0
                table[i].ndigits = 0
                i += 1
            }
        }
    }
}

//x:linkname test_string_powers math/big.TestStringPowers
export function test_string_powers(mutable t: &testing::T) {
    let mutable stk = get_stack()
    defer stk.free()
    let mutable p: Word = 0
    {
        let mutable b = 2
        while b <= 16 {
            {
                p = 0
                while p <= 512 {
                    if testing::short() and p > 10 {
                        break
                    }
                    let x = (nil as Nat).exp_ww(stk, b as Word, p)
                    let xs = x.utoa(b)
                    let xs2 = itoa(x, b)
                    if not bytes::equal(xs, xs2) {
                        t.errorf("failed at %d ** %d in base %d: %s != %s", b, p, b, xs, xs2)
                    }
                    p += 1
                }
            }
            if b >= 3 and testing::short() {
                break
            }
            b += 1
        }
    }
}
