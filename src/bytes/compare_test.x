// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/bytes/compare_test.go
module bytes_test

import bytes as .
import fmt
import testing

let compare_tests: [struct { a: [byte], b: [byte], i: integer }] = [
    struct { a: [byte], b: [byte], i: integer } { a: "" as [byte], b: "" as [byte], i: 0 },
    struct { a: [byte], b: [byte], i: integer } { a: "a" as [byte], b: "" as [byte], i: 1 },
    struct { a: [byte], b: [byte], i: integer } { a: "" as [byte], b: "a" as [byte], i: -1 },
    struct { a: [byte], b: [byte], i: integer } { a: "abc" as [byte], b: "abc" as [byte], i: 0 },
    struct { a: [byte], b: [byte], i: integer } { a: "abd" as [byte], b: "abc" as [byte], i: 1 },
    struct { a: [byte], b: [byte], i: integer } { a: "abc" as [byte], b: "abd" as [byte], i: -1 },
    struct { a: [byte], b: [byte], i: integer } { a: "ab" as [byte], b: "abc" as [byte], i: -1 },
    struct { a: [byte], b: [byte], i: integer } { a: "abc" as [byte], b: "ab" as [byte], i: 1 },
    struct { a: [byte], b: [byte], i: integer } { a: "x" as [byte], b: "ab" as [byte], i: 1 },
    struct { a: [byte], b: [byte], i: integer } { a: "ab" as [byte], b: "x" as [byte], i: -1 },
    struct { a: [byte], b: [byte], i: integer } { a: "x" as [byte], b: "a" as [byte], i: 1 },
    struct { a: [byte], b: [byte], i: integer } { a: "b" as [byte], b: "x" as [byte], i: -1 },
    struct { a: [byte], b: [byte], i: integer } { a: "abcdefgh" as [byte], b: "abcdefgh" as [byte], i: 0 },
    struct { a: [byte], b: [byte], i: integer } { a: "abcdefghi" as [byte], b: "abcdefghi" as [byte], i: 0 },
    struct { a: [byte], b: [byte], i: integer } { a: "abcdefghi" as [byte], b: "abcdefghj" as [byte], i: -1 },
    struct { a: [byte], b: [byte], i: integer } { a: "abcdefghj" as [byte], b: "abcdefghi" as [byte], i: 1 },
    struct { a: [byte], b: [byte], i: integer } { a: nil, b: nil, i: 0 },
    struct { a: [byte], b: [byte], i: integer } { a: "" as [byte], b: nil, i: 0 },
    struct { a: [byte], b: [byte], i: integer } { a: nil, b: "" as [byte], i: 0 },
    struct { a: [byte], b: [byte], i: integer } { a: "a" as [byte], b: nil, i: 1 },
    struct { a: [byte], b: [byte], i: integer } { a: nil, b: "a" as [byte], i: -1 }
]

export function test_compare(mutable t: &testing::T) {
    for tt in compare_tests {
        let num_shifts = 16
        let buffer = ([byte])::with_length(tt.b.length() + num_shifts)
        {
            let mutable offset = 0
            while offset <= num_shifts {
                let shifted_b = buffer[offset..<tt.b.length() + offset]
                shifted_b.copy_from(tt.b)
                let cmp = compare(tt.a, shifted_b)
                if cmp != tt.i {
                    t.common.errorf("Compare(%q, %q), offset %d = %v; want %v", tt.a, tt.b, offset, cmp, tt.i)
                }
                offset += 1
            }
        }
    }
}

export function test_compare_identical_slice(mutable t: &testing::T) {
    let b = "Hello Gophers!" as [byte]
    if compare(b, b) != 0 {
        t.common.error("b != b")
    }
    if compare(b, b[..<1]) != 1 {
        t.common.error("b > b[:1] failed")
    }
}

