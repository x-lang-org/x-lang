// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/strings/strings_test.x
module strings_test

import bytes
import fmt
import internal.asan
import io
import iter
import math
import math.rand
import slices
import strconv
import strings as .
import testing
import unicode
import unicode.utf8
import unsafe
import strings as strings_pkg

function collect(mutable t: &testing::T, seq: iter::Seq<string>) -> [string] {
    let out = slices::collect(seq)
    let out1 = slices::collect(seq)
    if not slices::equal(out, out1) {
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
        let result = slices::collect(lines(s.a))
        if not slices::equal(result, s.b) {
            t.errorf("slices.Collect(Lines(%q)) = %q; want %q", s.a, result, s.b)
        }
    }
}

let abcd = "abcd"

let faces = "☺☻☹"

let commas = "1,2,3,4"

let dots = "1....2....3....4"

export struct IndexTest {
    s: string,
    sep: string,
    out: integer,
}

let index_tests: [IndexTest] = [
    IndexTest { s: "", sep: "", out: 0 }, IndexTest { s: "", sep: "a", out: -1 },
    IndexTest { s: "", sep: "foo", out: -1 }, IndexTest { s: "fo", sep: "foo", out: -1 },
    IndexTest { s: "foo", sep: "foo", out: 0 },
    IndexTest { s: "oofofoofooo", sep: "f", out: 2 },
    IndexTest { s: "oofofoofooo", sep: "foo", out: 4 },
    IndexTest { s: "barfoobarfoo", sep: "foo", out: 3 },
    IndexTest { s: "foo", sep: "", out: 0 }, IndexTest { s: "foo", sep: "o", out: 1 },
    IndexTest { s: "abcABCabc", sep: "A", out: 3 },
    IndexTest { s: "jrzm6jjhorimglljrea4w3rlgosts0w2gia17hno2td4qd1jz", sep: "jz", out: 47 },
    IndexTest { s: "ekkuk5oft4eq0ocpacknhwouic1uua46unx12l37nioq9wbpnocqks6", sep: "ks6", out: 52 },
    IndexTest { s: "999f2xmimunbuyew5vrkla9cpwhmxan8o98ec", sep: "98ec", out: 33 },
    IndexTest { s: "9lpt9r98i04k8bz6c6dsrthb96bhi", sep: "96bhi", out: 24 },
    IndexTest { s: "55u558eqfaod2r2gu42xxsu631xf0zobs5840vl", sep: "5840vl", out: 33 },
    IndexTest { s: "", sep: "a", out: -1 }, IndexTest { s: "x", sep: "a", out: -1 },
    IndexTest { s: "x", sep: "x", out: 0 }, IndexTest { s: "abc", sep: "a", out: 0 },
    IndexTest { s: "abc", sep: "b", out: 1 }, IndexTest { s: "abc", sep: "c", out: 2 },
    IndexTest { s: "abc", sep: "x", out: -1 }, IndexTest { s: "", sep: "ab", out: -1 },
    IndexTest { s: "bc", sep: "ab", out: -1 }, IndexTest { s: "ab", sep: "ab", out: 0 },
    IndexTest { s: "xab", sep: "ab", out: 1 },
    IndexTest { s: "xab"[..<2], sep: "ab", out: -1 }, IndexTest { s: "", sep: "abc", out: -1 },
    IndexTest { s: "xbc", sep: "abc", out: -1 }, IndexTest { s: "abc", sep: "abc", out: 0 },
    IndexTest { s: "xabc", sep: "abc", out: 1 },
    IndexTest { s: "xabc"[..<3], sep: "abc", out: -1 },
    IndexTest { s: "xabxc", sep: "abc", out: -1 }, IndexTest { s: "", sep: "abcd", out: -1 },
    IndexTest { s: "xbcd", sep: "abcd", out: -1 },
    IndexTest { s: "abcd", sep: "abcd", out: 0 },
    IndexTest { s: "xabcd", sep: "abcd", out: 1 },
    IndexTest { s: "xyabcd"[..<5], sep: "abcd", out: -1 },
    IndexTest { s: "xbcqq", sep: "abcqq", out: -1 },
    IndexTest { s: "abcqq", sep: "abcqq", out: 0 },
    IndexTest { s: "xabcqq", sep: "abcqq", out: 1 },
    IndexTest { s: "xyabcqq"[..<6], sep: "abcqq", out: -1 },
    IndexTest { s: "xabxcqq", sep: "abcqq", out: -1 },
    IndexTest { s: "xabcqxq", sep: "abcqq", out: -1 },
    IndexTest { s: "", sep: "01234567", out: -1 },
    IndexTest { s: "32145678", sep: "01234567", out: -1 },
    IndexTest { s: "01234567", sep: "01234567", out: 0 },
    IndexTest { s: "x01234567", sep: "01234567", out: 1 },
    IndexTest { s: "x0123456x01234567", sep: "01234567", out: 9 },
    IndexTest { s: "xx01234567"[..<9], sep: "01234567", out: -1 },
    IndexTest { s: "", sep: "0123456789", out: -1 },
    IndexTest { s: "3214567844", sep: "0123456789", out: -1 },
    IndexTest { s: "0123456789", sep: "0123456789", out: 0 },
    IndexTest { s: "x0123456789", sep: "0123456789", out: 1 },
    IndexTest { s: "x012345678x0123456789", sep: "0123456789", out: 11 },
    IndexTest { s: "xyz0123456789"[..<12], sep: "0123456789", out: -1 },
    IndexTest { s: "x01234567x89", sep: "0123456789", out: -1 },
    IndexTest { s: "", sep: "0123456789012345", out: -1 },
    IndexTest { s: "3214567889012345", sep: "0123456789012345", out: -1 },
    IndexTest { s: "0123456789012345", sep: "0123456789012345", out: 0 },
    IndexTest { s: "x0123456789012345", sep: "0123456789012345", out: 1 },
    IndexTest { s: "x012345678901234x0123456789012345", sep: "0123456789012345", out: 17 },
    IndexTest { s: "", sep: "01234567890123456789", out: -1 },
    IndexTest { s: "32145678890123456789", sep: "01234567890123456789", out: -1 },
    IndexTest { s: "01234567890123456789", sep: "01234567890123456789", out: 0 },
    IndexTest { s: "x01234567890123456789", sep: "01234567890123456789", out: 1 },
    IndexTest { s: "x0123456789012345678x01234567890123456789", sep: "01234567890123456789", out: 21 },
    IndexTest { s: "xyz01234567890123456789"[..<22], sep: "01234567890123456789", out: -1 },
    IndexTest { s: "", sep: "0123456789012345678901234567890", out: -1 },
    IndexTest { s: "321456788901234567890123456789012345678911", sep: "0123456789012345678901234567890", out: -1 },
    IndexTest { s: "0123456789012345678901234567890", sep: "0123456789012345678901234567890", out: 0 },
    IndexTest { s: "x0123456789012345678901234567890", sep: "0123456789012345678901234567890", out: 1 },
    IndexTest { s: "x012345678901234567890123456789x0123456789012345678901234567890", sep: "0123456789012345678901234567890", out: 32 },
    IndexTest { s: "xyz0123456789012345678901234567890"[..<33], sep: "0123456789012345678901234567890", out: -1 },
    IndexTest { s: "", sep: "01234567890123456789012345678901", out: -1 },
    IndexTest { s: "32145678890123456789012345678901234567890211", sep: "01234567890123456789012345678901", out: -1 },
    IndexTest { s: "01234567890123456789012345678901", sep: "01234567890123456789012345678901", out: 0 },
    IndexTest { s: "x01234567890123456789012345678901", sep: "01234567890123456789012345678901", out: 1 },
    IndexTest { s: "x0123456789012345678901234567890x01234567890123456789012345678901", sep: "01234567890123456789012345678901", out: 33 },
    IndexTest { s: "xyz01234567890123456789012345678901"[..<34], sep: "01234567890123456789012345678901", out: -1 },
    IndexTest { s: "xxxxxx012345678901234567890123456789012345678901234567890123456789012", sep: "012345678901234567890123456789012345678901234567890123456789012", out: 6 },
    IndexTest { s: "", sep: "0123456789012345678901234567890123456789", out: -1 },
    IndexTest { s: "xx012345678901234567890123456789012345678901234567890123456789012", sep: "0123456789012345678901234567890123456789", out: 2 },
    IndexTest { s: "xx012345678901234567890123456789012345678901234567890123456789012"[..<41], sep: "0123456789012345678901234567890123456789", out: -1 },
    IndexTest { s: "xx012345678901234567890123456789012345678901234567890123456789012", sep: "0123456789012345678901234567890123456xxx", out: -1 },
    IndexTest { s: "xx0123456789012345678901234567890123456789012345678901234567890120123456789012345678901234567890123456xxx", sep: "0123456789012345678901234567890123456xxx", out: 65 },
    IndexTest { s: "oxoxoxoxoxoxoxoxoxoxoxoy", sep: "oy", out: 22 },
    IndexTest { s: "oxoxoxoxoxoxoxoxoxoxoxox", sep: "oy", out: -1 },
    IndexTest { s: "oxoxoxoxoxoxoxoxoxoxox☺", sep: "☺", out: 22 },
    IndexTest { s: "xx0123456789012345678901234567890123456789012345678901234567890120123456789012345678901234567890123456xxx\xed\x9f\xc0", sep: "\xed\x9f\xc0", out: 105 }
]

let last_index_tests: [IndexTest] = [
    IndexTest { s: "", sep: "", out: 0 }, IndexTest { s: "", sep: "a", out: -1 },
    IndexTest { s: "", sep: "foo", out: -1 }, IndexTest { s: "fo", sep: "foo", out: -1 },
    IndexTest { s: "foo", sep: "foo", out: 0 }, IndexTest { s: "foo", sep: "f", out: 0 },
    IndexTest { s: "oofofoofooo", sep: "f", out: 7 },
    IndexTest { s: "oofofoofooo", sep: "foo", out: 7 },
    IndexTest { s: "barfoobarfoo", sep: "foo", out: 9 },
    IndexTest { s: "foo", sep: "", out: 3 }, IndexTest { s: "foo", sep: "o", out: 2 },
    IndexTest { s: "abcABCabc", sep: "A", out: 3 },
    IndexTest { s: "abcABCabc", sep: "a", out: 6 }
]

let index_any_tests: [IndexTest] = [
    IndexTest { s: "", sep: "", out: -1 }, IndexTest { s: "", sep: "a", out: -1 },
    IndexTest { s: "", sep: "abc", out: -1 }, IndexTest { s: "a", sep: "", out: -1 },
    IndexTest { s: "a", sep: "a", out: 0 }, IndexTest { s: "\x80", sep: "\xffb", out: 0 },
    IndexTest { s: "aaa", sep: "a", out: 0 }, IndexTest { s: "abc", sep: "xyz", out: -1 },
    IndexTest { s: "abc", sep: "xcz", out: 2 },
    IndexTest { s: "ab☺c", sep: "x☺yz", out: 2 },
    IndexTest { s: "a☺b☻c☹d", sep: "cx", out: "a☺b☻".length() },
    IndexTest { s: "a☺b☻c☹d", sep: "uvw☻xyz", out: "a☺b".length() },
    IndexTest { s: "aRegExp*", sep: ".(|)*+?^$[]", out: 7 },
    IndexTest { s: dots + dots + dots, sep: " ", out: -1 },
    IndexTest { s: "012abcba210", sep: "\xffb", out: 4 },
    IndexTest { s: "012\x80bcb\x80210", sep: "\xffb", out: 3 },
    IndexTest { s: "0123456\xcf\x80abc", sep: "\xcfb\x80", out: 10 }
]

