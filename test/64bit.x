// runoutput
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Generate test of 64-bit arithmetic.
// Most synthesized routines have different cases for
// constants vs variables and even the generated code has
// different cases for large and small constants,
// so try a good range of inputs.

// X 0.0.1 — test/64bit.x
module main

import bufio
import fmt
import os

let mutable bout: &bufio::Writer

export struct Uint64 {
    hi: uint32,
    lo: uint32,
}

export struct Int64 {
    hi: int32,
    lo: uint32,
}

export function (a: Uint64).int64() -> Int64 {
    let mutable c = Int64 {}
    c.hi = a.hi as int32
    c.lo = a.lo
    return c
}

export function (a: Uint64).cmp(b: Uint64) -> integer {
    when {
        a.hi < b.hi => {
            return -1
        }
        a.hi > b.hi => {
            return 1
        }
        a.lo < b.lo => {
            return -1
        }
        a.lo > b.lo => {
            return 1
        }
    }
    return 0
}

export function (a: Uint64).left_shift(b: uint) -> Uint64 {
    let mutable c = Uint64 {}
    when {
        b >= 64 => {
            c.hi = 0
            c.lo = 0
        }
        b >= 32 => {
            c.hi = a.lo << (b - 32)
            c.lo = 0
        }
        _ => {
            c.hi = (a.hi << b) | (a.lo >> (32 - b))
            c.lo = a.lo << b
        }
    }
    return c
}

export function (a: Uint64).right_shift(b: uint) -> Uint64 {
    let mutable c = Uint64 {}
    when {
        b >= 64 => {
            c.hi = 0
            c.lo = a.hi
        }
        b >= 32 => {
            c.hi = 0
            c.lo = a.hi >> (b - 32)
        }
        _ => {
            c.hi = a.hi >> b
            c.lo = (a.hi << (32 - b)) | (a.lo >> b)
        }
    }
    return c
}

export function (a: Uint64).left_shift64(b: Uint64) -> Uint64 {
    let c = Uint64 {}
    if b.hi != 0 or b.lo >= 64 {
        return c
    }
    return a.left_shift(b.lo as uint)
}

export function (a: Uint64).right_shift64(b: Uint64) -> Uint64 {
    let c = Uint64 {}
    if b.hi != 0 or b.lo >= 64 {
        return c
    }
    return a.right_shift(b.lo as uint)
}

export function (a: Uint64).plus(b: Uint64) -> Uint64 {
    let mutable c = Uint64 {}
    let mutable carry: uint32 = 0
    {
        c.lo = a.lo + b.lo
        if c.lo < a.lo {
            carry = 1
        }
    }
    c.hi = a.hi + b.hi + carry
    return c
}

export function (a: Uint64).minus(b: Uint64) -> Uint64 {
    let mutable c = Uint64 {}
    let mutable borrow: uint32 = 0
    {
        c.lo = a.lo - b.lo
        if c.lo > a.lo {
            borrow = 1
        }
    }
    c.hi = a.hi - b.hi - borrow
    return c
}

export function (a: Uint64).neg() -> Uint64 {
    let zero = Uint64 {}
    return zero.minus(a)
}

export function (a: Uint64).com() -> Uint64 {
    let mutable c = Uint64 {}
    c.hi = ~a.hi
    c.lo = ~a.lo
    return c
}

export function (a: Uint64).len() -> integer {
    when {
        a.hi != 0 => {
            {
                let mutable i = 31
                while i >= 0 {
                    if a.hi & (1 << (i as uint)) != 0 {
                        return i + 1 + 32
                    }
                    i -= 1
                }
            }
        }
        a.lo != 0 => {
            {
                let mutable i = 31
                while i >= 0 {
                    if a.lo & (1 << (i as uint)) != 0 {
                        return i + 1
                    }
                    i -= 1
                }
            }
        }
    }
    return 0
}

export function (a: Uint64).has_bit(b: uint) -> boolean {
    when {
        b >= 64 => {
            return false
        }
        b >= 32 => {
            return a.hi & (1 << (b - 32)) != 0
        }
    }
    return a.lo & (1 << b) != 0
}

export function (a: Uint64).times(b: Uint64) -> Uint64 {
    let mutable c = Uint64 {}
    {
        let mutable i = 0 as uint
        while i < 64 {
            if b.has_bit(i) {
                c = c.plus(a.left_shift(i))
            }
            i += 1
        }
    }
    return c
}

export function (mutable a: Uint64).div_mod(mutable b: Uint64) -> (Uint64, Uint64) {
    let mutable quo = Uint64 {}
    let mutable rem = Uint64 {}
    let n = a.len() - b.len()
    if n >= 0 {
        b = b.left_shift(n as uint)
        {
            let mutable i = 0
            while i <= n {
                quo = quo.left_shift(1)
                if b.cmp(a) <= 0 {
                    quo.lo |= 1
                    a = a.minus(b)
                }
                b = b.right_shift(1)
                i += 1
            }
        }
    }
    rem = a
    return (quo, rem)
}

