// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/strconv/itoa_test.go
module strconv_test

import fmt
import internal.strconv as .
import testing

struct Itob64Test {
    in: int64,
    base: integer,
    out: string,
}

let itob64tests: [Itob64Test] = [
    Itob64Test { in: 0, base: 10, out: "0" }, Itob64Test { in: 1, base: 10, out: "1" },
    Itob64Test { in: -1, base: 10, out: "-1" },
    Itob64Test { in: 12345678, base: 10, out: "12345678" },
    Itob64Test { in: -987654321, base: 10, out: "-987654321" },
    Itob64Test { in: (1 << 31) - 1, base: 10, out: "2147483647" },
    Itob64Test { in: (-1 << 31) + 1, base: 10, out: "-2147483647" },
    Itob64Test { in: 1 << 31, base: 10, out: "2147483648" },
    Itob64Test { in: -1 << 31, base: 10, out: "-2147483648" },
    Itob64Test { in: (1 << 31) + 1, base: 10, out: "2147483649" },
    Itob64Test { in: (-1 << 31) - 1, base: 10, out: "-2147483649" },
    Itob64Test { in: (1 << 32) - 1, base: 10, out: "4294967295" },
    Itob64Test { in: (-1 << 32) + 1, base: 10, out: "-4294967295" },
    Itob64Test { in: 1 << 32, base: 10, out: "4294967296" },
    Itob64Test { in: -1 << 32, base: 10, out: "-4294967296" },
    Itob64Test { in: (1 << 32) + 1, base: 10, out: "4294967297" },
    Itob64Test { in: (-1 << 32) - 1, base: 10, out: "-4294967297" },
    Itob64Test { in: 1 << 50, base: 10, out: "1125899906842624" },
    Itob64Test { in: (1 << 63) - 1, base: 10, out: "9223372036854775807" },
    Itob64Test { in: (-1 << 63) + 1, base: 10, out: "-9223372036854775807" },
    Itob64Test { in: -1 << 63, base: 10, out: "-9223372036854775808" },
    Itob64Test { in: 0, base: 2, out: "0" }, Itob64Test { in: 10, base: 2, out: "1010" },
    Itob64Test { in: -1, base: 2, out: "-1" },
    Itob64Test { in: 1 << 15, base: 2, out: "1000000000000000" },
    Itob64Test { in: -8, base: 8, out: "-10" },
    Itob64Test { in: 0o57635436545, base: 8, out: "57635436545" },
    Itob64Test { in: 1 << 24, base: 8, out: "100000000" },
    Itob64Test { in: 16, base: 16, out: "10" },
    Itob64Test { in: -0x123456789abcdef, base: 16, out: "-123456789abcdef" },
    Itob64Test { in: (1 << 63) - 1, base: 16, out: "7fffffffffffffff" },
    Itob64Test { in: (1 << 63) - 1, base: 2, out: "111111111111111111111111111111111111111111111111111111111111111" },
    Itob64Test { in: -1 << 63, base: 2, out: "-1000000000000000000000000000000000000000000000000000000000000000" },
    Itob64Test { in: 16, base: 17, out: "g" }, Itob64Test { in: 25, base: 25, out: "10" },
    Itob64Test { in: (((((17 * 35 + 24) * 35 + 21) * 35 + 34) * 35 + 12) * 35 + 24) * 35 + 32, base: 35, out: "holycow" },
    Itob64Test { in: (((((17 * 36 + 24) * 36 + 21) * 36 + 34) * 36 + 12) * 36 + 24) * 36 + 32, base: 36, out: "holycow" }
]

export function test_itoa(mutable t: &testing::T) {
    for test in itob64tests {
        let s = format_int(test.in, test.base)
        if s != test.out {
            t.common.errorf("FormatInt(%v, %v) = %v want %v", test.in, test.base, s, test.out)
        }
        let x = append_int("abc" as [byte], test.in, test.base)
        if x as string != "abc" + test.out {
            t.common.errorf("AppendInt(%q, %v, %v) = %q want %v", "abc", test.in, test.base, x, test.out)
        }
        if test.in >= 0 {
            let s = format_uint(test.in as uint64, test.base)
            if s != test.out {
                t.common.errorf("FormatUint(%v, %v) = %v want %v", test.in, test.base, s, test.out)
            }
            let x = append_uint(nil, test.in as uint64, test.base)
            if x as string != test.out {
                t.common.errorf("AppendUint(%q, %v, %v) = %q want %v", "abc", test.in as uint64, test.base, x, test.out)
            }
        }
        if test.base == 10 and test.in >= 0 {
            let buf = ([byte])::with_length(32)
            let i = runtime_format_base10(buf[..], test.in as uint64)
            let s = buf[i..] as string
            if s != test.out {
                t.common.errorf("RuntimeFormatBase10(%d) = %q, want %q", test.in, s, test.out)
            }
        }
        if test.base == 10 and test.in as integer as int64 == test.in {
            let s = itoa(test.in as integer)
            if s != test.out {
                t.common.errorf("Itoa(%v) = %v want %v", test.in, s, test.out)
            }
        }
    }
    defer function() {
        {
            let r = recover()
            if r == nil {
                t.common.fatalf("expected panic due to illegal base")
            }
        }
    }()
    format_uint(12345678, 1)
}

struct Uitob64Test {
    in: uint64,
    base: integer,
    out: string,
}

