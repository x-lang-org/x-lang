// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/string_test.go
module runtime_test

import runtime
import strconv
import strings
import testing
import unicode.utf8
import unsafe as _

// Strings and slices that don't escape and fit into tmpBuf are stack allocated,
// which defeats using AllocsPerRun to test other optimizations.
const SIZE_NO_STACK = 100

//go:linkname benchmark_compare_string_equal runtime.BenchmarkCompareStringEqual
export function benchmark_compare_string_equal(mutable b: &testing::B) {
    let bytes = "Hello Gophers!" as [byte]
    let s1 = bytes as string
    let s2 = bytes as string
    {
        let mutable i = 0
        while i < b.n {
            if s1 != s2 {
                b.fatal("s1 != s2")
            }
            i += 1
        }
    }
}

//go:linkname benchmark_compare_string_identical runtime.BenchmarkCompareStringIdentical
export function benchmark_compare_string_identical(mutable b: &testing::B) {
    let s1 = "Hello Gophers!"
    let s2 = s1
    {
        let mutable i = 0
        while i < b.n {
            if s1 != s2 {
                b.fatal("s1 != s2")
            }
            i += 1
        }
    }
}

//go:linkname benchmark_compare_string_same_length runtime.BenchmarkCompareStringSameLength
export function benchmark_compare_string_same_length(mutable b: &testing::B) {
    let s1 = "Hello Gophers!"
    let s2 = "Hello, Gophers"
    {
        let mutable i = 0
        while i < b.n {
            if s1 == s2 {
                b.fatal("s1 == s2")
            }
            i += 1
        }
    }
}

//go:linkname benchmark_compare_string_different_length runtime.BenchmarkCompareStringDifferentLength
export function benchmark_compare_string_different_length(mutable b: &testing::B) {
    let s1 = "Hello Gophers!"
    let s2 = "Hello, Gophers!"
    {
        let mutable i = 0
        while i < b.n {
            if s1 == s2 {
                b.fatal("s1 == s2")
            }
            i += 1
        }
    }
}

//go:linkname benchmark_compare_string_big_unaligned runtime.BenchmarkCompareStringBigUnaligned
export function benchmark_compare_string_big_unaligned(mutable b: &testing::B) {
    let mutable bytes = ([byte])::with_capacity(1 << 20)
    while bytes.length() < 1 << 20 {
        bytes = bytes.extend("Hello Gophers!")
    }
    let s1 = bytes as string
    let s2 = "hello" + (bytes as string)
    {
        let mutable i = 0
        while i < b.n {
            if s1 != s2["hello".length()..] {
                b.fatal("s1 != s2")
            }
            i += 1
        }
    }
    b.set_bytes(s1.length() as int64)
}

//go:linkname benchmark_compare_string_big runtime.BenchmarkCompareStringBig
export function benchmark_compare_string_big(mutable b: &testing::B) {
    let mutable bytes = ([byte])::with_capacity(1 << 20)
    while bytes.length() < 1 << 20 {
        bytes = bytes.extend("Hello Gophers!")
    }
    let s1 = bytes as string
    let s2 = bytes as string
    {
        let mutable i = 0
        while i < b.n {
            if s1 != s2 {
                b.fatal("s1 != s2")
            }
            i += 1
        }
    }
    b.set_bytes(s1.length() as int64)
}

//go:linkname benchmark_concat_string_and_bytes runtime.BenchmarkConcatStringAndBytes
export function benchmark_concat_string_and_bytes(b: &testing::B) {
    let s1 = "Gophers!" as [byte]
    {
        let mutable i = 0
        while i < b.n {
            _ = "Hello " + (s1 as string)
            i += 1
        }
    }
}

//go:linkname escape_string runtime.escapeString
let mutable escape_string: string

//go:linkname benchmark_slice_byte_to_string runtime.BenchmarkSliceByteToString
export function benchmark_slice_byte_to_string(mutable b: &testing::B) {
    let mutable buf: [byte] = ['!']
    {
        let mutable n = 0
        while n < 8 {
            b.run(strconv::itoa(buf.length()), function(b: &testing::B) {
                {
                    let mutable i = 0
                    while i < b.n {
                        escape_string = buf as string
                        i += 1
                    }
                }
            })
            buf = buf.extend(buf)
            n += 1
        }
    }
}

let stringdata: [struct { name: string, data: string }] = [struct { name: string, data: string } { name: "ASCII", data: "01234567890" }, struct { name: string, data: string } { name: "Japanese", data: "日本語日本語日本語" }, struct { name: string, data: string } { name: "MixedLength", data: "$Ѐࠀက퀀𐀀\U00040000\U0010FFFF" }]

