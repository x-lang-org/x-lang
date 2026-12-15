// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/bytes/bytes_test.x
module bytes_test

import bytes as .
import fmt
import internal.asan
import internal.testenv
import iter
import math
import math.rand
import slices
import strings
import testing
import unicode
import unicode.utf8
import unsafe
import bytes as bytes_pkg

function slice_of_string(s: [[byte]]) -> [string] {
    let mutable result = ([string])::with_length(s.length())
    for (i, v) in s {
        result[i] = v as string
    }
    return result
}

function collect(mutable t: &testing::T, seq: iter::Seq<[byte]>) -> [[byte]] {
    let out = slices::collect(seq)
    let out1 = slices::collect(seq)
    if not slices::equal(slice_of_string(out), slice_of_string(out1)) {
        t.fatalf("inconsistent seq:\n%s\n%s", out, out1)
    }
    return out
}

export struct LinesTest {
    a: string,
    b: [string],
}

let lines_tests: [LinesTest] = [
    LinesTest { a: "abc\nabc\n", b: ["abc\n", "abc\n"] },
    LinesTest { a: "abc\r\nabc", b: ["abc\r\n", "abc"] },
    LinesTest { a: "abc\r\n", b: ["abc\r\n"] }, LinesTest { a: "\nabc", b: ["\n", "abc"] },
    LinesTest { a: "\nabc\n\n", b: ["\n", "abc\n", "\n"] }
]

export function test_lines(mutable t: &testing::T) {
    for s in lines_tests {
        let result = slice_of_string(slices::collect(lines(s.a as [byte])))
        if not slices::equal(result, s.b) {
            t.errorf("slices.Collect(Lines(%q)) = %q; want %q", s.a, result, s.b)
        }
    }
}

let abcd = "abcd"

let faces = "☺☻☹"

let commas = "1,2,3,4"

let dots = "1....2....3....4"

export struct BinOpTest {
    a: string,
    b: string,
    i: integer,
}

export function test_equal(mutable t: &testing::T) {
    let allocs = testing::allocs_per_run(10, function() {
        for tt in compare_tests {
            let eql = equal(tt.a, tt.b)
            if eql != (tt.i == 0) {
                t.errorf("Equal(%q, %q) = %v", tt.a, tt.b, eql)
            }
        }
    })
    if allocs > 0 {
        t.errorf("Equal allocated %v times", allocs)
    }
}

export function test_equal_exhaustive(mutable t: &testing::T) {
    let mutable size = 128
    if testing::short() {
        size = 32
    }
    let mutable a = ([byte])::with_length(size)
    let b = ([byte])::with_length(size)
    let mutable b_init = ([byte])::with_length(size)
    {
        let mutable i = 0
        while i < size {
            a[i] = (17 * i) as byte
            b_init[i] = (23 * i + 100) as byte
            i += 1
        }
    }
    {
        let mutable len = 0
        while len <= size {
            {
                let mutable x = 0
                while x <= size - len {
                    {
                        let mutable y = 0
                        while y <= size - len {
                            b.copy_from(b_init)
                            b[y..<y + len].copy_from(a[x..<x + len])
                            if not equal(a[x..<x + len], b[y..<y + len]) or not equal(b[y..<y + len], a[x..<x + len]) {
                                t.errorf("Equal(%d, %d, %d) = false", len, x, y)
                            }
                            y += 1
                        }
                    }
                    x += 1
                }
            }
            len += 1
        }
    }
}

// make sure Equal returns false for minimally different strings. The data
// is all zeros except for a single one in one location.
export function test_not_equal(mutable t: &testing::T) {
    let mutable size = 128
    if testing::short() {
        size = 32
    }
    let mutable a = ([byte])::with_length(size)
    let b = ([byte])::with_length(size)
    {
        let mutable len = 0
        while len <= size {
            {
                let mutable x = 0
                while x <= size - len {
                    {
                        let mutable y = 0
                        while y <= size - len {
                            {
                                let mutable diffpos = x
                                while diffpos < x + len {
                                    a[diffpos] = 1
                                    if equal(a[x..<x + len], b[y..<y + len]) or equal(b[y..<y + len], a[x..<x + len]) {
                                        t.errorf("NotEqual(%d, %d, %d, %d) = true", len, x, y, diffpos)
                                    }
                                    a[diffpos] = 0
                                    diffpos += 1
                                }
                            }
                            y += 1
                        }
                    }
                    x += 1
                }
            }
            len += 1
        }
    }
}

let index_tests: [BinOpTest] = [
    BinOpTest { a: "", b: "", i: 0 }, BinOpTest { a: "", b: "a", i: -1 },
    BinOpTest { a: "", b: "foo", i: -1 }, BinOpTest { a: "fo", b: "foo", i: -1 },
    BinOpTest { a: "foo", b: "baz", i: -1 }, BinOpTest { a: "foo", b: "foo", i: 0 },
    BinOpTest { a: "oofofoofooo", b: "f", i: 2 },
    BinOpTest { a: "oofofoofooo", b: "foo", i: 4 },
    BinOpTest { a: "barfoobarfoo", b: "foo", i: 3 }, BinOpTest { a: "foo", b: "", i: 0 },
    BinOpTest { a: "foo", b: "o", i: 1 }, BinOpTest { a: "abcABCabc", b: "A", i: 3 },
    BinOpTest { a: "", b: "a", i: -1 }, BinOpTest { a: "x", b: "a", i: -1 },
    BinOpTest { a: "x", b: "x", i: 0 }, BinOpTest { a: "abc", b: "a", i: 0 },
    BinOpTest { a: "abc", b: "b", i: 1 }, BinOpTest { a: "abc", b: "c", i: 2 },
    BinOpTest { a: "abc", b: "x", i: -1 },
    BinOpTest { a: "barfoobarfooyyyzzzyyyzzzyyyzzzyyyxxxzzzyyy", b: "x", i: 33 },
    BinOpTest { a: "fofofofooofoboo", b: "oo", i: 7 },
    BinOpTest { a: "fofofofofofoboo", b: "ob", i: 11 },
    BinOpTest { a: "fofofofofofoboo", b: "boo", i: 12 },
    BinOpTest { a: "fofofofofofoboo", b: "oboo", i: 11 },
    BinOpTest { a: "fofofofofoooboo", b: "fooo", i: 8 },
    BinOpTest { a: "fofofofofofoboo", b: "foboo", i: 10 },
    BinOpTest { a: "fofofofofofoboo", b: "fofob", i: 8 },
    BinOpTest { a: "fofofofofofofoffofoobarfoo", b: "foffof", i: 12 },
    BinOpTest { a: "fofofofofoofofoffofoobarfoo", b: "foffof", i: 13 },
    BinOpTest { a: "fofofofofofofoffofoobarfoo", b: "foffofo", i: 12 },
    BinOpTest { a: "fofofofofoofofoffofoobarfoo", b: "foffofo", i: 13 },
    BinOpTest { a: "fofofofofoofofoffofoobarfoo", b: "foffofoo", i: 13 },
    BinOpTest { a: "fofofofofofofoffofoobarfoo", b: "foffofoo", i: 12 },
    BinOpTest { a: "fofofofofoofofoffofoobarfoo", b: "foffofoob", i: 13 },
    BinOpTest { a: "fofofofofofofoffofoobarfoo", b: "foffofoob", i: 12 },
    BinOpTest { a: "fofofofofoofofoffofoobarfoo", b: "foffofooba", i: 13 },
    BinOpTest { a: "fofofofofofofoffofoobarfoo", b: "foffofooba", i: 12 },
    BinOpTest { a: "fofofofofoofofoffofoobarfoo", b: "foffofoobar", i: 13 },
    BinOpTest { a: "fofofofofofofoffofoobarfoo", b: "foffofoobar", i: 12 },
    BinOpTest { a: "fofofofofoofofoffofoobarfoo", b: "foffofoobarf", i: 13 },
    BinOpTest { a: "fofofofofofofoffofoobarfoo", b: "foffofoobarf", i: 12 },
    BinOpTest { a: "fofofofofoofofoffofoobarfoo", b: "foffofoobarfo", i: 13 },
    BinOpTest { a: "fofofofofofofoffofoobarfoo", b: "foffofoobarfo", i: 12 },
    BinOpTest { a: "fofofofofoofofoffofoobarfoo", b: "foffofoobarfoo", i: 13 },
    BinOpTest { a: "fofofofofofofoffofoobarfoo", b: "foffofoobarfoo", i: 12 },
    BinOpTest { a: "fofofofofoofofoffofoobarfoo", b: "ofoffofoobarfoo", i: 12 },
    BinOpTest { a: "fofofofofofofoffofoobarfoo", b: "ofoffofoobarfoo", i: 11 },
    BinOpTest { a: "fofofofofoofofoffofoobarfoo", b: "fofoffofoobarfoo", i: 11 },
    BinOpTest { a: "fofofofofofofoffofoobarfoo", b: "fofoffofoobarfoo", i: 10 },
    BinOpTest { a: "fofofofofoofofoffofoobarfoo", b: "foobars", i: -1 },
    BinOpTest { a: "foofyfoobarfoobar", b: "y", i: 4 },
    BinOpTest { a: "oooooooooooooooooooooo", b: "r", i: -1 },
    BinOpTest { a: "oxoxoxoxoxoxoxoxoxoxoxoy", b: "oy", i: 22 },
    BinOpTest { a: "oxoxoxoxoxoxoxoxoxoxoxox", b: "oy", i: -1 },
    BinOpTest { a: "000000000000000000000000000000000000000000000000000000000000000000000001", b: "0000000000000000000000000000000000000000000000000000000000000000001", i: 5 },
    BinOpTest { a: "oxoxoxoxoxoxoxoxoxoxox☺", b: "☺", i: 22 },
    BinOpTest { a: "xx0123456789012345678901234567890123456789012345678901234567890120123456789012345678901234567890123456xxx\xed\x9f\xc0", b: "\xed\x9f\xc0", i: 105 }
]

let last_index_tests: [BinOpTest] = [
    BinOpTest { a: "", b: "", i: 0 }, BinOpTest { a: "", b: "a", i: -1 },
    BinOpTest { a: "", b: "foo", i: -1 }, BinOpTest { a: "fo", b: "foo", i: -1 },
    BinOpTest { a: "foo", b: "foo", i: 0 }, BinOpTest { a: "foo", b: "f", i: 0 },
    BinOpTest { a: "oofofoofooo", b: "f", i: 7 },
    BinOpTest { a: "oofofoofooo", b: "foo", i: 7 },
    BinOpTest { a: "barfoobarfoo", b: "foo", i: 9 }, BinOpTest { a: "foo", b: "", i: 3 },
    BinOpTest { a: "foo", b: "o", i: 2 }, BinOpTest { a: "abcABCabc", b: "A", i: 3 },
    BinOpTest { a: "abcABCabc", b: "a", i: 6 }
]

let index_any_tests: [BinOpTest] = [
    BinOpTest { a: "", b: "", i: -1 }, BinOpTest { a: "", b: "a", i: -1 },
    BinOpTest { a: "", b: "abc", i: -1 }, BinOpTest { a: "a", b: "", i: -1 },
    BinOpTest { a: "a", b: "a", i: 0 }, BinOpTest { a: "\x80", b: "\xffb", i: 0 },
    BinOpTest { a: "aaa", b: "a", i: 0 }, BinOpTest { a: "abc", b: "xyz", i: -1 },
    BinOpTest { a: "abc", b: "xcz", i: 2 }, BinOpTest { a: "ab☺c", b: "x☺yz", i: 2 },
    BinOpTest { a: "a☺b☻c☹d", b: "cx", i: "a☺b☻".length() },
    BinOpTest { a: "a☺b☻c☹d", b: "uvw☻xyz", i: "a☺b".length() },
    BinOpTest { a: "aRegExp*", b: ".(|)*+?^$[]", i: 7 },
    BinOpTest { a: dots + dots + dots, b: " ", i: -1 },
    BinOpTest { a: "012abcba210", b: "\xffb", i: 4 },
    BinOpTest { a: "012\x80bcb\x80210", b: "\xffb", i: 3 },
    BinOpTest { a: "0123456\xcf\x80abc", b: "\xcfb\x80", i: 10 }
]

let last_index_any_tests: [BinOpTest] = [
    BinOpTest { a: "", b: "", i: -1 }, BinOpTest { a: "", b: "a", i: -1 },
    BinOpTest { a: "", b: "abc", i: -1 }, BinOpTest { a: "a", b: "", i: -1 },
    BinOpTest { a: "a", b: "a", i: 0 }, BinOpTest { a: "\x80", b: "\xffb", i: 0 },
    BinOpTest { a: "aaa", b: "a", i: 2 }, BinOpTest { a: "abc", b: "xyz", i: -1 },
    BinOpTest { a: "abc", b: "ab", i: 1 }, BinOpTest { a: "ab☺c", b: "x☺yz", i: 2 },
    BinOpTest { a: "a☺b☻c☹d", b: "cx", i: "a☺b☻".length() },
    BinOpTest { a: "a☺b☻c☹d", b: "uvw☻xyz", i: "a☺b".length() },
    BinOpTest { a: "a.RegExp*", b: ".(|)*+?^$[]", i: 8 },
    BinOpTest { a: dots + dots + dots, b: " ", i: -1 },
    BinOpTest { a: "012abcba210", b: "\xffb", i: 6 },
    BinOpTest { a: "012\x80bcb\x80210", b: "\xffb", i: 7 },
    BinOpTest { a: "0123456\xcf\x80abc", b: "\xcfb\x80", i: 10 }
]

// Execute f on each test case.  funcName should be the name of f; it's used
// in failure reports.
function run_index_tests(mutable t: &testing::T, f: ([byte], [byte]) -> integer, func_name: string, test_cases: [BinOpTest]) {
    for test in test_cases {
        let a = test.a as [byte]
        let b = test.b as [byte]
        let actual = f(a, b)
        if actual != test.i {
            t.errorf("%s(%q,%q) = %v; want %v", func_name, a, b, actual, test.i)
        }
    }
    let alloc_tests: [struct { a: [byte], b: [byte], i: integer }] = [struct { a: [byte], b: [byte], i: integer } { a: "000000000000000000000000000000000000000000000000000000000000000000000001" as [byte], b: "0000000000000000000000000000000000000000000000000000000000000000001" as [byte], i: 5 }, struct { a: [byte], b: [byte], i: integer } { a: "000000000000000000000000000000000000000000000000000000000000000010000" as [byte], b: "00000000000000000000000000000000000000000000000000000000000001" as [byte], i: 3 }]
    let allocs = testing::allocs_per_run(100, function() {
        {
            let i = index(alloc_tests[1].a, alloc_tests[1].b)
            if i != alloc_tests[1].i {
                t.errorf("Index([]byte(%q), []byte(%q)) = %v; want %v", alloc_tests[1].a, alloc_tests[1].b, i, alloc_tests[1].i)
            }
        }
        {
            let i = last_index(alloc_tests[0].a, alloc_tests[0].b)
            if i != alloc_tests[0].i {
                t.errorf("LastIndex([]byte(%q), []byte(%q)) = %v; want %v", alloc_tests[0].a, alloc_tests[0].b, i, alloc_tests[0].i)
            }
        }
    })
    if allocs != 0 {
        t.errorf("expected no allocations, got %f", allocs)
    }
}