export function test_compare_bytes(mutable t: &testing::T) {
    let mutable lengths = ([integer])::with_length(0)
    {
        let mutable i = 0
        while i <= 128 {
            lengths = lengths.appending(i)
            i += 1
        }
    }
    lengths = lengths.appending_all([256, 512, 1024, 1333, 4095, 4096, 4097])
    if not testing::short() {
        lengths = lengths.appending_all([65535, 65536, 65537, 99999])
    }
    let n = lengths[lengths.length() - 1]
    let mutable a = ([byte])::with_length(n + 1)
    let mutable b = ([byte])::with_length(n + 1)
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
        let mutable cmp = compare(a[..<len], b[..<len])
        if cmp != 0 {
            t.common.errorf("CompareIdentical(%d) = %d", len, cmp)
        }
        if len > 0 {
            cmp = compare(a[..<len - 1], b[..<len])
            if cmp != -1 {
                t.common.errorf("CompareAshorter(%d) = %d", len, cmp)
            }
            cmp = compare(a[..<len], b[..<len - 1])
            if cmp != 1 {
                t.common.errorf("CompareBshorter(%d) = %d", len, cmp)
            }
        }
        {
            let mutable k = 0
            while k < len {
                b[k] = a[k] - 1
                cmp = compare(a[..<len], b[..<len])
                if cmp != 1 {
                    t.common.errorf("CompareAbigger(%d,%d) = %d", len, k, cmp)
                }
                b[k] = a[k] + 1
                cmp = compare(a[..<len], b[..<len])
                if cmp != -1 {
                    t.common.errorf("CompareBbigger(%d,%d) = %d", len, k, cmp)
                }
                b[k] = a[k]
                k += 1
            }
        }
    }
}

export function test_endian_base_compare(mutable t: &testing::T) {
    // This test compares byte slices that are almost identical, except one
    // difference that for some j, a[j]>b[j] and a[j+1]<b[j+1]. If the implementation
    // compares large chunks with wrong endianness, it gets wrong result.
    // no vector register is larger than 512 bytes for now
    const MAX_LENGTH = 512
    let mutable a = ([byte])::with_length(MAX_LENGTH)
    let mutable b = ([byte])::with_length(MAX_LENGTH)
    {
        let mutable i = 0
        while i < MAX_LENGTH {
            a[i] = (1 + 31 * i % 254) as byte
            b[i] = (1 + 31 * i % 254) as byte
            i += 1
        }
    }
    {
        let mutable i = 2
        while i <= MAX_LENGTH {
            {
                let mutable j = 0
                while j < i - 1 {
                    a[j] = b[j] - 1
                    a[j + 1] = b[j + 1] + 1
                    let mutable cmp = compare(a[..<i], b[..<i])
                    if cmp != -1 {
                        t.common.errorf("CompareBbigger(%d,%d) = %d", i, j, cmp)
                    }
                    a[j] = b[j] + 1
                    a[j + 1] = b[j + 1] - 1
                    cmp = compare(a[..<i], b[..<i])
                    if cmp != 1 {
                        t.common.errorf("CompareAbigger(%d,%d) = %d", i, j, cmp)
                    }
                    a[j] = b[j]
                    a[j + 1] = b[j + 1]
                    j += 1
                }
            }
            i <<= 1
        }
    }
}

export function benchmark_compare_bytes_equal(mutable b: &testing::B) {
    let b1 = "Hello Gophers!" as [byte]
    let b2 = "Hello Gophers!" as [byte]
    {
        let mutable i = 0
        while i < b.n {
            if compare(b1, b2) != 0 {
                b.common.fatal("b1 != b2")
            }
            i += 1
        }
    }
}

export function benchmark_compare_bytes_to_nil(mutable b: &testing::B) {
    let b1 = "Hello Gophers!" as [byte]
    let b2: [byte] = nil
    {
        let mutable i = 0
        while i < b.n {
            if compare(b1, b2) != 1 {
                b.common.fatal("b1 > b2 failed")
            }
            i += 1
        }
    }
}

export function benchmark_compare_bytes_empty(mutable b: &testing::B) {
    let b1 = "" as [byte]
    let b2 = b1
    {
        let mutable i = 0
        while i < b.n {
            if compare(b1, b2) != 0 {
                b.common.fatal("b1 != b2")
            }
            i += 1
        }
    }
}

export function benchmark_compare_bytes_identical(mutable b: &testing::B) {
    let b1 = "Hello Gophers!" as [byte]
    let b2 = b1
    {
        let mutable i = 0
        while i < b.n {
            if compare(b1, b2) != 0 {
                b.common.fatal("b1 != b2")
            }
            i += 1
        }
    }
}

