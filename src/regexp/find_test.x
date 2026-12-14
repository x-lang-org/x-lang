// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/regexp/find_test.go
module regexp

import fmt
import strings
import testing

// For each pattern/text pair, what is the expected output of each function?
// We can derive the textual results from the indexed results, the non-submatch
// results from the submatched results, the single results from the 'all' results,
// and the byte results from the string results. Therefore the table includes
// only the FindAllStringSubmatchIndex result.
export struct FindTest {
    pat: string,
    text: string,
    max: integer,
    matches: [[integer]],
}

export function (t: FindTest).string() -> string {
    return fmt::sprintf("pat: %#q text: %#q", t.pat, t.text)
}

let find_tests: [FindTest] = [FindTest { pat: "", text: "", max: -1, matches: build(1, 0, 0) }, FindTest { pat: "^abcdefg", text: "abcdefg", max: -1, matches: build(1, 0, 7) }, FindTest { pat: "a+", text: "baaab", max: -1, matches: build(1, 1, 4) }, FindTest { pat: "a", text: "bababaab", max: -1, matches: build(4, 1, 2, 3, 4, 5, 6, 6, 7) }, FindTest { pat: "a", text: "bababaab", max: 0, matches: nil }, FindTest { pat: "a", text: "bababaab", max: 1, matches: build(1, 1, 2) }, FindTest { pat: "a", text: "bababaab", max: 2, matches: build(2, 1, 2, 3, 4) }, FindTest { pat: "a", text: "bababaab", max: 3, matches: build(3, 1, 2, 3, 4, 5, 6) }, FindTest { pat: "a", text: "bababaab", max: 4, matches: build(4, 1, 2, 3, 4, 5, 6, 6, 7) }, FindTest { pat: "a", text: "bababaab", max: 5, matches: build(4, 1, 2, 3, 4, 5, 6, 6, 7) }, FindTest { pat: "abcd..", text: "abcdef", max: -1, matches: build(1, 0, 6) }, FindTest { pat: "a", text: "a", max: -1, matches: build(1, 0, 1) }, FindTest { pat: "x", text: "y", max: -1, matches: nil }, FindTest { pat: "b", text: "abc", max: -1, matches: build(1, 1, 2) }, FindTest { pat: ".", text: "a", max: -1, matches: build(1, 0, 1) }, FindTest { pat: ".*", text: "abcdef", max: -1, matches: build(1, 0, 6) }, FindTest { pat: "^", text: "abcde", max: -1, matches: build(1, 0, 0) }, FindTest { pat: "$", text: "abcde", max: -1, matches: build(1, 5, 5) }, FindTest { pat: "^abcd$", text: "abcd", max: -1, matches: build(1, 0, 4) }, FindTest { pat: "^bcd'", text: "abcdef", max: -1, matches: nil }, FindTest { pat: "^abcd$", text: "abcde", max: -1, matches: nil }, FindTest { pat: "a+", text: "baaab", max: -1, matches: build(1, 1, 4) }, FindTest { pat: "a*", text: "baaab", max: -1, matches: build(3, 0, 0, 1, 4, 5, 5) }, FindTest { pat: "[a-z]+", text: "abcd", max: -1, matches: build(1, 0, 4) }, FindTest { pat: "[^a-z]+", text: "ab1234cd", max: -1, matches: build(1, 2, 6) }, FindTest { pat: "[a\\-\\]z]+", text: "az]-bcz", max: -1, matches: build(2, 0, 4, 6, 7) }, FindTest { pat: "[^\\n]+", text: "abcd\n", max: -1, matches: build(1, 0, 4) }, FindTest { pat: "[日本語]+", text: "日本語日本語", max: -1, matches: build(1, 0, 18) }, FindTest { pat: "日本語+", text: "日本語", max: -1, matches: build(1, 0, 9) }, FindTest { pat: "日本語+", text: "日本語語語語", max: -1, matches: build(1, 0, 18) }, FindTest { pat: "()", text: "", max: -1, matches: build(1, 0, 0, 0, 0) }, FindTest { pat: "(a)", text: "a", max: -1, matches: build(1, 0, 1, 0, 1) }, FindTest { pat: "(.)(.)", text: "日a", max: -1, matches: build(1, 0, 4, 0, 3, 3, 4) }, FindTest { pat: "(.*)", text: "", max: -1, matches: build(1, 0, 0, 0, 0) }, FindTest { pat: "(.*)", text: "abcd", max: -1, matches: build(1, 0, 4, 0, 4) }, FindTest { pat: "(..)(..)", text: "abcd", max: -1, matches: build(1, 0, 4, 0, 2, 2, 4) }, FindTest { pat: "(([^xyz]*)(d))", text: "abcd", max: -1, matches: build(1, 0, 4, 0, 4, 0, 3, 3, 4) }, FindTest { pat: "((a|b|c)*(d))", text: "abcd", max: -1, matches: build(1, 0, 4, 0, 4, 2, 3, 3, 4) }, FindTest { pat: "(((a|b|c)*)(d))", text: "abcd", max: -1, matches: build(1, 0, 4, 0, 4, 0, 3, 2, 3, 3, 4) }, FindTest { pat: "\\a\\f\\n\\r\\t\\v", text: "\a\f\n\r\t\v", max: -1, matches: build(1, 0, 6) }, FindTest { pat: "[\\a\\f\\n\\r\\t\\v]+", text: "\a\f\n\r\t\v", max: -1, matches: build(1, 0, 6) }, FindTest { pat: "a*(|(b))c*", text: "aacc", max: -1, matches: build(1, 0, 4, 2, 2, -1, -1) }, FindTest { pat: "(.*).*", text: "ab", max: -1, matches: build(1, 0, 2, 0, 2) }, FindTest { pat: "[.]", text: ".", max: -1, matches: build(1, 0, 1) }, FindTest { pat: "/$", text: "/abc/", max: -1, matches: build(1, 4, 5) }, FindTest { pat: "/$", text: "/abc", max: -1, matches: nil }, FindTest { pat: ".", text: "abc", max: -1, matches: build(3, 0, 1, 1, 2, 2, 3) }, FindTest { pat: "(.)", text: "abc", max: -1, matches: build(3, 0, 1, 0, 1, 1, 2, 1, 2, 2, 3, 2, 3) }, FindTest { pat: ".(.)", text: "abcd", max: -1, matches: build(2, 0, 2, 1, 2, 2, 4, 3, 4) }, FindTest { pat: "ab*", text: "abbaab", max: -1, matches: build(3, 0, 3, 3, 4, 4, 6) }, FindTest { pat: "a(b*)", text: "abbaab", max: -1, matches: build(3, 0, 3, 1, 3, 3, 4, 4, 4, 4, 6, 5, 6) }, FindTest { pat: "ab$", text: "cab", max: -1, matches: build(1, 1, 3) }, FindTest { pat: "axxb$", text: "axxcb", max: -1, matches: nil }, FindTest { pat: "data", text: "daXY data", max: -1, matches: build(1, 5, 9) }, FindTest { pat: "da(.)a$", text: "daXY data", max: -1, matches: build(1, 5, 9, 7, 8) }, FindTest { pat: "zx+", text: "zzx", max: -1, matches: build(1, 1, 3) }, FindTest { pat: "ab$", text: "abcab", max: -1, matches: build(1, 3, 5) }, FindTest { pat: "(aa)*$", text: "a", max: -1, matches: build(1, 1, 1, -1, -1) }, FindTest { pat: "(?:.|(?:.a))", text: "", max: -1, matches: nil }, FindTest { pat: "(?:A(?:A|a))", text: "Aa", max: -1, matches: build(1, 0, 2) }, FindTest { pat: "(?:A|(?:A|a))", text: "a", max: -1, matches: build(1, 0, 1) }, FindTest { pat: "(a){0}", text: "", max: -1, matches: build(1, 0, 0, -1, -1) }, FindTest { pat: "(?-s)(?:(?:^).)", text: "\n", max: -1, matches: nil }, FindTest { pat: "(?s)(?:(?:^).)", text: "\n", max: -1, matches: build(1, 0, 1) }, FindTest { pat: "(?:(?:^).)", text: "\n", max: -1, matches: nil }, FindTest { pat: "\\b", text: "x", max: -1, matches: build(2, 0, 0, 1, 1) }, FindTest { pat: "\\b", text: "xx", max: -1, matches: build(2, 0, 0, 2, 2) }, FindTest { pat: "\\b", text: "x y", max: -1, matches: build(4, 0, 0, 1, 1, 2, 2, 3, 3) }, FindTest { pat: "\\b", text: "xx yy", max: -1, matches: build(4, 0, 0, 2, 2, 3, 3, 5, 5) }, FindTest { pat: "\\B", text: "x", max: -1, matches: nil }, FindTest { pat: "\\B", text: "xx", max: -1, matches: build(1, 1, 1) }, FindTest { pat: "\\B", text: "x y", max: -1, matches: nil }, FindTest { pat: "\\B", text: "xx yy", max: -1, matches: build(2, 1, 1, 4, 4) }, FindTest { pat: "(|a)*", text: "aa", max: -1, matches: build(3, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2) }, FindTest { pat: "0A|0[aA]", text: "0a", max: -1, matches: build(1, 0, 2) }, FindTest { pat: "0[aA]|0A", text: "0a", max: -1, matches: build(1, 0, 2) }, FindTest { pat: "[^\\S\\s]", text: "abcd", max: -1, matches: nil }, FindTest { pat: "[^\\S[:space:]]", text: "abcd", max: -1, matches: nil }, FindTest { pat: "[^\\D\\d]", text: "abcd", max: -1, matches: nil }, FindTest { pat: "[^\\D[:digit:]]", text: "abcd", max: -1, matches: nil }, FindTest { pat: "(?i)\\W", text: "x", max: -1, matches: nil }, FindTest { pat: "(?i)\\W", text: "k", max: -1, matches: nil }, FindTest { pat: "(?i)\\W", text: "s", max: -1, matches: nil }, FindTest {
    pat: "\\!\\\"\\#\\$\\%\\&\\'\\(\\)\\*\\+\\,\\-\\.\\/\\:\\;\\<\\=\\>\\?\\@\\[\\\\\\]\\^\\_\\{\\|\\}\\~",
    text: "!\"#$%&'()*+,-./:;<=>?@[\\]^_{|}~",
    max: -1,
    matches: build(1, 0, 31),
}, FindTest {
    pat: "[\\!\\\"\\#\\$\\%\\&\\'\\(\\)\\*\\+\\,\\-\\.\\/\\:\\;\\<\\=\\>\\?\\@\\[\\\\\\]\\^\\_\\{\\|\\}\\~]+",
    text: "!\"#$%&'()*+,-./:;<=>?@[\\]^_{|}~",
    max: -1,
    matches: build(1, 0, 31),
}, FindTest { pat: "\\`", text: "`", max: -1, matches: build(1, 0, 1) }, FindTest { pat: "[\\`]+", text: "`", max: -1, matches: build(1, 0, 1) }, FindTest { pat: "\ufffd", text: "\xff", max: -1, matches: build(1, 0, 1) }, FindTest { pat: "\ufffd", text: "hello\xffworld", max: -1, matches: build(1, 5, 6) }, FindTest { pat: ".*", text: "hello\xffworld", max: -1, matches: build(1, 0, 11) }, FindTest { pat: "\\x{fffd}", text: "\xc2\x00", max: -1, matches: build(1, 0, 1) }, FindTest { pat: "[\ufffd]", text: "\xff", max: -1, matches: build(1, 0, 1) }, FindTest { pat: "[\\x{fffd}]", text: "\xc2\x00", max: -1, matches: build(1, 0, 1) }, FindTest {
    pat: ".",
    text: "qwertyuiopasdfghjklzxcvbnm1234567890",
    max: -1,
    matches: build(36, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13, 14, 14, 15, 15, 16, 16, 17, 17, 18, 18, 19, 19, 20, 20, 21, 21, 22, 22, 23, 23, 24, 24, 25, 25, 26, 26, 27, 27, 28, 28, 29, 29, 30, 30, 31, 31, 32, 32, 33, 33, 34, 34, 35, 35, 36),
}]

