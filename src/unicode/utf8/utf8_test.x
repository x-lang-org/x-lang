// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/unicode/utf8/utf8_test.go
module utf8_test

import bytes
import strings
import testing
import unicode
import unicode.utf8 as .

// Validate the constants redefined from unicode.
export function test_constants(mutable t: &testing::T) {
    if MAX_RUNE != unicode::MAX_RUNE {
        t.common.errorf("utf8.MaxRune is wrong: %x should be %x", MAX_RUNE, unicode::MAX_RUNE)
    }
    if RUNE_ERROR != unicode::REPLACEMENT_CHAR {
        t.common.errorf("utf8.RuneError is wrong: %x should be %x", RUNE_ERROR, unicode::REPLACEMENT_CHAR)
    }
}

export struct Utf8Map {
    r: character,
    str: string,
}

let utf8map: [Utf8Map] = [
    Utf8Map { r: 0x0000, str: "\x00" }, Utf8Map { r: 0x0001, str: "\x01" },
    Utf8Map { r: 0x007e, str: "\x7e" }, Utf8Map { r: 0x007f, str: "\x7f" },
    Utf8Map { r: 0x0080, str: "\xc2\x80" }, Utf8Map { r: 0x0081, str: "\xc2\x81" },
    Utf8Map { r: 0x00bf, str: "\xc2\xbf" }, Utf8Map { r: 0x00c0, str: "\xc3\x80" },
    Utf8Map { r: 0x00c1, str: "\xc3\x81" }, Utf8Map { r: 0x00c8, str: "\xc3\x88" },
    Utf8Map { r: 0x00d0, str: "\xc3\x90" }, Utf8Map { r: 0x00e0, str: "\xc3\xa0" },
    Utf8Map { r: 0x00f0, str: "\xc3\xb0" }, Utf8Map { r: 0x00f8, str: "\xc3\xb8" },
    Utf8Map { r: 0x00ff, str: "\xc3\xbf" }, Utf8Map { r: 0x0100, str: "\xc4\x80" },
    Utf8Map { r: 0x07ff, str: "\xdf\xbf" }, Utf8Map { r: 0x0400, str: "\xd0\x80" },
    Utf8Map { r: 0x0800, str: "\xe0\xa0\x80" }, Utf8Map { r: 0x0801, str: "\xe0\xa0\x81" },
    Utf8Map { r: 0x1000, str: "\xe1\x80\x80" }, Utf8Map { r: 0xd000, str: "\xed\x80\x80" },
    Utf8Map { r: 0xd7ff, str: "\xed\x9f\xbf" }, Utf8Map { r: 0xe000, str: "\xee\x80\x80" },
    Utf8Map { r: 0xfffe, str: "\xef\xbf\xbe" }, Utf8Map { r: 0xffff, str: "\xef\xbf\xbf" },
    Utf8Map { r: 0x10000, str: "\xf0\x90\x80\x80" },
    Utf8Map { r: 0x10001, str: "\xf0\x90\x80\x81" },
    Utf8Map { r: 0x40000, str: "\xf1\x80\x80\x80" },
    Utf8Map { r: 0x10fffe, str: "\xf4\x8f\xbf\xbe" },
    Utf8Map { r: 0x10ffff, str: "\xf4\x8f\xbf\xbf" }, Utf8Map { r: 0xFFFD, str: "\xef\xbf\xbd" }
]

let surrogate_map: [Utf8Map] = [Utf8Map { r: 0xd800, str: "\xed\xa0\x80" }, Utf8Map { r: 0xdfff, str: "\xed\xbf\xbf" }]

let test_strings = [
    "", "abcd", "☺☻☹", "日a本b語ç日ð本Ê語þ日¥本¼語i日©",
    "日a本b語ç日ð本Ê語þ日¥本¼語i日©日a本b語ç日ð本Ê語þ日¥本¼語i日©日a本b語ç日ð本Ê語þ日¥本¼語i日©",
    "\x80\x80\x80\x80"
]

