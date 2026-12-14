// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/strings/compare_test.go
module strings_test

import internal.testenv
import strings as .
import testing
import unsafe

let compare_tests: [struct { a: string, b: string, i: integer }] = [
    struct { a: string, b: string, i: integer } { a: "", b: "", i: 0 },
    struct { a: string, b: string, i: integer } { a: "a", b: "", i: 1 },
    struct { a: string, b: string, i: integer } { a: "", b: "a", i: -1 },
    struct { a: string, b: string, i: integer } { a: "abc", b: "abc", i: 0 },
    struct { a: string, b: string, i: integer } { a: "ab", b: "abc", i: -1 },
    struct { a: string, b: string, i: integer } { a: "abc", b: "ab", i: 1 },
    struct { a: string, b: string, i: integer } { a: "x", b: "ab", i: 1 },
    struct { a: string, b: string, i: integer } { a: "ab", b: "x", i: -1 },
    struct { a: string, b: string, i: integer } { a: "x", b: "a", i: 1 },
    struct { a: string, b: string, i: integer } { a: "b", b: "x", i: -1 },
    struct { a: string, b: string, i: integer } { a: "abcdefgh", b: "abcdefgh", i: 0 },
    struct { a: string, b: string, i: integer } { a: "abcdefghi", b: "abcdefghi", i: 0 },
    struct { a: string, b: string, i: integer } { a: "abcdefghi", b: "abcdefghj", i: -1 }
]

export function test_compare(mutable t: &testing::T) {
    for tt in compare_tests {
        let num_shifts = 16
        {
            let mutable offset = 0
            while offset <= num_shifts {
                let shifted_b = (repeat("*", offset) + tt.b)[offset..]
                let cmp = compare(tt.a, shifted_b)
                if cmp != tt.i {
                    t.common.errorf("Compare(%q, %q), offset %d = %v; want %v", tt.a, tt.b, offset, cmp, tt.i)
                }
                offset += 1
            }
        }
    }
}

export function test_compare_identical_string(mutable t: &testing::T) {
    let s = "Hello Gophers!"
    if compare(s, s) != 0 {
        t.common.error("s != s")
    }
    if compare(s, s[..<1]) != 1 {
        t.common.error("s > s[:1] failed")
    }
}

export function test_compare_strings(mutable t: &testing::T) {
    let unsafe_string = function(b: [byte]) -> string {
        return unsafe::string(unsafe::slice_data(b), b.length())
    }
    let mutable lengths = ([integer])::with_length(0)
    {
        let mutable i = 0
        while i <= 128 {
            lengths = lengths.appending(i)
            i += 1
        }
    }
    lengths = lengths.appending_all([256, 512, 1024, 1333, 4095, 4096, 4097])
    if not testing::short() or testenv::builder() != "" {
        lengths = lengths.appending_all([65535, 65536, 65537, 99999])
    }
    let n = lengths[lengths.length() - 1]
    let mutable a = ([byte])::with_length(n + 1)
    let mutable b = ([byte])::with_length(n + 1)
    let mutable last_len = 0
    for len in lengths {
        {
            let mutable i = 0
            while i < len {
                a[i] = (1 + 31 * i % 254) as byte
                b[i] = (1 + 31 * i % 254) as byte
                i += 1
            }
        }
        {
            let mutable i = len
            while i <= n {
                a[i] = 8
                b[i] = 9
                i += 1
            }
        }
        let sa = unsafe_string(a)
        let sb = unsafe_string(b)
        let mutable cmp = compare(sa[..<len], sb[..<len])
        if cmp != 0 {
            t.common.errorf("CompareIdentical(%d) = %d", len, cmp)
        }
        if len > 0 {
            cmp = compare(sa[..<len - 1], sb[..<len])
            if cmp != -1 {
                t.common.errorf("CompareAshorter(%d) = %d", len, cmp)
            }
            cmp = compare(sa[..<len], sb[..<len - 1])
            if cmp != 1 {
                t.common.errorf("CompareBshorter(%d) = %d", len, cmp)
            }
        }
        {
            let mutable k = last_len
            while k < len {
                b[k] = a[k] - 1
                cmp = compare(unsafe_string(a[..<len]), unsafe_string(b[..<len]))
                if cmp != 1 {
                    t.common.errorf("CompareAbigger(%d,%d) = %d", len, k, cmp)
                }
                b[k] = a[k] + 1
                cmp = compare(unsafe_string(a[..<len]), unsafe_string(b[..<len]))
                if cmp != -1 {
                    t.common.errorf("CompareBbigger(%d,%d) = %d", len, k, cmp)
                }
                b[k] = a[k]
                k += 1
            }
        }
        last_len = len
    }
}