// build is a helper to construct a [][]int by extracting n sequences from x.
// This represents n matches with x.length()/n submatches each.
function build(n: integer, x: [integer]...) -> [[integer]] {
    let mutable ret = ([[integer]])::with_length(n)
    let run_length = x.length() / n
    let mutable j = 0
    for i in 0..<ret.length() {
        ret[i] = ([integer])::with_length(run_length)
        ret[i].copy_from(x[j..])
        j += run_length
        if j > x.length() {
            panic("invalid build entry")
        }
    }
    return ret
}

export function test_find(mutable t: &testing::T) {
    for test in find_tests {
        let mutable re = must_compile(test.pat)
        if re.string() != test.pat {
            t.common.errorf("re.String() = %q, want %q", re.string(), test.pat)
        }
        let result = re.find(test.text as [byte])
        when {
            test.max == 0 => {
            }
            test.matches.length() == 0 and result.length() == 0 => {
            }
            test.matches == nil and result != nil => {
                t.common.errorf("got match %q, want none: %s", result, test)
            }
            test.matches != nil and result == nil => {
                t.common.errorf("got no match, want one: %s", test)
            }
            test.matches != nil and result != nil => {
                let want = test.text[test.matches[0][0]..<test.matches[0][1]]
                if result.length() != result.capacity() {
                    t.common.errorf("got capacity %d, want %d: %s", result.capacity(), result.length(), test)
                }
                if want != result as string {
                    t.common.errorf("got %q, want %q: %s", result, want, test)
                }
            }
        }
    }
}