function run_index_any_tests(mutable t: &testing::T, f: ([byte], string) -> integer, func_name: string, test_cases: [BinOpTest]) {
    for test in test_cases {
        let a = test.a as [byte]
        let actual = f(a, test.b)
        if actual != test.i {
            t.errorf("%s(%q,%q) = %v; want %v", func_name, a, test.b, actual, test.i)
        }
    }
}

export function test_index(t: &testing::T) {
    run_index_tests(t, index, "Index", index_tests)
}

export function test_last_index(t: &testing::T) {
    run_index_tests(t, last_index, "LastIndex", last_index_tests)
}

export function test_index_any(t: &testing::T) {
    run_index_any_tests(t, index_any, "IndexAny", index_any_tests)
}

export function test_last_index_any(t: &testing::T) {
    run_index_any_tests(t, last_index_any, "LastIndexAny", last_index_any_tests)
}

export function test_index_byte(mutable t: &testing::T) {
    for tt in index_tests {
        if tt.b.length() != 1 {
            continue
        }
        let a = tt.a as [byte]
        let b = tt.b[0]
        let pos = index_byte(a, b)
        if pos != tt.i {
            t.errorf("IndexByte(%q, '%c') = %v", tt.a, b, pos)
        }
    }
}

export function test_last_index_byte(mutable t: &testing::T) {
    let test_cases: [BinOpTest] = [
        BinOpTest { a: "", b: "q", i: -1 }, BinOpTest { a: "abcdef", b: "q", i: -1 },
        BinOpTest { a: "abcdefabcdef", b: "a", i: "abcdef".length() },
        BinOpTest { a: "abcdefabcdef", b: "f", i: "abcdefabcde".length() },
        BinOpTest { a: "zabcdefabcdef", b: "z", i: 0 },
        BinOpTest { a: "a☺b☻c☹d", b: "b", i: "a☺".length() }
    ]
    for test in test_cases {
        let actual = last_index_byte(test.a as [byte], test.b[0])
        if actual != test.i {
            t.errorf("LastIndexByte(%q,%c) = %v; want %v", test.a, test.b[0], actual, test.i)
        }
    }
}

// test a larger buffer with different sizes and alignments
export function test_index_byte_big(mutable t: &testing::T) {
    let mutable n = 1024
    if testing::short() {
        n = 128
    }
    let b = ([byte])::with_length(n)
    {
        let mutable i = 0
        while i < n {
            let mutable b1 = b[i..]
            {
                let mutable j = 0
                while j < b1.length() {
                    b1[j] = 'x'
                    let mutable pos = index_byte(b1, 'x')
                    if pos != j {
                        t.errorf("IndexByte(%q, 'x') = %v", b1, pos)
                    }
                    b1[j] = 0
                    pos = index_byte(b1, 'x')
                    if pos != -1 {
                        t.errorf("IndexByte(%q, 'x') = %v", b1, pos)
                    }
                    j += 1
                }
            }
            b1 = b[..<i]
            {
                let mutable j = 0
                while j < b1.length() {
                    b1[j] = 'x'
                    let mutable pos = index_byte(b1, 'x')
                    if pos != j {
                        t.errorf("IndexByte(%q, 'x') = %v", b1, pos)
                    }
                    b1[j] = 0
                    pos = index_byte(b1, 'x')
                    if pos != -1 {
                        t.errorf("IndexByte(%q, 'x') = %v", b1, pos)
                    }
                    j += 1
                }
            }
            b1 = b[i / 2..<n - (i + 1) / 2]
            {
                let mutable j = 0
                while j < b1.length() {
                    b1[j] = 'x'
                    let mutable pos = index_byte(b1, 'x')
                    if pos != j {
                        t.errorf("IndexByte(%q, 'x') = %v", b1, pos)
                    }
                    b1[j] = 0
                    pos = index_byte(b1, 'x')
                    if pos != -1 {
                        t.errorf("IndexByte(%q, 'x') = %v", b1, pos)
                    }
                    j += 1
                }
            }
            i += 1
        }
    }
}