export function test_full_rune(mutable t: &testing::T) {
    for m in utf8map {
        let b = m.str as [byte]
        if not full_rune(b) {
            t.common.errorf("FullRune(%q) (%U) = false, want true", b, m.r)
        }
        let s = m.str
        if not full_rune_in_string(s) {
            t.common.errorf("FullRuneInString(%q) (%U) = false, want true", s, m.r)
        }
        let b1 = b[0..<b.length() - 1]
        if full_rune(b1) {
            t.common.errorf("FullRune(%q) = true, want false", b1)
        }
        let s1 = b1 as string
        if full_rune_in_string(s1) {
            t.common.errorf("FullRune(%q) = true, want false", s1)
        }
    }
    for s in ["\xc0", "\xc1"] {
        let b = s as [byte]
        if not full_rune(b) {
            t.common.errorf("FullRune(%q) = false, want true", s)
        }
        if not full_rune_in_string(s) {
            t.common.errorf("FullRuneInString(%q) = false, want true", s)
        }
    }
}

export function test_encode_rune(mutable t: &testing::T) {
    for m in utf8map {
        let b = m.str as [byte]
        let buf: [byte; 10] = ([byte; 10])::zero()
        let n = encode_rune(buf[0..], m.r)
        let b1 = buf[0..<n]
        if not bytes::equal(b, b1) {
            t.common.errorf("EncodeRune(%#04x) = %q want %q", m.r, b1, b)
        }
    }
}

export function test_append_rune(mutable t: &testing::T) {
    for m in utf8map {
        {
            let buf = append_rune(nil, m.r)
            if buf as string != m.str {
                t.common.errorf("AppendRune(nil, %#04x) = %s, want %s", m.r, buf, m.str)
            }
        }
        {
            let buf = append_rune("init" as [byte], m.r)
            if buf as string != "init" + m.str {
                t.common.errorf("AppendRune(init, %#04x) = %s, want %s", m.r, buf, "init" + m.str)
            }
        }
    }
}

export function test_decode_rune(mutable t: &testing::T) {
    for m in utf8map {
        let mutable b = m.str as [byte]
        let (mutable r, mutable size) = decode_rune(b)
        if r != m.r or size != b.length() {
            t.common.errorf("DecodeRune(%q) = %#04x, %d want %#04x, %d", b, r, size, m.r, b.length())
        }
        let mutable s = m.str
        (r, size) = decode_rune_in_string(s)
        if r != m.r or size != b.length() {
            t.common.errorf("DecodeRuneInString(%q) = %#04x, %d want %#04x, %d", s, r, size, m.r, b.length())
        }
        (r, size) = decode_rune(b[0..<b.capacity()])
        if r != m.r or size != b.length() {
            t.common.errorf("DecodeRune(%q) = %#04x, %d want %#04x, %d", b, r, size, m.r, b.length())
        }
        s = m.str + "\x00"
        (r, size) = decode_rune_in_string(s)
        if r != m.r or size != b.length() {
            t.common.errorf("DecodeRuneInString(%q) = %#04x, %d want %#04x, %d", s, r, size, m.r, b.length())
        }
        let mutable wantsize = 1
        if wantsize >= b.length() {
            wantsize = 0
        }
        (r, size) = decode_rune(b[0..<b.length() - 1])
        if r != RUNE_ERROR or size != wantsize {
            t.common.errorf("DecodeRune(%q) = %#04x, %d want %#04x, %d", b[..<b.length() - 1], r, size, RUNE_ERROR, wantsize)
        }
        s = m.str[0..<m.str.length() - 1]
        (r, size) = decode_rune_in_string(s)
        if r != RUNE_ERROR or size != wantsize {
            t.common.errorf("DecodeRuneInString(%q) = %#04x, %d want %#04x, %d", s, r, size, RUNE_ERROR, wantsize)
        }
        if b.length() == 1 {
            b[0] = 0x80
        } else {
            b[b.length() - 1] = 0x7F
        }
        (r, size) = decode_rune(b)
        if r != RUNE_ERROR or size != 1 {
            t.common.errorf("DecodeRune(%q) = %#04x, %d want %#04x, %d", b, r, size, RUNE_ERROR, 1)
        }
        s = b as string
        (r, size) = decode_rune_in_string(s)
        if r != RUNE_ERROR or size != 1 {
            t.common.errorf("DecodeRuneInString(%q) = %#04x, %d want %#04x, %d", s, r, size, RUNE_ERROR, 1)
        }
    }
}