export function test_find_string(mutable t: &testing::T) {
    for test in find_tests {
        let result = must_compile(test.pat).find_string(test.text)
        when {
            test.max == 0 => {
            }
            test.matches.length() == 0 and result.length() == 0 => {
            }
            test.matches == nil and result != "" => {
                t.common.errorf("got match %q, want none: %s", result, test)
            }
            test.matches != nil and result == "" => {
                if test.matches[0][0] != test.matches[0][1] {
                    t.common.errorf("got no match, want one: %s", test)
                }
            }
            test.matches != nil and result != "" => {
                let want = test.text[test.matches[0][0]..<test.matches[0][1]]
                if want != result {
                    t.common.errorf("got %q, want %q: %s", result, want, test)
                }
            }
        }
    }
}

function test_find_index_inner(test: &FindTest, result: [integer], mutable t: &testing::T) {
    when {
        test.max == 0 => {
        }
        test.matches.length() == 0 and result.length() == 0 => {
        }
        test.matches == nil and result != nil => {
            t.common.errorf("got match %v, want none: %s", result, test)
        }
        test.matches != nil and result == nil => {
            t.common.errorf("got no match, want one: %s", test)
        }
        test.matches != nil and result != nil => {
            let want = test.matches[0]
            if want[0] != result[0] or want[1] != result[1] {
                t.common.errorf("got %v, want %v: %s", result, want, test)
            }
        }
    }
}

