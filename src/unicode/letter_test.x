// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/unicode/letter_test.go
module unicode_test

import flag
import fmt
import runtime
import sort
import strings
import testing
import unicode as .

let upper_test: [character] = [
    0x41, 0xc0, 0xd8, 0x100, 0x139, 0x14a, 0x178, 0x181, 0x376, 0x3cf, 0x13bd, 0x1f2a, 0x2102,
    0x2c00, 0x2c10, 0x2c20, 0xa650, 0xa722, 0xff3a, 0x10400, 0x1d400, 0x1d7ca
]

let notupper_test: [character] = [0x40, 0x5b, 0x61, 0x185, 0x1b0, 0x377, 0x387, 0x2150, 0xab7d, 0xffff, 0x10000]

let letter_test: [character] = [
    0x41, 0x61, 0xaa, 0xba, 0xc8, 0xdb, 0xf9, 0x2ec, 0x535, 0x620, 0x6e6, 0x93d, 0xa15, 0xb99,
    0xdc0, 0xedd, 0x1000, 0x1200, 0x1312, 0x1401, 0x2c00, 0xa800, 0xf900, 0xfa30, 0xffda,
    0xffdc, 0x10000, 0x10300, 0x10400, 0x20000, 0x2f800, 0x2fa1d
]

let notletter_test: [character] = [0x20, 0x35, 0x375, 0x619, 0x700, 0x1885, 0xfffe, 0x1ffff, 0x10ffff]

// Contains all the special cased Latin-1 chars.
let space_test: [character] = [0x09, 0x0a, 0x0b, 0x0c, 0x0d, 0x20, 0x85, 0xA0, 0x2000, 0x3000]

struct CaseT {
    cas: integer,
    in: character,
    out: character,
}