// test a small index across all page offsets
export function test_index_byte_small(mutable t: &testing::T) {
    let mutable b = ([byte])::with_length(5015)
    {
        let mutable i = 0
        while i <= b.length() - 15 {
            {
                let mutable j = 0
                while j < 15 {
                    b[i + j] = (100 + j) as byte
                    j += 1
                }
            }
            {
                let mutable j = 0
                while j < 15 {
                    let p = index_byte(b[i..<i + 15], (100 + j) as byte)
                    if p != j {
                        t.errorf("IndexByte(%q, %d) = %d", b[i..<i + 15], 100 + j, p)
                    }
                    j += 1
                }
            }
            {
                let mutable j = 0
                while j < 15 {
                    b[i + j] = 0
                    j += 1
                }
            }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i <= b.length() - 15 {
            {
                let mutable j = 0
                while j < 15 {
                    b[i + j] = 1
                    j += 1
                }
            }
            {
                let mutable j = 0
                while j < 15 {
                    let p = index_byte(b[i..<i + 15], 0 as byte)
                    if p != -1 {
                        t.errorf("IndexByte(%q, %d) = %d", b[i..<i + 15], 0, p)
                    }
                    j += 1
                }
            }
            {
                let mutable j = 0
                while j < 15 {
                    b[i + j] = 0
                    j += 1
                }
            }
            i += 1
        }
    }
}

export function test_index_rune(mutable t: &testing::T) {
    let tests: [struct { in: string, rune: character, want: integer }] = [
        struct { in: string, rune: int32, want: integer } { in: "", rune: 'a', want: -1 },
        struct { in: string, rune: int32, want: integer } { in: "", rune: '☺', want: -1 },
        struct { in: string, rune: int32, want: integer } { in: "foo", rune: '☹', want: -1 },
        struct { in: string, rune: int32, want: integer } { in: "foo", rune: 'o', want: 1 },
        struct { in: string, rune: int32, want: integer } { in: "foo☺bar", rune: '☺', want: 3 },
        struct { in: string, rune: int32, want: integer } { in: "foo☺☻☹bar", rune: '☹', want: 9 },
        struct { in: string, rune: int32, want: integer } { in: "a A x", rune: 'A', want: 2 },
        struct { in: string, rune: int32, want: integer } { in: "some_text=some_value", rune: '=', want: 9 },
        struct { in: string, rune: int32, want: integer } { in: "☺a", rune: 'a', want: 3 },
        struct { in: string, rune: int32, want: integer } { in: "a☻☺b", rune: '☺', want: 4 },
        struct { in: string, rune: int32, want: integer } { in: "𠀳𠀗𠀾𠁄𠀧𠁆𠁂𠀫𠀖𠀪𠀲𠀴𠁀𠀨𠀿", rune: '𠀿', want: 56 },
        struct { in: string, rune: int32, want: integer } { in: "ӆ", rune: 'ӆ', want: 0 },
        struct { in: string, rune: int32, want: integer } { in: "a", rune: 'ӆ', want: -1 },
        struct { in: string, rune: int32, want: integer } { in: "  ӆ", rune: 'ӆ', want: 2 },
        struct { in: string, rune: int32, want: integer } { in: "  a", rune: 'ӆ', want: -1 },
        struct { in: string, rune: int32, want: integer } { in: strings::repeat("ц", 64) + "ӆ", rune: 'ӆ', want: 128 },
        struct { in: string, rune: int32, want: integer } { in: strings::repeat("ц", 64), rune: 'ӆ', want: -1 },
        struct { in: string, rune: int32, want: integer } { in: "Ꚁ", rune: 'Ꚁ', want: 0 },
        struct { in: string, rune: int32, want: integer } { in: "a", rune: 'Ꚁ', want: -1 },
        struct { in: string, rune: int32, want: integer } { in: "  Ꚁ", rune: 'Ꚁ', want: 2 },
        struct { in: string, rune: int32, want: integer } { in: "  a", rune: 'Ꚁ', want: -1 },
        struct { in: string, rune: int32, want: integer } { in: strings::repeat("Ꙁ", 64) + "Ꚁ", rune: 'Ꚁ', want: 192 },
        struct { in: string, rune: int32, want: integer } { in: strings::repeat("Ꙁ", 64) + "Ꚁ", rune: '䚀', want: -1 },
        struct { in: string, rune: int32, want: integer } { in: "𡌀", rune: '𡌀', want: 0 },
        struct { in: string, rune: int32, want: integer } { in: "a", rune: '𡌀', want: -1 },
        struct { in: string, rune: int32, want: integer } { in: "  𡌀", rune: '𡌀', want: 2 },
        struct { in: string, rune: int32, want: integer } { in: "  a", rune: '𡌀', want: -1 },
        struct { in: string, rune: int32, want: integer } { in: strings::repeat("𡋀", 64) + "𡌀", rune: '𡌀', want: 256 },
        struct { in: string, rune: int32, want: integer } { in: strings::repeat("𡋀", 64) + "𡌀", rune: '𣌀', want: -1 },
        struct { in: string, rune: int32, want: integer } { in: "�", rune: '�', want: 0 },
        struct { in: string, rune: int32, want: integer } { in: "\xff", rune: '�', want: 0 },
        struct { in: string, rune: int32, want: integer } { in: "☻x�", rune: '�', want: "☻x".length() },
        struct { in: string, rune: int32, want: integer } { in: "☻x\xe2\x98", rune: '�', want: "☻x".length() },
        struct { in: string, rune: int32, want: integer } { in: "☻x\xe2\x98�", rune: '�', want: "☻x".length() },
        struct { in: string, rune: int32, want: integer } { in: "☻x\xe2\x98x", rune: '�', want: "☻x".length() },
        struct { in: string, rune: int32, want: integer } { in: "a☺b☻c☹d\xe2\x98�\xff�\xed\xa0\x80", rune: -1, want: -1 },
        struct { in: string, rune: int32, want: integer } { in: "a☺b☻c☹d\xe2\x98�\xff�\xed\xa0\x80", rune: 0xD800, want: -1 },
        struct { in: string, rune: int32, want: integer } { in: "a☺b☻c☹d\xe2\x98�\xff�\xed\xa0\x80", rune: utf8::MAX_RUNE + 1, want: -1 },
        struct { in: string, rune: int32, want: integer } { in: "aaaaaKKKK\U000bc104", rune: '\U000bc104', want: 17 },
        struct { in: string, rune: int32, want: integer } { in: "aaaaaKKKK鄄", rune: '鄄', want: 17 },
        struct { in: string, rune: int32, want: integer } { in: "aaKKKKKa\U000bc104", rune: '\U000bc104', want: 18 },
        struct { in: string, rune: int32, want: integer } { in: "aaKKKKKa鄄", rune: '鄄', want: 18 }
    ]
    for tt in tests {
        {
            let got = index_rune(tt.in as [byte], tt.rune)
            if got != tt.want {
                t.errorf("IndexRune(%q, %d) = %v; want %v", tt.in, tt.rune, got, tt.want)
            }
        }
    }
    let haystack = "test世界" as [byte]
    let allocs = testing::allocs_per_run(1000, function() {
        {
            let i = index_rune(haystack, 's')
            if i != 2 {
                t.fatalf("'s' at %d; want 2", i)
            }
        }
        {
            let i = index_rune(haystack, '世')
            if i != 4 {
                t.fatalf("'世' at %d; want 4", i)
            }
        }
    })
    if allocs != 0 {
        t.errorf("expected no allocations, got %f", allocs)
    }
}

// test count of a single byte across page offsets
export function test_count_byte(mutable t: &testing::T) {
    let mutable b = ([byte])::with_length(5015)
    let windows = [1, 2, 3, 4, 15, 16, 17, 31, 32, 33, 63, 64, 65, 128]
    let test_count_window = function(i: integer, window: integer) {
        {
            let mutable j = 0
            while j < window {
                b[i + j] = 100 as byte
                let p = count(b[i..<i + window], [100])
                if p != j + 1 {
                    t.errorf("TestCountByte.Count(%q, 100) = %d", b[i..<i + window], p)
                }
                j += 1
            }
        }
    }
    let max_wnd = windows[windows.length() - 1]
    {
        let mutable i = 0
        while i <= 2 * max_wnd {
            for window in windows {
                if window > b[i..].length() {
                    window = b[i..].length()
                }
                test_count_window(i, window)
                {
                    let mutable j = 0
                    while j < window {
                        b[i + j] = 0 as byte
                        j += 1
                    }
                }
            }
            i += 1
        }
    }
    {
        let mutable i = 4096 - (max_wnd + 1)
        while i < b.length() {
            for window in windows {
                if window > b[i..].length() {
                    window = b[i..].length()
                }
                test_count_window(i, window)
                {
                    let mutable j = 0
                    while j < window {
                        b[i + j] = 0 as byte
                        j += 1
                    }
                }
            }
            i += 1
        }
    }
}

// Make sure we don't count bytes outside our window
export function test_count_byte_no_match(mutable t: &testing::T) {
    let mutable b = ([byte])::with_length(5015)
    let windows = [1, 2, 3, 4, 15, 16, 17, 31, 32, 33, 63, 64, 65, 128]
    {
        let mutable i = 0
        while i <= b.length() {
            for window in windows {
                if window > b[i..].length() {
                    window = b[i..].length()
                }
                {
                    let mutable j = 0
                    while j < window {
                        b[i + j] = 100 as byte
                        j += 1
                    }
                }
                let p = count(b[i..<i + window], [0])
                if p != 0 {
                    t.errorf("TestCountByteNoMatch(%q, 0) = %d", b[i..<i + window], p)
                }
                {
                    let mutable j = 0
                    while j < window {
                        b[i + j] = 0 as byte
                        j += 1
                    }
                }
            }
            i += 1
        }
    }
}

let mutable bmbuf: [byte]

function val_name(x: integer) -> string {
    {
        let s = x >> 20
        if s << 20 == x {
            return fmt::sprintf("%dM", s)
        }
    }
    {
        let s = x >> 10
        if s << 10 == x {
            return fmt::sprintf("%dK", s)
        }
    }
    return fmt::sprint(x)
}

function bench_bytes(mutable b: &testing::B, sizes: [integer], f: (&testing::B, integer) -> unit) {
    for n in sizes {
        if is_race_builder and n > 4 << 10 {
            continue
        }
        b.run(val_name(n), function(mutable b: &testing::B) {
            if bmbuf.length() < n {
                bmbuf = ([byte])::with_length(n)
            }
            b.set_bytes(n as int64)
            f(b, n)
        })
    }
}

let index_sizes = [10, 32, 4 << 10, 4 << 20, 64 << 20]

let is_race_builder = strings::has_suffix(testenv::builder(), "-race")

export function benchmark_index_byte(b: &testing::B) {
    bench_bytes(b, index_sizes, bm_index_byte(index_byte))
}

// index_byte_portable use as the baseline for performance comparisons.
function index_byte_portable(s: [byte], c: byte) -> integer {
    for (i, b) in s {
        if b == c {
            return i
        }
    }
    return -1
}

export function benchmark_index_byte_portable(b: &testing::B) {
    bench_bytes(b, index_sizes, bm_index_byte(index_byte_portable))
}

function bm_index_byte(index: ([byte], byte) -> integer) -> (&testing::B, integer) -> unit {
    return function(mutable b: &testing::B, n: integer) {
        let mutable buf = bmbuf[0..<n]
        buf[n - 1] = 'x'
        {
            let mutable i = 0
            while i < b.n {
                let j = index(buf, 'x')
                if j != n - 1 {
                    b.fatal("bad index", j)
                }
                i += 1
            }
        }
        buf[n - 1] = '\x00'
    }
}

export function benchmark_index_rune(b: &testing::B) {
    bench_bytes(b, index_sizes, bm_index_rune(index_rune))
}

export function benchmark_index_rune_ascii(b: &testing::B) {
    bench_bytes(b, index_sizes, bm_index_rune_ascii(index_rune))
}

export function benchmark_index_rune_unicode(mutable b: &testing::B) {
    b.run("Latin", function(b: &testing::B) {
        bench_bytes(b, index_sizes, bm_index_rune_unicode(unicode::latin, 'é'))
    })
    b.run("Cyrillic", function(b: &testing::B) {
        bench_bytes(b, index_sizes, bm_index_rune_unicode(unicode::cyrillic, 'Ꙁ'))
    })
    b.run("Han", function(b: &testing::B) {
        bench_bytes(b, index_sizes, bm_index_rune_unicode(unicode::han, '𠀿'))
    })
}

function bm_index_rune_ascii(index: ([byte], character) -> integer) -> (&testing::B, integer) -> unit {
    return function(mutable b: &testing::B, n: integer) {
        let mutable buf = bmbuf[0..<n]
        buf[n - 1] = 'x'
        {
            let mutable i = 0
            while i < b.n {
                let j = index(buf, 'x')
                if j != n - 1 {
                    b.fatal("bad index", j)
                }
                i += 1
            }
        }
        buf[n - 1] = '\x00'
    }
}

function bm_index_rune(index: ([byte], character) -> integer) -> (&testing::B, integer) -> unit {
    return function(mutable b: &testing::B, n: integer) {
        let mutable buf = bmbuf[0..<n]
        utf8::encode_rune(buf[n - 3..], '世')
        {
            let mutable i = 0
            while i < b.n {
                let j = index(buf, '世')
                if j != n - 3 {
                    b.fatal("bad index", j)
                }
                i += 1
            }
        }
        buf[n - 3] = '\x00'
        buf[n - 2] = '\x00'
        buf[n - 1] = '\x00'
    }
}

function bm_index_rune_unicode(rt: &unicode::RangeTable, needle: character) -> (&testing::B, integer) -> unit {
    let mutable rs: [character] = nil
    for r16 in rt.r16 {
        {
            let mutable r = r16.lo as character
            while r <= r16.hi as character {
                if r != needle {
                    rs = rs.appending(r)
                }
                r += r16.stride as character
            }
        }
    }
    for r32 in rt.r32 {
        {
            let mutable r = r32.lo as character
            while r <= r32.hi as character {
                if r != needle {
                    rs = rs.appending(r)
                }
                r += r32.stride as character
            }
        }
    }
    let mutable rr = rand::new(rand::new_source(1))
    rr.shuffle(rs.length(), function(i: integer, j: integer) {
        (rs[i], rs[j]) = (rs[j], rs[i])
    })
    let uchars = rs as string
    return function(mutable b: &testing::B, mutable n: integer) {
        let mutable buf = bmbuf[0..<n]
        let mutable o = buf.copy_from(uchars)
        while o < buf.length() {
            o += buf[o..].copy_from(uchars)
        }
        let m = utf8::rune_len(needle)
        {
            let mutable o = m
            while o > 0 {
                let (_, sz) = utf8::decode_last_rune(buf)
                buf[buf.length() - sz..].copy_from("\x00\x00\x00\x00")
                buf = buf[..<buf.length() - sz]
                o -= sz
            }
        }
        buf = utf8::append_rune(buf[..<n - m], needle)
        n -= m
        {
            let mutable i = 0
            while i < b.n {
                let j = index_rune(buf, needle)
                if j != n {
                    b.fatal("bad index", j)
                }
                i += 1
            }
        }
        for i in 0..<buf.length() {
            buf[i] = '\x00'
        }
    }
}

export function benchmark_equal(mutable b: &testing::B) {
    b.run("0", function(mutable b: &testing::B) {
        let buf: [byte; 4] = ([byte; 4])::zero()
        let buf1 = buf[0..<0]
        let buf2 = buf[1..<1]
        {
            let mutable i = 0
            while i < b.n {
                let eq = equal(buf1, buf2)
                if not eq {
                    b.fatal("bad equal")
                }
                i += 1
            }
        }
    })
    let sizes = [1, 6, 9, 15, 16, 20, 32, 4 << 10, 4 << 20, 64 << 20]
    b.run("same", function(b: &testing::B) {
        bench_bytes(b, sizes, bm_equal(function(a: [byte], b: [byte]) -> boolean {
            return equal(a, a)
        }))
    })
    bench_bytes(b, sizes, bm_equal(equal))
}

function bm_equal(equal: ([byte], [byte]) -> boolean) -> (&testing::B, integer) -> unit {
    return function(mutable b: &testing::B, n: integer) {
        if bmbuf.length() < 2 * n {
            bmbuf = ([byte])::with_length(2 * n)
        }
        let mutable buf1 = bmbuf[0..<n]
        let mutable buf2 = bmbuf[n..<2 * n]
        buf1[n - 1] = 'x'
        buf2[n - 1] = 'x'
        {
            let mutable i = 0
            while i < b.n {
                let eq = equal(buf1, buf2)
                if not eq {
                    b.fatal("bad equal")
                }
                i += 1
            }
        }
        buf1[n - 1] = '\x00'
        buf2[n - 1] = '\x00'
    }
}

export function benchmark_equal_both_unaligned(mutable b: &testing::B) {
    let mutable sizes = [64, 4 << 10]
    if not is_race_builder {
        sizes = sizes.extend(([integer]) { 4 << 20, 64 << 20 })
    }
    let max_size = 2 * (sizes[sizes.length() - 1] + 8)
    if bmbuf.length() < max_size {
        bmbuf = ([byte])::with_length(max_size)
    }
    for n in sizes {
        for off in (([integer]) { 0, 1, 4, 7 }) {
            let mutable buf1 = bmbuf[off..<off + n]
            let buf2_start = bmbuf.length() / 2 + off
            let mutable buf2 = bmbuf[buf2_start..<buf2_start + n]
            buf1[n - 1] = 'x'
            buf2[n - 1] = 'x'
            b.run(fmt::sprint(n, off), function(mutable b: &testing::B) {
                b.set_bytes(n as int64)
                {
                    let mutable i = 0
                    while i < b.n {
                        let eq = equal(buf1, buf2)
                        if not eq {
                            b.fatal("bad equal")
                        }
                        i += 1
                    }
                }
            })
            buf1[n - 1] = '\x00'
            buf2[n - 1] = '\x00'
        }
    }
}

export function benchmark_index(b: &testing::B) {
    bench_bytes(b, index_sizes, function(mutable b: &testing::B, n: integer) {
        let mutable buf = bmbuf[0..<n]
        buf[n - 1] = 'x'
        {
            let mutable i = 0
            while i < b.n {
                let j = index(buf, buf[n - 7..])
                if j != n - 7 {
                    b.fatal("bad index", j)
                }
                i += 1
            }
        }
        buf[n - 1] = '\x00'
    })
}

export function benchmark_index_easy(b: &testing::B) {
    bench_bytes(b, index_sizes, function(mutable b: &testing::B, n: integer) {
        let mutable buf = bmbuf[0..<n]
        buf[n - 1] = 'x'
        buf[n - 7] = 'x'
        {
            let mutable i = 0
            while i < b.n {
                let j = index(buf, buf[n - 7..])
                if j != n - 7 {
                    b.fatal("bad index", j)
                }
                i += 1
            }
        }
        buf[n - 1] = '\x00'
        buf[n - 7] = '\x00'
    })
}

export function benchmark_count(b: &testing::B) {
    bench_bytes(b, index_sizes, function(mutable b: &testing::B, n: integer) {
        let mutable buf = bmbuf[0..<n]
        buf[n - 1] = 'x'
        {
            let mutable i = 0
            while i < b.n {
                let j = count(buf, buf[n - 7..])
                if j != 1 {
                    b.fatal("bad count", j)
                }
                i += 1
            }
        }
        buf[n - 1] = '\x00'
    })
}

export function benchmark_count_easy(b: &testing::B) {
    bench_bytes(b, index_sizes, function(mutable b: &testing::B, n: integer) {
        let mutable buf = bmbuf[0..<n]
        buf[n - 1] = 'x'
        buf[n - 7] = 'x'
        {
            let mutable i = 0
            while i < b.n {
                let j = count(buf, buf[n - 7..])
                if j != 1 {
                    b.fatal("bad count", j)
                }
                i += 1
            }
        }
        buf[n - 1] = '\x00'
        buf[n - 7] = '\x00'
    })
}

export function benchmark_count_single(b: &testing::B) {
    bench_bytes(b, index_sizes, function(mutable b: &testing::B, n: integer) {
        let mutable buf = bmbuf[0..<n]
        let step = 8
        {
            let mutable i = 0
            while i < buf.length() {
                buf[i] = 1
                i += step
            }
        }
        let expect = (buf.length() + (step - 1)) / step
        {
            let mutable i = 0
            while i < b.n {
                let j = count(buf, [1])
                if j != expect {
                    b.fatal("bad count", j, expect)
                }
                i += 1
            }
        }
        buf.clear()
    })
}

export struct SplitTest {
    s: string,
    sep: string,
    n: integer,
    a: [string],
}

let splittests: [SplitTest] = [
    SplitTest { s: "", sep: "", n: -1, a: ([string])::with_length(0) },
    SplitTest { s: abcd, sep: "a", n: 0, a: nil },
    SplitTest { s: abcd, sep: "", n: 2, a: ["a", "bcd"] },
    SplitTest { s: abcd, sep: "a", n: -1, a: ["", "bcd"] },
    SplitTest { s: abcd, sep: "z", n: -1, a: ["abcd"] },
    SplitTest { s: abcd, sep: "", n: -1, a: ["a", "b", "c", "d"] },
    SplitTest { s: commas, sep: ",", n: -1, a: ["1", "2", "3", "4"] },
    SplitTest { s: dots, sep: "...", n: -1, a: ["1", ".2", ".3", ".4"] },
    SplitTest { s: faces, sep: "☹", n: -1, a: ["☺☻", ""] },
    SplitTest { s: faces, sep: "~", n: -1, a: [faces] },
    SplitTest { s: faces, sep: "", n: -1, a: ["☺", "☻", "☹"] },
    SplitTest { s: "1 2 3 4", sep: " ", n: 3, a: ["1", "2", "3 4"] },
    SplitTest { s: "1 2", sep: " ", n: 3, a: ["1", "2"] },
    SplitTest { s: "123", sep: "", n: 2, a: ["1", "23"] },
    SplitTest { s: "123", sep: "", n: 17, a: ["1", "2", "3"] },
    SplitTest { s: "bT", sep: "T", n: math::MAX_INT / 4, a: ["b", ""] },
    SplitTest { s: "\xff-\xff", sep: "", n: -1, a: ["\xff", "-", "\xff"] },
    SplitTest { s: "\xff-\xff", sep: "-", n: -1, a: ["\xff", "\xff"] }
]

export function test_split(mutable t: &testing::T) {
    for tt in splittests {
        let a = split_n(tt.s as [byte], tt.sep as [byte], tt.n)
        let mutable x: [byte] = nil
        for v in a {
            x = v.appending('z')
        }
        let result = slice_of_string(a)
        if not slices::equal(result, tt.a) {
            t.errorf("Split(%q, %q, %d) = %v; want %v", tt.s, tt.sep, tt.n, result, tt.a)
            continue
        }
        if tt.n < 0 {
            let b = slice_of_string(slices::collect(split_seq(tt.s as [byte], tt.sep as [byte])))
            if not slices::equal(b, tt.a) {
                t.errorf("collect(SplitSeq(%q, %q)) = %v; want %v", tt.s, tt.sep, b, tt.a)
            }
        }
        if tt.n == 0 or a.length() == 0 {
            continue
        }
        {
            let want = tt.a[tt.a.length() - 1] + "z"
            if x as string != want {
                t.errorf("last appended result was %s; want %s", x, want)
            }
        }
        let s = join(a, tt.sep as [byte])
        if s as string != tt.s {
            t.errorf("Join(Split(%q, %q, %d), %q) = %q", tt.s, tt.sep, tt.n, tt.sep, s)
        }
        if tt.n < 0 {
            let b = slice_of_string(split(tt.s as [byte], tt.sep as [byte]))
            if not slices::equal(result, b) {
                t.errorf("Split disagrees with SplitN(%q, %q, %d) = %v; want %v", tt.s, tt.sep, tt.n, b, a)
            }
        }
        if a.length() > 0 {
            let mutable in = a[0]
            let mutable out = s
            if in.capacity() == out.capacity() and &in[..<1][0] == &out[..<1][0] {
                t.errorf("Join(%#v, %q) didn't copy", a, tt.sep)
            }
        }
    }
}

let splitaftertests: [SplitTest] = [
    SplitTest { s: abcd, sep: "a", n: -1, a: ["a", "bcd"] },
    SplitTest { s: abcd, sep: "z", n: -1, a: ["abcd"] },
    SplitTest { s: abcd, sep: "", n: -1, a: ["a", "b", "c", "d"] },
    SplitTest { s: commas, sep: ",", n: -1, a: ["1,", "2,", "3,", "4"] },
    SplitTest { s: dots, sep: "...", n: -1, a: ["1...", ".2...", ".3...", ".4"] },
    SplitTest { s: faces, sep: "☹", n: -1, a: ["☺☻☹", ""] },
    SplitTest { s: faces, sep: "~", n: -1, a: [faces] },
    SplitTest { s: faces, sep: "", n: -1, a: ["☺", "☻", "☹"] },
    SplitTest { s: "1 2 3 4", sep: " ", n: 3, a: ["1 ", "2 ", "3 4"] },
    SplitTest { s: "1 2 3", sep: " ", n: 3, a: ["1 ", "2 ", "3"] },
    SplitTest { s: "1 2", sep: " ", n: 3, a: ["1 ", "2"] },
    SplitTest { s: "123", sep: "", n: 2, a: ["1", "23"] },
    SplitTest { s: "123", sep: "", n: 17, a: ["1", "2", "3"] }
]

export function test_split_after(mutable t: &testing::T) {
    for tt in splitaftertests {
        let a = split_after_n(tt.s as [byte], tt.sep as [byte], tt.n)
        let mutable x: [byte] = nil
        for v in a {
            x = v.appending('z')
        }
        let result = slice_of_string(a)
        if not slices::equal(result, tt.a) {
            t.errorf("Split(%q, %q, %d) = %v; want %v", tt.s, tt.sep, tt.n, result, tt.a)
            continue
        }
        if tt.n < 0 {
            let b = slice_of_string(slices::collect(split_after_seq(tt.s as [byte], tt.sep as [byte])))
            if not slices::equal(b, tt.a) {
                t.errorf("collect(SplitAfterSeq(%q, %q)) = %v; want %v", tt.s, tt.sep, b, tt.a)
            }
        }
        {
            let want = tt.a[tt.a.length() - 1] + "z"
            if x as string != want {
                t.errorf("last appended result was %s; want %s", x, want)
            }
        }
        let s = join(a, nil)
        if s as string != tt.s {
            t.errorf("Join(Split(%q, %q, %d), %q) = %q", tt.s, tt.sep, tt.n, tt.sep, s)
        }
        if tt.n < 0 {
            let b = slice_of_string(split_after(tt.s as [byte], tt.sep as [byte]))
            if not slices::equal(result, b) {
                t.errorf("SplitAfter disagrees with SplitAfterN(%q, %q, %d) = %v; want %v", tt.s, tt.sep, tt.n, b, a)
            }
        }
    }
}

export struct FieldsTest {
    s: string,
    a: [string],
}

let fieldstests: [FieldsTest] = [
    FieldsTest { s: "", a: ([string])::with_length(0) },
    FieldsTest { s: " ", a: ([string])::with_length(0) },
    FieldsTest { s: " \t ", a: ([string])::with_length(0) },
    FieldsTest { s: "  abc  ", a: ["abc"] },
    FieldsTest { s: "1 2 3 4", a: ["1", "2", "3", "4"] },
    FieldsTest { s: "1  2  3  4", a: ["1", "2", "3", "4"] },
    FieldsTest { s: "1\t\t2\t\t3\t4", a: ["1", "2", "3", "4"] },
    FieldsTest { s: "1\u20002\u20013\u20024", a: ["1", "2", "3", "4"] },
    FieldsTest { s: "\u2000\u2001\u2002", a: ([string])::with_length(0) },
    FieldsTest { s: "\n™\t™\n", a: ["™", "™"] }, FieldsTest { s: faces, a: [faces] }
]

export function test_fields(mutable t: &testing::T) {
    for tt in fieldstests {
        let b = tt.s as [byte]
        let a = fields(b)
        let mutable x: [byte] = nil
        for v in a {
            x = v.appending('z')
        }
        let result = slice_of_string(a)
        if not slices::equal(result, tt.a) {
            t.errorf("Fields(%q) = %v; want %v", tt.s, a, tt.a)
            continue
        }
        let result2 = slice_of_string(collect(t, fields_seq(tt.s as [byte])))
        if not slices::equal(result2, tt.a) {
            t.errorf("collect(FieldsSeq(%q)) = %v; want %v", tt.s, result2, tt.a)
        }
        if b as string != tt.s {
            t.errorf("slice changed to %s; want %s", b as string, tt.s)
        }
        if tt.a.length() > 0 {
            {
                let want = tt.a[tt.a.length() - 1] + "z"
                if x as string != want {
                    t.errorf("last appended result was %s; want %s", x, want)
                }
            }
        }
    }
}

export function test_fields_func(mutable t: &testing::T) {
    for tt in fieldstests {
        let a = fields_func(tt.s as [byte], unicode::is_space)
        let result = slice_of_string(a)
        if not slices::equal(result, tt.a) {
            t.errorf("FieldsFunc(%q, unicode.IsSpace) = %v; want %v", tt.s, a, tt.a)
            continue
        }
    }
    let pred = function(c: character) -> boolean {
        return c == 'X'
    }
    let fields_func_tests: [FieldsTest] = [FieldsTest { s: "", a: ([string])::with_length(0) }, FieldsTest { s: "XX", a: ([string])::with_length(0) }, FieldsTest { s: "XXhiXXX", a: ["hi"] }, FieldsTest { s: "aXXbXXXcX", a: ["a", "b", "c"] }]
    for tt in fields_func_tests {
        let b = tt.s as [byte]
        let a = fields_func(b, pred)
        let mutable x: [byte] = nil
        for v in a {
            x = v.appending('z')
        }
        let result = slice_of_string(a)
        if not slices::equal(result, tt.a) {
            t.errorf("FieldsFunc(%q) = %v, want %v", tt.s, a, tt.a)
        }
        let result2 = slice_of_string(collect(t, fields_func_seq(tt.s as [byte], pred)))
        if not slices::equal(result2, tt.a) {
            t.errorf("collect(FieldsFuncSeq(%q)) = %v; want %v", tt.s, result2, tt.a)
        }
        if b as string != tt.s {
            t.errorf("slice changed to %s; want %s", b, tt.s)
        }
        if tt.a.length() > 0 {
            {
                let want = tt.a[tt.a.length() - 1] + "z"
                if x as string != want {
                    t.errorf("last appended result was %s; want %s", x, want)
                }
            }
        }
    }
}

// Test case for any function which accepts and returns a byte slice.
// For ease of creation, we write the input byte slice as a string.
export struct StringTest {
    in: string,
    out: [byte],
}

let upper_tests: [StringTest] = [
    StringTest { in: "", out: "" as [byte] },
    StringTest { in: "ONLYUPPER", out: "ONLYUPPER" as [byte] },
    StringTest { in: "abc", out: "ABC" as [byte] },
    StringTest { in: "AbC123", out: "ABC123" as [byte] },
    StringTest { in: "azAZ09_", out: "AZAZ09_" as [byte] },
    StringTest { in: "longStrinGwitHmixofsmaLLandcAps", out: "LONGSTRINGWITHMIXOFSMALLANDCAPS" as [byte] },
    StringTest { in: "long\u0250string\u0250with\u0250nonascii\u2C6Fchars", out: "LONG\u2C6FSTRING\u2C6FWITH\u2C6FNONASCII\u2C6FCHARS" as [byte] },
    StringTest { in: "\u0250\u0250\u0250\u0250\u0250", out: "\u2C6F\u2C6F\u2C6F\u2C6F\u2C6F" as [byte] },
    StringTest { in: "a\u0080\U0010FFFF", out: "A\u0080\U0010FFFF" as [byte] }
]

let lower_tests: [StringTest] = [
    StringTest { in: "", out: "" as [byte] }, StringTest { in: "abc", out: "abc" as [byte] },
    StringTest { in: "AbC123", out: "abc123" as [byte] },
    StringTest { in: "azAZ09_", out: "azaz09_" as [byte] },
    StringTest { in: "longStrinGwitHmixofsmaLLandcAps", out: "longstringwithmixofsmallandcaps" as [byte] },
    StringTest { in: "LONG\u2C6FSTRING\u2C6FWITH\u2C6FNONASCII\u2C6FCHARS", out: "long\u0250string\u0250with\u0250nonascii\u0250chars" as [byte] },
    StringTest { in: "\u2C6D\u2C6D\u2C6D\u2C6D\u2C6D", out: "\u0251\u0251\u0251\u0251\u0251" as [byte] },
    StringTest { in: "A\u0080\U0010FFFF", out: "a\u0080\U0010FFFF" as [byte] }
]

const SPACE = "\t\v\r\f\n\u0085\u00a0\u2000\u3000"

let trim_space_tests: [StringTest] = [
    StringTest { in: "", out: nil }, StringTest { in: "  a", out: "a" as [byte] },
    StringTest { in: "b  ", out: "b" as [byte] },
    StringTest { in: "abc", out: "abc" as [byte] },
    StringTest { in: SPACE + "abc" + SPACE, out: "abc" as [byte] },
    StringTest { in: " ", out: nil }, StringTest { in: "\u3000 ", out: nil },
    StringTest { in: " \u3000", out: nil },
    StringTest { in: " \t\r\n \t\t\r\r\n\n ", out: nil },
    StringTest { in: " \t\r\n x\t\t\r\r\n\n ", out: "x" as [byte] },
    StringTest { in: " \u2000\t\r\n x\t\t\r\r\ny\n \u3000", out: "x\t\t\r\r\ny" as [byte] },
    StringTest { in: "1 \t\r\n2", out: "1 \t\r\n2" as [byte] },
    StringTest { in: " x\x80", out: "x\x80" as [byte] },
    StringTest { in: " x\xc0", out: "x\xc0" as [byte] },
    StringTest { in: "x \xc0\xc0 ", out: "x \xc0\xc0" as [byte] },
    StringTest { in: "x \xc0", out: "x \xc0" as [byte] },
    StringTest { in: "x \xc0 ", out: "x \xc0" as [byte] },
    StringTest { in: "x \xc0\xc0 ", out: "x \xc0\xc0" as [byte] },
    StringTest { in: "x ☺\xc0\xc0 ", out: "x ☺\xc0\xc0" as [byte] },
    StringTest { in: "x ☺ ", out: "x ☺" as [byte] }
]

// Execute f on each test case.  funcName should be the name of f; it's used
// in failure reports.
function run_string_tests(mutable t: &testing::T, f: ([byte]) -> [byte], func_name: string, test_cases: [StringTest]) {
    for tc in test_cases {
        let actual = f(tc.in as [byte])
        if actual == nil and tc.out != nil {
            t.errorf("%s(%q) = nil; want %q", func_name, tc.in, tc.out)
        }
        if actual != nil and tc.out == nil {
            t.errorf("%s(%q) = %q; want nil", func_name, tc.in, actual)
        }
        if not equal(actual, tc.out) {
            t.errorf("%s(%q) = %q; want %q", func_name, tc.in, actual, tc.out)
        }
    }
}

function ten_runes(r: character) -> string {
    let mutable runes = ([character])::with_length(10)
    for i in 0..<runes.length() {
        runes[i] = r
    }
    return runes as string
}

// User-defined self-inverse mapping function
function rot13(r: character) -> character {
    const STEP = 13
    if r >= 'a' and r <= 'z' {
        return (r - 'a' + STEP) % 26 + 'a'
    }
    if r >= 'A' and r <= 'Z' {
        return (r - 'A' + STEP) % 26 + 'A'
    }
    return r
}

export function test_map(mutable t: &testing::T) {
    let a = ten_runes('a')
    let max_rune = function(r: character) -> character {
        return unicode::MAX_RUNE
    }
    let mutable m = map(max_rune, a as [byte])
    let mutable expect = ten_runes(unicode::MAX_RUNE)
    if m as string != expect {
        t.errorf("growing: expected %q got %q", expect, m)
    }
    let min_rune = function(r: character) -> character {
        return 'a'
    }
    m = map(min_rune, ten_runes(unicode::MAX_RUNE) as [byte])
    expect = a
    if m as string != expect {
        t.errorf("shrinking: expected %q got %q", expect, m)
    }
    m = map(rot13, "a to zed" as [byte])
    expect = "n gb mrq"
    if m as string != expect {
        t.errorf("rot13: expected %q got %q", expect, m)
    }
    m = map(rot13, map(rot13, "a to zed" as [byte]))
    expect = "a to zed"
    if m as string != expect {
        t.errorf("rot13: expected %q got %q", expect, m)
    }
    let drop_not_latin = function(r: character) -> character {
        if unicode::is(unicode::latin, r) {
            return r
        }
        return -1
    }
    m = map(drop_not_latin, "Hello, 세계" as [byte])
    expect = "Hello"
    if m as string != expect {
        t.errorf("drop: expected %q got %q", expect, m)
    }
    let invalid_rune = function(r: character) -> character {
        return utf8::MAX_RUNE + 1
    }
    m = map(invalid_rune, "x" as [byte])
    expect = "\uFFFD"
    if m as string != expect {
        t.errorf("invalidRune: expected %q got %q", expect, m)
    }
}

export function test_to_upper(t: &testing::T) {
    run_string_tests(t, to_upper, "ToUpper", upper_tests)
}

export function test_to_lower(t: &testing::T) {
    run_string_tests(t, to_lower, "ToLower", lower_tests)
}

export function benchmark_to_upper(mutable b: &testing::B) {
    for tc in upper_tests {
        let tin = tc.in as [byte]
        b.run(tc.in, function(mutable b: &testing::B) {
            {
                let mutable i = 0
                while i < b.n {
                    let actual = to_upper(tin)
                    if not equal(actual, tc.out) {
                        b.errorf("ToUpper(%q) = %q; want %q", tc.in, actual, tc.out)
                    }
                    i += 1
                }
            }
        })
    }
}

export function benchmark_to_lower(mutable b: &testing::B) {
    for tc in lower_tests {
        let tin = tc.in as [byte]
        b.run(tc.in, function(mutable b: &testing::B) {
            {
                let mutable i = 0
                while i < b.n {
                    let actual = to_lower(tin)
                    if not equal(actual, tc.out) {
                        b.errorf("ToLower(%q) = %q; want %q", tc.in, actual, tc.out)
                    }
                    i += 1
                }
            }
        })
    }
}

let to_valid_utf8_tests: [struct { in: string, repl: string, out: string }] = [
    struct { in: string, repl: string, out: string } { in: "", repl: "\uFFFD", out: "" },
    struct { in: string, repl: string, out: string } { in: "abc", repl: "\uFFFD", out: "abc" },
    struct { in: string, repl: string, out: string } { in: "\uFDDD", repl: "\uFFFD", out: "\uFDDD" },
    struct { in: string, repl: string, out: string } { in: "a\xffb", repl: "\uFFFD", out: "a\uFFFDb" },
    struct { in: string, repl: string, out: string } { in: "a\xffb\uFFFD", repl: "X", out: "aXb\uFFFD" },
    struct { in: string, repl: string, out: string } { in: "a☺\xffb☺\xC0\xAFc☺\xff", repl: "", out: "a☺b☺c☺" },
    struct { in: string, repl: string, out: string } { in: "a☺\xffb☺\xC0\xAFc☺\xff", repl: "日本語", out: "a☺日本語b☺日本語c☺日本語" },
    struct { in: string, repl: string, out: string } { in: "\xC0\xAF", repl: "\uFFFD", out: "\uFFFD" },
    struct { in: string, repl: string, out: string } { in: "\xE0\x80\xAF", repl: "\uFFFD", out: "\uFFFD" },
    struct { in: string, repl: string, out: string } { in: "\xed\xa0\x80", repl: "abc", out: "abc" },
    struct { in: string, repl: string, out: string } { in: "\xed\xbf\xbf", repl: "\uFFFD", out: "\uFFFD" },
    struct { in: string, repl: string, out: string } { in: "\xF0\x80\x80\xaf", repl: "☺", out: "☺" },
    struct { in: string, repl: string, out: string } { in: "\xF8\x80\x80\x80\xAF", repl: "\uFFFD", out: "\uFFFD" },
    struct { in: string, repl: string, out: string } { in: "\xFC\x80\x80\x80\x80\xAF", repl: "\uFFFD", out: "\uFFFD" }
]

export function test_to_valid_utf8(mutable t: &testing::T) {
    for tc in to_valid_utf8_tests {
        let got = to_valid_utf8(tc.in as [byte], tc.repl as [byte])
        if not equal(got, tc.out as [byte]) {
            t.errorf("ToValidUTF8(%q, %q) = %q; want %q", tc.in, tc.repl, got, tc.out)
        }
    }
}

export function test_trim_space(t: &testing::T) {
    run_string_tests(t, trim_space, "TrimSpace", trim_space_tests)
}

export struct RepeatTest {
    in: string,
    out: string,
    count: integer,
}

let long_string = "a" + (([byte])::with_length(1 << 16) as string) + "z"

export let repeat_tests: [RepeatTest] = [
    RepeatTest { in: "", out: "", count: 0 }, RepeatTest { in: "", out: "", count: 1 },
    RepeatTest { in: "", out: "", count: 2 }, RepeatTest { in: "-", out: "", count: 0 },
    RepeatTest { in: "-", out: "-", count: 1 },
    RepeatTest { in: "-", out: "----------", count: 10 },
    RepeatTest { in: "abc ", out: "abc abc abc ", count: 3 },
    RepeatTest { in: 0 as character as string, out: ([byte])::with_length(1 << 16) as string, count: 1 << 16 },
    RepeatTest { in: long_string, out: long_string + long_string, count: 2 }
]

export function test_repeat(mutable t: &testing::T) {
    for tt in repeat_tests {
        let tin = tt.in as [byte]
        let tout = tt.out as [byte]
        let a = repeat(tin, tt.count)
        if not equal(a, tout) {
            t.errorf("Repeat(%q, %d) = %q; want %q", tin, tt.count, a, tout)
            continue
        }
    }
}

function repeat_local(b: [byte], count: integer) -> (mutable err: Error) {
    defer function() {
        {
            let r = recover()
            if r != nil {
                {
                    let v = r
                    when v is {
                        Error as v => {
                            err = v
                        }
                        _ => {
                            err = fmt::errorf("%s", v)
                        }
                    }
                }
            }
        }
    }()
    repeat(b, count)
    return
}

// See Issue golang.org/issue/16237
export function test_repeat_catches_overflow(mutable t: &testing::T) {
    struct TestCase {
        s: string,
        count: integer,
        err_str: string,
    }
    let run_test_cases = function(prefix: string, tests: [TestCase]) {
        for (i, tt) in tests {
            let err = repeat_local(tt.s as [byte], tt.count)
            if tt.err_str == "" {
                if err != nil {
                    t.errorf("#%d panicked %v", i, err)
                }
                continue
            }
            if err == nil or not strings::contains(err.error(), tt.err_str) {
                t.errorf("%s#%d got %q want %q", prefix, i, err, tt.err_str)
            }
        }
    }
    const MAX_INT = (~(0 as uint) >> 1) as integer
    run_test_cases("", [
        TestCase { s: "--", count: -2147483647, err_str: "negative" },
        TestCase { s: "", count: MAX_INT, err_str: "" },
        TestCase { s: "-", count: 10, err_str: "" },
        TestCase { s: "gopher", count: 0, err_str: "" },
        TestCase { s: "-", count: -1, err_str: "negative" },
        TestCase { s: "--", count: -102, err_str: "negative" },
        TestCase { s: ([byte])::with_length(255) as string, count: (~(0 as uint) / 255 + 1) as integer, err_str: "overflow" }
    ])
    const IS64_BIT = (1 << (~(0 as uintptr) >> 63)) / 2 != 0
    if not IS64_BIT {
        return
    }
    run_test_cases("64-bit", [TestCase { s: "-", count: MAX_INT, err_str: "out of range" }])
}

export struct RunesTest {
    in: string,
    out: [character],
    lossy: boolean,
}

export let runes_tests: [RunesTest] = [
    RunesTest { in: "", out: ([character])::with_length(0), lossy: false },
    RunesTest { in: " ", out: [32], lossy: false },
    RunesTest { in: "ABC", out: [65, 66, 67], lossy: false },
    RunesTest { in: "abc", out: [97, 98, 99], lossy: false },
    RunesTest { in: "\u65e5\u672c\u8a9e", out: [26085, 26412, 35486], lossy: false },
    RunesTest { in: "ab\x80c", out: [97, 98, 0xFFFD, 99], lossy: true },
    RunesTest { in: "ab\xc0c", out: [97, 98, 0xFFFD, 99], lossy: true }
]

export function test_runes(mutable t: &testing::T) {
    for tt in runes_tests {
        let tin = tt.in as [byte]
        let a = runes(tin)
        if not slices::equal(a, tt.out) {
            t.errorf("Runes(%q) = %v; want %v", tin, a, tt.out)
            continue
        }
        if not tt.lossy {
            let s = a as string
            if s != tt.in {
                t.errorf("string(Runes(%q)) = %x; want %x", tin, s, tin)
            }
        }
    }
}

export struct TrimTest {
    f: string,
    in: string,
    arg: string,
    out: string,
}

let trim_tests: [TrimTest] = [
    TrimTest { f: "Trim", in: "abba", arg: "a", out: "bb" },
    TrimTest { f: "Trim", in: "abba", arg: "ab", out: "" },
    TrimTest { f: "TrimLeft", in: "abba", arg: "ab", out: "" },
    TrimTest { f: "TrimRight", in: "abba", arg: "ab", out: "" },
    TrimTest { f: "TrimLeft", in: "abba", arg: "a", out: "bba" },
    TrimTest { f: "TrimLeft", in: "abba", arg: "b", out: "abba" },
    TrimTest { f: "TrimRight", in: "abba", arg: "a", out: "abb" },
    TrimTest { f: "TrimRight", in: "abba", arg: "b", out: "abba" },
    TrimTest { f: "Trim", in: "<tag>", arg: "<>", out: "tag" },
    TrimTest { f: "Trim", in: "* listitem", arg: " *", out: "listitem" },
    TrimTest { f: "Trim", in: "\"quote\"", arg: "\"", out: "quote" },
    TrimTest { f: "Trim", in: "\u2C6F\u2C6F\u0250\u0250\u2C6F\u2C6F", arg: "\u2C6F", out: "\u0250\u0250" },
    TrimTest { f: "Trim", in: "\x80test\xff", arg: "\xff", out: "test" },
    TrimTest { f: "Trim", in: " Ġ ", arg: " ", out: "Ġ" },
    TrimTest { f: "Trim", in: " Ġİ0", arg: "0 ", out: "Ġİ" },
    TrimTest { f: "Trim", in: "abba", arg: "", out: "abba" },
    TrimTest { f: "Trim", in: "", arg: "123", out: "" },
    TrimTest { f: "Trim", in: "", arg: "", out: "" },
    TrimTest { f: "TrimLeft", in: "abba", arg: "", out: "abba" },
    TrimTest { f: "TrimLeft", in: "", arg: "123", out: "" },
    TrimTest { f: "TrimLeft", in: "", arg: "", out: "" },
    TrimTest { f: "TrimRight", in: "abba", arg: "", out: "abba" },
    TrimTest { f: "TrimRight", in: "", arg: "123", out: "" },
    TrimTest { f: "TrimRight", in: "", arg: "", out: "" },
    TrimTest { f: "TrimRight", in: "☺\xc0", arg: "☺", out: "☺\xc0" },
    TrimTest { f: "TrimPrefix", in: "aabb", arg: "a", out: "abb" },
    TrimTest { f: "TrimPrefix", in: "aabb", arg: "b", out: "aabb" },
    TrimTest { f: "TrimSuffix", in: "aabb", arg: "a", out: "aabb" },
    TrimTest { f: "TrimSuffix", in: "aabb", arg: "b", out: "aab" }
]

export struct TrimNilTest {
    f: string,
    in: [byte],
    arg: string,
    out: [byte],
}

let trim_nil_tests: [TrimNilTest] = [
    TrimNilTest { f: "Trim", in: nil, arg: "", out: nil },
    TrimNilTest { f: "Trim", in: ([byte])::with_length(0), arg: "", out: nil },
    TrimNilTest { f: "Trim", in: ['a'], arg: "a", out: nil },
    TrimNilTest { f: "Trim", in: ['a', 'a'], arg: "a", out: nil },
    TrimNilTest { f: "Trim", in: ['a'], arg: "ab", out: nil },
    TrimNilTest { f: "Trim", in: ['a', 'b'], arg: "ab", out: nil },
    TrimNilTest { f: "Trim", in: "☺" as [byte], arg: "☺", out: nil },
    TrimNilTest { f: "TrimLeft", in: nil, arg: "", out: nil },
    TrimNilTest { f: "TrimLeft", in: ([byte])::with_length(0), arg: "", out: nil },
    TrimNilTest { f: "TrimLeft", in: ['a'], arg: "a", out: nil },
    TrimNilTest { f: "TrimLeft", in: ['a', 'a'], arg: "a", out: nil },
    TrimNilTest { f: "TrimLeft", in: ['a'], arg: "ab", out: nil },
    TrimNilTest { f: "TrimLeft", in: ['a', 'b'], arg: "ab", out: nil },
    TrimNilTest { f: "TrimLeft", in: "☺" as [byte], arg: "☺", out: nil },
    TrimNilTest { f: "TrimRight", in: nil, arg: "", out: nil },
    TrimNilTest { f: "TrimRight", in: ([byte])::with_length(0), arg: "", out: ([byte])::with_length(0) },
    TrimNilTest { f: "TrimRight", in: ['a'], arg: "a", out: ([byte])::with_length(0) },
    TrimNilTest { f: "TrimRight", in: ['a', 'a'], arg: "a", out: ([byte])::with_length(0) },
    TrimNilTest { f: "TrimRight", in: ['a'], arg: "ab", out: ([byte])::with_length(0) },
    TrimNilTest { f: "TrimRight", in: ['a', 'b'], arg: "ab", out: ([byte])::with_length(0) },
    TrimNilTest { f: "TrimRight", in: "☺" as [byte], arg: "☺", out: ([byte])::with_length(0) },
    TrimNilTest { f: "TrimPrefix", in: nil, arg: "", out: nil },
    TrimNilTest { f: "TrimPrefix", in: ([byte])::with_length(0), arg: "", out: ([byte])::with_length(0) },
    TrimNilTest { f: "TrimPrefix", in: ['a'], arg: "a", out: ([byte])::with_length(0) },
    TrimNilTest { f: "TrimPrefix", in: "☺" as [byte], arg: "☺", out: ([byte])::with_length(0) },
    TrimNilTest { f: "TrimSuffix", in: nil, arg: "", out: nil },
    TrimNilTest { f: "TrimSuffix", in: ([byte])::with_length(0), arg: "", out: ([byte])::with_length(0) },
    TrimNilTest { f: "TrimSuffix", in: ['a'], arg: "a", out: ([byte])::with_length(0) },
    TrimNilTest { f: "TrimSuffix", in: "☺" as [byte], arg: "☺", out: ([byte])::with_length(0) }
]

export function test_trim(mutable t: &testing::T) {
    let to_fn = function(name: string) -> (([byte], string) -> [byte], ([byte], [byte]) -> [byte]) {
        when name is {
            "Trim" => {
                return (trim, nil)
            }
            "TrimLeft" => {
                return (trim_left, nil)
            }
            "TrimRight" => {
                return (trim_right, nil)
            }
            "TrimPrefix" => {
                return (nil, trim_prefix)
            }
            "TrimSuffix" => {
                return (nil, trim_suffix)
            }
            _ => {
                t.errorf("Undefined trim function %s", name)
                return (nil, nil)
            }
        }
    }
    for tc in trim_tests {
        let name = tc.f
        let (f, fb) = to_fn(name)
        if f == nil and fb == nil {
            continue
        }
        let mutable actual: string = ""
        if f != nil {
            actual = f(tc.in as [byte], tc.arg) as string
        } else {
            actual = fb(tc.in as [byte], tc.arg as [byte]) as string
        }
        if actual != tc.out {
            t.errorf("%s(%q, %q) = %q; want %q", name, tc.in, tc.arg, actual, tc.out)
        }
    }
    for tc in trim_nil_tests {
        let name = tc.f
        let (f, fb) = to_fn(name)
        if f == nil and fb == nil {
            continue
        }
        let mutable actual: [byte] = nil
        if f != nil {
            actual = f(tc.in, tc.arg)
        } else {
            actual = fb(tc.in, tc.arg as [byte])
        }
        let report = function(s: [byte]) -> string {
            if s == nil {
                return "nil"
            } else {
                return fmt::sprintf("%q", s)
            }
        }
        if actual.length() != 0 {
            t.errorf("%s(%s, %q) returned non-empty value", name, report(tc.in), tc.arg)
        } else {
            let actual_nil = actual == nil
            let out_nil = tc.out == nil
            if actual_nil != out_nil {
                t.errorf("%s(%s, %q) got nil %t; want nil %t", name, report(tc.in), tc.arg, actual_nil, out_nil)
            }
        }
    }
}

struct Predicate {
    f: (character) -> boolean,
    name: string,
}

let is_space = Predicate { f: unicode::is_space, name: "IsSpace" }

let is_digit = Predicate { f: unicode::is_digit, name: "IsDigit" }

let is_upper = Predicate { f: unicode::is_upper, name: "IsUpper" }

let is_valid_rune = Predicate { f: function(r: character) -> boolean {
    return r != utf8::RUNE_ERROR
}, name: "IsValidRune" }

export struct TrimFuncTest {
    f: Predicate,
    in: string,
    trim_out: [byte],
    left_out: [byte],
    right_out: [byte],
}

function negate(p: Predicate) -> Predicate {
    return Predicate { f: function(r: character) -> boolean {
        return not p.f(r)
    }, name: "not " + p.name }
}

let trim_func_tests: [TrimFuncTest] = [TrimFuncTest {
    f: is_space,
    in: SPACE + " hello " + SPACE,
    trim_out: "hello" as [byte],
    left_out: ("hello " + SPACE) as [byte],
    right_out: (SPACE + " hello") as [byte],
}, TrimFuncTest {
    f: is_digit,
    in: "\u0e50\u0e5212hello34\u0e50\u0e51",
    trim_out: "hello" as [byte],
    left_out: "hello34\u0e50\u0e51" as [byte],
    right_out: "\u0e50\u0e5212hello" as [byte],
}, TrimFuncTest {
    f: is_upper,
    in: "\u2C6F\u2C6F\u2C6F\u2C6FABCDhelloEF\u2C6F\u2C6FGH\u2C6F\u2C6F",
    trim_out: "hello" as [byte],
    left_out: "helloEF\u2C6F\u2C6FGH\u2C6F\u2C6F" as [byte],
    right_out: "\u2C6F\u2C6F\u2C6F\u2C6FABCDhello" as [byte],
}, TrimFuncTest {
    f: negate(is_space),
    in: "hello" + SPACE + "hello",
    trim_out: SPACE as [byte],
    left_out: (SPACE + "hello") as [byte],
    right_out: ("hello" + SPACE) as [byte],
}, TrimFuncTest {
    f: negate(is_digit),
    in: "hello\u0e50\u0e521234\u0e50\u0e51helo",
    trim_out: "\u0e50\u0e521234\u0e50\u0e51" as [byte],
    left_out: "\u0e50\u0e521234\u0e50\u0e51helo" as [byte],
    right_out: "hello\u0e50\u0e521234\u0e50\u0e51" as [byte],
}, TrimFuncTest {
    f: is_valid_rune,
    in: "ab\xc0a\xc0cd",
    trim_out: "\xc0a\xc0" as [byte],
    left_out: "\xc0a\xc0cd" as [byte],
    right_out: "ab\xc0a\xc0" as [byte],
}, TrimFuncTest {
    f: negate(is_valid_rune),
    in: "\xc0a\xc0",
    trim_out: "a" as [byte],
    left_out: "a\xc0" as [byte],
    right_out: "\xc0a" as [byte],
}, TrimFuncTest { f: is_space, in: "", trim_out: nil, left_out: nil, right_out: "" as [byte] }, TrimFuncTest { f: is_space, in: " ", trim_out: nil, left_out: nil, right_out: "" as [byte] }]

export function test_trim_func(mutable t: &testing::T) {
    for tc in trim_func_tests {
        let trimmers: [struct { name: string, trim: ([byte], (character) -> boolean) -> [byte], out: [byte] }] = [struct { name: string, trim: ([byte], (int32) -> boolean) -> [byte], out: [byte] } { name: "TrimFunc", trim: trim_func, out: tc.trim_out }, struct { name: string, trim: ([byte], (int32) -> boolean) -> [byte], out: [byte] } { name: "TrimLeftFunc", trim: trim_left_func, out: tc.left_out }, struct { name: string, trim: ([byte], (int32) -> boolean) -> [byte], out: [byte] } { name: "TrimRightFunc", trim: trim_right_func, out: tc.right_out }]
        for trimmer in trimmers {
            let actual = trimmer.trim(tc.in as [byte], tc.f.f)
            if actual == nil and trimmer.out != nil {
                t.errorf("%s(%q, %q) = nil; want %q", trimmer.name, tc.in, tc.f.name, trimmer.out)
            }
            if actual != nil and trimmer.out == nil {
                t.errorf("%s(%q, %q) = %q; want nil", trimmer.name, tc.in, tc.f.name, actual)
            }
            if not equal(actual, trimmer.out) {
                t.errorf("%s(%q, %q) = %q; want %q", trimmer.name, tc.in, tc.f.name, actual, trimmer.out)
            }
        }
    }
}

export struct IndexFuncTest {
    in: string,
    f: Predicate,
    first: integer,
    last: integer,
}

let index_func_tests: [IndexFuncTest] = [
    IndexFuncTest { in: "", f: is_valid_rune, first: -1, last: -1 },
    IndexFuncTest { in: "abc", f: is_digit, first: -1, last: -1 },
    IndexFuncTest { in: "0123", f: is_digit, first: 0, last: 3 },
    IndexFuncTest { in: "a1b", f: is_digit, first: 1, last: 1 },
    IndexFuncTest { in: SPACE, f: is_space, first: 0, last: SPACE.length() - 3 },
    IndexFuncTest { in: "\u0e50\u0e5212hello34\u0e50\u0e51", f: is_digit, first: 0, last: 18 },
    IndexFuncTest { in: "\u2C6F\u2C6F\u2C6F\u2C6FABCDhelloEF\u2C6F\u2C6FGH\u2C6F\u2C6F", f: is_upper, first: 0, last: 34 },
    IndexFuncTest { in: "12\u0e50\u0e52hello34\u0e50\u0e51", f: negate(is_digit), first: 8, last: 12 },
    IndexFuncTest { in: "\x801", f: is_digit, first: 1, last: 1 },
    IndexFuncTest { in: "\x80abc", f: is_digit, first: -1, last: -1 },
    IndexFuncTest { in: "\xc0a\xc0", f: is_valid_rune, first: 1, last: 1 },
    IndexFuncTest { in: "\xc0a\xc0", f: negate(is_valid_rune), first: 0, last: 2 },
    IndexFuncTest { in: "\xc0☺\xc0", f: negate(is_valid_rune), first: 0, last: 4 },
    IndexFuncTest { in: "\xc0☺\xc0\xc0", f: negate(is_valid_rune), first: 0, last: 5 },
    IndexFuncTest { in: "ab\xc0a\xc0cd", f: negate(is_valid_rune), first: 2, last: 4 },
    IndexFuncTest { in: "a\xe0\x80cd", f: negate(is_valid_rune), first: 1, last: 2 }
]

export function test_index_func(mutable t: &testing::T) {
    for tc in index_func_tests {
        let first = index_func(tc.in as [byte], tc.f.f)
        if first != tc.first {
            t.errorf("IndexFunc(%q, %s) = %d; want %d", tc.in, tc.f.name, first, tc.first)
        }
        let last = last_index_func(tc.in as [byte], tc.f.f)
        if last != tc.last {
            t.errorf("LastIndexFunc(%q, %s) = %d; want %d", tc.in, tc.f.name, last, tc.last)
        }
    }
}

export struct ReplaceTest {
    in: string,
    old: string,
    new: string,
    n: integer,
    out: string,
}

export let replace_tests: [ReplaceTest] = [
    ReplaceTest { in: "hello", old: "l", new: "L", n: 0, out: "hello" },
    ReplaceTest { in: "hello", old: "l", new: "L", n: -1, out: "heLLo" },
    ReplaceTest { in: "hello", old: "x", new: "X", n: -1, out: "hello" },
    ReplaceTest { in: "", old: "x", new: "X", n: -1, out: "" },
    ReplaceTest { in: "radar", old: "r", new: "<r>", n: -1, out: "<r>ada<r>" },
    ReplaceTest { in: "", old: "", new: "<>", n: -1, out: "<>" },
    ReplaceTest { in: "banana", old: "a", new: "<>", n: -1, out: "b<>n<>n<>" },
    ReplaceTest { in: "banana", old: "a", new: "<>", n: 1, out: "b<>nana" },
    ReplaceTest { in: "banana", old: "a", new: "<>", n: 1000, out: "b<>n<>n<>" },
    ReplaceTest { in: "banana", old: "an", new: "<>", n: -1, out: "b<><>a" },
    ReplaceTest { in: "banana", old: "ana", new: "<>", n: -1, out: "b<>na" },
    ReplaceTest { in: "banana", old: "", new: "<>", n: -1, out: "<>b<>a<>n<>a<>n<>a<>" },
    ReplaceTest { in: "banana", old: "", new: "<>", n: 10, out: "<>b<>a<>n<>a<>n<>a<>" },
    ReplaceTest { in: "banana", old: "", new: "<>", n: 6, out: "<>b<>a<>n<>a<>n<>a" },
    ReplaceTest { in: "banana", old: "", new: "<>", n: 5, out: "<>b<>a<>n<>a<>na" },
    ReplaceTest { in: "banana", old: "", new: "<>", n: 1, out: "<>banana" },
    ReplaceTest { in: "banana", old: "a", new: "a", n: -1, out: "banana" },
    ReplaceTest { in: "banana", old: "a", new: "a", n: 1, out: "banana" },
    ReplaceTest { in: "☺☻☹", old: "", new: "<>", n: -1, out: "<>☺<>☻<>☹<>" }
]

export function test_replace(mutable t: &testing::T) {
    for tt in replace_tests {
        let mutable in = tt.in as [byte]
        let old = tt.old as [byte]
        let new = tt.new as [byte]
        if not asan::ENABLED {
            let allocs = testing::allocs_per_run(10, function() {
                replace(in, old, new, tt.n)
            })
            if allocs > 1 {
                t.errorf("Replace(%q, %q, %q, %d) allocates %.2f objects", tt.in, tt.old, tt.new, tt.n, allocs)
            }
        }
        in = in.extend("<spare>")
        in = in[..<tt.in.length()]
        let mutable out = replace(in, old, new, tt.n)
        {
            let s = out as string
            if s != tt.out {
                t.errorf("Replace(%q, %q, %q, %d) = %q, want %q", tt.in, tt.old, tt.new, tt.n, s, tt.out)
            }
        }
        if in.capacity() == out.capacity() and &in[..<1][0] == &out[..<1][0] {
            t.errorf("Replace(%q, %q, %q, %d) didn't copy", tt.in, tt.old, tt.new, tt.n)
        }
        if tt.n == -1 {
            let out = replace_all(in, old, new)
            {
                let s = out as string
                if s != tt.out {
                    t.errorf("ReplaceAll(%q, %q, %q) = %q, want %q", tt.in, tt.old, tt.new, s, tt.out)
                }
            }
        }
    }
}

export function fuzz_replace(mutable f: &testing::F) {
    for tt in replace_tests {
        f.add(tt.in as [byte], tt.old as [byte], tt.new as [byte], tt.n)
    }
    f.fuzz(function(mutable t: &testing::T, in: [byte], old: [byte], new: [byte], n: integer) {
        let different_impl = function(in: [byte], old: [byte], new: [byte], mutable n: integer) -> [byte] {
            let mutable out: Buffer = bytes_pkg::Buffer {}
            if n < 0 {
                n = math::MAX_INT
            }
            {
                let mutable i = 0
                while i < in.length() {
                    if n == 0 {
                        out.write(in[i..])
                        break
                    }
                    if has_prefix(in[i..], old) {
                        out.write(new)
                        i += old.length()
                        n -= 1
                        if old.length() != 0 {
                            continue
                        }
                        if i == in.length() {
                            break
                        }
                    }
                    if old.length() == 0 {
                        let (_, length) = utf8::decode_rune(in[i..])
                        out.write(in[i..<i + length])
                        i += length
                    } else {
                        out.write_byte(in[i])
                        i += 1
                    }
                }
            }
            if old.length() == 0 and n != 0 {
                out.write(new)
            }
            return out.bytes()
        }
        {
            let simple = different_impl(in, old, new, n)
            let replace_1 = replace(in, old, new, n)
            if not slices::equal(simple, replace_1) {
                t.errorf("The two implementations do not match %q != %q for Replace(%q, %q, %q, %d)", simple, replace_1, in, old, new, n)
            }
        }
    })
}

export function benchmark_replace(mutable b: &testing::B) {
    for tt in replace_tests {
        let desc = fmt::sprintf("%q %q %q %d", tt.in, tt.old, tt.new, tt.n)
        let in = tt.in as [byte]
        let old = tt.old as [byte]
        let new = tt.new as [byte]
        b.run(desc, function(mutable b: &testing::B) {
            b.report_allocs()
            while b.loop() {
                replace(in, old, new, tt.n)
            }
        })
    }
}

export struct TitleTest {
    in: string,
    out: string,
}

export let title_tests: [TitleTest] = [
    TitleTest { in: "", out: "" }, TitleTest { in: "a", out: "A" },
    TitleTest { in: " aaa aaa aaa ", out: " Aaa Aaa Aaa " },
    TitleTest { in: " Aaa Aaa Aaa ", out: " Aaa Aaa Aaa " },
    TitleTest { in: "123a456", out: "123a456" },
    TitleTest { in: "double-blind", out: "Double-Blind" },
    TitleTest { in: "ÿøû", out: "Ÿøû" },
    TitleTest { in: "with_underscore", out: "With_underscore" },
    TitleTest { in: "unicode \xe2\x80\xa8 line separator", out: "Unicode \xe2\x80\xa8 Line Separator" }
]

export function test_title(mutable t: &testing::T) {
    for tt in title_tests {
        {
            let s = title(tt.in as [byte]) as string
            if s != tt.out {
                t.errorf("Title(%q) = %q, want %q", tt.in, s, tt.out)
            }
        }
    }
}

export let to_title_tests: [TitleTest] = [
    TitleTest { in: "", out: "" }, TitleTest { in: "a", out: "A" },
    TitleTest { in: " aaa aaa aaa ", out: " AAA AAA AAA " },
    TitleTest { in: " Aaa Aaa Aaa ", out: " AAA AAA AAA " },
    TitleTest { in: "123a456", out: "123A456" },
    TitleTest { in: "double-blind", out: "DOUBLE-BLIND" },
    TitleTest { in: "ÿøû", out: "ŸØÛ" }
]

export function test_to_title(mutable t: &testing::T) {
    for tt in to_title_tests {
        {
            let s = to_title(tt.in as [byte]) as string
            if s != tt.out {
                t.errorf("ToTitle(%q) = %q, want %q", tt.in, s, tt.out)
            }
        }
    }
}

export let equal_fold_tests: [struct { s: string, t: string, out: boolean }] = [
    struct { s: string, t: string, out: boolean } { s: "abc", t: "abc", out: true },
    struct { s: string, t: string, out: boolean } { s: "ABcd", t: "ABcd", out: true },
    struct { s: string, t: string, out: boolean } { s: "123abc", t: "123ABC", out: true },
    struct { s: string, t: string, out: boolean } { s: "αβδ", t: "ΑΒΔ", out: true },
    struct { s: string, t: string, out: boolean } { s: "abc", t: "xyz", out: false },
    struct { s: string, t: string, out: boolean } { s: "abc", t: "XYZ", out: false },
    struct { s: string, t: string, out: boolean } { s: "abcdefghijk", t: "abcdefghijX", out: false },
    struct { s: string, t: string, out: boolean } { s: "abcdefghijk", t: "abcdefghij\u212A", out: true },
    struct { s: string, t: string, out: boolean } { s: "abcdefghijK", t: "abcdefghij\u212A", out: true },
    struct { s: string, t: string, out: boolean } { s: "abcdefghijkz", t: "abcdefghij\u212Ay", out: false },
    struct { s: string, t: string, out: boolean } { s: "abcdefghijKz", t: "abcdefghij\u212Ay", out: false }
]

export function test_equal_fold(mutable t: &testing::T) {
    for tt in equal_fold_tests {
        {
            let out = equal_fold(tt.s as [byte], tt.t as [byte])
            if out != tt.out {
                t.errorf("EqualFold(%#q, %#q) = %v, want %v", tt.s, tt.t, out, tt.out)
            }
        }
        {
            let out = equal_fold(tt.t as [byte], tt.s as [byte])
            if out != tt.out {
                t.errorf("EqualFold(%#q, %#q) = %v, want %v", tt.t, tt.s, out, tt.out)
            }
        }
    }
}

let cut_tests: [struct { s: string, sep: string, before: string, after: string, found: boolean }] = [struct { s: string, sep: string, before: string, after: string, found: boolean } {
    s: "abc",
    sep: "b",
    before: "a",
    after: "c",
    found: true,
}, struct { s: string, sep: string, before: string, after: string, found: boolean } {
    s: "abc",
    sep: "a",
    before: "",
    after: "bc",
    found: true,
}, struct { s: string, sep: string, before: string, after: string, found: boolean } {
    s: "abc",
    sep: "c",
    before: "ab",
    after: "",
    found: true,
}, struct { s: string, sep: string, before: string, after: string, found: boolean } {
    s: "abc",
    sep: "abc",
    before: "",
    after: "",
    found: true,
}, struct { s: string, sep: string, before: string, after: string, found: boolean } {
    s: "abc",
    sep: "",
    before: "",
    after: "abc",
    found: true,
}, struct { s: string, sep: string, before: string, after: string, found: boolean } {
    s: "abc",
    sep: "d",
    before: "abc",
    after: "",
    found: false,
}, struct { s: string, sep: string, before: string, after: string, found: boolean } {
    s: "",
    sep: "d",
    before: "",
    after: "",
    found: false,
}, struct { s: string, sep: string, before: string, after: string, found: boolean } {
    s: "",
    sep: "",
    before: "",
    after: "",
    found: true,
}]

export function test_cut(mutable t: &testing::T) {
    for tt in cut_tests {
        {
            let (before, after, found) = cut(tt.s as [byte], tt.sep as [byte])
            if before as string != tt.before or after as string != tt.after or found != tt.found {
                t.errorf("Cut(%q, %q) = %q, %q, %v, want %q, %q, %v", tt.s, tt.sep, before, after, found, tt.before, tt.after, tt.found)
            }
        }
    }
}

export function test_cut_last(mutable t: &testing::T) {
    let tests: [struct { s: string, sep: string, before: string, after: string, found: boolean }] = [struct { s: string, sep: string, before: string, after: string, found: boolean } {
        s: "a/b/c",
        sep: "/",
        before: "a/b",
        after: "c",
        found: true,
    }, struct { s: string, sep: string, before: string, after: string, found: boolean } {
        s: "a//b//c",
        sep: "//",
        before: "a//b",
        after: "c",
        found: true,
    }, struct { s: string, sep: string, before: string, after: string, found: boolean } {
        s: "abc",
        sep: "/",
        before: "abc",
        after: "",
        found: false,
    }, struct { s: string, sep: string, before: string, after: string, found: boolean } {
        s: "abc",
        sep: "",
        before: "abc",
        after: "",
        found: true,
    }, struct { s: string, sep: string, before: string, after: string, found: boolean } {
        s: "",
        sep: "",
        before: "",
        after: "",
        found: true,
    }, struct { s: string, sep: string, before: string, after: string, found: boolean } {
        s: "/abc",
        sep: "/",
        before: "",
        after: "abc",
        found: true,
    }, struct { s: string, sep: string, before: string, after: string, found: boolean } {
        s: "abc/",
        sep: "/",
        before: "abc",
        after: "",
        found: true,
    }]
    for tt in tests {
        {
            let (before, after, found) = cut_last(tt.s as [byte], tt.sep as [byte])
            if before as string != tt.before or after as string != tt.after or found != tt.found {
                t.errorf("CutLast(%q, %q) = %q, %q, %v; want %q, %q, %v", tt.s, tt.sep, before, after, found, tt.before, tt.after, tt.found)
            }
        }
    }
}

let cut_prefix_tests: [struct { s: string, sep: string, after: string, found: boolean }] = [
    struct { s: string, sep: string, after: string, found: boolean } { s: "abc", sep: "a", after: "bc", found: true },
    struct { s: string, sep: string, after: string, found: boolean } { s: "abc", sep: "abc", after: "", found: true },
    struct { s: string, sep: string, after: string, found: boolean } { s: "abc", sep: "", after: "abc", found: true },
    struct { s: string, sep: string, after: string, found: boolean } { s: "abc", sep: "d", after: "abc", found: false },
    struct { s: string, sep: string, after: string, found: boolean } { s: "", sep: "d", after: "", found: false },
    struct { s: string, sep: string, after: string, found: boolean } { s: "", sep: "", after: "", found: true }
]

export function test_cut_prefix(mutable t: &testing::T) {
    for tt in cut_prefix_tests {
        {
            let (after, found) = cut_prefix(tt.s as [byte], tt.sep as [byte])
            if after as string != tt.after or found != tt.found {
                t.errorf("CutPrefix(%q, %q) = %q, %v, want %q, %v", tt.s, tt.sep, after, found, tt.after, tt.found)
            }
        }
    }
}

let cut_suffix_tests: [struct { s: string, sep: string, before: string, found: boolean }] = [
    struct { s: string, sep: string, before: string, found: boolean } { s: "abc", sep: "bc", before: "a", found: true },
    struct { s: string, sep: string, before: string, found: boolean } { s: "abc", sep: "abc", before: "", found: true },
    struct { s: string, sep: string, before: string, found: boolean } { s: "abc", sep: "", before: "abc", found: true },
    struct { s: string, sep: string, before: string, found: boolean } { s: "abc", sep: "d", before: "abc", found: false },
    struct { s: string, sep: string, before: string, found: boolean } { s: "", sep: "d", before: "", found: false },
    struct { s: string, sep: string, before: string, found: boolean } { s: "", sep: "", before: "", found: true }
]

export function test_cut_suffix(mutable t: &testing::T) {
    for tt in cut_suffix_tests {
        {
            let (before, found) = cut_suffix(tt.s as [byte], tt.sep as [byte])
            if before as string != tt.before or found != tt.found {
                t.errorf("CutSuffix(%q, %q) = %q, %v, want %q, %v", tt.s, tt.sep, before, found, tt.before, tt.found)
            }
        }
    }
}

export function test_buffer_grow_negative(mutable t: &testing::T) {
    defer function() {
        {
            let err = recover()
            if err == nil {
                t.fatal("Grow(-1) should have panicked")
            }
        }
    }()
    let mutable b: Buffer = bytes_pkg::Buffer {}
    b.grow(-1)
}

export function test_buffer_truncate_negative(mutable t: &testing::T) {
    defer function() {
        {
            let err = recover()
            if err == nil {
                t.fatal("Truncate(-1) should have panicked")
            }
        }
    }()
    let mutable b: Buffer = bytes_pkg::Buffer {}
    b.truncate(-1)
}

export function test_buffer_truncate_out_of_range(mutable t: &testing::T) {
    defer function() {
        {
            let err = recover()
            if err == nil {
                t.fatal("Truncate(20) should have panicked")
            }
        }
    }()
    let mutable b: Buffer = bytes_pkg::Buffer {}
    b.write(([byte])::with_length(10))
    b.truncate(20)
}

let contains_tests: [struct { b: [byte], subslice: [byte], want: boolean }] = [struct { b: [byte], subslice: [byte], want: boolean } { b: "hello" as [byte], subslice: "hel" as [byte], want: true }, struct { b: [byte], subslice: [byte], want: boolean } { b: "日本語" as [byte], subslice: "日本" as [byte], want: true }, struct { b: [byte], subslice: [byte], want: boolean } { b: "hello" as [byte], subslice: "Hello, world" as [byte], want: false }, struct { b: [byte], subslice: [byte], want: boolean } { b: "東京" as [byte], subslice: "京東" as [byte], want: false }]

export function test_contains(mutable t: &testing::T) {
    for tt in contains_tests {
        {
            let got = contains(tt.b, tt.subslice)
            if got != tt.want {
                t.errorf("Contains(%q, %q) = %v, want %v", tt.b, tt.subslice, got, tt.want)
            }
        }
    }
}

export let contains_any_tests: [struct { b: [byte], substr: string, expected: boolean }] = [
    struct { b: [byte], substr: string, expected: boolean } { b: "" as [byte], substr: "", expected: false },
    struct { b: [byte], substr: string, expected: boolean } { b: "" as [byte], substr: "a", expected: false },
    struct { b: [byte], substr: string, expected: boolean } { b: "" as [byte], substr: "abc", expected: false },
    struct { b: [byte], substr: string, expected: boolean } { b: "a" as [byte], substr: "", expected: false },
    struct { b: [byte], substr: string, expected: boolean } { b: "a" as [byte], substr: "a", expected: true },
    struct { b: [byte], substr: string, expected: boolean } { b: "aaa" as [byte], substr: "a", expected: true },
    struct { b: [byte], substr: string, expected: boolean } { b: "abc" as [byte], substr: "xyz", expected: false },
    struct { b: [byte], substr: string, expected: boolean } { b: "abc" as [byte], substr: "xcz", expected: true },
    struct { b: [byte], substr: string, expected: boolean } { b: "a☺b☻c☹d" as [byte], substr: "uvw☻xyz", expected: true },
    struct { b: [byte], substr: string, expected: boolean } { b: "aRegExp*" as [byte], substr: ".(|)*+?^$[]", expected: true },
    struct { b: [byte], substr: string, expected: boolean } { b: (dots + dots + dots) as [byte], substr: " ", expected: false }
]

export function test_contains_any(mutable t: &testing::T) {
    for ct in contains_any_tests {
        if contains_any(ct.b, ct.substr) != ct.expected {
            t.errorf("ContainsAny(%s, %s) = %v, want %v", ct.b, ct.substr, not ct.expected, ct.expected)
        }
    }
}

export let contains_rune_tests: [struct { b: [byte], r: character, expected: boolean }] = [
    struct { b: [byte], r: int32, expected: boolean } { b: "" as [byte], r: 'a', expected: false },
    struct { b: [byte], r: int32, expected: boolean } { b: "a" as [byte], r: 'a', expected: true },
    struct { b: [byte], r: int32, expected: boolean } { b: "aaa" as [byte], r: 'a', expected: true },
    struct { b: [byte], r: int32, expected: boolean } { b: "abc" as [byte], r: 'y', expected: false },
    struct { b: [byte], r: int32, expected: boolean } { b: "abc" as [byte], r: 'c', expected: true },
    struct { b: [byte], r: int32, expected: boolean } { b: "a☺b☻c☹d" as [byte], r: 'x', expected: false },
    struct { b: [byte], r: int32, expected: boolean } { b: "a☺b☻c☹d" as [byte], r: '☻', expected: true },
    struct { b: [byte], r: int32, expected: boolean } { b: "aRegExp*" as [byte], r: '*', expected: true }
]

export function test_contains_rune(mutable t: &testing::T) {
    for ct in contains_rune_tests {
        if contains_rune(ct.b, ct.r) != ct.expected {
            t.errorf("ContainsRune(%q, %q) = %v, want %v", ct.b, ct.r, not ct.expected, ct.expected)
        }
    }
}

export function test_contains_func(mutable t: &testing::T) {
    for ct in contains_rune_tests {
        if contains_func(ct.b, function(r: character) -> boolean {
            return ct.r == r
        }) != ct.expected {
            t.errorf("ContainsFunc(%q, func(%q)) = %v, want %v", ct.b, ct.r, not ct.expected, ct.expected)
        }
    }
}

let make_fields_input = function() -> [byte] {
    let mutable x = ([byte])::with_length(1 << 20)
    let mutable r = rand::new(rand::new_source(99))
    for i in 0..<x.length() {
        when r.intn(10) is {
            0 => {
                x[i] = ' '
            }
            1 => {
                if i > 0 and x[i - 1] == 'x' {
                    x[i - 1..].copy_from("χ")
                    break
                }
                {
                    x[i] = 'x'
                }
            }
            _ => {
                x[i] = 'x'
            }
        }
    }
    return x
}

let make_fields_input_ascii = function() -> [byte] {
    let mutable x = ([byte])::with_length(1 << 20)
    let mutable r = rand::new(rand::new_source(99))
    for i in 0..<x.length() {
        if r.intn(10) == 0 {
            x[i] = ' '
        } else {
            x[i] = 'x'
        }
    }
    return x
}

let bytesdata: [struct { name: string, data: [byte] }] = [struct { name: string, data: [byte] } { name: "ASCII", data: make_fields_input_ascii() }, struct { name: string, data: [byte] } { name: "Mixed", data: make_fields_input() }]

export function benchmark_fields(mutable b: &testing::B) {
    for sd in bytesdata {
        b.run(sd.name, function(mutable b: &testing::B) {
            {
                let mutable j_iter_0 = 1 << 4
                while j_iter_0 <= 1 << 20 {
                    let mutable j = j_iter_0
                    b.run(fmt::sprintf("%d", j), function(mutable b: &testing::B) {
                        b.report_allocs()
                        b.set_bytes(j as int64)
                        let data = sd.data[..<j]
                        {
                            let mutable i = 0
                            while i < b.n {
                                fields(data)
                                i += 1
                            }
                        }
                    })
                    j_iter_0 <<= 4
                }
            }
        })
    }
}

export function benchmark_fields_func(mutable b: &testing::B) {
    for sd in bytesdata {
        b.run(sd.name, function(mutable b: &testing::B) {
            {
                let mutable j_iter_1 = 1 << 4
                while j_iter_1 <= 1 << 20 {
                    let mutable j = j_iter_1
                    b.run(fmt::sprintf("%d", j), function(mutable b: &testing::B) {
                        b.report_allocs()
                        b.set_bytes(j as int64)
                        let data = sd.data[..<j]
                        {
                            let mutable i = 0
                            while i < b.n {
                                fields_func(data, unicode::is_space)
                                i += 1
                            }
                        }
                    })
                    j_iter_1 <<= 4
                }
            }
        })
    }
}

export function benchmark_trim_space(mutable b: &testing::B) {
    let tests: [struct { name: string, input: [byte] }] = [struct { name: string, input: [byte] } { name: "NoTrim", input: "typical" as [byte] }, struct { name: string, input: [byte] } { name: "ASCII", input: "  foo bar  " as [byte] }, struct { name: string, input: [byte] } { name: "SomeNonASCII", input: "    \u2000\t\r\n x\t\t\r\r\ny\n \u3000    " as [byte] }, struct { name: string, input: [byte] } { name: "JustNonASCII", input: "\u2000\u2000\u2000☺☺☺☺\u3000\u3000\u3000" as [byte] }]
    for test in tests {
        b.run(test.name, function(b: &testing::B) {
            {
                let mutable i = 0
                while i < b.n {
                    trim_space(test.input)
                    i += 1
                }
            }
        })
    }
}

export function benchmark_to_valid_utf8(mutable b: &testing::B) {
    let tests: [struct { name: string, input: [byte] }] = [struct { name: string, input: [byte] } { name: "Valid", input: "typical" as [byte] }, struct { name: string, input: [byte] } { name: "InvalidASCII", input: "foo\xffbar" as [byte] }, struct { name: string, input: [byte] } { name: "InvalidNonASCII", input: "日本語\xff日本語" as [byte] }]
    let replacement = "\uFFFD" as [byte]
    b.reset_timer()
    for test in tests {
        b.run(test.name, function(b: &testing::B) {
            {
                let mutable i = 0
                while i < b.n {
                    to_valid_utf8(test.input, replacement)
                    i += 1
                }
            }
        })
    }
}

function make_bench_input_hard() -> [byte] {
    let tokens = ([string; 10]) { "<a>", "<p>", "<b>", "<strong>", "</a>", "</p>", "</b>", "</strong>", "hello", "world" }
    let mutable x = ([byte])::with_capacity(1 << 20)
    let mutable r = rand::new(rand::new_source(99))
    loop {
        let i = r.intn(tokens.length())
        if x.length() + tokens[i].length() >= 1 << 20 {
            break
        }
        x = x.extend(tokens[i])
    }
    return x
}

let bench_input_hard = make_bench_input_hard()

function benchmark_index_hard(mutable b: &testing::B, sep: [byte]) {
    let mutable n = index(bench_input_hard, sep)
    if n < 0 {
        n = bench_input_hard.length()
    }
    b.set_bytes(n as int64)
    {
        let mutable i = 0
        while i < b.n {
            index(bench_input_hard, sep)
            i += 1
        }
    }
}

function benchmark_last_index_hard(b: &testing::B, sep: [byte]) {
    {
        let mutable i = 0
        while i < b.n {
            last_index(bench_input_hard, sep)
            i += 1
        }
    }
}

function benchmark_count_hard(b: &testing::B, sep: [byte]) {
    {
        let mutable i = 0
        while i < b.n {
            count(bench_input_hard, sep)
            i += 1
        }
    }
}

export function benchmark_index_hard1(b: &testing::B) {
    benchmark_index_hard(b, "<>" as [byte])
}

export function benchmark_index_hard2(b: &testing::B) {
    benchmark_index_hard(b, "</pre>" as [byte])
}

export function benchmark_index_hard3(b: &testing::B) {
    benchmark_index_hard(b, "<b>hello world</b>" as [byte])
}

export function benchmark_index_hard4(b: &testing::B) {
    benchmark_index_hard(b, "<pre><b>hello</b><strong>world</strong></pre>" as [byte])
}

export function benchmark_last_index_hard1(b: &testing::B) {
    benchmark_last_index_hard(b, "<>" as [byte])
}

export function benchmark_last_index_hard2(b: &testing::B) {
    benchmark_last_index_hard(b, "</pre>" as [byte])
}

export function benchmark_last_index_hard3(b: &testing::B) {
    benchmark_last_index_hard(b, "<b>hello world</b>" as [byte])
}

export function benchmark_count_hard1(b: &testing::B) {
    benchmark_count_hard(b, "<>" as [byte])
}

export function benchmark_count_hard2(b: &testing::B) {
    benchmark_count_hard(b, "</pre>" as [byte])
}

export function benchmark_count_hard3(b: &testing::B) {
    benchmark_count_hard(b, "<b>hello world</b>" as [byte])
}

export function benchmark_split_empty_separator(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            split(bench_input_hard, nil)
            i += 1
        }
    }
}