//go:linkname sink_int runtime.sinkInt
let mutable sink_int: integer

//go:linkname benchmark_rune_count runtime.BenchmarkRuneCount
export function benchmark_rune_count(mutable b: &testing::B) {
    b.run("lenruneslice", function(mutable b: &testing::B) {
        for sd in stringdata {
            b.run(sd.name, function(b: &testing::B) {
                {
                    let mutable i = 0
                    while i < b.n {
                        sink_int += (sd.data as [character]).length()
                        i += 1
                    }
                }
            })
        }
    })
    b.run("rangeloop", function(mutable b: &testing::B) {
        for sd in stringdata {
            b.run(sd.name, function(b: &testing::B) {
                {
                    let mutable i = 0
                    while i < b.n {
                        let mutable n = 0
                        for _ in sd.data {
                            n += 1
                        }
                        sink_int += n
                        i += 1
                    }
                }
            })
        }
    })
    b.run("utf8.RuneCountInString", function(mutable b: &testing::B) {
        for sd in stringdata {
            b.run(sd.name, function(b: &testing::B) {
                {
                    let mutable i = 0
                    while i < b.n {
                        sink_int += utf8::rune_count_in_string(sd.data)
                        i += 1
                    }
                }
            })
        }
    })
}

//go:linkname benchmark_rune_iterate runtime.BenchmarkRuneIterate
export function benchmark_rune_iterate(mutable b: &testing::B) {
    b.run("range", function(mutable b: &testing::B) {
        for sd in stringdata {
            b.run(sd.name, function(b: &testing::B) {
                {
                    let mutable i = 0
                    while i < b.n {
                        for _ in sd.data {
                        }
                        i += 1
                    }
                }
            })
        }
    })
    b.run("range1", function(mutable b: &testing::B) {
        for sd in stringdata {
            b.run(sd.name, function(b: &testing::B) {
                {
                    let mutable i = 0
                    while i < b.n {
                        for _ in sd.data {
                        }
                        i += 1
                    }
                }
            })
        }
    })
    b.run("range2", function(mutable b: &testing::B) {
        for sd in stringdata {
            b.run(sd.name, function(b: &testing::B) {
                {
                    let mutable i = 0
                    while i < b.n {
                        for _ in sd.data {
                        }
                        i += 1
                    }
                }
            })
        }
    })
}

//go:linkname benchmark_array_equal runtime.BenchmarkArrayEqual
export function benchmark_array_equal(mutable b: &testing::B) {
    let a1 = ([byte; 16]) { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16 }
    let a2 = ([byte; 16]) { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16 }
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            if a1 != a2 {
                b.fatal("not equal")
            }
            i += 1
        }
    }
}

//go:linkname test_string_w runtime.TestStringW
export function test_string_w(mutable t: &testing::T) {
    let strings = ["hello", "a\u5566\u7788b"]
    for s in strings {
        let mutable b: [uint16] = nil
        for c in s {
            b = b.appending(c as uint16)
            if c != c as uint16 as character {
                t.errorf("bad test: stringW can't handle >16 bit runes")
            }
        }
        b = b.appending(0)
        let r = runtime::gostring_w(b)
        if r != s {
            t.errorf("gostringW(%v) = %s, want %s", b, r, s)
        }
    }
}

//go:linkname test_large_string_concat runtime.TestLargeStringConcat
export function test_large_string_concat(mutable t: &testing::T) {
    let output = run_test_prog(t, "testprog", "stringconcat")
    let want = "panic: " + strings::repeat("0", 1 << 10) + strings::repeat("1", 1 << 10) + strings::repeat("2", 1 << 10) + strings::repeat("3", 1 << 10)
    if not strings::has_prefix(output, want) {
        t.fatalf("output does not start with %q:\n%s", want, output)
    }
}

//go:linkname test_concat_temp_string runtime.TestConcatTempString
export function test_concat_temp_string(mutable t: &testing::T) {
    let s = "bytes"
    let b = s as [byte]
    let n = testing::allocs_per_run(1000, function() {
        if "prefix " + (b as string) + " suffix" != "prefix bytes suffix" {
            t.fatalf("strings are not equal: '%v' and '%v'", "prefix " + (b as string) + " suffix", "prefix bytes suffix")
        }
    })
    if n != 0 {
        t.fatalf("want 0 allocs, got %v", n)
    }
}