export function test_decode_surrogate_rune(mutable t: &testing::T) {
    for m in surrogate_map {
        let b = m.str as [byte]
        let (mutable r, mutable size) = decode_rune(b)
        if r != RUNE_ERROR or size != 1 {
            t.common.errorf("DecodeRune(%q) = %x, %d want %x, %d", b, r, size, RUNE_ERROR, 1)
        }
        let s = m.str
        (r, size) = decode_rune_in_string(s)
        if r != RUNE_ERROR or size != 1 {
            t.common.errorf("DecodeRuneInString(%q) = %x, %d want %x, %d", b, r, size, RUNE_ERROR, 1)
        }
    }
}

// Check that DecodeRune and DecodeLastRune correspond to
// the equivalent range loop.
export function test_sequencing(t: &testing::T) {
    for ts in test_strings {
        for m in utf8map {
            for s in [ts + m.str, m.str + ts, ts + m.str + ts] {
                test_sequence(t, s)
            }
        }
    }
}

function runtime_rune_count(s: string) -> integer {
    return (s as [character]).length()
}

// Check that a range loop, len([]character(string)) optimization and
// []character conversions visit the same characters.
// Not really a test of this package, but the assumption is used here and
// it's good to verify.
export function test_runtime_conversion(mutable t: &testing::T) {
    for ts in test_strings {
        let count = rune_count_in_string(ts)
        {
            let n = runtime_rune_count(ts)
            if n != count {
                t.common.errorf("%q: len([]rune()) counted %d runes; got %d from RuneCountInString", ts, n, count)
                break
            }
        }
        let runes = ts as [character]
        {
            let n = runes.length()
            if n != count {
                t.common.errorf("%q: []rune() has length %d; got %d from RuneCountInString", ts, n, count)
                break
            }
        }
        let mutable i = 0
        for r in ts {
            if r != runes[i] {
                t.common.errorf("%q[%d]: expected %c (%U); got %c (%U)", ts, i, runes[i], runes[i], r, r)
            }
            i += 1
        }
    }
}

let invalid_sequence_tests = [
    "\xed\xa0\x80\x80", "\xed\xbf\xbf\x80", "\x91\x80\x80\x80", "\xC2\x7F\x80\x80",
    "\xC2\xC0\x80\x80", "\xDF\x7F\x80\x80", "\xDF\xC0\x80\x80", "\xE0\x9F\xBF\x80",
    "\xE0\xA0\x7F\x80", "\xE0\xBF\xC0\x80", "\xE0\xC0\x80\x80", "\xE1\x7F\xBF\x80",
    "\xE1\x80\x7F\x80", "\xE1\xBF\xC0\x80", "\xE1\xC0\x80\x80", "\xED\x7F\xBF\x80",
    "\xED\x80\x7F\x80", "\xED\x9F\xC0\x80", "\xED\xA0\x80\x80", "\xF0\x8F\xBF\xBF",
    "\xF0\x90\x7F\xBF", "\xF0\x90\x80\x7F", "\xF0\xBF\xBF\xC0", "\xF0\xBF\xC0\x80",
    "\xF0\xC0\x80\x80", "\xF1\x7F\xBF\xBF", "\xF1\x80\x7F\xBF", "\xF1\x80\x80\x7F",
    "\xF1\xBF\xBF\xC0", "\xF1\xBF\xC0\x80", "\xF1\xC0\x80\x80", "\xF4\x7F\xBF\xBF",
    "\xF4\x80\x7F\xBF", "\xF4\x80\x80\x7F", "\xF4\x8F\xBF\xC0", "\xF4\x8F\xC0\x80",
    "\xF4\x90\x80\x80"
]

function runtime_decode_rune(s: string) -> character {
    for r in s {
        return r
    }
    return -1
}

export function test_decode_invalid_sequence(mutable t: &testing::T) {
    for s in invalid_sequence_tests {
        let (r1, _) = decode_rune(s as [byte])
        {
            let want = RUNE_ERROR
            if r1 != want {
                t.common.errorf("DecodeRune(%#x) = %#04x, want %#04x", s, r1, want)
                return
            }
        }
        let (r2, _) = decode_rune_in_string(s)
        {
            let want = RUNE_ERROR
            if r2 != want {
                t.common.errorf("DecodeRuneInString(%q) = %#04x, want %#04x", s, r2, want)
                return
            }
        }
        if r1 != r2 {
            t.common.errorf("DecodeRune(%#x) = %#04x mismatch with DecodeRuneInString(%q) = %#04x", s, r1, s, r2)
            return
        }
        let r3 = runtime_decode_rune(s)
        if r2 != r3 {
            t.common.errorf("DecodeRuneInString(%q) = %#04x mismatch with runtime.decoderune(%q) = %#04x", s, r2, s, r3)
            return
        }
    }
}