export function (a: Uint64).and(b: Uint64) -> Uint64 {
    let mutable c = Uint64 {}
    c.hi = a.hi & b.hi
    c.lo = a.lo & b.lo
    return c
}

export function (a: Uint64).and_not(b: Uint64) -> Uint64 {
    let mutable c = Uint64 {}
    c.hi = a.hi & ~b.hi
    c.lo = a.lo & ~b.lo
    return c
}

export function (a: Uint64).or(b: Uint64) -> Uint64 {
    let mutable c = Uint64 {}
    c.hi = a.hi | b.hi
    c.lo = a.lo | b.lo
    return c
}

export function (a: Uint64).xor(b: Uint64) -> Uint64 {
    let mutable c = Uint64 {}
    c.hi = a.hi ^ b.hi
    c.lo = a.lo ^ b.lo
    return c
}

export function (a: Uint64).string() -> string {
    return fmt::sprintf("%#x%08x", a.hi, a.lo)
}

export function (a: Int64).uint64() -> Uint64 {
    let mutable c = Uint64 {}
    c.hi = a.hi as uint32
    c.lo = a.lo
    return c
}

export function (a: Int64).cmp(b: Int64) -> integer {
    when {
        a.hi < b.hi => {
            return -1
        }
        a.hi > b.hi => {
            return 1
        }
        a.lo < b.lo => {
            return -1
        }
        a.lo > b.lo => {
            return 1
        }
    }
    return 0
}

export function (a: Int64).left_shift(b: uint) -> Int64 {
    return a.uint64().left_shift(b).int64()
}

export function (a: Int64).right_shift(b: uint) -> Int64 {
    let mutable c = Int64 {}
    when {
        b >= 64 => {
            c.hi = a.hi >> 31
            c.lo = c.hi as uint32
        }
        b >= 32 => {
            c.hi = a.hi >> 31
            c.lo = (a.hi >> (b - 32)) as uint32
        }
        _ => {
            c.hi = a.hi >> b
            c.lo = ((a.hi << (32 - b)) as uint32) | (a.lo >> b)
        }
    }
    return c
}

export function (a: Int64).left_shift64(b: Uint64) -> Int64 {
    let c = Int64 {}
    if b.hi != 0 or b.lo >= 64 {
        return c
    }
    return a.left_shift(b.lo as uint)
}

export function (a: Int64).right_shift64(b: Uint64) -> Int64 {
    if b.hi != 0 or b.lo >= 64 {
        return a.right_shift(64)
    }
    return a.right_shift(b.lo as uint)
}

export function (a: Int64).plus(b: Int64) -> Int64 {
    return a.uint64().plus(b.uint64()).int64()
}

export function (a: Int64).minus(b: Int64) -> Int64 {
    return a.uint64().minus(b.uint64()).int64()
}

export function (a: Int64).neg() -> Int64 {
    return a.uint64().neg().int64()
}

export function (a: Int64).com() -> Int64 {
    return a.uint64().com().int64()
}

export function (a: Int64).times(b: Int64) -> Int64 {
    return a.uint64().times(b.uint64()).int64()
}

export function (mutable a: Int64).div_mod(mutable b: Int64) -> (Int64, Int64) {
    let mutable quo = Int64 {}
    let mutable rem = Int64 {}
    let zero = Int64 {}
    let mutable quo_sign = +1
    let mutable rem_sign = +1
    if a.cmp(zero) < 0 {
        quo_sign = -1
        rem_sign = -1
        a = a.neg()
    }
    if b.cmp(zero) < 0 {
        quo_sign = -quo_sign
        b = b.neg()
    }
    let (q, r) = a.uint64().div_mod(b.uint64())
    quo = q.int64()
    rem = r.int64()
    if quo_sign < 0 {
        quo = quo.neg()
    }
    if rem_sign < 0 {
        rem = rem.neg()
    }
    return (quo, rem)
}

export function (a: Int64).and(b: Int64) -> Int64 {
    return a.uint64().and(b.uint64()).int64()
}

export function (a: Int64).and_not(b: Int64) -> Int64 {
    return a.uint64().and_not(b.uint64()).int64()
}

export function (a: Int64).or(b: Int64) -> Int64 {
    return a.uint64().or(b.uint64()).int64()
}

export function (a: Int64).xor(b: Int64) -> Int64 {
    return a.uint64().xor(b.uint64()).int64()
}

export function (a: Int64).string() -> string {
    if a.hi < 0 {
        return fmt::sprintf("-%s", a.neg().uint64())
    }
    return a.uint64().string()
}