//go:linkname test_compare_temp_string runtime.TestCompareTempString
export function test_compare_temp_string(mutable t: &testing::T) {
    let s = strings::repeat("x", SIZE_NO_STACK)
    let b = s as [byte]
    let n = testing::allocs_per_run(1000, function() {
        if b as string != s {
            t.fatalf("strings are not equal: '%v' and '%v'", b as string, s)
        }
        if b as string < s {
            t.fatalf("strings are not equal: '%v' and '%v'", b as string, s)
        }
        if b as string > s {
            t.fatalf("strings are not equal: '%v' and '%v'", b as string, s)
        }
        if b as string == s {
        } else {
            t.fatalf("strings are not equal: '%v' and '%v'", b as string, s)
        }
        if b as string <= s {
        } else {
            t.fatalf("strings are not equal: '%v' and '%v'", b as string, s)
        }
        if b as string >= s {
        } else {
            t.fatalf("strings are not equal: '%v' and '%v'", b as string, s)
        }
    })
    if n != 0 {
        t.fatalf("want 0 allocs, got %v", n)
    }
}

//go:linkname test_string_index_haystack runtime.TestStringIndexHaystack
export function test_string_index_haystack(mutable t: &testing::T) {
    let haystack = "hello" as [byte]
    let needle = "ll"
    let n = testing::allocs_per_run(1000, function() {
        if strings::index(haystack as string, needle) != 2 {
            t.fatalf("needle not found")
        }
    })
    if n != 0 {
        t.fatalf("want 0 allocs, got %v", n)
    }
}

//go:linkname test_string_index_needle runtime.TestStringIndexNeedle
export function test_string_index_needle(mutable t: &testing::T) {
    let haystack = "hello"
    let needle = "ll" as [byte]
    let n = testing::allocs_per_run(1000, function() {
        if strings::index(haystack, needle as string) != 2 {
            t.fatalf("needle not found")
        }
    })
    if n != 0 {
        t.fatalf("want 0 allocs, got %v", n)
    }
}

//go:linkname test_string_on_stack runtime.TestStringOnStack
export function test_string_on_stack(mutable t: &testing::T) {
    let mutable s = ""
    {
        let mutable i = 0
        while i < 3 {
            s = "a" + s + "b" + s + "c"
            i += 1
        }
    }
    {
        let want = "aaabcbabccbaabcbabccc"
        if s != want {
            t.fatalf("want: '%v', got '%v'", want, s)
        }
    }
}

//go:linkname test_int_string runtime.TestIntString
export function test_int_string(mutable t: &testing::T) {
    let mutable s = ""
    {
        let mutable i = 0 as character
        while i < 4 {
            s += ((i + '0') as string) + ((i + '0' + 1) as string)
            i += 1
        }
    }
    {
        let want = "01122334"
        if s != want {
            t.fatalf("want '%v', got '%v'", want, s)
        }
    }
    let mutable a: [string; 4] = ([string; 4])::zero()
    {
        let mutable i = 0 as character
        while i < 4 {
            a[i] = (i + '0') as string
            i += 1
        }
    }
    s = a[0] + a[1] + a[2] + a[3]
    {
        let want = "0123"
        if s != want {
            t.fatalf("want '%v', got '%v'", want, s)
        }
    }
}

//go:linkname test_int_string_allocs runtime.TestIntStringAllocs
export function test_int_string_allocs(mutable t: &testing::T) {
    let unknown = '0'
    let n = testing::allocs_per_run(1000, function() {
        let s1 = unknown as string
        let s2 = (unknown + 1) as string
        if s1 == s2 {
            t.fatalf("bad")
        }
    })
    if n != 0 {
        t.fatalf("want 0 allocs, got %v", n)
    }
}

//go:linkname test_range_string_cast runtime.TestRangeStringCast
export function test_range_string_cast(mutable t: &testing::T) {
    let s = strings::repeat("x", SIZE_NO_STACK)
    let n = testing::allocs_per_run(1000, function() {
        for (i, c) in s as [byte] {
            if c != s[i] {
                t.fatalf("want '%c' at pos %v, got '%c'", s[i], i, c)
            }
        }
    })
    if n != 0 {
        t.fatalf("want 0 allocs, got %v", n)
    }
}

//go:linkname is_zeroed runtime.isZeroed
function is_zeroed(b: [byte]) -> boolean {
    for x in b {
        if x != 0 {
            return false
        }
    }
    return true
}

//go:linkname is_zeroed_r runtime.isZeroedR
function is_zeroed_r(r: [character]) -> boolean {
    for x in r {
        if x != 0 {
            return false
        }
    }
    return true
}

//go:linkname test_string2_slice runtime.TestString2Slice
export function test_string2_slice(mutable t: &testing::T) {
    let s = "foož"
    let b = s as [byte]
    if not is_zeroed(b[b.length()..<b.capacity()]) {
        t.errorf("extra bytes not zeroed")
    }
    let r = s as [character]
    if not is_zeroed_r(r[r.length()..<r.capacity()]) {
        t.errorf("extra runes not zeroed")
    }
}