export function benchmark_split_single_byte_separator(b: &testing::B) {
    let sep = "/" as [byte]
    {
        let mutable i = 0
        while i < b.n {
            split(bench_input_hard, sep)
            i += 1
        }
    }
}

export function benchmark_split_multi_byte_separator(b: &testing::B) {
    let sep = "hello" as [byte]
    {
        let mutable i = 0
        while i < b.n {
            split(bench_input_hard, sep)
            i += 1
        }
    }
}

export function benchmark_split_n_single_byte_separator(b: &testing::B) {
    let sep = "/" as [byte]
    {
        let mutable i = 0
        while i < b.n {
            split_n(bench_input_hard, sep, 10)
            i += 1
        }
    }
}

export function benchmark_split_n_multi_byte_separator(b: &testing::B) {
    let sep = "hello" as [byte]
    {
        let mutable i = 0
        while i < b.n {
            split_n(bench_input_hard, sep, 10)
            i += 1
        }
    }
}

export function benchmark_repeat(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            repeat("-" as [byte], 80)
            i += 1
        }
    }
}

export function benchmark_repeat_large(mutable b: &testing::B) {
    let s = repeat("@" as [byte], 8 * 1024)
    {
        let mutable j = 8
        while j <= 30 {
            for k in (([integer]) { 1, 16, 4097 }) {
                let s = s[..<k]
                let n = (1 << j) / k
                if n == 0 {
                    continue
                }
                b.run(fmt::sprintf("%d/%d", 1 << j, k), function(mutable b: &testing::B) {
                    {
                        let mutable i = 0
                        while i < b.n {
                            repeat(s, n)
                            i += 1
                        }
                    }
                    b.set_bytes((n * s.length()) as int64)
                })
            }
            j += 1
        }
    }
}