let int64_values: [Int64] = [
    Int64 { hi: 0, lo: 0 }, Int64 { hi: 0, lo: 1 }, Int64 { hi: 0, lo: 2 },
    Int64 { hi: 0, lo: 3 }, Int64 { hi: 0, lo: 100 }, Int64 { hi: 0, lo: 10001 },
    Int64 { hi: 0, lo: (1 << 31) - 1 }, Int64 { hi: 0, lo: 1 << 31 },
    Int64 { hi: 0, lo: (1 << 31) + 1 }, Int64 { hi: 0, lo: (1 << 32) - (1 << 30) },
    Int64 { hi: 0, lo: (1 << 32) - 1 }, Int64 { hi: 1, lo: 0 }, Int64 { hi: 1, lo: 1 },
    Int64 { hi: 2, lo: 0 }, Int64 { hi: (1 << 31) - 1, lo: (1 << 32) - 10000 },
    Int64 { hi: (1 << 31) - 1, lo: (1 << 32) - 1 }, Int64 { hi: 0x789abcde, lo: 0xf0123456 },
    Int64 { hi: -1, lo: (1 << 32) - 1 }, Int64 { hi: -1, lo: (1 << 32) - 2 },
    Int64 { hi: -1, lo: (1 << 32) - 3 }, Int64 { hi: -1, lo: (1 << 32) - 100 },
    Int64 { hi: -1, lo: (1 << 32) - 10001 }, Int64 { hi: -1, lo: (1 << 32) - ((1 << 31) - 1) },
    Int64 { hi: -1, lo: (1 << 32) - (1 << 31) },
    Int64 { hi: -1, lo: (1 << 32) - ((1 << 31) + 1) },
    Int64 { hi: -1, lo: (1 << 32) - ((1 << 32) - (1 << 30)) }, Int64 { hi: -1, lo: 0 },
    Int64 { hi: -1, lo: 1 }, Int64 { hi: -2, lo: 0 }, Int64 { hi: -(1 << 31), lo: 10000 },
    Int64 { hi: -(1 << 31), lo: 1 }, Int64 { hi: -(1 << 31), lo: 0 },
    Int64 { hi: -0x789abcde, lo: 0xf0123456 }
]

let uint64_values: [Uint64] = [
    Uint64 { hi: 0, lo: 0 }, Uint64 { hi: 0, lo: 1 }, Uint64 { hi: 0, lo: 2 },
    Uint64 { hi: 0, lo: 3 }, Uint64 { hi: 0, lo: 100 }, Uint64 { hi: 0, lo: 10001 },
    Uint64 { hi: 0, lo: (1 << 31) - 1 }, Uint64 { hi: 0, lo: 1 << 31 },
    Uint64 { hi: 0, lo: (1 << 31) + 1 }, Uint64 { hi: 0, lo: (1 << 32) - (1 << 30) },
    Uint64 { hi: 0, lo: (1 << 32) - 1 }, Uint64 { hi: 1, lo: 0 }, Uint64 { hi: 1, lo: 1 },
    Uint64 { hi: 2, lo: 0 }, Uint64 { hi: (1 << 31) - 1, lo: (1 << 32) - 10000 },
    Uint64 { hi: (1 << 31) - 1, lo: (1 << 32) - 1 },
    Uint64 { hi: (1 << 32) - (1 << 30), lo: 0 }, Uint64 { hi: (1 << 32) - 1, lo: 0 },
    Uint64 { hi: (1 << 32) - 1, lo: (1 << 32) - 100 },
    Uint64 { hi: (1 << 32) - 1, lo: (1 << 32) - 1 }, Uint64 { hi: 0x789abcde, lo: 0xf0123456 },
    Uint64 { hi: 0xfedcba98, lo: 0x76543210 }
]

let shift_values: [Uint64] = [
    Uint64 { hi: 0, lo: 0 }, Uint64 { hi: 0, lo: 1 }, Uint64 { hi: 0, lo: 2 },
    Uint64 { hi: 0, lo: 3 }, Uint64 { hi: 0, lo: 15 }, Uint64 { hi: 0, lo: 16 },
    Uint64 { hi: 0, lo: 17 }, Uint64 { hi: 0, lo: 31 }, Uint64 { hi: 0, lo: 32 },
    Uint64 { hi: 0, lo: 33 }, Uint64 { hi: 0, lo: 61 }, Uint64 { hi: 0, lo: 62 },
    Uint64 { hi: 0, lo: 63 }, Uint64 { hi: 0, lo: 64 }, Uint64 { hi: 0, lo: 65 },
    Uint64 { hi: 0, lo: (1 << 32) - 1 }, Uint64 { hi: 1, lo: 0 }, Uint64 { hi: 1, lo: 1 },
    Uint64 { hi: 1 << 28, lo: 0 }, Uint64 { hi: 1 << 31, lo: 0 },
    Uint64 { hi: (1 << 32) - 1, lo: 0 }, Uint64 { hi: (1 << 32) - 1, lo: (1 << 32) - 1 }
]