function test_sequence(mutable t: &testing::T, s: string) {
    struct Info {
        index: integer,
        r: character,
    }
    let mutable index = ([Info])::with_length(s.length())
    let b = s as [byte]
    let mutable si = 0
    let mutable j = 0
    for (i, r) in s {
        if si != i {
            t.common.errorf("Sequence(%q) mismatched index %d, want %d", s, si, i)
            return
        }
        index[j] = Info { index: i, r: r }
        j += 1
        let (r1, size1) = decode_rune(b[i..])
        if r != r1 {
            t.common.errorf("DecodeRune(%q) = %#04x, want %#04x", s[i..], r1, r)
            return
        }
        let (r2, size2) = decode_rune_in_string(s[i..])
        if r != r2 {
            t.common.errorf("DecodeRuneInString(%q) = %#04x, want %#04x", s[i..], r2, r)
            return
        }
        if size1 != size2 {
            t.common.errorf("DecodeRune/DecodeRuneInString(%q) size mismatch %d/%d", s[i..], size1, size2)
            return
        }
        si += size1
    }
    j -= 1
    {
        si = s.length()
        while si > 0 {
            let (r1, size1) = decode_last_rune(b[0..<si])
            let (r2, size2) = decode_last_rune_in_string(s[0..<si])
            if size1 != size2 {
                t.common.errorf("DecodeLastRune/DecodeLastRuneInString(%q, %d) size mismatch %d/%d", s, si, size1, size2)
                return
            }
            if r1 != index[j].r {
                t.common.errorf("DecodeLastRune(%q, %d) = %#04x, want %#04x", s, si, r1, index[j].r)
                return
            }
            if r2 != index[j].r {
                t.common.errorf("DecodeLastRuneInString(%q, %d) = %#04x, want %#04x", s, si, r2, index[j].r)
                return
            }
            si -= size1
            if si != index[j].index {
                t.common.errorf("DecodeLastRune(%q) index mismatch at %d, want %d", s, si, index[j].index)
                return
            }
            j -= 1
        }
    }
    if si != 0 {
        t.common.errorf("DecodeLastRune(%q) finished at %d, not 0", s, si)
    }
}

// Check that negative characters encode as U+FFFD.
export function test_negative_rune(mutable t: &testing::T) {
    let mutable errorbuf = ([byte])::with_length(UTF_MAX)
    errorbuf = errorbuf[0..<encode_rune(errorbuf, RUNE_ERROR)]
    let mutable buf = ([byte])::with_length(UTF_MAX)
    buf = buf[0..<encode_rune(buf, -1)]
    if not bytes::equal(buf, errorbuf) {
        t.common.errorf("incorrect encoding [% x] for -1; expected [% x]", buf, errorbuf)
    }
}

export struct RuneCountTest {
    in: string,
    out: integer,
}

let runecounttests: [RuneCountTest] = [
    RuneCountTest { in: "abcd", out: 4 }, RuneCountTest { in: "☺☻☹", out: 3 },
    RuneCountTest { in: "1,2,3,4", out: 7 }, RuneCountTest { in: "\xe2\x00", out: 2 },
    RuneCountTest { in: "\xe2\x80", out: 2 }, RuneCountTest { in: "a\xe2\x80", out: 3 }
]

export function test_rune_count(mutable t: &testing::T) {
    for tt in runecounttests {
        {
            let out = rune_count_in_string(tt.in)
            if out != tt.out {
                t.common.errorf("RuneCountInString(%q) = %d, want %d", tt.in, out, tt.out)
            }
        }
        {
            let out = rune_count(tt.in as [byte])
            if out != tt.out {
                t.common.errorf("RuneCount(%q) = %d, want %d", tt.in, out, tt.out)
            }
        }
    }
}

export function test_rune_count_non_ascii_allocation(mutable t: &testing::T) {
    {
        let n = testing::allocs_per_run(10, function() {
            let s = "日本語日本語日本語日" as [byte]
            _ = rune_count(s)
        })
        if n > 0 {
            t.common.errorf("unexpected RuneCount allocation, got %v, want 0", n)
        }
    }
}

export struct RuneLenTest {
    r: character,
    size: integer,
}