export function benchmark_bytes_compare(mutable b: &testing::B) {
    {
        let mutable n_iter_2 = 1
        while n_iter_2 <= 2048 {
            let mutable n = n_iter_2
            b.run(fmt::sprint(n), function(mutable b: &testing::B) {
                let mutable x = ([byte])::with_length(n)
                let mutable y = ([byte])::with_length(n)
                {
                    let mutable i = 0
                    while i < n {
                        x[i] = 'a'
                        i += 1
                    }
                }
                {
                    let mutable i = 0
                    while i < n {
                        y[i] = 'a'
                        i += 1
                    }
                }
                b.reset_timer()
                {
                    let mutable i = 0
                    while i < b.n {
                        compare(x, y)
                        i += 1
                    }
                }
            })
            n_iter_2 <<= 1
        }
    }
}

export function benchmark_index_any_ascii(mutable b: &testing::B) {
    let x = repeat(['#'], 2048)
    let cs = "0123456789abcdefghijklmnopqrstuvwxyz0123456789abcdefghijklmnopqrstuvwxyz"
    {
        let mutable k_iter_3 = 1
        while k_iter_3 <= 2048 {
            let mutable k = k_iter_3
            {
                let mutable j_iter_4 = 1
                while j_iter_4 <= 64 {
                    let mutable j = j_iter_4
                    b.run(fmt::sprintf("%d:%d", k, j), function(b: &testing::B) {
                        {
                            let mutable i = 0
                            while i < b.n {
                                index_any(x[..<k], cs[..<j])
                                i += 1
                            }
                        }
                    })
                    j_iter_4 <<= 1
                }
            }
            k_iter_3 <<= 4
        }
    }
}