let ntest = 0

const PROLOG = "\n" + "package main\n" + "\n" + "import \"os\"\n" + "\n" + "var ok = true\n" + "\n" + "func testInt64Unary(a, plus, xor, minus int64) {\n" + "	if n, op, want := +a, `+`, plus; n != want { ok=false; println(`int64`, op, a, `=`, n, `should be`, want); }\n" + "	if n, op, want := ^a, `^`, xor; n != want { ok=false; println(`int64`, op, a, `=`, n, `should be`, want); }\n" + "	if n, op, want := -a, `-`, minus; n != want { ok=false; println(`int64`, op, a, `=`, n, `should be`, want); }\n" + "}\n" + "\n" + "func testInt64Binary(a, b, add, sub, mul, div, mod, and, or, xor, andnot int64, dodiv bool) {\n" + "	if n, op, want := a + b, `+`, add; n != want { ok=false; println(`int64`, a, op, b, `=`, n, `should be`, want); }\n" + "	if n, op, want := a - b, `-`, sub; n != want { ok=false; println(`int64`, a, op, b, `=`, n, `should be`, want); }\n" + "	if n, op, want := a * b, `*`, mul; n != want { ok=false; println(`int64`, a, op, b, `=`, n, `should be`, want); }\n" + "	if dodiv {\n" + "		if n, op, want := a / b, `/`, div; n != want { ok=false; println(`int64`, a, op, b, `=`, n, `should be`, want); }\n" + "		if n, op, want := a % b, `%`, mod; n != want { ok=false; println(`int64`, a, op, b, `=`, n, `should be`, want); }\n" + "	}\n" + "	if n, op, want := a & b, `&`, and; n != want { ok=false; println(`int64`, a, op, b, `=`, n, `should be`, want); }\n" + "	if n, op, want := a | b, `|`, or; n != want { ok=false; println(`int64`, a, op, b, `=`, n, `should be`, want); }\n" + "	if n, op, want := a ^ b, `^`, xor; n != want { ok=false; println(`int64`, a, op, b, `=`, n, `should be`, want); }\n" + "	if n, op, want := a &^ b, `&^`, andnot; n != want { ok=false; println(`int64`, a, op, b, `=`, n, `should be`, want); }\n" + "}\n" + "\n" + "func testInt64Shift(a int64, b uint64, left, right int64) {\n" + "	if n, op, s, want := a << b, `<<`, b, left; n != want { ok=false; println(`int64`, a, op, `uint64`, s, `=`, n, `should be`, want); }\n" + "	if n, op, s, want := a >> b, `>>`, b, right; n != want { ok=false; println(`int64`, a, op, `uint64`, s, `=`, n, `should be`, want); }\n" + "	if uint64(uint(b)) == b {\n" + "		b := uint(b);\n" + "		if n, op, s, want := a << b, `<<`, b, left; n != want { ok=false; println(`int64`, a, op, `uint`, s, `=`, n, `should be`, want); }\n" + "		if n, op, s, want := a >> b, `>>`, b, right; n != want { ok=false; println(`int64`, a, op, `uint`, s, `=`, n, `should be`, want); }\n" + "	}\n" + "	if uint64(uint32(b)) == b {\n" + "		b := uint32(b);\n" + "		if n, op, s, want := a << b, `<<`, b, left; n != want { ok=false; println(`int64`, a, op, `uint32`, s, `=`, n, `should be`, want); }\n" + "		if n, op, s, want := a >> b, `>>`, b, right; n != want { ok=false; println(`int64`, a, op, `uint32`, s, `=`, n, `should be`, want); }\n" + "	}\n" + "	if uint64(uint16(b)) == b {\n" + "		b := uint16(b);\n" + "		if n, op, s, want := a << b, `<<`, b, left; n != want { ok=false; println(`int64`, a, op, `uint16`, s, `=`, n, `should be`, want); }\n" + "		if n, op, s, want := a >> b, `>>`, b, right; n != want { ok=false; println(`int64`, a, op, `uint16`, s, `=`, n, `should be`, want); }\n" + "	}\n" + "	if uint64(uint8(b)) == b {\n" + "		b := uint8(b);\n" + "		if n, op, s, want := a << b, `<<`, b, left; n != want { ok=false; println(`int64`, a, op, `uint8`, s, `=`, n, `should be`, want); }\n" + "		if n, op, s, want := a >> b, `>>`, b, right; n != want { ok=false; println(`int64`, a, op, `uint8`, s, `=`, n, `should be`, want); }\n" + "	}\n" + "}\n" + "\n" + "func testUint64Unary(a, plus, xor, minus uint64) {\n" + "	if n, op, want := +a, `+`, plus; n != want { ok=false; println(`uint64`, op, a, `=`, n, `should be`, want); }\n" + "	if n, op, want := ^a, `^`, xor; n != want { ok=false; println(`uint64`, op, a, `=`, n, `should be`, want); }\n" + "	if n, op, want := -a, `-`, minus; n != want { ok=false; println(`uint64`, op, a, `=`, n, `should be`, want); }\n" + "}\n" + "\n" + "func testUint64Binary(a, b, add, sub, mul, div, mod, and, or, xor, andnot uint64, dodiv bool) {\n" + "	if n, op, want := a + b, `+`, add; n != want { ok=false; println(`uint64`, a, op, b, `=`, n, `should be`, want); }\n" + "	if n, op, want := a - b, `-`, sub; n != want { ok=false; println(`uint64`, a, op, b, `=`, n, `should be`, want); }\n" + "	if n, op, want := a * b, `*`, mul; n != want { ok=false; println(`uint64`, a, op, b, `=`, n, `should be`, want); }\n" + "	if dodiv {\n" + "		if n, op, want := a / b, `/`, div; n != want { ok=false; println(`uint64`, a, op, b, `=`, n, `should be`, want); }\n" + "		if n, op, want := a % b, `%`, mod; n != want { ok=false; println(`uint64`, a, op, b, `=`, n, `should be`, want); }\n" + "	}\n" + "	if n, op, want := a & b, `&`, and; n != want { ok=false; println(`uint64`, a, op, b, `=`, n, `should be`, want); }\n" + "	if n, op, want := a | b, `|`, or; n != want { ok=false; println(`uint64`, a, op, b, `=`, n, `should be`, want); }\n" + "	if n, op, want := a ^ b, `^`, xor; n != want { ok=false; println(`uint64`, a, op, b, `=`, n, `should be`, want); }\n" + "	if n, op, want := a &^ b, `&^`, andnot; n != want { ok=false; println(`uint64`, a, op, b, `=`, n, `should be`, want); }\n" + "}\n" + "\n" + "func testUint64Shift(a, b, left, right uint64) {\n" + "	if n, op, s, want := a << b, `<<`, b, left; n != want { ok=false; println(`uint64`, a, op, `uint64`, s, `=`, n, `should be`, want); }\n" + "	if n, op, s, want := a >> b, `>>`, b, right; n != want { ok=false; println(`uint64`, a, op, `uint64`, s, `=`, n, `should be`, want); }\n" + "	if uint64(uint(b)) == b {\n" + "		b := uint(b);\n" + "		if n, op, s, want := a << b, `<<`, b, left; n != want { ok=false; println(`uint64`, a, op, `uint`, s, `=`, n, `should be`, want); }\n" + "		if n, op, s, want := a >> b, `>>`, b, right; n != want { ok=false; println(`uint64`, a, op, `uint`, s, `=`, n, `should be`, want); }\n" + "	}\n" + "	if uint64(uint32(b)) == b {\n" + "		b := uint32(b);\n" + "		if n, op, s, want := a << b, `<<`, b, left; n != want { ok=false; println(`uint64`, a, op, `uint32`, s, `=`, n, `should be`, want); }\n" + "		if n, op, s, want := a >> b, `>>`, b, right; n != want { ok=false; println(`uint64`, a, op, `uint32`, s, `=`, n, `should be`, want); }\n" + "	}\n" + "	if uint64(uint16(b)) == b {\n" + "		b := uint16(b);\n" + "		if n, op, s, want := a << b, `<<`, b, left; n != want { ok=false; println(`uint64`, a, op, `uint16`, s, `=`, n, `should be`, want); }\n" + "		if n, op, s, want := a >> b, `>>`, b, right; n != want { ok=false; println(`uint64`, a, op, `uint16`, s, `=`, n, `should be`, want); }\n" + "	}\n" + "	if uint64(uint8(b)) == b {\n" + "		b := uint8(b);\n" + "		if n, op, s, want := a << b, `<<`, b, left; n != want { ok=false; println(`uint64`, a, op, `uint8`, s, `=`, n, `should be`, want); }\n" + "		if n, op, s, want := a >> b, `>>`, b, right; n != want { ok=false; println(`uint64`, a, op, `uint8`, s, `=`, n, `should be`, want); }\n" + "	}\n" + "}\n" + "\n"