let last_index_any_tests: [IndexTest] = [
    IndexTest { s: "", sep: "", out: -1 }, IndexTest { s: "", sep: "a", out: -1 },
    IndexTest { s: "", sep: "abc", out: -1 }, IndexTest { s: "a", sep: "", out: -1 },
    IndexTest { s: "a", sep: "a", out: 0 }, IndexTest { s: "\x80", sep: "\xffb", out: 0 },
    IndexTest { s: "aaa", sep: "a", out: 2 }, IndexTest { s: "abc", sep: "xyz", out: -1 },
    IndexTest { s: "abc", sep: "ab", out: 1 },
    IndexTest { s: "ab☺c", sep: "x☺yz", out: 2 },
    IndexTest { s: "a☺b☻c☹d", sep: "cx", out: "a☺b☻".length() },
    IndexTest { s: "a☺b☻c☹d", sep: "uvw☻xyz", out: "a☺b".length() },
    IndexTest { s: "a.RegExp*", sep: ".(|)*+?^$[]", out: 8 },
    IndexTest { s: dots + dots + dots, sep: " ", out: -1 },
    IndexTest { s: "012abcba210", sep: "\xffb", out: 6 },
    IndexTest { s: "012\x80bcb\x80210", sep: "\xffb", out: 7 },
    IndexTest { s: "0123456\xcf\x80abc", sep: "\xcfb\x80", out: 10 }
]