export function benchmark_index_any_utf8(mutable b: &testing::B) {
    let x = repeat(['#'], 2048)
    let cs = "你好世界, hello world. 你好世界, hello world. 你好世界, hello world."
    {
        let mutable k_iter_5 = 1
        while k_iter_5 <= 2048 {
            let mutable k = k_iter_5
            {
                let mutable j_iter_6 = 1
                while j_iter_6 <= 64 {
                    let mutable j = j_iter_6
                    b.run(fmt::sprintf("%d:%d", k, j), function(b: &testing::B) {
                        {
                            let mutable i = 0
                            while i < b.n {
                                index_any(x[..<k], cs[..<j])
                                i += 1
                            }
                        }
                    })
                    j_iter_6 <<= 1
                }
            }
            k_iter_5 <<= 4
        }
    }
}

export function benchmark_last_index_any_ascii(mutable b: &testing::B) {
    let x = repeat(['#'], 2048)
    let cs = "0123456789abcdefghijklmnopqrstuvwxyz0123456789abcdefghijklmnopqrstuvwxyz"
    {
        let mutable k_iter_7 = 1
        while k_iter_7 <= 2048 {
            let mutable k = k_iter_7
            {
                let mutable j_iter_8 = 1
                while j_iter_8 <= 64 {
                    let mutable j = j_iter_8
                    b.run(fmt::sprintf("%d:%d", k, j), function(b: &testing::B) {
                        {
                            let mutable i = 0
                            while i < b.n {
                                last_index_any(x[..<k], cs[..<j])
                                i += 1
                            }
                        }
                    })
                    j_iter_8 <<= 1
                }
            }
            k_iter_7 <<= 4
        }
    }
}

