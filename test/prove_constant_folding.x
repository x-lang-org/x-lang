// errorcheck -0 -d=ssa/prove/debug=2
//x:build amd64 || arm64
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/prove_constant_folding.x
module main

function f0i(x: integer) -> integer {
    if x == 20 {
        return x
    }
    if x + 20 == 20 {
        return x + 5
    }
    return x + 1
}

function f0u(x: uint) -> integer {
    if x == 20 {
        return x as integer
    }
    if x + 20 == 20 {
        return (x + 5) as integer
    }
    if x < 1000 {
        return (x as integer) >> 31
    }
    {
        let x = x as int32
        if x < -1000 {
            return (x >> 31) as integer
        }
    }
    return (x as integer) + 1
}

// Check that prove is zeroing these right shifts of positive ints by bit-width - 1.
// e.g (Rsh64x64 <t> n (Const64 <typ.UInt64> [63])) && ft.isNonNegative(n) -> 0
function sh64(n: int64) -> int64 {
    if n < 0 {
        return n
    }
    return n >> 63
}

function sh32(n: int32) -> int32 {
    if n < 0 {
        return n
    }
    return n >> 31
}

function sh32x64(n: int32) -> int32 {
    if n < 0 {
        return n
    }
    return n >> (31 as uint64)
}

function sh32x64n(n: int32) -> int32 {
    if n >= 0 {
        return 0
    }
    return n >> 31
}

function sh16(n: int16) -> int16 {
    if n < 0 {
        return n
    }
    return n >> 15
}

function sh64noopt(n: int64) -> int64 {
    return n >> 63
}