// Execute f on each test case.  funcName should be the name of f; it's used
// in failure reports.
function run_index_tests(mutable t: &testing::T, f: (string, string) -> integer, func_name: string, test_cases: [IndexTest]) {
    for test in test_cases {
        let actual = f(test.s, test.sep)
        if actual != test.out {
            t.errorf("%s(%q,%q) = %v; want %v", func_name, test.s, test.sep, actual, test.out)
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
    run_index_tests(t, index_any, "IndexAny", index_any_tests)
}

export function test_last_index_any(t: &testing::T) {
    run_index_tests(t, last_index_any, "LastIndexAny", last_index_any_tests)
}

export function test_index_byte(mutable t: &testing::T) {
    for tt in index_tests {
        if tt.sep.length() != 1 {
            continue
        }
        let pos = index_byte(tt.s, tt.sep[0])
        if pos != tt.out {
            t.errorf("IndexByte(%q, %q) = %v; want %v", tt.s, tt.sep[0], pos, tt.out)
        }
    }
}

export function test_last_index_byte(mutable t: &testing::T) {
    let test_cases: [IndexTest] = [
        IndexTest { s: "", sep: "q", out: -1 }, IndexTest { s: "abcdef", sep: "q", out: -1 },
        IndexTest { s: "abcdefabcdef", sep: "a", out: "abcdef".length() },
        IndexTest { s: "abcdefabcdef", sep: "f", out: "abcdefabcde".length() },
        IndexTest { s: "zabcdefabcdef", sep: "z", out: 0 },
        IndexTest { s: "a☺b☻c☹d", sep: "b", out: "a☺".length() }
    ]
    for test in test_cases {
        let actual = last_index_byte(test.s, test.sep[0])
        if actual != test.out {
            t.errorf("LastIndexByte(%q,%c) = %v; want %v", test.s, test.sep[0], actual, test.out)
        }
    }
}

function simple_index(s: string, sep: string) -> integer {
    let n = sep.length()
    {
        let mutable i = n
        while i <= s.length() {
            if s[i - n..<i] == sep {
                return i - n
            }
            i += 1
        }
    }
    return -1
}

export function test_index_random(mutable t: &testing::T) {
    const CHARS = "abcdefghijklmnopqrstuvwxyz0123456789"
    {
        let mutable times = 0
        while times < 10 {
            {
                let mutable str_len = 5 + rand::intn(5)
                while str_len < 140 {
                    let mutable s1 = ([byte])::with_length(str_len)
                    for i in 0..<s1.length() {
                        s1[i] = CHARS[rand::intn(CHARS.length())]
                    }
                    let s = s1 as string
                    {
                        let mutable i = 0
                        while i < 50 {
                            let begin = rand::intn(s.length() + 1)
                            let end = begin + rand::intn(s.length() + 1 - begin)
                            let mutable sep = s[begin..<end]
                            if i % 4 == 0 {
                                let pos = rand::intn(sep.length() + 1)
                                sep = sep[..<pos] + "A" + sep[pos..]
                            }
                            let want = simple_index(s, sep)
                            let res = index(s, sep)
                            if res != want {
                                t.errorf("Index(%s,%s) = %d; want %d", s, sep, res, want)
                            }
                            i += 1
                        }
                    }
                    str_len += 10
                }
            }
            times += 1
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
        struct { in: string, rune: int32, want: integer } { in: "�", rune: '�', want: 0 },
        struct { in: string, rune: int32, want: integer } { in: "\xff", rune: '�', want: 0 },
        struct { in: string, rune: int32, want: integer } { in: "☻x�", rune: '�', want: "☻x".length() },
        struct { in: string, rune: int32, want: integer } { in: "☻x\xe2\x98", rune: '�', want: "☻x".length() },
        struct { in: string, rune: int32, want: integer } { in: "☻x\xe2\x98�", rune: '�', want: "☻x".length() },
        struct { in: string, rune: int32, want: integer } { in: "☻x\xe2\x98x", rune: '�', want: "☻x".length() },
        struct { in: string, rune: int32, want: integer } { in: "a☺b☻c☹d\xe2\x98�\xff�\xed\xa0\x80", rune: -1, want: -1 },
        struct { in: string, rune: int32, want: integer } { in: "a☺b☻c☹d\xe2\x98�\xff�\xed\xa0\x80", rune: 0xD800, want: -1 },
        struct { in: string, rune: int32, want: integer } { in: "a☺b☻c☹d\xe2\x98�\xff�\xed\xa0\x80", rune: utf8::MAX_RUNE + 1, want: -1 },
        struct { in: string, rune: int32, want: integer } { in: "ӆ", rune: 'ӆ', want: 0 },
        struct { in: string, rune: int32, want: integer } { in: "a", rune: 'ӆ', want: -1 },
        struct { in: string, rune: int32, want: integer } { in: "  ӆ", rune: 'ӆ', want: 2 },
        struct { in: string, rune: int32, want: integer } { in: "  a", rune: 'ӆ', want: -1 },
        struct { in: string, rune: int32, want: integer } { in: repeat("ц", 64) + "ӆ", rune: 'ӆ', want: 128 },
        struct { in: string, rune: int32, want: integer } { in: repeat("Ꙁ", 64) + "Ꚁ", rune: '䚀', want: -1 },
        struct { in: string, rune: int32, want: integer } { in: "Ꚁ", rune: 'Ꚁ', want: 0 },
        struct { in: string, rune: int32, want: integer } { in: "a", rune: 'Ꚁ', want: -1 },
        struct { in: string, rune: int32, want: integer } { in: "  Ꚁ", rune: 'Ꚁ', want: 2 },
        struct { in: string, rune: int32, want: integer } { in: "  a", rune: 'Ꚁ', want: -1 },
        struct { in: string, rune: int32, want: integer } { in: repeat("Ꙁ", 64) + "Ꚁ", rune: 'Ꚁ', want: 192 },
        struct { in: string, rune: int32, want: integer } { in: repeat("𡋀", 64) + "𡌀", rune: '𣌀', want: -1 },
        struct { in: string, rune: int32, want: integer } { in: "𡌀", rune: '𡌀', want: 0 },
        struct { in: string, rune: int32, want: integer } { in: "a", rune: '𡌀', want: -1 },
        struct { in: string, rune: int32, want: integer } { in: "  𡌀", rune: '𡌀', want: 2 },
        struct { in: string, rune: int32, want: integer } { in: "  a", rune: '𡌀', want: -1 },
        struct { in: string, rune: int32, want: integer } { in: repeat("𡋀", 64) + "𡌀", rune: '𡌀', want: 256 },
        struct { in: string, rune: int32, want: integer } { in: repeat("𡋀", 64), rune: '𡌀', want: -1 },
        struct { in: string, rune: int32, want: integer } { in: "aaaaaKKKK\U000bc104", rune: '\U000bc104', want: 17 },
        struct { in: string, rune: int32, want: integer } { in: "aaaaaKKKK鄄", rune: '鄄', want: 17 },
        struct { in: string, rune: int32, want: integer } { in: "aaKKKKKa\U000bc104", rune: '\U000bc104', want: 18 },
        struct { in: string, rune: int32, want: integer } { in: "aaKKKKKa鄄", rune: '鄄', want: 18 }
    ]
    for tt in tests {
        {
            let got = index_rune(tt.in, tt.rune)
            if got != tt.want {
                t.errorf("IndexRune(%q, %d) = %v; want %v", tt.in, tt.rune, got, tt.want)
            }
        }
    }
    let haystack = "test" + repeat("𡋀", 32) + "𡌀"
    let allocs = testing::allocs_per_run(1000, function() {
        {
            let i = index_rune(haystack, 's')
            if i != 2 {
                t.fatalf("'s' at %d; want 2", i)
            }
        }
        {
            let i = index_rune(haystack, '𡌀')
            if i != 132 {
                t.fatalf("'𡌀' at %d; want 4", i)
            }
        }
    })
    if allocs != 0 and testing::cover_mode() == "" {
        t.errorf("expected no allocations, got %f", allocs)
    }
}

const BENCHMARK_STRING = "some_text=some☺value"

export function benchmark_index_rune(mutable b: &testing::B) {
    {
        let got = index_rune(BENCHMARK_STRING, '☺')
        if got != 14 {
            b.fatalf("wrong index: expected 14, got=%d", got)
        }
    }
    {
        let mutable i = 0
        while i < b.n {
            index_rune(BENCHMARK_STRING, '☺')
            i += 1
        }
    }
}

let benchmark_long_string = repeat(" ", 100) + BENCHMARK_STRING

export function benchmark_index_rune_long_string(mutable b: &testing::B) {
    {
        let got = index_rune(benchmark_long_string, '☺')
        if got != 114 {
            b.fatalf("wrong index: expected 114, got=%d", got)
        }
    }
    {
        let mutable i = 0
        while i < b.n {
            index_rune(benchmark_long_string, '☺')
            i += 1
        }
    }
}

export function benchmark_index_rune_fast_path(mutable b: &testing::B) {
    {
        let got = index_rune(BENCHMARK_STRING, 'v')
        if got != 17 {
            b.fatalf("wrong index: expected 17, got=%d", got)
        }
    }
    {
        let mutable i = 0
        while i < b.n {
            index_rune(BENCHMARK_STRING, 'v')
            i += 1
        }
    }
}

export function benchmark_index(mutable b: &testing::B) {
    {
        let got = index(BENCHMARK_STRING, "v")
        if got != 17 {
            b.fatalf("wrong index: expected 17, got=%d", got)
        }
    }
    {
        let mutable i = 0
        while i < b.n {
            index(BENCHMARK_STRING, "v")
            i += 1
        }
    }
}

export function benchmark_last_index(mutable b: &testing::B) {
    {
        let got = index(BENCHMARK_STRING, "v")
        if got != 17 {
            b.fatalf("wrong index: expected 17, got=%d", got)
        }
    }
    {
        let mutable i = 0
        while i < b.n {
            last_index(BENCHMARK_STRING, "v")
            i += 1
        }
    }
}

export function benchmark_index_byte(mutable b: &testing::B) {
    {
        let got = index_byte(BENCHMARK_STRING, 'v')
        if got != 17 {
            b.fatalf("wrong index: expected 17, got=%d", got)
        }
    }
    {
        let mutable i = 0
        while i < b.n {
            index_byte(BENCHMARK_STRING, 'v')
            i += 1
        }
    }
}

export struct SplitTest {
    s: string,
    sep: string,
    n: integer,
    a: [string],
}

let splittests: [SplitTest] = [
    SplitTest { s: "", sep: "", n: -1, a: ([string])::with_length(0) },
    SplitTest { s: abcd, sep: "", n: 2, a: ["a", "bcd"] },
    SplitTest { s: abcd, sep: "", n: 4, a: ["a", "b", "c", "d"] },
    SplitTest { s: abcd, sep: "", n: -1, a: ["a", "b", "c", "d"] },
    SplitTest { s: faces, sep: "", n: -1, a: ["☺", "☻", "☹"] },
    SplitTest { s: faces, sep: "", n: 3, a: ["☺", "☻", "☹"] },
    SplitTest { s: faces, sep: "", n: 17, a: ["☺", "☻", "☹"] },
    SplitTest { s: "☺�☹", sep: "", n: -1, a: ["☺", "�", "☹"] },
    SplitTest { s: abcd, sep: "a", n: 0, a: nil },
    SplitTest { s: abcd, sep: "a", n: -1, a: ["", "bcd"] },
    SplitTest { s: abcd, sep: "z", n: -1, a: ["abcd"] },
    SplitTest { s: commas, sep: ",", n: -1, a: ["1", "2", "3", "4"] },
    SplitTest { s: dots, sep: "...", n: -1, a: ["1", ".2", ".3", ".4"] },
    SplitTest { s: faces, sep: "☹", n: -1, a: ["☺☻", ""] },
    SplitTest { s: faces, sep: "~", n: -1, a: [faces] },
    SplitTest { s: "1 2 3 4", sep: " ", n: 3, a: ["1", "2", "3 4"] },
    SplitTest { s: "1 2", sep: " ", n: 3, a: ["1", "2"] },
    SplitTest { s: "", sep: "T", n: math::MAX_INT / 4, a: [""] },
    SplitTest { s: "\xff-\xff", sep: "", n: -1, a: ["\xff", "-", "\xff"] },
    SplitTest { s: "\xff-\xff", sep: "-", n: -1, a: ["\xff", "\xff"] }
]

export function test_split(mutable t: &testing::T) {
    for tt in splittests {
        let a = split_n(tt.s, tt.sep, tt.n)
        if not slices::equal(a, tt.a) {
            t.errorf("Split(%q, %q, %d) = %v; want %v", tt.s, tt.sep, tt.n, a, tt.a)
            continue
        }
        if tt.n < 0 {
            let a2 = slices::collect(split_seq(tt.s, tt.sep))
            if not slices::equal(a2, tt.a) {
                t.errorf("collect(SplitSeq(%q, %q)) = %v; want %v", tt.s, tt.sep, a2, tt.a)
            }
        }
        if tt.n == 0 {
            continue
        }
        let s = join(a, tt.sep)
        if s != tt.s {
            t.errorf("Join(Split(%q, %q, %d), %q) = %q", tt.s, tt.sep, tt.n, tt.sep, s)
        }
        if tt.n < 0 {
            let b = split(tt.s, tt.sep)
            if not slices::equal(a, b) {
                t.errorf("Split disagrees with SplitN(%q, %q, %d) = %v; want %v", tt.s, tt.sep, tt.n, b, a)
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
        let a = split_after_n(tt.s, tt.sep, tt.n)
        if not slices::equal(a, tt.a) {
            t.errorf("Split(%q, %q, %d) = %v; want %v", tt.s, tt.sep, tt.n, a, tt.a)
            continue
        }
        if tt.n < 0 {
            let a2 = slices::collect(split_after_seq(tt.s, tt.sep))
            if not slices::equal(a2, tt.a) {
                t.errorf("collect(SplitAfterSeq(%q, %q)) = %v; want %v", tt.s, tt.sep, a2, tt.a)
            }
        }
        let s = join(a, "")
        if s != tt.s {
            t.errorf("Join(Split(%q, %q, %d), %q) = %q", tt.s, tt.sep, tt.n, tt.sep, s)
        }
        if tt.n < 0 {
            let b = split_after(tt.s, tt.sep)
            if not slices::equal(a, b) {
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
    FieldsTest { s: "\u2000", a: ([string])::with_length(0) },
    FieldsTest { s: "  abc  ", a: ["abc"] },
    FieldsTest { s: "1 2 3 4", a: ["1", "2", "3", "4"] },
    FieldsTest { s: "1  2  3  4", a: ["1", "2", "3", "4"] },
    FieldsTest { s: "1\t\t2\t\t3\t4", a: ["1", "2", "3", "4"] },
    FieldsTest { s: "1\u20002\u20013\u20024", a: ["1", "2", "3", "4"] },
    FieldsTest { s: "\u2000\u2001\u2002", a: ([string])::with_length(0) },
    FieldsTest { s: "\n™\t™\n", a: ["™", "™"] },
    FieldsTest { s: "\n\u20001™2\u2000 \u2001 ™", a: ["1™2", "™"] },
    FieldsTest { s: "\n1\uFFFD \uFFFD2\u20003\uFFFD4", a: ["1\uFFFD", "\uFFFD2", "3\uFFFD4"] },
    FieldsTest { s: "1\xFF\u2000\xFF2\xFF \xFF", a: ["1\xFF", "\xFF2\xFF", "\xFF"] },
    FieldsTest { s: faces, a: [faces] }
]

export function test_fields(mutable t: &testing::T) {
    for tt in fieldstests {
        let a = fields(tt.s)
        if not slices::equal(a, tt.a) {
            t.errorf("Fields(%q) = %v; want %v", tt.s, a, tt.a)
            continue
        }
        let a2 = collect(t, fields_seq(tt.s))
        if not slices::equal(a2, tt.a) {
            t.errorf("collect(FieldsSeq(%q)) = %v; want %v", tt.s, a2, tt.a)
        }
    }
}

export let fields_func_tests: [FieldsTest] = [FieldsTest { s: "", a: ([string])::with_length(0) }, FieldsTest { s: "XX", a: ([string])::with_length(0) }, FieldsTest { s: "XXhiXXX", a: ["hi"] }, FieldsTest { s: "aXXbXXXcX", a: ["a", "b", "c"] }]

export function test_fields_func(mutable t: &testing::T) {
    for tt in fieldstests {
        let a = fields_func(tt.s, unicode::is_space)
        if not slices::equal(a, tt.a) {
            t.errorf("FieldsFunc(%q, unicode.IsSpace) = %v; want %v", tt.s, a, tt.a)
            continue
        }
    }
    let pred = function(c: character) -> boolean {
        return c == 'X'
    }
    for tt in fields_func_tests {
        let a = fields_func(tt.s, pred)
        if not slices::equal(a, tt.a) {
            t.errorf("FieldsFunc(%q) = %v, want %v", tt.s, a, tt.a)
        }
        let a2 = collect(t, fields_func_seq(tt.s, pred))
        if not slices::equal(a2, tt.a) {
            t.errorf("collect(FieldsFuncSeq(%q)) = %v; want %v", tt.s, a2, tt.a)
        }
    }
}

// Test case for any function which accepts and returns a single string.
export struct StringTest {
    in: string,
    out: string,
}

// Execute f on each test case.  funcName should be the name of f; it's used
// in failure reports.
function run_string_tests(mutable t: &testing::T, f: (string) -> string, func_name: string, test_cases: [StringTest]) {
    for tc in test_cases {
        let actual = f(tc.in)
        if actual != tc.out {
            t.errorf("%s(%q) = %q; want %q", func_name, tc.in, actual, tc.out)
        }
    }
}

let upper_tests: [StringTest] = [
    StringTest { in: "", out: "" }, StringTest { in: "ONLYUPPER", out: "ONLYUPPER" },
    StringTest { in: "abc", out: "ABC" }, StringTest { in: "AbC123", out: "ABC123" },
    StringTest { in: "azAZ09_", out: "AZAZ09_" },
    StringTest { in: "longStrinGwitHmixofsmaLLandcAps", out: "LONGSTRINGWITHMIXOFSMALLANDCAPS" },
    StringTest { in: "RENAN BASTOS 93 AOSDAJDJAIDJAIDAJIaidsjjaidijadsjiadjiOOKKO", out: "RENAN BASTOS 93 AOSDAJDJAIDJAIDAJIAIDSJJAIDIJADSJIADJIOOKKO" },
    StringTest { in: "long\u0250string\u0250with\u0250nonascii\u2C6Fchars", out: "LONG\u2C6FSTRING\u2C6FWITH\u2C6FNONASCII\u2C6FCHARS" },
    StringTest { in: "\u0250\u0250\u0250\u0250\u0250", out: "\u2C6F\u2C6F\u2C6F\u2C6F\u2C6F" },
    StringTest { in: "a\u0080\U0010FFFF", out: "A\u0080\U0010FFFF" }
]

let lower_tests: [StringTest] = [
    StringTest { in: "", out: "" }, StringTest { in: "abc", out: "abc" },
    StringTest { in: "AbC123", out: "abc123" }, StringTest { in: "azAZ09_", out: "azaz09_" },
    StringTest { in: "longStrinGwitHmixofsmaLLandcAps", out: "longstringwithmixofsmallandcaps" },
    StringTest { in: "renan bastos 93 AOSDAJDJAIDJAIDAJIaidsjjaidijadsjiadjiOOKKO", out: "renan bastos 93 aosdajdjaidjaidajiaidsjjaidijadsjiadjiookko" },
    StringTest { in: "LONG\u2C6FSTRING\u2C6FWITH\u2C6FNONASCII\u2C6FCHARS", out: "long\u0250string\u0250with\u0250nonascii\u0250chars" },
    StringTest { in: "\u2C6D\u2C6D\u2C6D\u2C6D\u2C6D", out: "\u0251\u0251\u0251\u0251\u0251" },
    StringTest { in: "A\u0080\U0010FFFF", out: "a\u0080\U0010FFFF" }
]

const SPACE = "\t\v\r\f\n\u0085\u00a0\u2000\u3000"

let trim_space_tests: [StringTest] = [
    StringTest { in: "", out: "" }, StringTest { in: "abc", out: "abc" },
    StringTest { in: SPACE + "abc" + SPACE, out: "abc" }, StringTest { in: " ", out: "" },
    StringTest { in: " \t\r\n \t\t\r\r\n\n ", out: "" },
    StringTest { in: " \t\r\n x\t\t\r\r\n\n ", out: "x" },
    StringTest { in: " \u2000\t\r\n x\t\t\r\r\ny\n \u3000", out: "x\t\t\r\r\ny" },
    StringTest { in: "1 \t\r\n2", out: "1 \t\r\n2" },
    StringTest { in: " x\x80", out: "x\x80" }, StringTest { in: " x\xc0", out: "x\xc0" },
    StringTest { in: "x \xc0\xc0 ", out: "x \xc0\xc0" },
    StringTest { in: "x \xc0", out: "x \xc0" }, StringTest { in: "x \xc0 ", out: "x \xc0" },
    StringTest { in: "x \xc0\xc0 ", out: "x \xc0\xc0" },
    StringTest { in: "x ☺\xc0\xc0 ", out: "x ☺\xc0\xc0" },
    StringTest { in: "x ☺ ", out: "x ☺" }
]

function ten_runes(ch: character) -> string {
    let mutable r = ([character])::with_length(10)
    for i in 0..<r.length() {
        r[i] = ch
    }
    return r as string
}

// User-defined self-inverse mapping function
function rot13(r: character) -> character {
    let step = 13 as character
    if r >= 'a' and r <= 'z' {
        return (r - 'a' + step) % 26 + 'a'
    }
    if r >= 'A' and r <= 'Z' {
        return (r - 'A' + step) % 26 + 'A'
    }
    return r
}

export function test_map(mutable t: &testing::T) {
    let a = ten_runes('a')
    let max_rune = function(_: character) -> character {
        return unicode::MAX_RUNE
    }
    let mutable m = map(max_rune, a)
    let mutable expect = ten_runes(unicode::MAX_RUNE)
    if m != expect {
        t.errorf("growing: expected %q got %q", expect, m)
    }
    let min_rune = function(_: character) -> character {
        return 'a'
    }
    m = map(min_rune, ten_runes(unicode::MAX_RUNE))
    expect = a
    if m != expect {
        t.errorf("shrinking: expected %q got %q", expect, m)
    }
    m = map(rot13, "a to zed")
    expect = "n gb mrq"
    if m != expect {
        t.errorf("rot13: expected %q got %q", expect, m)
    }
    m = map(rot13, map(rot13, "a to zed"))
    expect = "a to zed"
    if m != expect {
        t.errorf("rot13: expected %q got %q", expect, m)
    }
    let drop_not_latin = function(r: character) -> character {
        if unicode::is(unicode::latin, r) {
            return r
        }
        return -1
    }
    m = map(drop_not_latin, "Hello, 세계")
    expect = "Hello"
    if m != expect {
        t.errorf("drop: expected %q got %q", expect, m)
    }
    let identity = function(r: character) -> character {
        return r
    }
    let orig = "Input string that we expect not to be copied."
    m = map(identity, orig)
    if unsafe::string_data(orig) != unsafe::string_data(m) {
        t.error("unexpected copy during identity map")
    }
    let replace_not_latin = function(r: character) -> character {
        if unicode::is(unicode::latin, r) {
            return r
        }
        return utf8::RUNE_ERROR
    }
    m = map(replace_not_latin, "Hello\255World")
    expect = "Hello\uFFFDWorld"
    if m != expect {
        t.errorf("replace invalid sequence: expected %q got %q", expect, m)
    }
    let encode = function(r: character) -> character {
        when r is {
            utf8::RUNE_SELF => {
                return unicode::MAX_RUNE
            }
            unicode::MAX_RUNE => {
                return utf8::RUNE_SELF
            }
        }
        return r
    }
    let s = (utf8::RUNE_SELF as character as string) + (utf8::MAX_RUNE as string)
    let r = (utf8::MAX_RUNE as string) + (utf8::RUNE_SELF as character as string)
    m = map(encode, s)
    if m != r {
        t.errorf("encoding not handled correctly: expected %q got %q", r, m)
    }
    m = map(encode, r)
    if m != s {
        t.errorf("encoding not handled correctly: expected %q got %q", s, m)
    }
    let trim_spaces = function(r: character) -> character {
        if unicode::is_space(r) {
            return -1
        }
        return r
    }
    m = map(trim_spaces, "   abc    123   ")
    expect = "abc123"
    if m != expect {
        t.errorf("trimSpaces: expected %q got %q", expect, m)
    }
}

export function test_to_upper(t: &testing::T) {
    run_string_tests(t, to_upper, "ToUpper", upper_tests)
}

export function test_to_lower(t: &testing::T) {
    run_string_tests(t, to_lower, "ToLower", lower_tests)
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
        let got = to_valid_utf8(tc.in, tc.repl)
        if got != tc.out {
            t.errorf("ToValidUTF8(%q, %q) = %q; want %q", tc.in, tc.repl, got, tc.out)
        }
    }
}

export function benchmark_to_upper(mutable b: &testing::B) {
    for tc in upper_tests {
        b.run(tc.in, function(mutable b: &testing::B) {
            {
                let mutable i = 0
                while i < b.n {
                    let actual = to_upper(tc.in)
                    if actual != tc.out {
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
        b.run(tc.in, function(mutable b: &testing::B) {
            {
                let mutable i = 0
                while i < b.n {
                    let actual = to_lower(tc.in)
                    if actual != tc.out {
                        b.errorf("ToLower(%q) = %q; want %q", tc.in, actual, tc.out)
                    }
                    i += 1
                }
            }
        })
    }
}

export function benchmark_map_no_changes(b: &testing::B) {
    let identity = function(r: character) -> character {
        return r
    }
    {
        let mutable i = 0
        while i < b.n {
            map(identity, "Some string that won't be modified.")
            i += 1
        }
    }
}

export function test_special_case(mutable t: &testing::T) {
    let lower = "abcçdefgğhıijklmnoöprsştuüvyz"
    let upper = "ABCÇDEFGĞHIİJKLMNOÖPRSŞTUÜVYZ"
    let mutable u = to_upper_special(unicode::turkish_case, upper)
    if u != upper {
        t.errorf("Upper(upper) is %s not %s", u, upper)
    }
    u = to_upper_special(unicode::turkish_case, lower)
    if u != upper {
        t.errorf("Upper(lower) is %s not %s", u, upper)
    }
    let mutable l = to_lower_special(unicode::turkish_case, lower)
    if l != lower {
        t.errorf("Lower(lower) is %s not %s", l, lower)
    }
    l = to_lower_special(unicode::turkish_case, upper)
    if l != lower {
        t.errorf("Lower(upper) is %s not %s", l, lower)
    }
}

export function test_trim_space(t: &testing::T) {
    run_string_tests(t, trim_space, "TrimSpace", trim_space_tests)
}

let trim_tests: [struct { f: string, in: string, arg: string, out: string }] = [struct { f: string, in: string, arg: string, out: string } { f: "Trim", in: "abba", arg: "a", out: "bb" }, struct { f: string, in: string, arg: string, out: string } { f: "Trim", in: "abba", arg: "ab", out: "" }, struct { f: string, in: string, arg: string, out: string } { f: "TrimLeft", in: "abba", arg: "ab", out: "" }, struct { f: string, in: string, arg: string, out: string } { f: "TrimRight", in: "abba", arg: "ab", out: "" }, struct { f: string, in: string, arg: string, out: string } { f: "TrimLeft", in: "abba", arg: "a", out: "bba" }, struct { f: string, in: string, arg: string, out: string } { f: "TrimLeft", in: "abba", arg: "b", out: "abba" }, struct { f: string, in: string, arg: string, out: string } { f: "TrimRight", in: "abba", arg: "a", out: "abb" }, struct { f: string, in: string, arg: string, out: string } { f: "TrimRight", in: "abba", arg: "b", out: "abba" }, struct { f: string, in: string, arg: string, out: string } { f: "Trim", in: "<tag>", arg: "<>", out: "tag" }, struct { f: string, in: string, arg: string, out: string } { f: "Trim", in: "* listitem", arg: " *", out: "listitem" }, struct { f: string, in: string, arg: string, out: string } { f: "Trim", in: "\"quote\"", arg: "\"", out: "quote" }, struct { f: string, in: string, arg: string, out: string } {
    f: "Trim",
    in: "\u2C6F\u2C6F\u0250\u0250\u2C6F\u2C6F",
    arg: "\u2C6F",
    out: "\u0250\u0250",
}, struct { f: string, in: string, arg: string, out: string } { f: "Trim", in: "\x80test\xff", arg: "\xff", out: "test" }, struct { f: string, in: string, arg: string, out: string } { f: "Trim", in: " Ġ ", arg: " ", out: "Ġ" }, struct { f: string, in: string, arg: string, out: string } { f: "Trim", in: " Ġİ0", arg: "0 ", out: "Ġİ" }, struct { f: string, in: string, arg: string, out: string } { f: "Trim", in: "abba", arg: "", out: "abba" }, struct { f: string, in: string, arg: string, out: string } { f: "Trim", in: "", arg: "123", out: "" }, struct { f: string, in: string, arg: string, out: string } { f: "Trim", in: "", arg: "", out: "" }, struct { f: string, in: string, arg: string, out: string } { f: "TrimLeft", in: "abba", arg: "", out: "abba" }, struct { f: string, in: string, arg: string, out: string } { f: "TrimLeft", in: "", arg: "123", out: "" }, struct { f: string, in: string, arg: string, out: string } { f: "TrimLeft", in: "", arg: "", out: "" }, struct { f: string, in: string, arg: string, out: string } { f: "TrimRight", in: "abba", arg: "", out: "abba" }, struct { f: string, in: string, arg: string, out: string } { f: "TrimRight", in: "", arg: "123", out: "" }, struct { f: string, in: string, arg: string, out: string } { f: "TrimRight", in: "", arg: "", out: "" }, struct { f: string, in: string, arg: string, out: string } { f: "TrimRight", in: "☺\xc0", arg: "☺", out: "☺\xc0" }, struct { f: string, in: string, arg: string, out: string } { f: "TrimPrefix", in: "aabb", arg: "a", out: "abb" }, struct { f: string, in: string, arg: string, out: string } { f: "TrimPrefix", in: "aabb", arg: "b", out: "aabb" }, struct { f: string, in: string, arg: string, out: string } { f: "TrimSuffix", in: "aabb", arg: "a", out: "aabb" }, struct { f: string, in: string, arg: string, out: string } { f: "TrimSuffix", in: "aabb", arg: "b", out: "aab" }]

export function test_trim(mutable t: &testing::T) {
    for tc in trim_tests {
        let name = tc.f
        let mutable f: (string, string) -> string = nil
        when name is {
            "Trim" => {
                f = trim
            }
            "TrimLeft" => {
                f = trim_left
            }
            "TrimRight" => {
                f = trim_right
            }
            "TrimPrefix" => {
                f = trim_prefix
            }
            "TrimSuffix" => {
                f = trim_suffix
            }
            _ => {
                t.errorf("Undefined trim function %s", name)
            }
        }
        let actual = f(tc.in, tc.arg)
        if actual != tc.out {
            t.errorf("%s(%q, %q) = %q; want %q", name, tc.in, tc.arg, actual, tc.out)
        }
    }
}

export function benchmark_trim(mutable b: &testing::B) {
    b.report_allocs()
    {
        let mutable i = 0
        while i < b.n {
            for tc in trim_tests {
                let name = tc.f
                let mutable f: (string, string) -> string = nil
                when name is {
                    "Trim" => {
                        f = trim
                    }
                    "TrimLeft" => {
                        f = trim_left
                    }
                    "TrimRight" => {
                        f = trim_right
                    }
                    "TrimPrefix" => {
                        f = trim_prefix
                    }
                    "TrimSuffix" => {
                        f = trim_suffix
                    }
                    _ => {
                        b.errorf("Undefined trim function %s", name)
                    }
                }
                let actual = f(tc.in, tc.arg)
                if actual != tc.out {
                    b.errorf("%s(%q, %q) = %q; want %q", name, tc.in, tc.arg, actual, tc.out)
                }
            }
            i += 1
        }
    }
}

export function benchmark_to_valid_utf8(mutable b: &testing::B) {
    let tests: [struct { name: string, input: string }] = [struct { name: string, input: string } { name: "Valid", input: "typical" }, struct { name: string, input: string } { name: "InvalidASCII", input: "foo\xffbar" }, struct { name: string, input: string } { name: "InvalidNonASCII", input: "日本語\xff日本語" }]
    let replacement = "\uFFFD"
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

function negate(p: Predicate) -> Predicate {
    return Predicate { f: function(r: character) -> boolean {
        return not p.f(r)
    }, name: "not " + p.name }
}

let trim_func_tests: [struct { f: Predicate, in: string, trim_out: string, left_out: string, right_out: string }] = [struct { f: Predicate, in: string, trim_out: string, left_out: string, right_out: string } {
    f: is_space,
    in: SPACE + " hello " + SPACE,
    trim_out: "hello",
    left_out: "hello " + SPACE,
    right_out: SPACE + " hello",
}, struct { f: Predicate, in: string, trim_out: string, left_out: string, right_out: string } {
    f: is_digit,
    in: "\u0e50\u0e5212hello34\u0e50\u0e51",
    trim_out: "hello",
    left_out: "hello34\u0e50\u0e51",
    right_out: "\u0e50\u0e5212hello",
}, struct { f: Predicate, in: string, trim_out: string, left_out: string, right_out: string } {
    f: is_upper,
    in: "\u2C6F\u2C6F\u2C6F\u2C6FABCDhelloEF\u2C6F\u2C6FGH\u2C6F\u2C6F",
    trim_out: "hello",
    left_out: "helloEF\u2C6F\u2C6FGH\u2C6F\u2C6F",
    right_out: "\u2C6F\u2C6F\u2C6F\u2C6FABCDhello",
}, struct { f: Predicate, in: string, trim_out: string, left_out: string, right_out: string } {
    f: negate(is_space),
    in: "hello" + SPACE + "hello",
    trim_out: SPACE,
    left_out: SPACE + "hello",
    right_out: "hello" + SPACE,
}, struct { f: Predicate, in: string, trim_out: string, left_out: string, right_out: string } {
    f: negate(is_digit),
    in: "hello\u0e50\u0e521234\u0e50\u0e51helo",
    trim_out: "\u0e50\u0e521234\u0e50\u0e51",
    left_out: "\u0e50\u0e521234\u0e50\u0e51helo",
    right_out: "hello\u0e50\u0e521234\u0e50\u0e51",
}, struct { f: Predicate, in: string, trim_out: string, left_out: string, right_out: string } {
    f: is_valid_rune,
    in: "ab\xc0a\xc0cd",
    trim_out: "\xc0a\xc0",
    left_out: "\xc0a\xc0cd",
    right_out: "ab\xc0a\xc0",
}, struct { f: Predicate, in: string, trim_out: string, left_out: string, right_out: string } {
    f: negate(is_valid_rune),
    in: "\xc0a\xc0",
    trim_out: "a",
    left_out: "a\xc0",
    right_out: "\xc0a",
}, struct { f: Predicate, in: string, trim_out: string, left_out: string, right_out: string } {
    f: is_space,
    in: "",
    trim_out: "",
    left_out: "",
    right_out: "",
}, struct { f: Predicate, in: string, trim_out: string, left_out: string, right_out: string } {
    f: is_space,
    in: " ",
    trim_out: "",
    left_out: "",
    right_out: "",
}]

export function test_trim_func(mutable t: &testing::T) {
    for tc in trim_func_tests {
        let trimmers: [struct { name: string, trim: (string, (character) -> boolean) -> string, out: string }] = [struct { name: string, trim: (string, (int32) -> boolean) -> string, out: string } { name: "TrimFunc", trim: trim_func, out: tc.trim_out }, struct { name: string, trim: (string, (int32) -> boolean) -> string, out: string } { name: "TrimLeftFunc", trim: trim_left_func, out: tc.left_out }, struct { name: string, trim: (string, (int32) -> boolean) -> string, out: string } { name: "TrimRightFunc", trim: trim_right_func, out: tc.right_out }]
        for trimmer in trimmers {
            let actual = trimmer.trim(tc.in, tc.f.f)
            if actual != trimmer.out {
                t.errorf("%s(%q, %q) = %q; want %q", trimmer.name, tc.in, tc.f.name, actual, trimmer.out)
            }
        }
    }
}

let index_func_tests: [struct { in: string, f: Predicate, first: integer, last: integer }] = [struct { in: string, f: Predicate, first: integer, last: integer } { in: "", f: is_valid_rune, first: -1, last: -1 }, struct { in: string, f: Predicate, first: integer, last: integer } { in: "abc", f: is_digit, first: -1, last: -1 }, struct { in: string, f: Predicate, first: integer, last: integer } { in: "0123", f: is_digit, first: 0, last: 3 }, struct { in: string, f: Predicate, first: integer, last: integer } { in: "a1b", f: is_digit, first: 1, last: 1 }, struct { in: string, f: Predicate, first: integer, last: integer } {
    in: SPACE,
    f: is_space,
    first: 0,
    last: SPACE.length() - 3,
}, struct { in: string, f: Predicate, first: integer, last: integer } {
    in: "\u0e50\u0e5212hello34\u0e50\u0e51",
    f: is_digit,
    first: 0,
    last: 18,
}, struct { in: string, f: Predicate, first: integer, last: integer } {
    in: "\u2C6F\u2C6F\u2C6F\u2C6FABCDhelloEF\u2C6F\u2C6FGH\u2C6F\u2C6F",
    f: is_upper,
    first: 0,
    last: 34,
}, struct { in: string, f: Predicate, first: integer, last: integer } {
    in: "12\u0e50\u0e52hello34\u0e50\u0e51",
    f: negate(is_digit),
    first: 8,
    last: 12,
}, struct { in: string, f: Predicate, first: integer, last: integer } { in: "\x801", f: is_digit, first: 1, last: 1 }, struct { in: string, f: Predicate, first: integer, last: integer } { in: "\x80abc", f: is_digit, first: -1, last: -1 }, struct { in: string, f: Predicate, first: integer, last: integer } {
    in: "\xc0a\xc0",
    f: is_valid_rune,
    first: 1,
    last: 1,
}, struct { in: string, f: Predicate, first: integer, last: integer } {
    in: "\xc0a\xc0",
    f: negate(is_valid_rune),
    first: 0,
    last: 2,
}, struct { in: string, f: Predicate, first: integer, last: integer } {
    in: "\xc0☺\xc0",
    f: negate(is_valid_rune),
    first: 0,
    last: 4,
}, struct { in: string, f: Predicate, first: integer, last: integer } {
    in: "\xc0☺\xc0\xc0",
    f: negate(is_valid_rune),
    first: 0,
    last: 5,
}, struct { in: string, f: Predicate, first: integer, last: integer } {
    in: "ab\xc0a\xc0cd",
    f: negate(is_valid_rune),
    first: 2,
    last: 4,
}, struct { in: string, f: Predicate, first: integer, last: integer } {
    in: "a\xe0\x80cd",
    f: negate(is_valid_rune),
    first: 1,
    last: 2,
}, struct { in: string, f: Predicate, first: integer, last: integer } {
    in: "\x80\x80\x80\x80",
    f: negate(is_valid_rune),
    first: 0,
    last: 3,
}]

export function test_index_func(mutable t: &testing::T) {
    for tc in index_func_tests {
        let first = index_func(tc.in, tc.f.f)
        if first != tc.first {
            t.errorf("IndexFunc(%q, %s) = %d; want %d", tc.in, tc.f.name, first, tc.first)
        }
        let last = last_index_func(tc.in, tc.f.f)
        if last != tc.last {
            t.errorf("LastIndexFunc(%q, %s) = %d; want %d", tc.in, tc.f.name, last, tc.last)
        }
    }
}

function equal(m: string, s1: string, s2: string, mutable t: &testing::T) -> boolean {
    if s1 == s2 {
        return true
    }
    let e1 = split(s1, "")
    let e2 = split(s2, "")
    for (i, c1) in e1 {
        if i >= e2.length() {
            break
        }
        let (r1, _) = utf8::decode_rune_in_string(c1)
        let (r2, _) = utf8::decode_rune_in_string(e2[i])
        if r1 != r2 {
            t.errorf("%s diff at %d: U+%04X U+%04X", m, i, r1, r2)
        }
    }
    return false
}

export function test_case_consistency(mutable t: &testing::T) {
    let mutable num_runes = (unicode::MAX_RUNE + 1) as integer
    if testing::short() {
        num_runes = 1000
    }
    let mutable a = ([character])::with_length(num_runes)
    for i in 0..<a.length() {
        a[i] = i as character
    }
    let s = a as string
    let upper = to_upper(s)
    let lower = to_lower(s)
    {
        let n = utf8::rune_count_in_string(upper)
        if n != num_runes {
            t.error("rune count wrong in upper:", n)
        }
    }
    {
        let n = utf8::rune_count_in_string(lower)
        if n != num_runes {
            t.error("rune count wrong in lower:", n)
        }
    }
    if not equal("ToUpper(upper)", to_upper(upper), upper, t) {
        t.error("ToUpper(upper) consistency fail")
    }
    if not equal("ToLower(lower)", to_lower(lower), lower, t) {
        t.error("ToLower(lower) consistency fail")
    }
}

let long_string = "a" + (([byte])::with_length(1 << 16) as string) + "z"

let long_spaces = function() -> string {
    let mutable b = ([byte])::with_length(200)
    for i in 0..<b.length() {
        b[i] = ' '
    }
    return b as string
}()

export let repeat_tests: [struct { in: string, out: string, count: integer }] = [
    struct { in: string, out: string, count: integer } { in: "", out: "", count: 0 },
    struct { in: string, out: string, count: integer } { in: "", out: "", count: 1 },
    struct { in: string, out: string, count: integer } { in: "", out: "", count: 2 },
    struct { in: string, out: string, count: integer } { in: "-", out: "", count: 0 },
    struct { in: string, out: string, count: integer } { in: "-", out: "-", count: 1 },
    struct { in: string, out: string, count: integer } { in: "-", out: "----------", count: 10 },
    struct { in: string, out: string, count: integer } { in: "abc ", out: "abc abc abc ", count: 3 },
    struct { in: string, out: string, count: integer } { in: " ", out: " ", count: 1 },
    struct { in: string, out: string, count: integer } { in: "--", out: "----", count: 2 },
    struct { in: string, out: string, count: integer } { in: "===", out: "======", count: 2 },
    struct { in: string, out: string, count: integer } { in: "000", out: "000000000", count: 3 },
    struct { in: string, out: string, count: integer } { in: "\t\t\t\t", out: "\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t\t", count: 4 },
    struct { in: string, out: string, count: integer } { in: " ", out: long_spaces, count: long_spaces.length() },
    struct { in: string, out: string, count: integer } { in: 0 as character as string, out: ([byte])::with_length(1 << 16) as string, count: 1 << 16 },
    struct { in: string, out: string, count: integer } { in: long_string, out: long_string + long_string, count: 2 }
]

export function test_repeat(mutable t: &testing::T) {
    for tt in repeat_tests {
        let a = repeat(tt.in, tt.count)
        if not equal("Repeat(s)", a, tt.out, t) {
            t.errorf("Repeat(%v, %d) = %v; want %v", tt.in, tt.count, a, tt.out)
            continue
        }
    }
}

function repeat_local(s: string, count: integer) -> (mutable err: Error) {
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
    repeat(s, count)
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
            let err = repeat_local(tt.s, tt.count)
            if tt.err_str == "" {
                if err != nil {
                    t.errorf("#%d panicked %v", i, err)
                }
                continue
            }
            if err == nil or not contains(err.error(), tt.err_str) {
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

function runes_equal(a: [character], b: [character]) -> boolean {
    if a.length() != b.length() {
        return false
    }
    for (i, r) in a {
        if r != b[i] {
            return false
        }
    }
    return true
}

export let runes_tests: [struct { in: string, out: [character], lossy: boolean }] = [
    struct { in: string, out: [int32], lossy: boolean } { in: "", out: ([character])::with_length(0), lossy: false },
    struct { in: string, out: [int32], lossy: boolean } { in: " ", out: [32], lossy: false },
    struct { in: string, out: [int32], lossy: boolean } { in: "ABC", out: [65, 66, 67], lossy: false },
    struct { in: string, out: [int32], lossy: boolean } { in: "abc", out: [97, 98, 99], lossy: false },
    struct { in: string, out: [int32], lossy: boolean } { in: "\u65e5\u672c\u8a9e", out: [26085, 26412, 35486], lossy: false },
    struct { in: string, out: [int32], lossy: boolean } { in: "ab\x80c", out: [97, 98, 0xFFFD, 99], lossy: true },
    struct { in: string, out: [int32], lossy: boolean } { in: "ab\xc0c", out: [97, 98, 0xFFFD, 99], lossy: true }
]

export function test_runes(mutable t: &testing::T) {
    for tt in runes_tests {
        let a = tt.in as [character]
        if not runes_equal(a, tt.out) {
            t.errorf("[]rune(%q) = %v; want %v", tt.in, a, tt.out)
            continue
        }
        if not tt.lossy {
            let s = a as string
            if s != tt.in {
                t.errorf("string([]rune(%q)) = %x; want %x", tt.in, s, tt.in)
            }
        }
    }
}

export function test_read_byte(mutable t: &testing::T) {
    let test_strings = ["", abcd, faces, commas]
    for s in test_strings {
        let mutable reader = new_reader(s)
        {
            let e = reader.unread_byte()
            if e == nil {
                t.errorf("Unreading %q at beginning: expected error", s)
            }
        }
        let mutable res = bytes::Buffer {}
        loop {
            let (b, mutable e) = reader.read_byte()
            if e == io::eof {
                break
            }
            if e != nil {
                t.errorf("Reading %q: %s", s, e)
                break
            }
            res.write_byte(b)
            e = reader.unread_byte()
            if e != nil {
                t.errorf("Unreading %q: %s", s, e)
                break
            }
            let (b1, _re_0_1) = reader.read_byte()
            e = _re_0_1
            if e != nil {
                t.errorf("Reading %q after unreading: %s", s, e)
                break
            }
            if b1 != b {
                t.errorf("Reading %q after unreading: want byte %q, got %q", s, b, b1)
                break
            }
        }
        if res.string() != s {
            t.errorf("Reader(%q).ReadByte() produced %q", s, res.string())
        }
    }
}

export function test_read_rune(mutable t: &testing::T) {
    let test_strings = ["", abcd, faces, commas]
    for s in test_strings {
        let mutable reader = new_reader(s)
        {
            let e = reader.unread_rune()
            if e == nil {
                t.errorf("Unreading %q at beginning: expected error", s)
            }
        }
        let mutable res = ""
        loop {
            let (r, z, mutable e) = reader.read_rune()
            if e == io::eof {
                break
            }
            if e != nil {
                t.errorf("Reading %q: %s", s, e)
                break
            }
            res += r as string
            e = reader.unread_rune()
            if e != nil {
                t.errorf("Unreading %q: %s", s, e)
                break
            }
            let (r1, z1, _re_1_2) = reader.read_rune()
            e = _re_1_2
            if e != nil {
                t.errorf("Reading %q after unreading: %s", s, e)
                break
            }
            if r1 != r {
                t.errorf("Reading %q after unreading: want rune %q, got %q", s, r, r1)
                break
            }
            if z1 != z {
                t.errorf("Reading %q after unreading: want size %d, got %d", s, z, z1)
                break
            }
        }
        if res != s {
            t.errorf("Reader(%q).ReadRune() produced %q", s, res)
        }
    }
}

export let unread_rune_error_tests: [struct { name: string, f: (&Reader) -> unit }] = [struct { name: string, f: (&strings_pkg::Reader) -> unit } { name: "Read", f: function(mutable r: &Reader) {
    r.read([0])
} }, struct { name: string, f: (&strings_pkg::Reader) -> unit } { name: "ReadByte", f: function(mutable r: &Reader) {
    r.read_byte()
} }, struct { name: string, f: (&strings_pkg::Reader) -> unit } { name: "UnreadRune", f: function(mutable r: &Reader) {
    r.unread_rune()
} }, struct { name: string, f: (&strings_pkg::Reader) -> unit } { name: "Seek", f: function(mutable r: &Reader) {
    r.seek(0, io::SEEK_CURRENT)
} }, struct { name: string, f: (&strings_pkg::Reader) -> unit } { name: "WriteTo", f: function(mutable r: &Reader) {
    r.write_to(&bytes::Buffer {})
} }]

export function test_unread_rune_error(mutable t: &testing::T) {
    for tt in unread_rune_error_tests {
        let mutable reader = new_reader("0123456789")
        {
            let (_, _, err) = reader.read_rune()
            if err != nil {
                t.fatal(err)
            }
        }
        tt.f(reader)
        let err = reader.unread_rune()
        if err == nil {
            t.errorf("Unreading after %s: expected error", tt.name)
        }
    }
}

export let replace_tests: [struct { in: string, old: string, new: string, n: integer, out: string }] = [struct { in: string, old: string, new: string, n: integer, out: string } {
    in: "hello",
    old: "l",
    new: "L",
    n: 0,
    out: "hello",
}, struct { in: string, old: string, new: string, n: integer, out: string } {
    in: "hello",
    old: "l",
    new: "L",
    n: -1,
    out: "heLLo",
}, struct { in: string, old: string, new: string, n: integer, out: string } {
    in: "hello",
    old: "x",
    new: "X",
    n: -1,
    out: "hello",
}, struct { in: string, old: string, new: string, n: integer, out: string } { in: "", old: "x", new: "X", n: -1, out: "" }, struct { in: string, old: string, new: string, n: integer, out: string } {
    in: "radar",
    old: "r",
    new: "<r>",
    n: -1,
    out: "<r>ada<r>",
}, struct { in: string, old: string, new: string, n: integer, out: string } {
    in: "",
    old: "",
    new: "<>",
    n: -1,
    out: "<>",
}, struct { in: string, old: string, new: string, n: integer, out: string } {
    in: "banana",
    old: "a",
    new: "<>",
    n: -1,
    out: "b<>n<>n<>",
}, struct { in: string, old: string, new: string, n: integer, out: string } {
    in: "banana",
    old: "a",
    new: "<>",
    n: 1,
    out: "b<>nana",
}, struct { in: string, old: string, new: string, n: integer, out: string } {
    in: "banana",
    old: "a",
    new: "<>",
    n: 1000,
    out: "b<>n<>n<>",
}, struct { in: string, old: string, new: string, n: integer, out: string } {
    in: "banana",
    old: "an",
    new: "<>",
    n: -1,
    out: "b<><>a",
}, struct { in: string, old: string, new: string, n: integer, out: string } {
    in: "banana",
    old: "ana",
    new: "<>",
    n: -1,
    out: "b<>na",
}, struct { in: string, old: string, new: string, n: integer, out: string } {
    in: "banana",
    old: "",
    new: "<>",
    n: -1,
    out: "<>b<>a<>n<>a<>n<>a<>",
}, struct { in: string, old: string, new: string, n: integer, out: string } {
    in: "banana",
    old: "",
    new: "<>",
    n: 10,
    out: "<>b<>a<>n<>a<>n<>a<>",
}, struct { in: string, old: string, new: string, n: integer, out: string } {
    in: "banana",
    old: "",
    new: "<>",
    n: 6,
    out: "<>b<>a<>n<>a<>n<>a",
}, struct { in: string, old: string, new: string, n: integer, out: string } {
    in: "banana",
    old: "",
    new: "<>",
    n: 5,
    out: "<>b<>a<>n<>a<>na",
}, struct { in: string, old: string, new: string, n: integer, out: string } {
    in: "banana",
    old: "",
    new: "<>",
    n: 1,
    out: "<>banana",
}, struct { in: string, old: string, new: string, n: integer, out: string } {
    in: "banana",
    old: "a",
    new: "a",
    n: -1,
    out: "banana",
}, struct { in: string, old: string, new: string, n: integer, out: string } {
    in: "banana",
    old: "a",
    new: "a",
    n: 1,
    out: "banana",
}, struct { in: string, old: string, new: string, n: integer, out: string } {
    in: "☺☻☹",
    old: "",
    new: "<>",
    n: -1,
    out: "<>☺<>☻<>☹<>",
}]

export function test_replace(mutable t: &testing::T) {
    for tt in replace_tests {
        if not asan::ENABLED {
            let allocs = testing::allocs_per_run(10, function() {
                replace(tt.in, tt.old, tt.new, tt.n)
            })
            if allocs > 1 {
                t.errorf("Replace(%q, %q, %q, %d) allocates %.2f objects", tt.in, tt.old, tt.new, tt.n, allocs)
            }
        }
        {
            let s = replace(tt.in, tt.old, tt.new, tt.n)
            if s != tt.out {
                t.errorf("Replace(%q, %q, %q, %d) = %q, want %q", tt.in, tt.old, tt.new, tt.n, s, tt.out)
            }
        }
        if tt.n == -1 {
            let s = replace_all(tt.in, tt.old, tt.new)
            if s != tt.out {
                t.errorf("ReplaceAll(%q, %q, %q) = %q, want %q", tt.in, tt.old, tt.new, s, tt.out)
            }
        }
    }
}

export function fuzz_replace(mutable f: &testing::F) {
    for tt in replace_tests {
        f.add(tt.in, tt.old, tt.new, tt.n)
    }
    f.fuzz(function(mutable t: &testing::T, in: string, old: string, new: string, n: integer) {
        let different_impl = function(in: string, old: string, new: string, mutable n: integer) -> string {
            let mutable out: Builder = strings_pkg::Builder {}
            if n < 0 {
                n = math::MAX_INT
            }
            {
                let mutable i = 0
                while i < in.length() {
                    if n == 0 {
                        out.write_string(in[i..])
                        break
                    }
                    if has_prefix(in[i..], old) {
                        out.write_string(new)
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
                        let (_, length) = utf8::decode_rune_in_string(in[i..])
                        out.write_string(in[i..<i + length])
                        i += length
                    } else {
                        out.write_byte(in[i])
                        i += 1
                    }
                }
            }
            if old.length() == 0 and n != 0 {
                out.write_string(new)
            }
            return out.string()
        }
        {
            let simple = different_impl(in, old, new, n)
            let replace_1 = replace(in, old, new, n)
            if simple != replace_1 {
                t.errorf("The two implementations do not match %q != %q for Replace(%q, %q, %q, %d)", simple, replace_1, in, old, new, n)
            }
        }
    })
}

export function benchmark_replace(mutable b: &testing::B) {
    for tt in replace_tests {
        let desc = fmt::sprintf("%q %q %q %d", tt.in, tt.old, tt.new, tt.n)
        b.run(desc, function(mutable b: &testing::B) {
            b.report_allocs()
            while b.loop() {
                replace(tt.in, tt.old, tt.new, tt.n)
            }
        })
    }
}

export let title_tests: [struct { in: string, out: string }] = [
    struct { in: string, out: string } { in: "", out: "" },
    struct { in: string, out: string } { in: "a", out: "A" },
    struct { in: string, out: string } { in: " aaa aaa aaa ", out: " Aaa Aaa Aaa " },
    struct { in: string, out: string } { in: " Aaa Aaa Aaa ", out: " Aaa Aaa Aaa " },
    struct { in: string, out: string } { in: "123a456", out: "123a456" },
    struct { in: string, out: string } { in: "double-blind", out: "Double-Blind" },
    struct { in: string, out: string } { in: "ÿøû", out: "Ÿøû" },
    struct { in: string, out: string } { in: "with_underscore", out: "With_underscore" },
    struct { in: string, out: string } { in: "unicode \xe2\x80\xa8 line separator", out: "Unicode \xe2\x80\xa8 Line Separator" }
]

export function test_title(mutable t: &testing::T) {
    for tt in title_tests {
        {
            let s = title(tt.in)
            if s != tt.out {
                t.errorf("Title(%q) = %q, want %q", tt.in, s, tt.out)
            }
        }
    }
}

export let contains_tests: [struct { str: string, substr: string, expected: boolean }] = [
    struct { str: string, substr: string, expected: boolean } { str: "abc", substr: "bc", expected: true },
    struct { str: string, substr: string, expected: boolean } { str: "abc", substr: "bcd", expected: false },
    struct { str: string, substr: string, expected: boolean } { str: "abc", substr: "", expected: true },
    struct { str: string, substr: string, expected: boolean } { str: "", substr: "a", expected: false },
    struct { str: string, substr: string, expected: boolean } { str: "xxxxxx", substr: "01", expected: false },
    struct { str: string, substr: string, expected: boolean } { str: "01xxxx", substr: "01", expected: true },
    struct { str: string, substr: string, expected: boolean } { str: "xx01xx", substr: "01", expected: true },
    struct { str: string, substr: string, expected: boolean } { str: "xxxx01", substr: "01", expected: true },
    struct { str: string, substr: string, expected: boolean } { str: "01xxxxx"[1..], substr: "01", expected: false },
    struct { str: string, substr: string, expected: boolean } { str: "xxxxx01"[..<6], substr: "01", expected: false },
    struct { str: string, substr: string, expected: boolean } { str: "xxxxxxx", substr: "012", expected: false },
    struct { str: string, substr: string, expected: boolean } { str: "012xxxx", substr: "012", expected: true },
    struct { str: string, substr: string, expected: boolean } { str: "xx012xx", substr: "012", expected: true },
    struct { str: string, substr: string, expected: boolean } { str: "xxxx012", substr: "012", expected: true },
    struct { str: string, substr: string, expected: boolean } { str: "012xxxxx"[1..], substr: "012", expected: false },
    struct { str: string, substr: string, expected: boolean } { str: "xxxxx012"[..<7], substr: "012", expected: false },
    struct { str: string, substr: string, expected: boolean } { str: "xxxxxxxx", substr: "0123", expected: false },
    struct { str: string, substr: string, expected: boolean } { str: "0123xxxx", substr: "0123", expected: true },
    struct { str: string, substr: string, expected: boolean } { str: "xx0123xx", substr: "0123", expected: true },
    struct { str: string, substr: string, expected: boolean } { str: "xxxx0123", substr: "0123", expected: true },
    struct { str: string, substr: string, expected: boolean } { str: "0123xxxxx"[1..], substr: "0123", expected: false },
    struct { str: string, substr: string, expected: boolean } { str: "xxxxx0123"[..<8], substr: "0123", expected: false },
    struct { str: string, substr: string, expected: boolean } { str: "xxxxxxxxx", substr: "01234", expected: false },
    struct { str: string, substr: string, expected: boolean } { str: "01234xxxx", substr: "01234", expected: true },
    struct { str: string, substr: string, expected: boolean } { str: "xx01234xx", substr: "01234", expected: true },
    struct { str: string, substr: string, expected: boolean } { str: "xxxx01234", substr: "01234", expected: true },
    struct { str: string, substr: string, expected: boolean } { str: "01234xxxxx"[1..], substr: "01234", expected: false },
    struct { str: string, substr: string, expected: boolean } { str: "xxxxx01234"[..<9], substr: "01234", expected: false },
    struct { str: string, substr: string, expected: boolean } { str: "xxxxxxxxxxxx", substr: "01234567", expected: false },
    struct { str: string, substr: string, expected: boolean } { str: "01234567xxxx", substr: "01234567", expected: true },
    struct { str: string, substr: string, expected: boolean } { str: "xx01234567xx", substr: "01234567", expected: true },
    struct { str: string, substr: string, expected: boolean } { str: "xxxx01234567", substr: "01234567", expected: true },
    struct { str: string, substr: string, expected: boolean } { str: "01234567xxxxx"[1..], substr: "01234567", expected: false },
    struct { str: string, substr: string, expected: boolean } { str: "xxxxx01234567"[..<12], substr: "01234567", expected: false },
    struct { str: string, substr: string, expected: boolean } { str: "xxxxxxxxxxxxx", substr: "012345678", expected: false },
    struct { str: string, substr: string, expected: boolean } { str: "012345678xxxx", substr: "012345678", expected: true },
    struct { str: string, substr: string, expected: boolean } { str: "xx012345678xx", substr: "012345678", expected: true },
    struct { str: string, substr: string, expected: boolean } { str: "xxxx012345678", substr: "012345678", expected: true },
    struct { str: string, substr: string, expected: boolean } { str: "012345678xxxxx"[1..], substr: "012345678", expected: false },
    struct { str: string, substr: string, expected: boolean } { str: "xxxxx012345678"[..<13], substr: "012345678", expected: false },
    struct { str: string, substr: string, expected: boolean } { str: "xxxxxxxxxxxxxxxxxxxx", substr: "0123456789ABCDEF", expected: false },
    struct { str: string, substr: string, expected: boolean } { str: "0123456789ABCDEFxxxx", substr: "0123456789ABCDEF", expected: true },
    struct { str: string, substr: string, expected: boolean } { str: "xx0123456789ABCDEFxx", substr: "0123456789ABCDEF", expected: true },
    struct { str: string, substr: string, expected: boolean } { str: "xxxx0123456789ABCDEF", substr: "0123456789ABCDEF", expected: true },
    struct { str: string, substr: string, expected: boolean } { str: "0123456789ABCDEFxxxxx"[1..], substr: "0123456789ABCDEF", expected: false },
    struct { str: string, substr: string, expected: boolean } { str: "xxxxx0123456789ABCDEF"[..<20], substr: "0123456789ABCDEF", expected: false },
    struct { str: string, substr: string, expected: boolean } { str: "xxxxxxxxxxxxxxxxxxxxx", substr: "0123456789ABCDEFG", expected: false },
    struct { str: string, substr: string, expected: boolean } { str: "0123456789ABCDEFGxxxx", substr: "0123456789ABCDEFG", expected: true },
    struct { str: string, substr: string, expected: boolean } { str: "xx0123456789ABCDEFGxx", substr: "0123456789ABCDEFG", expected: true },
    struct { str: string, substr: string, expected: boolean } { str: "xxxx0123456789ABCDEFG", substr: "0123456789ABCDEFG", expected: true },
    struct { str: string, substr: string, expected: boolean } { str: "0123456789ABCDEFGxxxxx"[1..], substr: "0123456789ABCDEFG", expected: false },
    struct { str: string, substr: string, expected: boolean } { str: "xxxxx0123456789ABCDEFG"[..<21], substr: "0123456789ABCDEFG", expected: false },
    struct { str: string, substr: string, expected: boolean } { str: "xx01x", substr: "012", expected: false },
    struct { str: string, substr: string, expected: boolean } { str: "xx0123x", substr: "01234", expected: false },
    struct { str: string, substr: string, expected: boolean } { str: "xx01234567x", substr: "012345678", expected: false },
    struct { str: string, substr: string, expected: boolean } { str: "xx0123456789ABCDEFx", substr: "0123456789ABCDEFG", expected: false }
]

export function test_contains(mutable t: &testing::T) {
    for ct in contains_tests {
        if contains(ct.str, ct.substr) != ct.expected {
            t.errorf("Contains(%s, %s) = %v, want %v", ct.str, ct.substr, not ct.expected, ct.expected)
        }
    }
}

export let contains_any_tests: [struct { str: string, substr: string, expected: boolean }] = [
    struct { str: string, substr: string, expected: boolean } { str: "", substr: "", expected: false },
    struct { str: string, substr: string, expected: boolean } { str: "", substr: "a", expected: false },
    struct { str: string, substr: string, expected: boolean } { str: "", substr: "abc", expected: false },
    struct { str: string, substr: string, expected: boolean } { str: "a", substr: "", expected: false },
    struct { str: string, substr: string, expected: boolean } { str: "a", substr: "a", expected: true },
    struct { str: string, substr: string, expected: boolean } { str: "aaa", substr: "a", expected: true },
    struct { str: string, substr: string, expected: boolean } { str: "abc", substr: "xyz", expected: false },
    struct { str: string, substr: string, expected: boolean } { str: "abc", substr: "xcz", expected: true },
    struct { str: string, substr: string, expected: boolean } { str: "a☺b☻c☹d", substr: "uvw☻xyz", expected: true },
    struct { str: string, substr: string, expected: boolean } { str: "aRegExp*", substr: ".(|)*+?^$[]", expected: true },
    struct { str: string, substr: string, expected: boolean } { str: dots + dots + dots, substr: " ", expected: false }
]

export function test_contains_any(mutable t: &testing::T) {
    for ct in contains_any_tests {
        if contains_any(ct.str, ct.substr) != ct.expected {
            t.errorf("ContainsAny(%s, %s) = %v, want %v", ct.str, ct.substr, not ct.expected, ct.expected)
        }
    }
}

export let contains_rune_tests: [struct { str: string, r: character, expected: boolean }] = [
    struct { str: string, r: int32, expected: boolean } { str: "", r: 'a', expected: false },
    struct { str: string, r: int32, expected: boolean } { str: "a", r: 'a', expected: true },
    struct { str: string, r: int32, expected: boolean } { str: "aaa", r: 'a', expected: true },
    struct { str: string, r: int32, expected: boolean } { str: "abc", r: 'y', expected: false },
    struct { str: string, r: int32, expected: boolean } { str: "abc", r: 'c', expected: true },
    struct { str: string, r: int32, expected: boolean } { str: "a☺b☻c☹d", r: 'x', expected: false },
    struct { str: string, r: int32, expected: boolean } { str: "a☺b☻c☹d", r: '☻', expected: true },
    struct { str: string, r: int32, expected: boolean } { str: "aRegExp*", r: '*', expected: true }
]

export function test_contains_rune(mutable t: &testing::T) {
    for ct in contains_rune_tests {
        if contains_rune(ct.str, ct.r) != ct.expected {
            t.errorf("ContainsRune(%q, %q) = %v, want %v", ct.str, ct.r, not ct.expected, ct.expected)
        }
    }
}

export function test_contains_func(mutable t: &testing::T) {
    for ct in contains_rune_tests {
        if contains_func(ct.str, function(r: character) -> boolean {
            return ct.r == r
        }) != ct.expected {
            t.errorf("ContainsFunc(%q, func(%q)) = %v, want %v", ct.str, ct.r, not ct.expected, ct.expected)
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
    struct { s: string, t: string, out: boolean } { s: "abcdefghijKz", t: "abcdefghij\u212Ay", out: false },
    struct { s: string, t: string, out: boolean } { s: "1", t: "2", out: false },
    struct { s: string, t: string, out: boolean } { s: "utf-8", t: "US-ASCII", out: false }
]

export function test_equal_fold(mutable t: &testing::T) {
    for tt in equal_fold_tests {
        {
            let out = equal_fold(tt.s, tt.t)
            if out != tt.out {
                t.errorf("EqualFold(%#q, %#q) = %v, want %v", tt.s, tt.t, out, tt.out)
            }
        }
        {
            let out = equal_fold(tt.t, tt.s)
            if out != tt.out {
                t.errorf("EqualFold(%#q, %#q) = %v, want %v", tt.t, tt.s, out, tt.out)
            }
        }
    }
}

export function benchmark_equal_fold(mutable b: &testing::B) {
    b.run("Tests", function(mutable b: &testing::B) {
        {
            let mutable i = 0
            while i < b.n {
                for tt in equal_fold_tests {
                    {
                        let out = equal_fold(tt.s, tt.t)
                        if out != tt.out {
                            b.fatal("wrong result")
                        }
                    }
                }
                i += 1
            }
        }
    })
    const S1 = "abcdefghijKz"
    const S2 = "abcDefGhijKz"
    b.run("ASCII", function(b: &testing::B) {
        {
            let mutable i = 0
            while i < b.n {
                equal_fold(S1, S2)
                i += 1
            }
        }
    })
    b.run("UnicodePrefix", function(b: &testing::B) {
        {
            let mutable i = 0
            while i < b.n {
                equal_fold("αβδ" + S1, "ΑΒΔ" + S2)
                i += 1
            }
        }
    })
    b.run("UnicodeSuffix", function(b: &testing::B) {
        {
            let mutable i = 0
            while i < b.n {
                equal_fold(S1 + "αβδ", S2 + "ΑΒΔ")
                i += 1
            }
        }
    })
}

export let count_tests: [struct { s: string, sep: string, num: integer }] = [
    struct { s: string, sep: string, num: integer } { s: "", sep: "", num: 1 },
    struct { s: string, sep: string, num: integer } { s: "", sep: "notempty", num: 0 },
    struct { s: string, sep: string, num: integer } { s: "notempty", sep: "", num: 9 },
    struct { s: string, sep: string, num: integer } { s: "smaller", sep: "not smaller", num: 0 },
    struct { s: string, sep: string, num: integer } { s: "12345678987654321", sep: "6", num: 2 },
    struct { s: string, sep: string, num: integer } { s: "611161116", sep: "6", num: 3 },
    struct { s: string, sep: string, num: integer } { s: "notequal", sep: "NotEqual", num: 0 },
    struct { s: string, sep: string, num: integer } { s: "equal", sep: "equal", num: 1 },
    struct { s: string, sep: string, num: integer } { s: "abc1231231123q", sep: "123", num: 3 },
    struct { s: string, sep: string, num: integer } { s: "11111", sep: "11", num: 2 }
]

export function test_count(mutable t: &testing::T) {
    for tt in count_tests {
        {
            let num = count(tt.s, tt.sep)
            if num != tt.num {
                t.errorf("Count(%q, %q) = %d, want %d", tt.s, tt.sep, num, tt.num)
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
            let (before, after, found) = cut(tt.s, tt.sep)
            if before != tt.before or after != tt.after or found != tt.found {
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
            let (before, after, found) = cut_last(tt.s, tt.sep)
            if before != tt.before or after != tt.after or found != tt.found {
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
            let (after, found) = cut_prefix(tt.s, tt.sep)
            if after != tt.after or found != tt.found {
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
            let (before, found) = cut_suffix(tt.s, tt.sep)
            if before != tt.before or found != tt.found {
                t.errorf("CutSuffix(%q, %q) = %q, %v, want %q, %v", tt.s, tt.sep, before, found, tt.before, tt.found)
            }
        }
    }
}

function make_bench_input_hard() -> string {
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
    return x as string
}

let bench_input_hard = make_bench_input_hard()

function benchmark_index_hard(b: &testing::B, sep: string) {
    {
        let mutable i = 0
        while i < b.n {
            index(bench_input_hard, sep)
            i += 1
        }
    }
}

function benchmark_last_index_hard(b: &testing::B, sep: string) {
    {
        let mutable i = 0
        while i < b.n {
            last_index(bench_input_hard, sep)
            i += 1
        }
    }
}

function benchmark_count_hard(b: &testing::B, sep: string) {
    {
        let mutable i = 0
        while i < b.n {
            count(bench_input_hard, sep)
            i += 1
        }
    }
}

export function benchmark_index_hard1(b: &testing::B) {
    benchmark_index_hard(b, "<>")
}

export function benchmark_index_hard2(b: &testing::B) {
    benchmark_index_hard(b, "</pre>")
}

export function benchmark_index_hard3(b: &testing::B) {
    benchmark_index_hard(b, "<b>hello world</b>")
}

export function benchmark_index_hard4(b: &testing::B) {
    benchmark_index_hard(b, "<pre><b>hello</b><strong>world</strong></pre>")
}

export function benchmark_last_index_hard1(b: &testing::B) {
    benchmark_last_index_hard(b, "<>")
}

export function benchmark_last_index_hard2(b: &testing::B) {
    benchmark_last_index_hard(b, "</pre>")
}

export function benchmark_last_index_hard3(b: &testing::B) {
    benchmark_last_index_hard(b, "<b>hello world</b>")
}

export function benchmark_count_hard1(b: &testing::B) {
    benchmark_count_hard(b, "<>")
}

export function benchmark_count_hard2(b: &testing::B) {
    benchmark_count_hard(b, "</pre>")
}

export function benchmark_count_hard3(b: &testing::B) {
    benchmark_count_hard(b, "<b>hello world</b>")
}

let bench_input_torture = repeat("ABC", 1 << 10) + "123" + repeat("ABC", 1 << 10)

let bench_needle_torture = repeat("ABC", (1 << 10) + 1)

export function benchmark_index_torture(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            index(bench_input_torture, bench_needle_torture)
            i += 1
        }
    }
}

export function benchmark_count_torture(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            count(bench_input_torture, bench_needle_torture)
            i += 1
        }
    }
}

export function benchmark_count_torture_overlapping(b: &testing::B) {
    let a = repeat("ABC", 1 << 20)
    let b_1 = repeat("ABC", 1 << 10)
    {
        let mutable i = 0
        while i < b.n {
            count(a, b_1)
            i += 1
        }
    }
}

export function benchmark_count_byte(mutable b: &testing::B) {
    let index_sizes = [10, 32, 4 << 10, 4 << 20, 64 << 20]
    let bench_str = repeat(BENCHMARK_STRING, (index_sizes[index_sizes.length() - 1] + BENCHMARK_STRING.length() - 1) / BENCHMARK_STRING.length())
    let bench_func = function(mutable b: &testing::B, bench_str: string) {
        b.set_bytes(bench_str.length() as int64)
        {
            let mutable i = 0
            while i < b.n {
                count(bench_str, "=")
                i += 1
            }
        }
    }
    for size in index_sizes {
        b.run(fmt::sprintf("%d", size), function(b: &testing::B) {
            bench_func(b, bench_str[..<size])
        })
    }
}

let make_fields_input = function() -> string {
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
    return x as string
}

let make_fields_input_ascii = function() -> string {
    let mutable x = ([byte])::with_length(1 << 20)
    let mutable r = rand::new(rand::new_source(99))
    for i in 0..<x.length() {
        if r.intn(10) == 0 {
            x[i] = ' '
        } else {
            x[i] = 'x'
        }
    }
    return x as string
}

let stringdata: [struct { name: string, data: string }] = [struct { name: string, data: string } { name: "ASCII", data: make_fields_input_ascii() }, struct { name: string, data: string } { name: "Mixed", data: make_fields_input() }]

export function benchmark_fields(mutable b: &testing::B) {
    for sd in stringdata {
        b.run(sd.name, function(mutable b: &testing::B) {
            {
                let mutable j_iter_2 = 1 << 4
                while j_iter_2 <= 1 << 20 {
                    let mutable j = j_iter_2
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
                    j_iter_2 <<= 4
                }
            }
        })
    }
}

export function benchmark_fields_func(mutable b: &testing::B) {
    for sd in stringdata {
        b.run(sd.name, function(mutable b: &testing::B) {
            {
                let mutable j_iter_3 = 1 << 4
                while j_iter_3 <= 1 << 20 {
                    let mutable j = j_iter_3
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
                    j_iter_3 <<= 4
                }
            }
        })
    }
}

export function benchmark_split_empty_separator(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            split(bench_input_hard, "")
            i += 1
        }
    }
}

export function benchmark_split_single_byte_separator(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            split(bench_input_hard, "/")
            i += 1
        }
    }
}

export function benchmark_split_multi_byte_separator(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            split(bench_input_hard, "hello")
            i += 1
        }
    }
}

export function benchmark_split_n_single_byte_separator(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            split_n(bench_input_hard, "/", 10)
            i += 1
        }
    }
}

export function benchmark_split_n_multi_byte_separator(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            split_n(bench_input_hard, "hello", 10)
            i += 1
        }
    }
}

export function benchmark_repeat(mutable b: &testing::B) {
    let s = "0123456789"
    for n in (([integer]) { 5, 10 }) {
        for c in (([integer]) { 0, 1, 2, 6 }) {
            b.run(fmt::sprintf("%dx%d", n, c), function(b: &testing::B) {
                {
                    let mutable i = 0
                    while i < b.n {
                        repeat(s[..<n], c)
                        i += 1
                    }
                }
            })
        }
    }
}

export function benchmark_repeat_large(mutable b: &testing::B) {
    let s = repeat("@", 8 * 1024)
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

export function benchmark_repeat_spaces(mutable b: &testing::B) {
    b.report_allocs()
    {
        let mutable i = 0
        while i < b.n {
            repeat(" ", 2)
            i += 1
        }
    }
}

export function benchmark_index_any_ascii(mutable b: &testing::B) {
    let x = repeat("#", 2048)
    let cs = "0123456789abcdefghijklmnopqrstuvwxyz0123456789abcdefghijklmnopqrstuvwxyz"
    {
        let mutable k_iter_4 = 1
        while k_iter_4 <= 2048 {
            let mutable k = k_iter_4
            {
                let mutable j_iter_5 = 1
                while j_iter_5 <= 64 {
                    let mutable j = j_iter_5
                    b.run(fmt::sprintf("%d:%d", k, j), function(b: &testing::B) {
                        {
                            let mutable i = 0
                            while i < b.n {
                                index_any(x[..<k], cs[..<j])
                                i += 1
                            }
                        }
                    })
                    j_iter_5 <<= 1
                }
            }
            k_iter_4 <<= 4
        }
    }
}

export function benchmark_index_any_utf8(mutable b: &testing::B) {
    let x = repeat("#", 2048)
    let cs = "你好世界, hello world. 你好世界, hello world. 你好世界, hello world."
    {
        let mutable k_iter_6 = 1
        while k_iter_6 <= 2048 {
            let mutable k = k_iter_6
            {
                let mutable j_iter_7 = 1
                while j_iter_7 <= 64 {
                    let mutable j = j_iter_7
                    b.run(fmt::sprintf("%d:%d", k, j), function(b: &testing::B) {
                        {
                            let mutable i = 0
                            while i < b.n {
                                index_any(x[..<k], cs[..<j])
                                i += 1
                            }
                        }
                    })
                    j_iter_7 <<= 1
                }
            }
            k_iter_6 <<= 4
        }
    }
}

export function benchmark_last_index_any_ascii(mutable b: &testing::B) {
    let x = repeat("#", 2048)
    let cs = "0123456789abcdefghijklmnopqrstuvwxyz0123456789abcdefghijklmnopqrstuvwxyz"
    {
        let mutable k_iter_8 = 1
        while k_iter_8 <= 2048 {
            let mutable k = k_iter_8
            {
                let mutable j_iter_9 = 1
                while j_iter_9 <= 64 {
                    let mutable j = j_iter_9
                    b.run(fmt::sprintf("%d:%d", k, j), function(b: &testing::B) {
                        {
                            let mutable i = 0
                            while i < b.n {
                                last_index_any(x[..<k], cs[..<j])
                                i += 1
                            }
                        }
                    })
                    j_iter_9 <<= 1
                }
            }
            k_iter_8 <<= 4
        }
    }
}

export function benchmark_last_index_any_utf8(mutable b: &testing::B) {
    let x = repeat("#", 2048)
    let cs = "你好世界, hello world. 你好世界, hello world. 你好世界, hello world."
    {
        let mutable k_iter_10 = 1
        while k_iter_10 <= 2048 {
            let mutable k = k_iter_10
            {
                let mutable j_iter_11 = 1
                while j_iter_11 <= 64 {
                    let mutable j = j_iter_11
                    b.run(fmt::sprintf("%d:%d", k, j), function(b: &testing::B) {
                        {
                            let mutable i = 0
                            while i < b.n {
                                last_index_any(x[..<k], cs[..<j])
                                i += 1
                            }
                        }
                    })
                    j_iter_11 <<= 1
                }
            }
            k_iter_10 <<= 4
        }
    }
}

export function benchmark_trim_ascii(mutable b: &testing::B) {
    let cs = "0123456789abcdef"
    {
        let mutable k_iter_12 = 1
        while k_iter_12 <= 4096 {
            let mutable k = k_iter_12
            {
                let mutable j_iter_13 = 1
                while j_iter_13 <= 16 {
                    let mutable j = j_iter_13
                    b.run(fmt::sprintf("%d:%d", k, j), function(b: &testing::B) {
                        let x = repeat(cs[..<j], k)
                        {
                            let mutable i = 0
                            while i < b.n {
                                trim(x[..<k], cs[..<j])
                                i += 1
                            }
                        }
                    })
                    j_iter_13 <<= 1
                }
            }
            k_iter_12 <<= 4
        }
    }
}

export function benchmark_trim_byte(b: &testing::B) {
    let x = "  the quick brown fox   "
    {
        let mutable i = 0
        while i < b.n {
            trim(x, " ")
            i += 1
        }
    }
}

export function benchmark_index_periodic(mutable b: &testing::B) {
    let key = "aa"
    for skip in (([integer; 6]) { 2, 4, 8, 16, 32, 64 }) {
        b.run(fmt::sprintf("IndexPeriodic%d", skip), function(b: &testing::B) {
            let s = repeat("a" + repeat(" ", skip - 1), (1 << 16) / skip)
            {
                let mutable i = 0
                while i < b.n {
                    index(s, key)
                    i += 1
                }
            }
        })
    }
}

export function benchmark_join(mutable b: &testing::B) {
    let vals = ["red", "yellow", "pink", "green", "purple", "orange", "blue"]
    {
        let mutable l_iter_14 = 0
        while l_iter_14 <= vals.length() {
            let mutable l = l_iter_14
            b.run(strconv::itoa(l), function(mutable b: &testing::B) {
                b.report_allocs()
                let vals = vals[..<l]
                {
                    let mutable i = 0
                    while i < b.n {
                        join(vals, " and ")
                        i += 1
                    }
                }
            })
            l_iter_14 += 1
        }
    }
}

export function benchmark_trim_space(mutable b: &testing::B) {
    let tests: [struct { name: string, input: string }] = [struct { name: string, input: string } { name: "NoTrim", input: "typical" }, struct { name: string, input: string } { name: "ASCII", input: "  foo bar  " }, struct { name: string, input: string } { name: "SomeNonASCII", input: "    \u2000\t\r\n x\t\t\r\r\ny\n \u3000    " }, struct { name: string, input: string } { name: "JustNonASCII", input: "\u2000\u2000\u2000☺☺☺☺\u3000\u3000\u3000" }]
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

let mutable string_sink: string

export function benchmark_replace_all(mutable b: &testing::B) {
    b.report_allocs()
    {
        let mutable i = 0
        while i < b.n {
            string_sink = replace_all("banana", "a", "<>")
            i += 1
        }
    }
}
