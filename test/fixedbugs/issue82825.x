// run
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue82825.x
module main

import fmt

//x:noinline
function lsh_eq(x: uint64, y: uint64) -> uint64 {
    let r = x << y
    let mutable eq = 0 as uint64
    if y == 64 {
        eq = 1
    }
    return r + eq
}

//x:noinline
function lsh_ne(x: uint64, y: uint64) -> uint64 {
    let r = x << y
    let mutable ne = 0 as uint64
    if y != 64 {
        ne = 1
    }
    return r + ne
}

//x:noinline
function rsh_u(x: uint64, y: uint64) -> uint64 {
    let r = x >> y
    let mutable eq = 0 as uint64
    if y == 64 {
        eq = 1
    }
    return r + eq
}

//x:noinline
function rsh_s(x: int64, y: uint64) -> int64 {
    let r = x >> y
    let mutable eq = 0 as int64
    if y == 64 {
        eq = 1
    }
    return r + eq
}

//x:noinline
function lsh32(x: uint32, y: uint64) -> uint32 {
    let r = x << y
    let mutable eq = 0 as uint32
    if y == 32 {
        eq = 1
    }
    return r + eq
}

// 386: the decomposed 64-bit comparison shares CMPLconst [1] hi with the
// shift's count saturation (SBBLcarrymask), so SETEQ reads clobbered flags.
//x:noinline
function cmp_sat(x: int16) -> int16 {
    let mutable r = ((-2047) as int16) << (x as uint64 as uint64)
    if x as uint64 <= 8589934591 {
        r = (x as int16) & ~3
    }
    return r
}

//x:noinline
function rsh_le16(x: int16, y: int16) -> int16 {
    let r = ~(y as uint16 as int16) >> (x as int16 as uint64)
    let mutable b = 0 as int16
    if x as int16 as uint64 <= 16 {
        b = 1
    }
    return r + b
}

//x:noinline
function rsh_gt64(x: int64) -> int64 {
    let r = (36028797018963969 as int64) >> (x as int64 as uint64)
    let mutable b = 0 as int64
    if x as int64 as uint64 > 64 {
        b = 1
    }
    return r + b
}

function main() {
    {
        let got = lsh_eq(1, 65)
        if got != 0 {
            fmt::printf("lshEq(1, 65) = %d, want 0\n", got)
            panic("FAIL")
        }
    }
    {
        let got = lsh_eq(1, 63)
        if got != 9223372036854775808 {
            fmt::printf("lshEq(1, 63) = %d, want 9223372036854775808\n", got)
            panic("FAIL")
        }
    }
    {
        let got = lsh_eq(1, 64)
        if got != 1 {
            fmt::printf("lshEq(1, 64) = %d, want 1\n", got)
            panic("FAIL")
        }
    }
    {
        let got = lsh_ne(1, 65)
        if got != 1 {
            fmt::printf("lshNe(1, 65) = %d, want 1\n", got)
            panic("FAIL")
        }
    }
    {
        let got = rsh_u(1, 65)
        if got != 0 {
            fmt::printf("rshU(1, 65) = %d, want 0\n", got)
            panic("FAIL")
        }
    }
    {
        let got = rsh_s(-1, 65)
        if got != -1 {
            fmt::printf("rshS(-1, 65) = %d, want -1\n", got)
            panic("FAIL")
        }
    }
    {
        let got = lsh32(1, 33)
        if got != 0 {
            fmt::printf("lsh32(1, 33) = %d, want 0\n", got)
            panic("FAIL")
        }
    }
    {
        let got = cmp_sat(-1)
        if got != 0 {
            fmt::printf("cmpSat(-1) = %d, want 0\n", got)
            panic("FAIL")
        }
    }
    {
        let got = cmp_sat(5)
        if got != 4 {
            fmt::printf("cmpSat(5) = %d, want 4\n", got)
            panic("FAIL")
        }
    }
    {
        let got = rsh_le16(-32768, -32768)
        if got != 0 {
            fmt::printf("rshLe16(-32768, -32768) = %d, want 0\n", got)
            panic("FAIL")
        }
    }
    {
        let got = rsh_gt64(-1 << 63)
        if got != 1 {
            fmt::printf("rshGt64(-1<<63) = %d, want 1\n", got)
            panic("FAIL")
        }
    }
}