let case_test: [CaseT] = [
    CaseT { cas: -1, in: '\n', out: 0xFFFD }, CaseT { cas: UPPER_CASE, in: -1, out: -1 },
    CaseT { cas: UPPER_CASE, in: 1 << 30, out: 1 << 30 },
    CaseT { cas: UPPER_CASE, in: '\n', out: '\n' },
    CaseT { cas: UPPER_CASE, in: 'a', out: 'A' }, CaseT { cas: UPPER_CASE, in: 'A', out: 'A' },
    CaseT { cas: UPPER_CASE, in: '7', out: '7' },
    CaseT { cas: LOWER_CASE, in: '\n', out: '\n' },
    CaseT { cas: LOWER_CASE, in: 'a', out: 'a' }, CaseT { cas: LOWER_CASE, in: 'A', out: 'a' },
    CaseT { cas: LOWER_CASE, in: '7', out: '7' },
    CaseT { cas: TITLE_CASE, in: '\n', out: '\n' },
    CaseT { cas: TITLE_CASE, in: 'a', out: 'A' }, CaseT { cas: TITLE_CASE, in: 'A', out: 'A' },
    CaseT { cas: TITLE_CASE, in: '7', out: '7' },
    CaseT { cas: UPPER_CASE, in: 0x80, out: 0x80 },
    CaseT { cas: UPPER_CASE, in: 'Å', out: 'Å' },
    CaseT { cas: UPPER_CASE, in: 'å', out: 'Å' },
    CaseT { cas: LOWER_CASE, in: 0x80, out: 0x80 },
    CaseT { cas: LOWER_CASE, in: 'Å', out: 'å' },
    CaseT { cas: LOWER_CASE, in: 'å', out: 'å' },
    CaseT { cas: TITLE_CASE, in: 0x80, out: 0x80 },
    CaseT { cas: TITLE_CASE, in: 'Å', out: 'Å' },
    CaseT { cas: TITLE_CASE, in: 'å', out: 'Å' },
    CaseT { cas: UPPER_CASE, in: 0x0131, out: 'I' },
    CaseT { cas: LOWER_CASE, in: 0x0131, out: 0x0131 },
    CaseT { cas: TITLE_CASE, in: 0x0131, out: 'I' },
    CaseT { cas: UPPER_CASE, in: 0x0133, out: 0x0132 },
    CaseT { cas: LOWER_CASE, in: 0x0133, out: 0x0133 },
    CaseT { cas: TITLE_CASE, in: 0x0133, out: 0x0132 },
    CaseT { cas: UPPER_CASE, in: 0x212A, out: 0x212A },
    CaseT { cas: LOWER_CASE, in: 0x212A, out: 'k' },
    CaseT { cas: TITLE_CASE, in: 0x212A, out: 0x212A },
    CaseT { cas: UPPER_CASE, in: 0xA640, out: 0xA640 },
    CaseT { cas: LOWER_CASE, in: 0xA640, out: 0xA641 },
    CaseT { cas: TITLE_CASE, in: 0xA640, out: 0xA640 },
    CaseT { cas: UPPER_CASE, in: 0xA641, out: 0xA640 },
    CaseT { cas: LOWER_CASE, in: 0xA641, out: 0xA641 },
    CaseT { cas: TITLE_CASE, in: 0xA641, out: 0xA640 },
    CaseT { cas: UPPER_CASE, in: 0xA64E, out: 0xA64E },
    CaseT { cas: LOWER_CASE, in: 0xA64E, out: 0xA64F },
    CaseT { cas: TITLE_CASE, in: 0xA64E, out: 0xA64E },
    CaseT { cas: UPPER_CASE, in: 0xA65F, out: 0xA65E },
    CaseT { cas: LOWER_CASE, in: 0xA65F, out: 0xA65F },
    CaseT { cas: TITLE_CASE, in: 0xA65F, out: 0xA65E },
    CaseT { cas: UPPER_CASE, in: 0x0139, out: 0x0139 },
    CaseT { cas: LOWER_CASE, in: 0x0139, out: 0x013A },
    CaseT { cas: TITLE_CASE, in: 0x0139, out: 0x0139 },
    CaseT { cas: UPPER_CASE, in: 0x013f, out: 0x013f },
    CaseT { cas: LOWER_CASE, in: 0x013f, out: 0x0140 },
    CaseT { cas: TITLE_CASE, in: 0x013f, out: 0x013f },
    CaseT { cas: UPPER_CASE, in: 0x0148, out: 0x0147 },
    CaseT { cas: LOWER_CASE, in: 0x0148, out: 0x0148 },
    CaseT { cas: TITLE_CASE, in: 0x0148, out: 0x0147 },
    CaseT { cas: UPPER_CASE, in: 0xab78, out: 0x13a8 },
    CaseT { cas: LOWER_CASE, in: 0xab78, out: 0xab78 },
    CaseT { cas: TITLE_CASE, in: 0xab78, out: 0x13a8 },
    CaseT { cas: UPPER_CASE, in: 0x13a8, out: 0x13a8 },
    CaseT { cas: LOWER_CASE, in: 0x13a8, out: 0xab78 },
    CaseT { cas: TITLE_CASE, in: 0x13a8, out: 0x13a8 },
    CaseT { cas: UPPER_CASE, in: 0x10400, out: 0x10400 },
    CaseT { cas: LOWER_CASE, in: 0x10400, out: 0x10428 },
    CaseT { cas: TITLE_CASE, in: 0x10400, out: 0x10400 },
    CaseT { cas: UPPER_CASE, in: 0x10427, out: 0x10427 },
    CaseT { cas: LOWER_CASE, in: 0x10427, out: 0x1044F },
    CaseT { cas: TITLE_CASE, in: 0x10427, out: 0x10427 },
    CaseT { cas: UPPER_CASE, in: 0x10428, out: 0x10400 },
    CaseT { cas: LOWER_CASE, in: 0x10428, out: 0x10428 },
    CaseT { cas: TITLE_CASE, in: 0x10428, out: 0x10400 },
    CaseT { cas: UPPER_CASE, in: 0x1044F, out: 0x10427 },
    CaseT { cas: LOWER_CASE, in: 0x1044F, out: 0x1044F },
    CaseT { cas: TITLE_CASE, in: 0x1044F, out: 0x10427 },
    CaseT { cas: UPPER_CASE, in: 0x10450, out: 0x10450 },
    CaseT { cas: LOWER_CASE, in: 0x10450, out: 0x10450 },
    CaseT { cas: TITLE_CASE, in: 0x10450, out: 0x10450 },
    CaseT { cas: LOWER_CASE, in: 0x2161, out: 0x2171 },
    CaseT { cas: UPPER_CASE, in: 0x0345, out: 0x0399 }
]