export function test_find_index(t: &testing::T) {
    for test in find_tests {
        test_find_index_inner(&test, must_compile(test.pat).find_index(test.text as [byte]), t)
    }
}

export function test_find_string_index(t: &testing::T) {
    for test in find_tests {
        test_find_index_inner(&test, must_compile(test.pat).find_string_index(test.text), t)
    }
}

export function test_find_reader_index(t: &testing::T) {
    for test in find_tests {
        test_find_index_inner(&test, must_compile(test.pat).find_reader_index(strings::new_reader(test.text)), t)
    }
}

export function test_find_all(mutable t: &testing::T) {
    for test in find_tests {
        let result = must_compile(test.pat).find_all(test.text as [byte], test.max)
        when {
            test.matches == nil and result == nil => {
            }
            test.matches == nil and result != nil => {
                t.common.errorf("got match %q, want none: %s", result, test)
            }
            test.matches != nil and result == nil => {
                t.common.fatalf("got no match, want one: %s", test)
            }
            test.matches != nil and result != nil => {
                if test.matches.length() != result.length() {
                    t.common.errorf("got %d matches, want %d: %s", result.length(), test.matches.length(), test)
                    continue
                }
                for (k, e) in test.matches {
                    let got = result[k]
                    if got.length() != got.capacity() {
                        t.common.errorf("match %d: got capacity %d, want %d: %s", k, got.capacity(), got.length(), test)
                    }
                    let want = test.text[e[0]..<e[1]]
                    if want != got as string {
                        t.common.errorf("match %d: got %q, want %q: %s", k, got, want, test)
                    }
                }
            }
        }
    }
}

export function test_find_all_string(mutable t: &testing::T) {
    for test in find_tests {
        let result = must_compile(test.pat).find_all_string(test.text, test.max)
        when {
            test.matches == nil and result == nil => {
            }
            test.matches == nil and result != nil => {
                t.common.errorf("got match %q, want none: %s", result, test)
            }
            test.matches != nil and result == nil => {
                t.common.errorf("got no match, want one: %s", test)
            }
            test.matches != nil and result != nil => {
                if test.matches.length() != result.length() {
                    t.common.errorf("got %d matches, want %d: %s", result.length(), test.matches.length(), test)
                    continue
                }
                for (k, e) in test.matches {
                    let want = test.text[e[0]..<e[1]]
                    if want != result[k] {
                        t.common.errorf("got %q, want %q: %s", result[k], want, test)
                    }
                }
            }
        }
    }
}