let runelentests: [RuneLenTest] = [
    RuneLenTest { r: 0, size: 1 }, RuneLenTest { r: 'e', size: 1 },
    RuneLenTest { r: 'é', size: 2 }, RuneLenTest { r: '☺', size: 3 },
    RuneLenTest { r: RUNE_ERROR, size: 3 }, RuneLenTest { r: MAX_RUNE, size: 4 },
    RuneLenTest { r: 0xD800, size: -1 }, RuneLenTest { r: 0xDFFF, size: -1 },
    RuneLenTest { r: MAX_RUNE + 1, size: -1 }, RuneLenTest { r: -1, size: -1 }
]

export function test_rune_len(mutable t: &testing::T) {
    for tt in runelentests {
        {
            let size = rune_len(tt.r)
            if size != tt.size {
                t.common.errorf("RuneLen(%#U) = %d, want %d", tt.r, size, tt.size)
            }
        }
    }
}

export struct ValidTest {
    in: string,
    out: boolean,
}

let mutable valid_tests: [ValidTest] = [
    ValidTest { in: "", out: true }, ValidTest { in: "a", out: true },
    ValidTest { in: "abc", out: true }, ValidTest { in: "Ж", out: true },
    ValidTest { in: "ЖЖ", out: true }, ValidTest { in: "брэд-ЛГТМ", out: true },
    ValidTest { in: "☺☻☹", out: true }, ValidTest { in: "aa\xe2", out: false },
    ValidTest { in: [66, 250] as string, out: false },
    ValidTest { in: [66, 250, 67] as string, out: false },
    ValidTest { in: "a\uFFFDb", out: true },
    ValidTest { in: "\xF4\x8F\xBF\xBF" as string, out: true },
    ValidTest { in: "\xF4\x90\x80\x80" as string, out: false },
    ValidTest { in: "\xF7\xBF\xBF\xBF" as string, out: false },
    ValidTest { in: "\xFB\xBF\xBF\xBF\xBF" as string, out: false },
    ValidTest { in: "\xc0\x80" as string, out: false },
    ValidTest { in: "\xed\xa0\x80" as string, out: false },
    ValidTest { in: "\xed\xbf\xbf" as string, out: false }
]

function init() {
    for i in 0..<100 {
        valid_tests = valid_tests.appending(ValidTest { in: strings::repeat("a", i), out: true })
        valid_tests = valid_tests.appending(ValidTest { in: strings::repeat("a", i) + "Ж", out: true })
        valid_tests = valid_tests.appending(ValidTest { in: strings::repeat("a", i) + "\xe2", out: false })
        valid_tests = valid_tests.appending(ValidTest { in: strings::repeat("a", i) + "Ж" + strings::repeat("b", i), out: true })
        valid_tests = valid_tests.appending(ValidTest { in: strings::repeat("a", i) + "\xe2" + strings::repeat("b", i), out: false })
    }
}

export function test_valid(mutable t: &testing::T) {
    for tt in valid_tests {
        if valid(tt.in as [byte]) != tt.out {
            t.common.errorf("Valid(%q) = %v; want %v", tt.in, not tt.out, tt.out)
        }
        if valid_string(tt.in) != tt.out {
            t.common.errorf("ValidString(%q) = %v; want %v", tt.in, not tt.out, tt.out)
        }
    }
}

export struct ValidRuneTest {
    r: character,
    ok: boolean,
}

let validrunetests: [ValidRuneTest] = [
    ValidRuneTest { r: 0, ok: true }, ValidRuneTest { r: 'e', ok: true },
    ValidRuneTest { r: 'é', ok: true }, ValidRuneTest { r: '☺', ok: true },
    ValidRuneTest { r: RUNE_ERROR, ok: true }, ValidRuneTest { r: MAX_RUNE, ok: true },
    ValidRuneTest { r: 0xD7FF, ok: true }, ValidRuneTest { r: 0xD800, ok: false },
    ValidRuneTest { r: 0xDFFF, ok: false }, ValidRuneTest { r: 0xE000, ok: true },
    ValidRuneTest { r: MAX_RUNE + 1, ok: false }, ValidRuneTest { r: -1, ok: false }
]

export function test_valid_rune(mutable t: &testing::T) {
    for tt in validrunetests {
        {
            let ok = valid_rune(tt.r)
            if ok != tt.ok {
                t.common.errorf("ValidRune(%#U) = %t, want %t", tt.r, ok, tt.ok)
            }
        }
    }
}