export function benchmark_last_index_any_utf8(mutable b: &testing::B) {
    let x = repeat(['#'], 2048)
    let cs = "你好世界, hello world. 你好世界, hello world. 你好世界, hello world."
    {
        let mutable k_iter_9 = 1
        while k_iter_9 <= 2048 {
            let mutable k = k_iter_9
            {
                let mutable j_iter_10 = 1
                while j_iter_10 <= 64 {
                    let mutable j = j_iter_10
                    b.run(fmt::sprintf("%d:%d", k, j), function(b: &testing::B) {
                        {
                            let mutable i = 0
                            while i < b.n {
                                last_index_any(x[..<k], cs[..<j])
                                i += 1
                            }
                        }
                    })
                    j_iter_10 <<= 1
                }
            }
            k_iter_9 <<= 4
        }
    }
}

export function benchmark_trim_ascii(mutable b: &testing::B) {
    let cs = "0123456789abcdef"
    {
        let mutable k_iter_11 = 1
        while k_iter_11 <= 4096 {
            let mutable k = k_iter_11
            {
                let mutable j_iter_12 = 1
                while j_iter_12 <= 16 {
                    let mutable j = j_iter_12
                    b.run(fmt::sprintf("%d:%d", k, j), function(b: &testing::B) {
                        let x = repeat(cs[..<j] as [byte], k)
                        {
                            let mutable i = 0
                            while i < b.n {
                                trim(x[..<k], cs[..<j])
                                i += 1
                            }
                        }
                    })
                    j_iter_12 <<= 1
                }
            }
            k_iter_11 <<= 4
        }
    }
}