function test_find_all_index_inner(test: &FindTest, result: [[integer]], mutable t: &testing::T) {
    when {
        test.matches == nil and result == nil => {
        }
        test.matches == nil and result != nil => {
            t.common.errorf("got match %v, want none: %s", result, test)
        }
        test.matches != nil and result == nil => {
            t.common.errorf("got no match, want one: %s", test)
        }
        test.matches != nil and result != nil => {
            if test.matches.length() != result.length() {
                t.common.errorf("got %d matches, want %d: %s", result.length(), test.matches.length(), test)
                return
            }
            for (k, e) in test.matches {
                if e[0] != result[k][0] or e[1] != result[k][1] {
                    t.common.errorf("match %d: got %v, want %v: %s", k, result[k], e, test)
                }
            }
        }
    }
}

export function test_find_all_index(t: &testing::T) {
    for test in find_tests {
        test_find_all_index_inner(&test, must_compile(test.pat).find_all_index(test.text as [byte], test.max), t)
    }
}

export function test_find_all_string_index(t: &testing::T) {
    for test in find_tests {
        test_find_all_index_inner(&test, must_compile(test.pat).find_all_string_index(test.text, test.max), t)
    }
}

function test_submatch_bytes(test: &FindTest, n: integer, submatches: [integer], result: [[byte]], mutable t: &testing::T) {
    if submatches.length() != result.length() * 2 {
        t.common.errorf("match %d: got %d submatches, want %d: %s", n, result.length(), submatches.length() / 2, test)
        return
    }
    {
        let mutable k = 0
        while k < submatches.length() {
            if submatches[k] == -1 {
                if result[k / 2] != nil {
                    t.common.errorf("match %d: got %q, want nil: %s", n, result, test)
                }
                k += 2
                continue
            }
            let got = result[k / 2]
            if got.length() != got.capacity() {
                t.common.errorf("match %d: got capacity %d, want %d: %s", n, got.capacity(), got.length(), test)
                return
            }
            let want = test.text[submatches[k]..<submatches[k + 1]]
            if want != got as string {
                t.common.errorf("match %d: got %q, want %q: %s", n, got, want, test)
                return
            }
            k += 2
        }
    }
}

export function test_find_submatch(mutable t: &testing::T) {
    for test in find_tests {
        let result = must_compile(test.pat).find_submatch(test.text as [byte])
        when {
            test.max == 0 => {
            }
            test.matches == nil and result == nil => {
            }
            test.matches == nil and result != nil => {
                t.common.errorf("got match %q, want none: %s", result, test)
            }
            test.matches != nil and result == nil => {
                t.common.errorf("got no match, want one: %s", test)
            }
            test.matches != nil and result != nil => {
                test_submatch_bytes(&test, 0, test.matches[0], result, t)
            }
        }
    }
}

function test_submatch_string(test: &FindTest, n: integer, submatches: [integer], result: [string], mutable t: &testing::T) {
    if submatches.length() != result.length() * 2 {
        t.common.errorf("match %d: got %d submatches, want %d: %s", n, result.length(), submatches.length() / 2, test)
        return
    }
    {
        let mutable k = 0
        while k < submatches.length() {
            if submatches[k] == -1 {
                if result[k / 2] != "" {
                    t.common.errorf("match %d: got %q, want empty string: %s", n, result, test)
                }
                k += 2
                continue
            }
            let want = test.text[submatches[k]..<submatches[k + 1]]
            if want != result[k / 2] {
                t.common.errorf("match %d: got %q, want %q: %s", n, result[k / 2], want, test)
                return
            }
            k += 2
        }
    }
}

export function test_find_string_submatch(mutable t: &testing::T) {
    for test in find_tests {
        let result = must_compile(test.pat).find_string_submatch(test.text)
        when {
            test.max == 0 => {
            }
            test.matches == nil and result == nil => {
            }
            test.matches == nil and result != nil => {
                t.common.errorf("got match %q, want none: %s", result, test)
            }
            test.matches != nil and result == nil => {
                t.common.errorf("got no match, want one: %s", test)
            }
            test.matches != nil and result != nil => {
                test_submatch_string(&test, 0, test.matches[0], result, t)
            }
        }
    }
}