function var_tests() {
    fmt::fprint(bout, PROLOG)
    for a in int64_values {
        fmt::fprintf(bout, "func test%v() {\n", ntest)
        ntest += 1
        fmt::fprintf(bout, "\ttestInt64Unary(%v, %v, %v, %v);\n", a, a, a.com(), a.neg())
        for b in int64_values {
            let mutable div = Int64 {}
            let mutable mod = Int64 {}
            let mutable dodiv = false
            let zero = Int64 {}
            if b.cmp(zero) != 0 {
                let bigneg = Int64 { hi: -0x80000000, lo: 0 }
                let minus1 = Int64 { hi: -1, lo: ~(0 as uint32) }
                if a.cmp(bigneg) != 0 or b.cmp(minus1) != 0 {
                    (div, mod) = a.div_mod(b)
                    dodiv = true
                }
            }
            fmt::fprintf(bout, "\ttestInt64Binary(%v, %v, %v, %v, %v, %v, %v, %v, %v, %v, %v, %v);\n", a, b, a.plus(b), a.minus(b), a.times(b), div, mod, a.and(b), a.or(b), a.xor(b), a.and_not(b), dodiv)
        }
        for b in shift_values {
            fmt::fprintf(bout, "\ttestInt64Shift(%v, %v, %v, %v);\n", a, b, a.left_shift64(b), a.right_shift64(b))
        }
        fmt::fprintf(bout, "}\n")
    }
    for a in uint64_values {
        fmt::fprintf(bout, "func test%v() {\n", ntest)
        ntest += 1
        fmt::fprintf(bout, "\ttestUint64Unary(%v, %v, %v, %v);\n", a, a, a.com(), a.neg())
        for b in uint64_values {
            let mutable div = Uint64 {}
            let mutable mod = Uint64 {}
            let mutable dodiv = false
            let zero = Uint64 {}
            if b.cmp(zero) != 0 {
                (div, mod) = a.div_mod(b)
                dodiv = true
            }
            fmt::fprintf(bout, "\ttestUint64Binary(%v, %v, %v, %v, %v, %v, %v, %v, %v, %v, %v, %v);\n", a, b, a.plus(b), a.minus(b), a.times(b), div, mod, a.and(b), a.or(b), a.xor(b), a.and_not(b), dodiv)
        }
        for b in shift_values {
            fmt::fprintf(bout, "\ttestUint64Shift(%v, %v, %v, %v);\n", a, b, a.left_shift64(b), a.right_shift64(b))
        }
        fmt::fprintf(bout, "}\n")
    }
}