export function benchmark_trim_byte(b: &testing::B) {
    let x = "  the quick brown fox   " as [byte]
    {
        let mutable i = 0
        while i < b.n {
            trim(x, " ")
            i += 1
        }
    }
}

export function benchmark_index_periodic(mutable b: &testing::B) {
    let key: [byte] = [1, 1]
    for skip in (([integer; 6]) { 2, 4, 8, 16, 32, 64 }) {
        b.run(fmt::sprintf("IndexPeriodic%d", skip), function(b: &testing::B) {
            let mutable buf = ([byte])::with_length(1 << 16)
            {
                let mutable i = 0
                while i < buf.length() {
                    buf[i] = 1
                    i += skip
                }
            }
            {
                let mutable i = 0
                while i < b.n {
                    index(buf, key)
                    i += 1
                }
            }
        })
    }
}

export function test_clone(mutable t: &testing::T) {
    let clone_tests: [[byte]] = [
        nil as [byte], ([byte])::with_length(0), clone(([byte])::with_length(0)),
        (strings::repeat("a", 42) as [byte])[..<0],
        (strings::repeat("a", 42) as [byte])[..<0].clip(), "short" as [byte],
        strings::repeat("a", 42) as [byte]
    ]
    for input in clone_tests {
        let clone_1 = clone(input)
        if not equal(clone_1, input) {
            t.errorf("Clone(%q) = %q; want %q", input, clone_1, input)
        }
        if input == nil and clone_1 != nil {
            t.errorf("Clone(%#v) return value should be equal to nil slice.", input)
        }
        if input != nil and clone_1 == nil {
            t.errorf("Clone(%#v) return value should not be equal to nil slice.", input)
        }
        if input.capacity() != 0 and unsafe::slice_data(input) == unsafe::slice_data(clone_1) {
            t.errorf("Clone(%q) return value should not reference inputs backing memory.", input)
        }
    }
}