export function test_is_letter(mutable t: &testing::T) {
    for r in upper_test {
        if not is_letter(r) {
            t.common.errorf("IsLetter(U+%04X) = false, want true", r)
        }
    }
    for r in letter_test {
        if not is_letter(r) {
            t.common.errorf("IsLetter(U+%04X) = false, want true", r)
        }
    }
    for r in notletter_test {
        if is_letter(r) {
            t.common.errorf("IsLetter(U+%04X) = true, want false", r)
        }
    }
}

export function test_is_upper(mutable t: &testing::T) {
    for r in upper_test {
        if not is_upper(r) {
            t.common.errorf("IsUpper(U+%04X) = false, want true", r)
        }
    }
    for r in notupper_test {
        if is_upper(r) {
            t.common.errorf("IsUpper(U+%04X) = true, want false", r)
        }
    }
    for r in notletter_test {
        if is_upper(r) {
            t.common.errorf("IsUpper(U+%04X) = true, want false", r)
        }
    }
}

function case_string(c: integer) -> string {
    when c is {
        UPPER_CASE => {
            return "UpperCase"
        }
        LOWER_CASE => {
            return "LowerCase"
        }
        TITLE_CASE => {
            return "TitleCase"
        }
    }
    return "ErrorCase"
}

export function test_to(mutable t: &testing::T) {
    for c in case_test {
        let r = to(c.cas, c.in)
        if c.out != r {
            t.common.errorf("To(U+%04X, %s) = U+%04X want U+%04X", c.in, case_string(c.cas), r, c.out)
        }
    }
}

export function test_to_upper_case(mutable t: &testing::T) {
    for c in case_test {
        if c.cas != UPPER_CASE {
            continue
        }
        let r = to_upper(c.in)
        if c.out != r {
            t.common.errorf("ToUpper(U+%04X) = U+%04X want U+%04X", c.in, r, c.out)
        }
    }
}

export function test_to_lower_case(mutable t: &testing::T) {
    for c in case_test {
        if c.cas != LOWER_CASE {
            continue
        }
        let r = to_lower(c.in)
        if c.out != r {
            t.common.errorf("ToLower(U+%04X) = U+%04X want U+%04X", c.in, r, c.out)
        }
    }
}

export function test_to_title_case(mutable t: &testing::T) {
    for c in case_test {
        if c.cas != TITLE_CASE {
            continue
        }
        let r = to_title(c.in)
        if c.out != r {
            t.common.errorf("ToTitle(U+%04X) = U+%04X want U+%04X", c.in, r, c.out)
        }
    }
}

export function test_is_space(mutable t: &testing::T) {
    for c in space_test {
        if not is_space(c) {
            t.common.errorf("IsSpace(U+%04X) = false; want true", c)
        }
    }
    for c in letter_test {
        if is_space(c) {
            t.common.errorf("IsSpace(U+%04X) = true; want false", c)
        }
    }
}

// Check that the optimizations for IsLetter etc. agree with the tables.
// We only need to check the Latin-1 range.
export function test_letter_optimizations(mutable t: &testing::T) {
    {
        let mutable i = 0 as character
        while i <= MAX_LATIN1 {
            if is(letter, i) != is_letter(i) {
                t.common.errorf("IsLetter(U+%04X) disagrees with Is(Letter)", i)
            }
            if is(upper, i) != is_upper(i) {
                t.common.errorf("IsUpper(U+%04X) disagrees with Is(Upper)", i)
            }
            if is(lower, i) != is_lower(i) {
                t.common.errorf("IsLower(U+%04X) disagrees with Is(Lower)", i)
            }
            if is(title, i) != is_title(i) {
                t.common.errorf("IsTitle(U+%04X) disagrees with Is(Title)", i)
            }
            if is(white_space, i) != is_space(i) {
                t.common.errorf("IsSpace(U+%04X) disagrees with Is(White_Space)", i)
            }
            if to(UPPER_CASE, i) != to_upper(i) {
                t.common.errorf("ToUpper(U+%04X) disagrees with To(Upper)", i)
            }
            if to(LOWER_CASE, i) != to_lower(i) {
                t.common.errorf("ToLower(U+%04X) disagrees with To(Lower)", i)
            }
            if to(TITLE_CASE, i) != to_title(i) {
                t.common.errorf("ToTitle(U+%04X) disagrees with To(Title)", i)
            }
            i += 1
        }
    }
}