export function benchmark_rune_count_ten_ascii_chars(b: &testing::B) {
    let s = "0123456789" as [byte]
    {
        let mutable i = 0
        while i < b.n {
            rune_count(s)
            i += 1
        }
    }
}

export function benchmark_rune_count_ten_japanese_chars(b: &testing::B) {
    let s = "日本語日本語日本語日" as [byte]
    {
        let mutable i = 0
        while i < b.n {
            rune_count(s)
            i += 1
        }
    }
}

export function benchmark_rune_count_in_string_ten_ascii_chars(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            rune_count_in_string("0123456789")
            i += 1
        }
    }
}

export function benchmark_rune_count_in_string_ten_japanese_chars(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            rune_count_in_string("日本語日本語日本語日")
            i += 1
        }
    }
}

let ascii100000 = strings::repeat("0123456789", 10000)

export function benchmark_valid_ten_ascii_chars(b: &testing::B) {
    let s = "0123456789" as [byte]
    {
        let mutable i = 0
        while i < b.n {
            valid(s)
            i += 1
        }
    }
}

export function benchmark_valid100_kascii_chars(b: &testing::B) {
    let s = ascii100000 as [byte]
    {
        let mutable i = 0
        while i < b.n {
            valid(s)
            i += 1
        }
    }
}

export function benchmark_valid_ten_japanese_chars(b: &testing::B) {
    let s = "日本語日本語日本語日" as [byte]
    {
        let mutable i = 0
        while i < b.n {
            valid(s)
            i += 1
        }
    }
}

export function benchmark_valid_long_mostly_ascii(b: &testing::B) {
    let long_mostly_ascii = long_string_mostly_ascii as [byte]
    {
        let mutable i = 0
        while i < b.n {
            valid(long_mostly_ascii)
            i += 1
        }
    }
}

export function benchmark_valid_long_japanese(b: &testing::B) {
    let long_japanese = long_string_japanese as [byte]
    {
        let mutable i = 0
        while i < b.n {
            valid(long_japanese)
            i += 1
        }
    }
}

export function benchmark_valid_string_ten_ascii_chars(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            valid_string("0123456789")
            i += 1
        }
    }
}

export function benchmark_valid_string100_kascii_chars(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            valid_string(ascii100000)
            i += 1
        }
    }
}

export function benchmark_valid_string_ten_japanese_chars(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            valid_string("日本語日本語日本語日")
            i += 1
        }
    }
}

export function benchmark_valid_string_long_mostly_ascii(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            valid_string(long_string_mostly_ascii)
            i += 1
        }
    }
}

export function benchmark_valid_string_long_japanese(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            valid_string(long_string_japanese)
            i += 1
        }
    }
}

let mutable long_string_mostly_ascii: string = ""

let mutable long_string_japanese: string = ""

function init() {
    const JAPANESE = "日本語日本語日本語日"
    let mutable b = strings::Builder {}
    {
        let mutable i = 0
        while b.len() < 100_000 {
            if i % 100 == 0 {
                b.write_string(JAPANESE)
            } else {
                b.write_string("0123456789")
            }
            i += 1
        }
    }
    long_string_mostly_ascii = b.string()
    long_string_japanese = strings::repeat(JAPANESE, 100_000 / JAPANESE.length())
}

export function benchmark_encode_ascii_rune(b: &testing::B) {
    let buf = ([byte])::with_length(UTF_MAX)
    {
        let mutable i = 0
        while i < b.n {
            encode_rune(buf, 'a')
            i += 1
        }
    }
}

export function benchmark_encode_spanish_rune(b: &testing::B) {
    let buf = ([byte])::with_length(UTF_MAX)
    {
        let mutable i = 0
        while i < b.n {
            encode_rune(buf, 'Ñ')
            i += 1
        }
    }
}

export function benchmark_encode_japanese_rune(b: &testing::B) {
    let buf = ([byte])::with_length(UTF_MAX)
    {
        let mutable i = 0
        while i < b.n {
            encode_rune(buf, '本')
            i += 1
        }
    }
}

export function benchmark_encode_max_rune(b: &testing::B) {
    let buf = ([byte])::with_length(UTF_MAX)
    {
        let mutable i = 0
        while i < b.n {
            encode_rune(buf, MAX_RUNE)
            i += 1
        }
    }
}