//go:linkname test_parse_byte_count runtime.TestParseByteCount
export function test_parse_byte_count(mutable t: &testing::T) {
    for test in [
        struct { in: string, out: int64, ok: boolean } { in: "1", out: 1, ok: true },
        struct { in: string, out: int64, ok: boolean } { in: "12345", out: 12345, ok: true },
        struct { in: string, out: int64, ok: boolean } { in: "012345", out: 12345, ok: true },
        struct { in: string, out: int64, ok: boolean } { in: "98765432100", out: 98765432100, ok: true },
        struct { in: string, out: int64, ok: boolean } { in: "9223372036854775807", out: (1 << 63) - 1, ok: true },
        struct { in: string, out: int64, ok: boolean } { in: "1B", out: 1, ok: true },
        struct { in: string, out: int64, ok: boolean } { in: "12345B", out: 12345, ok: true },
        struct { in: string, out: int64, ok: boolean } { in: "012345B", out: 12345, ok: true },
        struct { in: string, out: int64, ok: boolean } { in: "98765432100B", out: 98765432100, ok: true },
        struct { in: string, out: int64, ok: boolean } { in: "9223372036854775807B", out: (1 << 63) - 1, ok: true },
        struct { in: string, out: int64, ok: boolean } { in: "1KiB", out: 1 << 10, ok: true },
        struct { in: string, out: int64, ok: boolean } { in: "05KiB", out: 5 << 10, ok: true },
        struct { in: string, out: int64, ok: boolean } { in: "1MiB", out: 1 << 20, ok: true },
        struct { in: string, out: int64, ok: boolean } { in: "10MiB", out: 10 << 20, ok: true },
        struct { in: string, out: int64, ok: boolean } { in: "1GiB", out: 1 << 30, ok: true },
        struct { in: string, out: int64, ok: boolean } { in: "100GiB", out: 100 << 30, ok: true },
        struct { in: string, out: int64, ok: boolean } { in: "1TiB", out: 1 << 40, ok: true },
        struct { in: string, out: int64, ok: boolean } { in: "99TiB", out: 99 << 40, ok: true },
        struct { in: string, out: int64, ok: boolean } { in: "-0", out: 0, ok: true },
        struct { in: string, out: int64, ok: boolean } { in: "0", out: 0, ok: true },
        struct { in: string, out: int64, ok: boolean } { in: "0B", out: 0, ok: true },
        struct { in: string, out: int64, ok: boolean } { in: "0KiB", out: 0, ok: true },
        struct { in: string, out: int64, ok: boolean } { in: "0MiB", out: 0, ok: true },
        struct { in: string, out: int64, ok: boolean } { in: "0GiB", out: 0, ok: true },
        struct { in: string, out: int64, ok: boolean } { in: "0TiB", out: 0, ok: true },
        struct { in: string, out: int64, ok: boolean } { in: "", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "-1", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "a12345", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "a12345B", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "12345x", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "0x12345", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "9223372036854775808", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "9223372036854775809", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "18446744073709551615", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "20496382327982653440", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "18446744073709551616", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "18446744073709551617", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "9999999999999999999999", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "9223372036854775808B", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "9223372036854775809B", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "18446744073709551615B", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "20496382327982653440B", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "18446744073709551616B", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "18446744073709551617B", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "9999999999999999999999B", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "1Ki", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "05Ki", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "10Mi", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "100Gi", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "99Ti", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "22iB", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "B", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "iB", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "KiB", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "MiB", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "GiB", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "TiB", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "-120KiB", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "-891MiB", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "-704GiB", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "-42TiB", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "99999999999999999999KiB", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "99999999999999999MiB", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "99999999999999GiB", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "99999999999TiB", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "555EiB", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "0KB", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "0MB", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "0GB", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "0TB", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "1KB", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "05KB", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "1MB", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "10MB", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "1GB", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "100GB", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "1TB", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "99TB", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "1K", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "05K", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "10M", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "100G", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "99T", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "99999999999999999999KB", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "99999999999999999MB", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "99999999999999GB", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "99999999999TB", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "99999999999TiB", out: 0, ok: false },
        struct { in: string, out: int64, ok: boolean } { in: "555EB", out: 0, ok: false }
    ] {
        let (out, ok) = runtime::parse_byte_count(test.in)
        if test.out != out or test.ok != ok {
            t.errorf("parseByteCount(%q) = (%v, %v) want (%v, %v)", test.in, out, ok, test.out, test.ok)
        }
    }
}