const BINARY_CONST_L = "func test%vBinaryL%v(b, add, sub, mul, div, mod, and, or, xor, andnot %v, dodiv bool) {\n" + "	const a %v = %v;\n" + "	const typ = `%s`;\n" + "	if n, op, want := a + b, `+`, add; n != want { ok=false; println(typ, `const`, a, op, `var`, b, `=`, n, `should be`, want); }\n" + "	if n, op, want := a - b, `-`, sub; n != want { ok=false; println(typ, `const`, a, op, `var`, b, `=`, n, `should be`, want); }\n" + "	if n, op, want := a * b, `*`, mul; n != want { ok=false; println(typ, `const`, a, op, `var`, b, `=`, n, `should be`, want); }\n" + "	if dodiv {\n" + "		if n, op, want := a / b, `/`, div; n != want { ok=false; println(typ, `const`, a, op, `var`, b, `=`, n, `should be`, want); }\n" + "		if n, op, want := a %% b, `%%`, mod; n != want { ok=false; println(typ, `const`, a, op, `var`, b, `=`, n, `should be`, want); }\n" + "	}\n" + "	if n, op, want := a & b, `&`, and; n != want { ok=false; println(typ, `const`, a, op, `var`, b, `=`, n, `should be`, want); }\n" + "	if n, op, want := a | b, `|`, or; n != want { ok=false; println(typ, `const`, a, op, `var`, b, `=`, n, `should be`, want); }\n" + "	if n, op, want := a ^ b, `^`, xor; n != want { ok=false; println(typ, `const`, a, op, `var`, b, `=`, n, `should be`, want); }\n" + "	if n, op, want := a &^ b, `&^`, andnot; n != want { ok=false; println(typ, `const`, a, op, `var`, b, `=`, n, `should be`, want); }\n" + "}\n" + "\n"