export function test_turkish_case(mutable t: &testing::T) {
    let lower = "abcçdefgğhıijklmnoöprsştuüvyz" as [character]
    let upper = "ABCÇDEFGĞHIİJKLMNOÖPRSŞTUÜVYZ" as [character]
    for (i, l) in lower {
        let u = upper[i]
        if turkish_case.to_lower(l) != l {
            t.common.errorf("lower(U+%04X) is U+%04X not U+%04X", l, turkish_case.to_lower(l), l)
        }
        if turkish_case.to_upper(u) != u {
            t.common.errorf("upper(U+%04X) is U+%04X not U+%04X", u, turkish_case.to_upper(u), u)
        }
        if turkish_case.to_upper(l) != u {
            t.common.errorf("upper(U+%04X) is U+%04X not U+%04X", l, turkish_case.to_upper(l), u)
        }
        if turkish_case.to_lower(u) != l {
            t.common.errorf("lower(U+%04X) is U+%04X not U+%04X", u, turkish_case.to_lower(l), l)
        }
        if turkish_case.to_title(u) != u {
            t.common.errorf("title(U+%04X) is U+%04X not U+%04X", u, turkish_case.to_title(u), u)
        }
        if turkish_case.to_title(l) != u {
            t.common.errorf("title(U+%04X) is U+%04X not U+%04X", l, turkish_case.to_title(l), u)
        }
    }
}

let simple_fold_tests = ["Aa", "δΔ", "KkK", "Ssſ", "ρϱΡ", "ͅΙιι", "İ", "ı", "\u13b0\uab80"]

export function test_simple_fold(mutable t: &testing::T) {
    for tt in simple_fold_tests {
        let cycle = tt as [character]
        let mutable r = cycle[cycle.length() - 1]
        for out in cycle {
            {
                let r = simple_fold(r)
                if r != out {
                    t.common.errorf("SimpleFold(%#U) = %#U, want %#U", r, r, out)
                }
            }
            r = out
        }
    }
    {
        let r = simple_fold(-42)
        if r != -42 {
            t.common.errorf("SimpleFold(-42) = %v, want -42", r)
        }
    }
}

let calibrate = flag::bool("calibrate", false, "compute crossover for linear vs. binary search")

export function test_calibrate(t: &testing::T) {
    if not (*calibrate) {
        return
    }
    if runtime::GOARCH == "amd64" {
        fmt::printf("warning: running calibration on %s\n", runtime::GOARCH)
    }
    let n = sort::search(64, function(n: integer) -> boolean {
        let tab = fake_table(n)
        let blinear = function(b: &testing::B) {
            let tab = tab
            let max = n * 5 + 20
            {
                let mutable i = 0
                while i < b.n {
                    {
                        let mutable j = 0
                        while j <= max {
                            linear(tab, j as uint16)
                            j += 1
                        }
                    }
                    i += 1
                }
            }
        }
        let bbinary = function(b: &testing::B) {
            let tab = tab
            let max = n * 5 + 20
            {
                let mutable i = 0
                while i < b.n {
                    {
                        let mutable j = 0
                        while j <= max {
                            binary(tab, j as uint16)
                            j += 1
                        }
                    }
                    i += 1
                }
            }
        }
        let bmlinear = testing::benchmark(blinear)
        let bmbinary = testing::benchmark(bbinary)
        fmt::printf("n=%d: linear=%d binary=%d\n", n, bmlinear.ns_per_op(), bmbinary.ns_per_op())
        return bmlinear.ns_per_op() * 100 > bmbinary.ns_per_op() * 110
    })
    fmt::printf("calibration: linear cutoff = %d\n", n)
}

function fake_table(n: integer) -> [Range16] {
    let mutable r16: [Range16] = nil
    {
        let mutable i = 0
        while i < n {
            r16 = r16.appending(Range16 { lo: (i * 5 + 10) as uint16, hi: (i * 5 + 12) as uint16, stride: 1 })
            i += 1
        }
    }
    return r16
}

function linear(mutable ranges: [Range16], r: uint16) -> boolean {
    for i in 0..<ranges.length() {
        let range_ = &ranges[i]
        if r < range_.lo {
            return false
        }
        if r <= range_.hi {
            return (r - range_.lo) % range_.stride == 0
        }
    }
    return false
}