function test_submatch_indices(test: &FindTest, n: integer, want: [integer], result: [integer], mutable t: &testing::T) {
    if want.length() != result.length() {
        t.common.errorf("match %d: got %d matches, want %d: %s", n, result.length() / 2, want.length() / 2, test)
        return
    }
    for (k, e) in want {
        if e != result[k] {
            t.common.errorf("match %d: submatch error: got %v, want %v: %s", n, result, want, test)
        }
    }
}

function test_find_submatch_index_inner(test: &FindTest, result: [integer], mutable t: &testing::T) {
    when {
        test.max == 0 => {
        }
        test.matches == nil and result == nil => {
        }
        test.matches == nil and result != nil => {
            t.common.errorf("got match %v, want none: %s", result, test)
        }
        test.matches != nil and result == nil => {
            t.common.errorf("got no match, want one: %s", test)
        }
        test.matches != nil and result != nil => {
            test_submatch_indices(test, 0, test.matches[0], result, t)
        }
    }
}

export function test_find_submatch_index(t: &testing::T) {
    for test in find_tests {
        test_find_submatch_index_inner(&test, must_compile(test.pat).find_submatch_index(test.text as [byte]), t)
    }
}

export function test_find_string_submatch_index(t: &testing::T) {
    for test in find_tests {
        test_find_submatch_index_inner(&test, must_compile(test.pat).find_string_submatch_index(test.text), t)
    }
}

export function test_find_reader_submatch_index(t: &testing::T) {
    for test in find_tests {
        test_find_submatch_index_inner(&test, must_compile(test.pat).find_reader_submatch_index(strings::new_reader(test.text)), t)
    }
}

export function test_find_all_submatch(mutable t: &testing::T) {
    for test in find_tests {
        let result = must_compile(test.pat).find_all_submatch(test.text as [byte], test.max)
        when {
            test.matches == nil and result == nil => {
            }
            test.matches == nil and result != nil => {
                t.common.errorf("got match %q, want none: %s", result, test)
            }
            test.matches != nil and result == nil => {
                t.common.errorf("got no match, want one: %s", test)
            }
            test.matches.length() != result.length() => {
                t.common.errorf("got %d matches, want %d: %s", result.length(), test.matches.length(), test)
            }
            test.matches != nil and result != nil => {
                for (k, match) in test.matches {
                    test_submatch_bytes(&test, k, match, result[k], t)
                }
            }
        }
    }
}

export function test_find_all_string_submatch(mutable t: &testing::T) {
    for test in find_tests {
        let result = must_compile(test.pat).find_all_string_submatch(test.text, test.max)
        when {
            test.matches == nil and result == nil => {
            }
            test.matches == nil and result != nil => {
                t.common.errorf("got match %q, want none: %s", result, test)
            }
            test.matches != nil and result == nil => {
                t.common.errorf("got no match, want one: %s", test)
            }
            test.matches.length() != result.length() => {
                t.common.errorf("got %d matches, want %d: %s", result.length(), test.matches.length(), test)
            }
            test.matches != nil and result != nil => {
                for (k, match) in test.matches {
                    test_submatch_string(&test, k, match, result[k], t)
                }
            }
        }
    }
}

function test_find_all_submatch_index_inner(test: &FindTest, result: [[integer]], mutable t: &testing::T) {
    when {
        test.matches == nil and result == nil => {
        }
        test.matches == nil and result != nil => {
            t.common.errorf("got match %v, want none: %s", result, test)
        }
        test.matches != nil and result == nil => {
            t.common.errorf("got no match, want one: %s", test)
        }
        test.matches.length() != result.length() => {
            t.common.errorf("got %d matches, want %d: %s", result.length(), test.matches.length(), test)
        }
        test.matches != nil and result != nil => {
            for (k, match) in test.matches {
                test_submatch_indices(test, k, match, result[k], t)
            }
        }
    }
}

export function test_find_all_submatch_index(t: &testing::T) {
    for test in find_tests {
        test_find_all_submatch_index_inner(&test, must_compile(test.pat).find_all_submatch_index(test.text as [byte], test.max), t)
    }
}

export function test_find_all_string_submatch_index(t: &testing::T) {
    for test in find_tests {
        test_find_all_submatch_index_inner(&test, must_compile(test.pat).find_all_string_submatch_index(test.text, test.max), t)
    }
}