const BINARY_CONST_R = "func test%vBinaryR%v(a, add, sub, mul, div, mod, and, or, xor, andnot %v, dodiv bool) {\n" + "	const b %v = %v;\n" + "	const typ = `%s`;\n" + "	if n, op, want := a + b, `+`, add; n != want { ok=false; println(typ, `var`, a, op, `const`, b, `=`, n, `should be`, want); }\n" + "	if n, op, want := a - b, `-`, sub; n != want { ok=false; println(typ, `var`, a, op, `const`, b, `=`, n, `should be`, want); }\n" + "	if n, op, want := a * b, `*`, mul; n != want { ok=false; println(typ, `var`, a, op, `const`, b, `=`, n, `should be`, want); }\n" + "	if dodiv {\n" + "		if n, op, want := a / b, `/`, div; n != want { ok=false; println(typ, `var`, a, op, `const`, b, `=`, n, `should be`, want); }\n" + "		if n, op, want := a %% b, `%%`, mod; n != want { ok=false; println(typ, `var`, a, op, `const`, b, `=`, n, `should be`, want); }\n" + "	}\n" + "	if n, op, want := a & b, `&`, and; n != want { ok=false; println(typ, `var`, a, op, `const`, b, `=`, n, `should be`, want); }\n" + "	if n, op, want := a | b, `|`, or; n != want { ok=false; println(typ, `var`, a, op, `const`, b, `=`, n, `should be`, want); }\n" + "	if n, op, want := a ^ b, `^`, xor; n != want { ok=false; println(typ, `var`, a, op, `const`, b, `=`, n, `should be`, want); }\n" + "	if n, op, want := a &^ b, `&^`, andnot; n != want { ok=false; println(typ, `var`, a, op, `const`, b, `=`, n, `should be`, want); }\n" + "}\n" + "\n"

const BINARY_CONST_R0 = "func test%vBinaryR%v(a, add, sub, mul, div, mod, and, or, xor, andnot %v, dodiv bool) {\n" + "	const b %v = %v;\n" + "	const typ = `%s`;\n" + "	if n, op, want := a + b, `+`, add; n != want { ok=false; println(typ, `var`, a, op, `const`, b, `=`, n, `should be`, want); }\n" + "	if n, op, want := a - b, `-`, sub; n != want { ok=false; println(typ, `var`, a, op, `const`, b, `=`, n, `should be`, want); }\n" + "	if n, op, want := a * b, `*`, mul; n != want { ok=false; println(typ, `var`, a, op, `const`, b, `=`, n, `should be`, want); }\n" + "	if n, op, want := a & b, `&`, and; n != want { ok=false; println(typ, `var`, a, op, `const`, b, `=`, n, `should be`, want); }\n" + "	if n, op, want := a | b, `|`, or; n != want { ok=false; println(typ, `var`, a, op, `const`, b, `=`, n, `should be`, want); }\n" + "	if n, op, want := a ^ b, `^`, xor; n != want { ok=false; println(typ, `var`, a, op, `const`, b, `=`, n, `should be`, want); }\n" + "	if n, op, want := a &^ b, `&^`, andnot; n != want { ok=false; println(typ, `var`, a, op, `const`, b, `=`, n, `should be`, want); }\n" + "}\n" + "\n"

const SHIFT_CONST_L = "func test%vShiftL%v(b uint64, left, right %v) {\n" + "	const a %v = %v;\n" + "	const typ = `%s`;\n" + "	if n, op, s, want := a << b, `<<`, b, left; n != want { ok=false; println(typ, `const`, a, op, `var`, s, `=`, n, `should be`, want); }\n" + "	if n, op, s, want := a >> b, `>>`, b, right; n != want { ok=false; println(typ, `const`, a, op, `var`, s, `=`, n, `should be`, want); }\n" + "	if uint64(uint32(b)) == b {\n" + "		b := uint32(b);\n" + "		if n, op, s, want := a << b, `<<`, b, left; n != want { ok=false; println(typ, `const`, a, op, `var`, s, `=`, n, `should be`, want); }\n" + "		if n, op, s, want := a >> b, `>>`, b, right; n != want { ok=false; println(typ, `const`, a, op, `var`, s, `=`, n, `should be`, want); }\n" + "	}\n" + "}\n"

const SHIFT_CONST_R = "func test%vShiftR%v(a, left, right %v) {\n" + "	const b uint64 = %v;\n" + "	const typ = `%s`;\n" + "	if n, op, s, want := a << b, `<<`, b, left; n != want { ok=false; println(typ, `var`, a, op, `const`, s, `=`, n, `should be`, want); }\n" + "	if n, op, s, want := a >> b, `>>`, b, right; n != want { ok=false; println(typ, `var`, a, op, `const`, s, `=`, n, `should be`, want); }\n" + "	if b & 0xffffffff == b {\n" + "		const b = uint32(b & 0xffffffff);\n" + "		if n, op, s, want := a << b, `<<`, b, left; n != want { ok=false; println(typ, `var`, a, op, `const`, s, `=`, n, `should be`, want); }\n" + "		if n, op, s, want := a >> b, `>>`, b, right; n != want { ok=false; println(typ, `var`, a, op, `const`, s, `=`, n, `should be`, want); }\n" + "	}\n" + "}\n"