function binary(mutable ranges: [Range16], r: uint16) -> boolean {
    let mutable lo = 0
    let mutable hi = ranges.length()
    while lo < hi {
        let m = (((lo + hi) as uint) >> 1) as integer
        let range_ = &ranges[m]
        if range_.lo <= r and r <= range_.hi {
            return (r - range_.lo) % range_.stride == 0
        }
        if r < range_.lo {
            hi = m
        } else {
            lo = m + 1
        }
    }
    return false
}

export function test_latin_offset(mutable t: &testing::T) {
    let maps: [{string: &RangeTable}] = [categories, fold_category, fold_script, properties, scripts]
    for m in maps {
        for (name, tab) in m {
            let mutable i = 0
            while i < tab.r16.length() and tab.r16[i].hi <= MAX_LATIN1 {
                i += 1
            }
            if tab.latin_offset != i {
                t.common.errorf("%s: LatinOffset=%d, want %d", name, tab.latin_offset, i)
            }
        }
    }
}

export function test_special_case_no_mapping(mutable t: &testing::T) {
    let no_change_for_capital_a = CaseRange { lo: 'A', hi: 'A', delta: [0, 0, 0] }
    let got = strings::to_lower_special([no_change_for_capital_a] as SpecialCase, "ABC")
    let want = "Abc"
    if got != want {
        t.common.errorf("got %q; want %q", got, want)
    }
}

export function test_negative_rune(mutable t: &testing::T) {
    let non_latin1: [uint32] = [0x0100, 0x0101, 0x01C5, 0x0300, 0x0660, 0x037E, 0x02C2, 0x1680]
    {
        let mutable i = 0
        while i < MAX_LATIN1 + non_latin1.length() {
            let mutable base = i as uint32
            if i >= MAX_LATIN1 {
                base = non_latin1[i - MAX_LATIN1]
            }
            let r = (base - (1 << 31)) as character
            if is(letter, r) {
                t.common.errorf("Is(Letter, 0x%x - 1<<31) = true, want false", base)
            }
            if is_control(r) {
                t.common.errorf("IsControl(0x%x - 1<<31) = true, want false", base)
            }
            if is_digit(r) {
                t.common.errorf("IsDigit(0x%x - 1<<31) = true, want false", base)
            }
            if is_graphic(r) {
                t.common.errorf("IsGraphic(0x%x - 1<<31) = true, want false", base)
            }
            if is_letter(r) {
                t.common.errorf("IsLetter(0x%x - 1<<31) = true, want false", base)
            }
            if is_lower(r) {
                t.common.errorf("IsLower(0x%x - 1<<31) = true, want false", base)
            }
            if is_mark(r) {
                t.common.errorf("IsMark(0x%x - 1<<31) = true, want false", base)
            }
            if is_number(r) {
                t.common.errorf("IsNumber(0x%x - 1<<31) = true, want false", base)
            }
            if is_print(r) {
                t.common.errorf("IsPrint(0x%x - 1<<31) = true, want false", base)
            }
            if is_punct(r) {
                t.common.errorf("IsPunct(0x%x - 1<<31) = true, want false", base)
            }
            if is_space(r) {
                t.common.errorf("IsSpace(0x%x - 1<<31) = true, want false", base)
            }
            if is_symbol(r) {
                t.common.errorf("IsSymbol(0x%x - 1<<31) = true, want false", base)
            }
            if is_title(r) {
                t.common.errorf("IsTitle(0x%x - 1<<31) = true, want false", base)
            }
            if is_upper(r) {
                t.common.errorf("IsUpper(0x%x - 1<<31) = true, want false", base)
            }
            i += 1
        }
    }
}

export function benchmark_to_upper(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            _ = to_upper('δ')
            i += 1
        }
    }
}

export function benchmark_to_lower(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            _ = to_lower('Δ')
            i += 1
        }
    }
}

export function benchmark_simple_fold(mutable b: &testing::B) {
    let bench = function(name: string, r: character) {
        b.run(name, function(b: &testing::B) {
            {
                let mutable i = 0
                while i < b.n {
                    _ = simple_fold(r)
                    i += 1
                }
            }
        })
    }
    bench("Upper", 'Δ')
    bench("Lower", 'δ')
    bench("Fold", '\u212A')
    bench("NoFold", '習')
}