let uitob64tests: [Uitob64Test] = [
    Uitob64Test { in: (1 << 63) - 1, base: 10, out: "9223372036854775807" },
    Uitob64Test { in: 1 << 63, base: 10, out: "9223372036854775808" },
    Uitob64Test { in: (1 << 63) + 1, base: 10, out: "9223372036854775809" },
    Uitob64Test { in: (1 << 64) - 2, base: 10, out: "18446744073709551614" },
    Uitob64Test { in: (1 << 64) - 1, base: 10, out: "18446744073709551615" },
    Uitob64Test { in: (1 << 64) - 1, base: 2, out: "1111111111111111111111111111111111111111111111111111111111111111" }
]

export function test_uitoa(mutable t: &testing::T) {
    for test in uitob64tests {
        let s = format_uint(test.in, test.base)
        if s != test.out {
            t.common.errorf("FormatUint(%v, %v) = %v want %v", test.in, test.base, s, test.out)
        }
        let x = append_uint("abc" as [byte], test.in, test.base)
        if x as string != "abc" + test.out {
            t.common.errorf("AppendUint(%q, %v, %v) = %q want %v", "abc", test.in, test.base, x, test.out)
        }
        if test.base == 10 {
            let buf = ([byte])::with_length(32)
            let i = runtime_format_base10(buf[..], test.in)
            let s = buf[i..] as string
            if s != test.out {
                t.common.errorf("RuntimeFormatBase10(%d) = %q, want %q", test.in, s, test.out)
            }
        }
    }
}

let varlen_uints: [struct { in: uint64, out: string }] = [
    struct { in: uint64, out: string } { in: 1, out: "1" },
    struct { in: uint64, out: string } { in: 12, out: "12" },
    struct { in: uint64, out: string } { in: 123, out: "123" },
    struct { in: uint64, out: string } { in: 1234, out: "1234" },
    struct { in: uint64, out: string } { in: 12345, out: "12345" },
    struct { in: uint64, out: string } { in: 123456, out: "123456" },
    struct { in: uint64, out: string } { in: 1234567, out: "1234567" },
    struct { in: uint64, out: string } { in: 12345678, out: "12345678" },
    struct { in: uint64, out: string } { in: 123456789, out: "123456789" },
    struct { in: uint64, out: string } { in: 1234567890, out: "1234567890" },
    struct { in: uint64, out: string } { in: 12345678901, out: "12345678901" },
    struct { in: uint64, out: string } { in: 123456789012, out: "123456789012" },
    struct { in: uint64, out: string } { in: 1234567890123, out: "1234567890123" },
    struct { in: uint64, out: string } { in: 12345678901234, out: "12345678901234" },
    struct { in: uint64, out: string } { in: 123456789012345, out: "123456789012345" },
    struct { in: uint64, out: string } { in: 1234567890123456, out: "1234567890123456" },
    struct { in: uint64, out: string } { in: 12345678901234567, out: "12345678901234567" },
    struct { in: uint64, out: string } { in: 123456789012345678, out: "123456789012345678" },
    struct { in: uint64, out: string } { in: 1234567890123456789, out: "1234567890123456789" },
    struct { in: uint64, out: string } { in: 12345678901234567890, out: "12345678901234567890" }
]

export function test_format_uint_varlen(mutable t: &testing::T) {
    for test in varlen_uints {
        let s = format_uint(test.in, 10)
        if s != test.out {
            t.common.errorf("FormatUint(%v, 10) = %v want %v", test.in, s, test.out)
        }
    }
}

export function benchmark_format_int(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            for test in itob64tests {
                let s = format_int(test.in, test.base)
                bench_sink += s.length()
            }
            i += 1
        }
    }
}

export function benchmark_append_int(b: &testing::B) {
    let mutable dst = ([byte])::with_capacity(30)
    {
        let mutable i = 0
        while i < b.n {
            for test in itob64tests {
                dst = append_int(dst[..<0], test.in, test.base)
                bench_sink += dst.length()
            }
            i += 1
        }
    }
}

export function benchmark_format_uint(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            for test in uitob64tests {
                let s = format_uint(test.in, test.base)
                bench_sink += s.length()
            }
            i += 1
        }
    }
}

export function benchmark_append_uint(b: &testing::B) {
    let mutable dst = ([byte])::with_capacity(30)
    {
        let mutable i = 0
        while i < b.n {
            for test in uitob64tests {
                dst = append_uint(dst[..<0], test.in, test.base)
                bench_sink += dst.length()
            }
            i += 1
        }
    }
}

export function benchmark_format_int_small(mutable b: &testing::B) {
    let small_ints: [int64] = [7, 42]
    for small_int in small_ints {
        b.run(itoa(small_int as integer), function(b: &testing::B) {
            {
                let mutable i = 0
                while i < b.n {
                    let s = format_int(small_int, 10)
                    bench_sink += s.length()
                    i += 1
                }
            }
        })
    }
}

export function benchmark_append_int_small(b: &testing::B) {
    let mutable dst = ([byte])::with_capacity(30)
    const SMALL_INT = 42
    {
        let mutable i = 0
        while i < b.n {
            dst = append_int(dst[..<0], SMALL_INT, 10)
            bench_sink += dst.length()
            i += 1
        }
    }
}

export function benchmark_append_uint_varlen(mutable b: &testing::B) {
    for test in varlen_uints {
        b.run(fmt::sprint("digits=", test.out.length()), function(b: &testing::B) {
            let mutable dst = ([byte])::with_capacity(30)
            {
                let mutable j = 0
                while j < b.n {
                    dst = append_uint(dst[..<0], test.in, 10)
                    bench_sink += dst.length()
                    j += 1
                }
            }
        })
    }
}

export let mutable bench_sink: integer = 0
