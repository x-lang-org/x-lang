// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/test/divconst_test.go
module test

import testing

let mutable boolres: boolean = false

let mutable i64res: int64 = 0

export function benchmark_divconst_i64(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            i64res = (i as int64) / 7
            i += 1
        }
    }
}

export function benchmark_modconst_i64(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            i64res = (i as int64) % 7
            i += 1
        }
    }
}

export function benchmark_divisible_pow2const_i64(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            boolres = (i as int64) % 16 == 0
            i += 1
        }
    }
}

export function benchmark_divisibleconst_i64(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            boolres = (i as int64) % 7 == 0
            i += 1
        }
    }
}

export function benchmark_divisible_w_divconst_i64(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            i64res = (i as int64) / 7
            boolres = (i as int64) % 7 == 0
            i += 1
        }
    }
}

let mutable u64res: uint64 = 0

export function test_divmod_const_u64(mutable t: &testing::T) {
    let testdiv = function(c: uint64, f: (uint64) -> (uint64, uint64)) -> (&testing::T) -> unit {
        return function(mutable t: &testing::T) {
            let mutable x = 12345 as uint64
            {
                let mutable i = 0
                while i < 10000 {
                    x += x << 2
                    let (q, r) = f(x)
                    if r < 0 or r >= c or q * c + r != x {
                        t.common.errorf("divmod(%d, %d) returned incorrect (%d, %d)", x, c, q, r)
                    }
                    i += 1
                }
            }
            let max = (((1 << 64) - 1) as uint64) / c * c
            let xs: [uint64] = [
                0, 1, c - 1, c, c + 1, 2 * c - 1, 2 * c, 2 * c + 1, c * c - 1, c * c, c * c + 1, max - 1,
                max, max + 1, (1 << 64) - 1
            ]
            for x in xs {
                let (q, r) = f(x)
                if r < 0 or r >= c or q * c + r != x {
                    t.common.errorf("divmod(%d, %d) returned incorrect (%d, %d)", x, c, q, r)
                }
            }
        }
    }
    t.run("2", testdiv(2, function(n: uint64) -> (uint64, uint64) {
        return (n / 2, n % 2)
    }))
    t.run("3", testdiv(3, function(n: uint64) -> (uint64, uint64) {
        return (n / 3, n % 3)
    }))
    t.run("4", testdiv(4, function(n: uint64) -> (uint64, uint64) {
        return (n / 4, n % 4)
    }))
    t.run("5", testdiv(5, function(n: uint64) -> (uint64, uint64) {
        return (n / 5, n % 5)
    }))
    t.run("6", testdiv(6, function(n: uint64) -> (uint64, uint64) {
        return (n / 6, n % 6)
    }))
    t.run("7", testdiv(7, function(n: uint64) -> (uint64, uint64) {
        return (n / 7, n % 7)
    }))
    t.run("8", testdiv(8, function(n: uint64) -> (uint64, uint64) {
        return (n / 8, n % 8)
    }))
    t.run("9", testdiv(9, function(n: uint64) -> (uint64, uint64) {
        return (n / 9, n % 9)
    }))
    t.run("10", testdiv(10, function(n: uint64) -> (uint64, uint64) {
        return (n / 10, n % 10)
    }))
    t.run("11", testdiv(11, function(n: uint64) -> (uint64, uint64) {
        return (n / 11, n % 11)
    }))
    t.run("12", testdiv(12, function(n: uint64) -> (uint64, uint64) {
        return (n / 12, n % 12)
    }))
    t.run("13", testdiv(13, function(n: uint64) -> (uint64, uint64) {
        return (n / 13, n % 13)
    }))
    t.run("14", testdiv(14, function(n: uint64) -> (uint64, uint64) {
        return (n / 14, n % 14)
    }))
    t.run("15", testdiv(15, function(n: uint64) -> (uint64, uint64) {
        return (n / 15, n % 15)
    }))
    t.run("16", testdiv(16, function(n: uint64) -> (uint64, uint64) {
        return (n / 16, n % 16)
    }))
    t.run("17", testdiv(17, function(n: uint64) -> (uint64, uint64) {
        return (n / 17, n % 17)
    }))
    t.run("255", testdiv(255, function(n: uint64) -> (uint64, uint64) {
        return (n / 255, n % 255)
    }))
    t.run("256", testdiv(256, function(n: uint64) -> (uint64, uint64) {
        return (n / 256, n % 256)
    }))
    t.run("257", testdiv(257, function(n: uint64) -> (uint64, uint64) {
        return (n / 257, n % 257)
    }))
    t.run("65535", testdiv(65535, function(n: uint64) -> (uint64, uint64) {
        return (n / 65535, n % 65535)
    }))
    t.run("65536", testdiv(65536, function(n: uint64) -> (uint64, uint64) {
        return (n / 65536, n % 65536)
    }))
    t.run("65537", testdiv(65537, function(n: uint64) -> (uint64, uint64) {
        return (n / 65537, n % 65537)
    }))
    t.run("1<<32-1", testdiv((1 << 32) - 1, function(n: uint64) -> (uint64, uint64) {
        return (n / ((1 << 32) - 1), n % ((1 << 32) - 1))
    }))
    t.run("1<<32+1", testdiv((1 << 32) + 1, function(n: uint64) -> (uint64, uint64) {
        return (n / ((1 << 32) + 1), n % ((1 << 32) + 1))
    }))
    t.run("1<<64-1", testdiv((1 << 64) - 1, function(n: uint64) -> (uint64, uint64) {
        return (n / ((1 << 64) - 1), n % ((1 << 64) - 1))
    }))
}