function const_tests() {
    for (i, a) in int64_values {
        fmt::fprintf(bout, BINARY_CONST_L, "Int64", i, "int64", "int64", a, "int64")
        if a.hi == 0 and a.lo == 0 {
            fmt::fprintf(bout, BINARY_CONST_R0, "Int64", i, "int64", "int64", a, "int64")
        } else {
            fmt::fprintf(bout, BINARY_CONST_R, "Int64", i, "int64", "int64", a, "int64")
        }
        fmt::fprintf(bout, SHIFT_CONST_L, "Int64", i, "int64", "int64", a, "int64")
    }
    for (i, a) in uint64_values {
        fmt::fprintf(bout, BINARY_CONST_L, "Uint64", i, "uint64", "uint64", a, "uint64")
        if a.hi == 0 and a.lo == 0 {
            fmt::fprintf(bout, BINARY_CONST_R0, "Uint64", i, "uint64", "uint64", a, "uint64")
        } else {
            fmt::fprintf(bout, BINARY_CONST_R, "Uint64", i, "uint64", "uint64", a, "uint64")
        }
        fmt::fprintf(bout, SHIFT_CONST_L, "Uint64", i, "uint64", "uint64", a, "uint64")
    }
    for (i, a) in shift_values {
        fmt::fprintf(bout, SHIFT_CONST_R, "Int64", i, "int64", a, "int64")
        fmt::fprintf(bout, SHIFT_CONST_R, "Uint64", i, "uint64", a, "uint64")
    }
    for (i, a) in int64_values {
        fmt::fprintf(bout, "func test%v() {\n", ntest)
        ntest += 1
        for (j, b) in int64_values {
            let mutable div = Int64 {}
            let mutable mod = Int64 {}
            let mutable dodiv = false
            let zero = Int64 {}
            if b.cmp(zero) != 0 {
                let bigneg = Int64 { hi: -0x80000000, lo: 0 }
                let minus1 = Int64 { hi: -1, lo: ~(0 as uint32) }
                if a.cmp(bigneg) != 0 or b.cmp(minus1) != 0 {
                    (div, mod) = a.div_mod(b)
                    dodiv = true
                }
            }
            fmt::fprintf(bout, "\ttestInt64BinaryL%v(%v, %v, %v, %v, %v, %v, %v, %v, %v, %v, %v);\n", i, b, a.plus(b), a.minus(b), a.times(b), div, mod, a.and(b), a.or(b), a.xor(b), a.and_not(b), dodiv)
            fmt::fprintf(bout, "\ttestInt64BinaryR%v(%v, %v, %v, %v, %v, %v, %v, %v, %v, %v, %v);\n", j, a, a.plus(b), a.minus(b), a.times(b), div, mod, a.and(b), a.or(b), a.xor(b), a.and_not(b), dodiv)
        }
        for (j, b) in shift_values {
            fmt::fprintf(bout, "\ttestInt64ShiftL%v(%v, %v, %v);\n", i, b, a.left_shift64(b), a.right_shift64(b))
            fmt::fprintf(bout, "\ttestInt64ShiftR%v(%v, %v, %v);\n", j, a, a.left_shift64(b), a.right_shift64(b))
        }
        fmt::fprintf(bout, "}\n")
    }
    for (i, a) in uint64_values {
        fmt::fprintf(bout, "func test%v() {\n", ntest)
        ntest += 1
        for (j, b) in uint64_values {
            let mutable div = Uint64 {}
            let mutable mod = Uint64 {}
            let mutable dodiv = false
            let zero = Uint64 {}
            if b.cmp(zero) != 0 {
                (div, mod) = a.div_mod(b)
                dodiv = true
            }
            fmt::fprintf(bout, "\ttestUint64BinaryL%v(%v, %v, %v, %v, %v, %v, %v, %v, %v, %v, %v);\n", i, b, a.plus(b), a.minus(b), a.times(b), div, mod, a.and(b), a.or(b), a.xor(b), a.and_not(b), dodiv)
            fmt::fprintf(bout, "\ttestUint64BinaryR%v(%v, %v, %v, %v, %v, %v, %v, %v, %v, %v, %v);\n", j, a, a.plus(b), a.minus(b), a.times(b), div, mod, a.and(b), a.or(b), a.xor(b), a.and_not(b), dodiv)
        }
        for (j, b) in shift_values {
            fmt::fprintf(bout, "\ttestUint64ShiftL%v(%v, %v, %v);\n", i, b, a.left_shift64(b), a.right_shift64(b))
            fmt::fprintf(bout, "\ttestUint64ShiftR%v(%v, %v, %v);\n", j, a, a.left_shift64(b), a.right_shift64(b))
        }
        fmt::fprintf(bout, "}\n")
    }
}

function main() {
    bout = bufio::new_writer(os::stdout)
    var_tests()
    const_tests()
    fmt::fprintf(bout, "func main() {\n")
    {
        let mutable i = 0
        while i < ntest {
            fmt::fprintf(bout, "\ttest%v();\n", i)
            i += 1
        }
    }
    fmt::fprintf(bout, "\tif !ok { os.Exit(1) }\n")
    fmt::fprintf(bout, "}\n")
    bout.flush()
}