export function benchmark_compare_bytes_same_length(mutable b: &testing::B) {
    let b1 = "Hello Gophers!" as [byte]
    let b2 = "Hello, Gophers" as [byte]
    {
        let mutable i = 0
        while i < b.n {
            if compare(b1, b2) != -1 {
                b.common.fatal("b1 < b2 failed")
            }
            i += 1
        }
    }
}

export function benchmark_compare_bytes_different_length(mutable b: &testing::B) {
    let b1 = "Hello Gophers!" as [byte]
    let b2 = "Hello, Gophers!" as [byte]
    {
        let mutable i = 0
        while i < b.n {
            if compare(b1, b2) != -1 {
                b.common.fatal("b1 < b2 failed")
            }
            i += 1
        }
    }
}

function benchmark_compare_bytes_big_unaligned_inner(mutable b: &testing::B, offset: integer) {
    b.stop_timer()
    let mutable b1 = ([byte])::with_capacity(1 << 20)
    while b1.length() < 1 << 20 {
        b1 = b1.extend("Hello Gophers!")
    }
    let b2 = ("12345678" as [byte])[..<offset].extend(b1)
    b.start_timer()
    {
        let mutable j = 0
        while j < b.n {
            if compare(b1, b2[offset..]) != 0 {
                b.common.fatal("b1 != b2")
            }
            j += 1
        }
    }
    b.set_bytes(b1.length() as int64)
}

export function benchmark_compare_bytes_big_unaligned(mutable b: &testing::B) {
    {
        let mutable i = 1
        while i < 8 {
            b.run(fmt::sprintf("offset=%d", i), function(b: &testing::B) {
                benchmark_compare_bytes_big_unaligned_inner(b, i)
            })
            i += 1
        }
    }
}

function benchmark_compare_bytes_big_both_unaligned_inner(mutable b: &testing::B, offset: integer) {
    b.stop_timer()
    let pattern = "Hello Gophers!" as [byte]
    let mutable b1 = ([byte])::with_capacity((1 << 20) + pattern.length())
    while b1.length() < 1 << 20 {
        b1 = b1.extend(pattern)
    }
    let b2 = ([byte])::with_length(b1.length())
    b2.copy_from(b1)
    b.start_timer()
    {
        let mutable j = 0
        while j < b.n {
            if compare(b1[offset..], b2[offset..]) != 0 {
                b.common.fatal("b1 != b2")
            }
            j += 1
        }
    }
    b.set_bytes(b1[offset..].length() as int64)
}

export function benchmark_compare_bytes_big_both_unaligned(mutable b: &testing::B) {
    {
        let mutable i = 0
        while i < 8 {
            b.run(fmt::sprintf("offset=%d", i), function(b: &testing::B) {
                benchmark_compare_bytes_big_both_unaligned_inner(b, i)
            })
            i += 1
        }
    }
}

export function benchmark_compare_bytes_big(mutable b: &testing::B) {
    b.stop_timer()
    let mutable b1 = ([byte])::with_capacity(1 << 20)
    while b1.length() < 1 << 20 {
        b1 = b1.extend("Hello Gophers!")
    }
    let b2 = ([byte])::with_length(0).extend(b1)
    b.start_timer()
    {
        let mutable i = 0
        while i < b.n {
            if compare(b1, b2) != 0 {
                b.common.fatal("b1 != b2")
            }
            i += 1
        }
    }
    b.set_bytes(b1.length() as int64)
}

export function benchmark_compare_bytes_big_identical(mutable b: &testing::B) {
    b.stop_timer()
    let mutable b1 = ([byte])::with_capacity(1 << 20)
    while b1.length() < 1 << 20 {
        b1 = b1.extend("Hello Gophers!")
    }
    let b2 = b1
    b.start_timer()
    {
        let mutable i = 0
        while i < b.n {
            if compare(b1, b2) != 0 {
                b.common.fatal("b1 != b2")
            }
            i += 1
        }
    }
    b.set_bytes(b1.length() as int64)
}