export function benchmark_divconst_u64(mutable b: &testing::B) {
    b.run("3", function(b: &testing::B) {
        let mutable x = 123456789123456789 as uint64
        {
            let mutable i = 0
            while i < b.n {
                x += x << 4
                u64res = x / 3
                i += 1
            }
        }
    })
    b.run("5", function(b: &testing::B) {
        let mutable x = 123456789123456789 as uint64
        {
            let mutable i = 0
            while i < b.n {
                x += x << 4
                u64res = x / 5
                i += 1
            }
        }
    })
    b.run("37", function(b: &testing::B) {
        let mutable x = 123456789123456789 as uint64
        {
            let mutable i = 0
            while i < b.n {
                x += x << 4
                u64res = x / 37
                i += 1
            }
        }
    })
    b.run("1234567", function(b: &testing::B) {
        let mutable x = 123456789123456789 as uint64
        {
            let mutable i = 0
            while i < b.n {
                x += x << 4
                u64res = x / 1234567
                i += 1
            }
        }
    })
}

export function benchmark_modconst_u64(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            u64res = (i as uint64) % 7
            i += 1
        }
    }
}

export function benchmark_divisibleconst_u64(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            boolres = (i as uint64) % 7 == 0
            i += 1
        }
    }
}

export function benchmark_divisible_w_divconst_u64(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            u64res = (i as uint64) / 7
            boolres = (i as uint64) % 7 == 0
            i += 1
        }
    }
}

let mutable i32res: int32 = 0

export function benchmark_divconst_i32(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            i32res = (i as int32) / 7
            i += 1
        }
    }
}

export function benchmark_modconst_i32(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            i32res = (i as int32) % 7
            i += 1
        }
    }
}

export function benchmark_divisible_pow2const_i32(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            boolres = (i as int32) % 16 == 0
            i += 1
        }
    }
}

export function benchmark_divisibleconst_i32(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            boolres = (i as int32) % 7 == 0
            i += 1
        }
    }
}

export function benchmark_divisible_w_divconst_i32(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            i32res = (i as int32) / 7
            boolres = (i as int32) % 7 == 0
            i += 1
        }
    }
}

let mutable u32res: uint32 = 0

export function benchmark_divconst_u32(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            u32res = (i as uint32) / 7
            i += 1
        }
    }
}

export function benchmark_modconst_u32(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            u32res = (i as uint32) % 7
            i += 1
        }
    }
}

export function benchmark_divisibleconst_u32(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            boolres = (i as uint32) % 7 == 0
            i += 1
        }
    }
}

export function benchmark_divisible_w_divconst_u32(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            u32res = (i as uint32) / 7
            boolres = (i as uint32) % 7 == 0
            i += 1
        }
    }
}

let mutable i16res: int16 = 0

export function benchmark_divconst_i16(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            i16res = (i as int16) / 7
            i += 1
        }
    }
}

export function benchmark_modconst_i16(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            i16res = (i as int16) % 7
            i += 1
        }
    }
}

export function benchmark_divisible_pow2const_i16(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            boolres = (i as int16) % 16 == 0
            i += 1
        }
    }
}

export function benchmark_divisibleconst_i16(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            boolres = (i as int16) % 7 == 0
            i += 1
        }
    }
}

export function benchmark_divisible_w_divconst_i16(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            i16res = (i as int16) / 7
            boolres = (i as int16) % 7 == 0
            i += 1
        }
    }
}

let mutable u16res: uint16 = 0

export function benchmark_divconst_u16(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            u16res = (i as uint16) / 7
            i += 1
        }
    }
}

export function benchmark_modconst_u16(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            u16res = (i as uint16) % 7
            i += 1
        }
    }
}

export function benchmark_divisibleconst_u16(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            boolres = (i as uint16) % 7 == 0
            i += 1
        }
    }
}

export function benchmark_divisible_w_divconst_u16(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            u16res = (i as uint16) / 7
            boolres = (i as uint16) % 7 == 0
            i += 1
        }
    }
}

let mutable i8res: int8 = 0

export function benchmark_divconst_i8(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            i8res = (i as int8) / 7
            i += 1
        }
    }
}

export function benchmark_modconst_i8(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            i8res = (i as int8) % 7
            i += 1
        }
    }
}

export function benchmark_divisible_pow2const_i8(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            boolres = (i as int8) % 16 == 0
            i += 1
        }
    }
}

export function benchmark_divisibleconst_i8(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            boolres = (i as int8) % 7 == 0
            i += 1
        }
    }
}

export function benchmark_divisible_w_divconst_i8(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            i8res = (i as int8) / 7
            boolres = (i as int8) % 7 == 0
            i += 1
        }
    }
}

let mutable u8res: uint8 = 0

export function benchmark_divconst_u8(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            u8res = (i as uint8) / 7
            i += 1
        }
    }
}

export function benchmark_modconst_u8(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            u8res = (i as uint8) % 7
            i += 1
        }
    }
}

export function benchmark_divisibleconst_u8(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            boolres = (i as uint8) % 7 == 0
            i += 1
        }
    }
}

export function benchmark_divisible_w_divconst_u8(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            u8res = (i as uint8) / 7
            boolres = (i as uint8) % 7 == 0
            i += 1
        }
    }
}