export function benchmark_encode_invalid_rune_max_plus_one(b: &testing::B) {
    let buf = ([byte])::with_length(UTF_MAX)
    {
        let mutable i = 0
        while i < b.n {
            encode_rune(buf, MAX_RUNE + 1)
            i += 1
        }
    }
}

export function benchmark_encode_invalid_rune_surrogate(b: &testing::B) {
    let buf = ([byte])::with_length(UTF_MAX)
    {
        let mutable i = 0
        while i < b.n {
            encode_rune(buf, 0xD800)
            i += 1
        }
    }
}

export function benchmark_encode_invalid_rune_negative(b: &testing::B) {
    let buf = ([byte])::with_length(UTF_MAX)
    {
        let mutable i = 0
        while i < b.n {
            encode_rune(buf, -1)
            i += 1
        }
    }
}

export function benchmark_append_ascii_rune(b: &testing::B) {
    let buf = ([byte])::with_length(UTF_MAX)
    {
        let mutable i = 0
        while i < b.n {
            append_rune(buf[..<0], 'a')
            i += 1
        }
    }
}

export function benchmark_append_spanish_rune(b: &testing::B) {
    let buf = ([byte])::with_length(UTF_MAX)
    {
        let mutable i = 0
        while i < b.n {
            append_rune(buf[..<0], 'Ñ')
            i += 1
        }
    }
}

export function benchmark_append_japanese_rune(b: &testing::B) {
    let buf = ([byte])::with_length(UTF_MAX)
    {
        let mutable i = 0
        while i < b.n {
            append_rune(buf[..<0], '本')
            i += 1
        }
    }
}

export function benchmark_append_max_rune(b: &testing::B) {
    let buf = ([byte])::with_length(UTF_MAX)
    {
        let mutable i = 0
        while i < b.n {
            append_rune(buf[..<0], MAX_RUNE)
            i += 1
        }
    }
}

export function benchmark_append_invalid_rune_max_plus_one(b: &testing::B) {
    let buf = ([byte])::with_length(UTF_MAX)
    {
        let mutable i = 0
        while i < b.n {
            append_rune(buf[..<0], MAX_RUNE + 1)
            i += 1
        }
    }
}

export function benchmark_append_invalid_rune_surrogate(b: &testing::B) {
    let buf = ([byte])::with_length(UTF_MAX)
    {
        let mutable i = 0
        while i < b.n {
            append_rune(buf[..<0], 0xD800)
            i += 1
        }
    }
}

export function benchmark_append_invalid_rune_negative(b: &testing::B) {
    let buf = ([byte])::with_length(UTF_MAX)
    {
        let mutable i = 0
        while i < b.n {
            append_rune(buf[..<0], -1)
            i += 1
        }
    }
}

export function benchmark_decode_ascii_rune(b: &testing::B) {
    let a: [byte] = ['a']
    for _ in 0..<b.n {
        (rune_sink, size_sink) = decode_rune(a)
    }
}

export function benchmark_decode_japanese_rune(b: &testing::B) {
    let nihon = "本" as [byte]
    for _ in 0..<b.n {
        (rune_sink, size_sink) = decode_rune(nihon)
    }
}

export function benchmark_decode_ascii_rune_in_string(b: &testing::B) {
    let a = "a"
    for _ in 0..<b.n {
        (rune_sink, size_sink) = decode_rune_in_string(a)
    }
}

export function benchmark_decode_japanese_rune_in_string(b: &testing::B) {
    let nihon = "本"
    for _ in 0..<b.n {
        (rune_sink, size_sink) = decode_rune_in_string(nihon)
    }
}

let mutable rune_sink: character = '\0'

let mutable size_sink: integer = 0

// bool_sink is used to reference the return value of benchmarked
// functions to avoid dead code elimination.
let mutable bool_sink: boolean = false

export function benchmark_full_rune(mutable b: &testing::B) {
    let benchmarks: [struct { name: string, data: [byte] }] = [struct { name: string, data: [byte] } { name: "ASCII", data: "a" as [byte] }, struct { name: string, data: [byte] } { name: "Incomplete", data: "\xf0\x90\x80" as [byte] }, struct { name: string, data: [byte] } { name: "Japanese", data: "本" as [byte] }]
    for bm in benchmarks {
        b.run(bm.name, function(b: &testing::B) {
            {
                let mutable i = 0
                while i < b.n {
                    bool_sink = full_rune(bm.data)
                    i += 1
                }
            }
        })
    }
}
