// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/test/shift_test.go
module test

import math.bits
import reflect
import testing

//go:noinline
function ofz64l64(n: uint64) -> int64 {
    let x: int64 = 0
    return x << n
}

//go:noinline
function ofz64l32(n: uint32) -> int64 {
    let x: int64 = 0
    return x << n
}

//go:noinline
function ofz64l16(n: uint16) -> int64 {
    let x: int64 = 0
    return x << n
}

//go:noinline
function ofz64l8(n: uint8) -> int64 {
    let x: int64 = 0
    return x << n
}

//go:noinline
function ofz64r64(n: uint64) -> int64 {
    let x: int64 = 0
    return x >> n
}

//go:noinline
function ofz64r32(n: uint32) -> int64 {
    let x: int64 = 0
    return x >> n
}

//go:noinline
function ofz64r16(n: uint16) -> int64 {
    let x: int64 = 0
    return x >> n
}

//go:noinline
function ofz64r8(n: uint8) -> int64 {
    let x: int64 = 0
    return x >> n
}

//go:noinline
function ofz64ur64(n: uint64) -> uint64 {
    let x: uint64 = 0
    return x >> n
}

//go:noinline
function ofz64ur32(n: uint32) -> uint64 {
    let x: uint64 = 0
    return x >> n
}

//go:noinline
function ofz64ur16(n: uint16) -> uint64 {
    let x: uint64 = 0
    return x >> n
}

//go:noinline
function ofz64ur8(n: uint8) -> uint64 {
    let x: uint64 = 0
    return x >> n
}

//go:noinline
function ofz32l64(n: uint64) -> int32 {
    let x: int32 = 0
    return x << n
}

//go:noinline
function ofz32l32(n: uint32) -> int32 {
    let x: int32 = 0
    return x << n
}

//go:noinline
function ofz32l16(n: uint16) -> int32 {
    let x: int32 = 0
    return x << n
}

//go:noinline
function ofz32l8(n: uint8) -> int32 {
    let x: int32 = 0
    return x << n
}

//go:noinline
function ofz32r64(n: uint64) -> int32 {
    let x: int32 = 0
    return x >> n
}

//go:noinline
function ofz32r32(n: uint32) -> int32 {
    let x: int32 = 0
    return x >> n
}

//go:noinline
function ofz32r16(n: uint16) -> int32 {
    let x: int32 = 0
    return x >> n
}

//go:noinline
function ofz32r8(n: uint8) -> int32 {
    let x: int32 = 0
    return x >> n
}

//go:noinline
function ofz32ur64(n: uint64) -> uint32 {
    let x: uint32 = 0
    return x >> n
}

//go:noinline
function ofz32ur32(n: uint32) -> uint32 {
    let x: uint32 = 0
    return x >> n
}

//go:noinline
function ofz32ur16(n: uint16) -> uint32 {
    let x: uint32 = 0
    return x >> n
}

//go:noinline
function ofz32ur8(n: uint8) -> uint32 {
    let x: uint32 = 0
    return x >> n
}

//go:noinline
function ofz16l64(n: uint64) -> int16 {
    let x: int16 = 0
    return x << n
}

//go:noinline
function ofz16l32(n: uint32) -> int16 {
    let x: int16 = 0
    return x << n
}

//go:noinline
function ofz16l16(n: uint16) -> int16 {
    let x: int16 = 0
    return x << n
}

//go:noinline
function ofz16l8(n: uint8) -> int16 {
    let x: int16 = 0
    return x << n
}

//go:noinline
function ofz16r64(n: uint64) -> int16 {
    let x: int16 = 0
    return x >> n
}

//go:noinline
function ofz16r32(n: uint32) -> int16 {
    let x: int16 = 0
    return x >> n
}

//go:noinline
function ofz16r16(n: uint16) -> int16 {
    let x: int16 = 0
    return x >> n
}

//go:noinline
function ofz16r8(n: uint8) -> int16 {
    let x: int16 = 0
    return x >> n
}

//go:noinline
function ofz16ur64(n: uint64) -> uint16 {
    let x: uint16 = 0
    return x >> n
}

//go:noinline
function ofz16ur32(n: uint32) -> uint16 {
    let x: uint16 = 0
    return x >> n
}

//go:noinline
function ofz16ur16(n: uint16) -> uint16 {
    let x: uint16 = 0
    return x >> n
}

//go:noinline
function ofz16ur8(n: uint8) -> uint16 {
    let x: uint16 = 0
    return x >> n
}

//go:noinline
function ofz8l64(n: uint64) -> int8 {
    let x: int8 = 0
    return x << n
}

//go:noinline
function ofz8l32(n: uint32) -> int8 {
    let x: int8 = 0
    return x << n
}

//go:noinline
function ofz8l16(n: uint16) -> int8 {
    let x: int8 = 0
    return x << n
}

//go:noinline
function ofz8l8(n: uint8) -> int8 {
    let x: int8 = 0
    return x << n
}

//go:noinline
function ofz8r64(n: uint64) -> int8 {
    let x: int8 = 0
    return x >> n
}

//go:noinline
function ofz8r32(n: uint32) -> int8 {
    let x: int8 = 0
    return x >> n
}

//go:noinline
function ofz8r16(n: uint16) -> int8 {
    let x: int8 = 0
    return x >> n
}

//go:noinline
function ofz8r8(n: uint8) -> int8 {
    let x: int8 = 0
    return x >> n
}

//go:noinline
function ofz8ur64(n: uint64) -> uint8 {
    let x: uint8 = 0
    return x >> n
}

//go:noinline
function ofz8ur32(n: uint32) -> uint8 {
    let x: uint8 = 0
    return x >> n
}

//go:noinline
function ofz8ur16(n: uint16) -> uint8 {
    let x: uint8 = 0
    return x >> n
}

//go:noinline
function ofz8ur8(n: uint8) -> uint8 {
    let x: uint8 = 0
    return x >> n
}

export function test_shift_of_zero(mutable t: &testing::T) {
    {
        let got = ofz64l64(5)
        if got != 0 {
            t.common.errorf("0<<5 == %d, want 0", got)
        }
    }
    {
        let got = ofz64l32(5)
        if got != 0 {
            t.common.errorf("0<<5 == %d, want 0", got)
        }
    }
    {
        let got = ofz64l16(5)
        if got != 0 {
            t.common.errorf("0<<5 == %d, want 0", got)
        }
    }
    {
        let got = ofz64l8(5)
        if got != 0 {
            t.common.errorf("0<<5 == %d, want 0", got)
        }
    }
    {
        let got = ofz64r64(5)
        if got != 0 {
            t.common.errorf("0>>5 == %d, want 0", got)
        }
    }
    {
        let got = ofz64r32(5)
        if got != 0 {
            t.common.errorf("0>>5 == %d, want 0", got)
        }
    }
    {
        let got = ofz64r16(5)
        if got != 0 {
            t.common.errorf("0>>5 == %d, want 0", got)
        }
    }
    {
        let got = ofz64r8(5)
        if got != 0 {
            t.common.errorf("0>>5 == %d, want 0", got)
        }
    }
    {
        let got = ofz64ur64(5)
        if got != 0 {
            t.common.errorf("0>>>5 == %d, want 0", got)
        }
    }
    {
        let got = ofz64ur32(5)
        if got != 0 {
            t.common.errorf("0>>>5 == %d, want 0", got)
        }
    }
    {
        let got = ofz64ur16(5)
        if got != 0 {
            t.common.errorf("0>>>5 == %d, want 0", got)
        }
    }
    {
        let got = ofz64ur8(5)
        if got != 0 {
            t.common.errorf("0>>>5 == %d, want 0", got)
        }
    }
    {
        let got = ofz32l64(5)
        if got != 0 {
            t.common.errorf("0<<5 == %d, want 0", got)
        }
    }
    {
        let got = ofz32l32(5)
        if got != 0 {
            t.common.errorf("0<<5 == %d, want 0", got)
        }
    }
    {
        let got = ofz32l16(5)
        if got != 0 {
            t.common.errorf("0<<5 == %d, want 0", got)
        }
    }
    {
        let got = ofz32l8(5)
        if got != 0 {
            t.common.errorf("0<<5 == %d, want 0", got)
        }
    }
    {
        let got = ofz32r64(5)
        if got != 0 {
            t.common.errorf("0>>5 == %d, want 0", got)
        }
    }
    {
        let got = ofz32r32(5)
        if got != 0 {
            t.common.errorf("0>>5 == %d, want 0", got)
        }
    }
    {
        let got = ofz32r16(5)
        if got != 0 {
            t.common.errorf("0>>5 == %d, want 0", got)
        }
    }
    {
        let got = ofz32r8(5)
        if got != 0 {
            t.common.errorf("0>>5 == %d, want 0", got)
        }
    }
    {
        let got = ofz32ur64(5)
        if got != 0 {
            t.common.errorf("0>>>5 == %d, want 0", got)
        }
    }
    {
        let got = ofz32ur32(5)
        if got != 0 {
            t.common.errorf("0>>>5 == %d, want 0", got)
        }
    }
    {
        let got = ofz32ur16(5)
        if got != 0 {
            t.common.errorf("0>>>5 == %d, want 0", got)
        }
    }
    {
        let got = ofz32ur8(5)
        if got != 0 {
            t.common.errorf("0>>>5 == %d, want 0", got)
        }
    }
    {
        let got = ofz16l64(5)
        if got != 0 {
            t.common.errorf("0<<5 == %d, want 0", got)
        }
    }
    {
        let got = ofz16l32(5)
        if got != 0 {
            t.common.errorf("0<<5 == %d, want 0", got)
        }
    }
    {
        let got = ofz16l16(5)
        if got != 0 {
            t.common.errorf("0<<5 == %d, want 0", got)
        }
    }
    {
        let got = ofz16l8(5)
        if got != 0 {
            t.common.errorf("0<<5 == %d, want 0", got)
        }
    }
    {
        let got = ofz16r64(5)
        if got != 0 {
            t.common.errorf("0>>5 == %d, want 0", got)
        }
    }
    {
        let got = ofz16r32(5)
        if got != 0 {
            t.common.errorf("0>>5 == %d, want 0", got)
        }
    }
    {
        let got = ofz16r16(5)
        if got != 0 {
            t.common.errorf("0>>5 == %d, want 0", got)
        }
    }
    {
        let got = ofz16r8(5)
        if got != 0 {
            t.common.errorf("0>>5 == %d, want 0", got)
        }
    }
    {
        let got = ofz16ur64(5)
        if got != 0 {
            t.common.errorf("0>>>5 == %d, want 0", got)
        }
    }
    {
        let got = ofz16ur32(5)
        if got != 0 {
            t.common.errorf("0>>>5 == %d, want 0", got)
        }
    }
    {
        let got = ofz16ur16(5)
        if got != 0 {
            t.common.errorf("0>>>5 == %d, want 0", got)
        }
    }
    {
        let got = ofz16ur8(5)
        if got != 0 {
            t.common.errorf("0>>>5 == %d, want 0", got)
        }
    }
    {
        let got = ofz8l64(5)
        if got != 0 {
            t.common.errorf("0<<5 == %d, want 0", got)
        }
    }
    {
        let got = ofz8l32(5)
        if got != 0 {
            t.common.errorf("0<<5 == %d, want 0", got)
        }
    }
    {
        let got = ofz8l16(5)
        if got != 0 {
            t.common.errorf("0<<5 == %d, want 0", got)
        }
    }
    {
        let got = ofz8l8(5)
        if got != 0 {
            t.common.errorf("0<<5 == %d, want 0", got)
        }
    }
    {
        let got = ofz8r64(5)
        if got != 0 {
            t.common.errorf("0>>5 == %d, want 0", got)
        }
    }
    {
        let got = ofz8r32(5)
        if got != 0 {
            t.common.errorf("0>>5 == %d, want 0", got)
        }
    }
    {
        let got = ofz8r16(5)
        if got != 0 {
            t.common.errorf("0>>5 == %d, want 0", got)
        }
    }
    {
        let got = ofz8r8(5)
        if got != 0 {
            t.common.errorf("0>>5 == %d, want 0", got)
        }
    }
    {
        let got = ofz8ur64(5)
        if got != 0 {
            t.common.errorf("0>>>5 == %d, want 0", got)
        }
    }
    {
        let got = ofz8ur32(5)
        if got != 0 {
            t.common.errorf("0>>>5 == %d, want 0", got)
        }
    }
    {
        let got = ofz8ur16(5)
        if got != 0 {
            t.common.errorf("0>>>5 == %d, want 0", got)
        }
    }
    {
        let got = ofz8ur8(5)
        if got != 0 {
            t.common.errorf("0>>>5 == %d, want 0", got)
        }
    }
}

//go:noinline
function byz64l(n: int64) -> int64 {
    return n << 0
}

//go:noinline
function byz64r(n: int64) -> int64 {
    return n >> 0
}

//go:noinline
function byz64ur(n: uint64) -> uint64 {
    return n >> 0
}

//go:noinline
function byz32l(n: int32) -> int32 {
    return n << 0
}

//go:noinline
function byz32r(n: int32) -> int32 {
    return n >> 0
}

//go:noinline
function byz32ur(n: uint32) -> uint32 {
    return n >> 0
}

//go:noinline
function byz16l(n: int16) -> int16 {
    return n << 0
}

//go:noinline
function byz16r(n: int16) -> int16 {
    return n >> 0
}

//go:noinline
function byz16ur(n: uint16) -> uint16 {
    return n >> 0
}

//go:noinline
function byz8l(n: int8) -> int8 {
    return n << 0
}

//go:noinline
function byz8r(n: int8) -> int8 {
    return n >> 0
}

//go:noinline
function byz8ur(n: uint8) -> uint8 {
    return n >> 0
}

export function test_shift_by_zero(mutable t: &testing::T) {
    {
        let n: int64 = 0x5555555555555555
        {
            let got = byz64l(n)
            if got != n {
                t.common.errorf("%x<<0 == %x, want %x", n, got, n)
            }
        }
        {
            let got = byz64r(n)
            if got != n {
                t.common.errorf("%x>>0 == %x, want %x", n, got, n)
            }
        }
    }
    {
        let n: uint64 = 0xaaaaaaaaaaaaaaaa
        {
            let got = byz64ur(n)
            if got != n {
                t.common.errorf("%x>>>0 == %x, want %x", n, got, n)
            }
        }
    }
    {
        let n: int32 = 0x55555555
        {
            let got = byz32l(n)
            if got != n {
                t.common.errorf("%x<<0 == %x, want %x", n, got, n)
            }
        }
        {
            let got = byz32r(n)
            if got != n {
                t.common.errorf("%x>>0 == %x, want %x", n, got, n)
            }
        }
    }
    {
        let n: uint32 = 0xaaaaaaaa
        {
            let got = byz32ur(n)
            if got != n {
                t.common.errorf("%x>>>0 == %x, want %x", n, got, n)
            }
        }
    }
    {
        let n: int16 = 0x5555
        {
            let got = byz16l(n)
            if got != n {
                t.common.errorf("%x<<0 == %x, want %x", n, got, n)
            }
        }
        {
            let got = byz16r(n)
            if got != n {
                t.common.errorf("%x>>0 == %x, want %x", n, got, n)
            }
        }
    }
    {
        let n: uint16 = 0xaaaa
        {
            let got = byz16ur(n)
            if got != n {
                t.common.errorf("%x>>>0 == %x, want %x", n, got, n)
            }
        }
    }
    {
        let n: int8 = 0x55
        {
            let got = byz8l(n)
            if got != n {
                t.common.errorf("%x<<0 == %x, want %x", n, got, n)
            }
        }
        {
            let got = byz8r(n)
            if got != n {
                t.common.errorf("%x>>0 == %x, want %x", n, got, n)
            }
        }
    }
    {
        let n: uint8 = 0x55
        {
            let got = byz8ur(n)
            if got != n {
                t.common.errorf("%x>>>0 == %x, want %x", n, got, n)
            }
        }
    }
}

//go:noinline
function two64l(x: int64) -> int64 {
    return x << 1 << 1
}

//go:noinline
function two64r(x: int64) -> int64 {
    return x >> 1 >> 1
}

//go:noinline
function two64ur(x: uint64) -> uint64 {
    return x >> 1 >> 1
}

//go:noinline
function two32l(x: int32) -> int32 {
    return x << 1 << 1
}

//go:noinline
function two32r(x: int32) -> int32 {
    return x >> 1 >> 1
}

//go:noinline
function two32ur(x: uint32) -> uint32 {
    return x >> 1 >> 1
}

//go:noinline
function two16l(x: int16) -> int16 {
    return x << 1 << 1
}

//go:noinline
function two16r(x: int16) -> int16 {
    return x >> 1 >> 1
}

//go:noinline
function two16ur(x: uint16) -> uint16 {
    return x >> 1 >> 1
}

//go:noinline
function two8l(x: int8) -> int8 {
    return x << 1 << 1
}

//go:noinline
function two8r(x: int8) -> int8 {
    return x >> 1 >> 1
}

//go:noinline
function two8ur(x: uint8) -> uint8 {
    return x >> 1 >> 1
}

export function test_shift_combine(mutable t: &testing::T) {
    {
        let got = two64l(4)
        let want = 16 as int64
        if want != got {
            t.common.errorf("4<<1<<1 == %d, want %d", got, want)
        }
    }
    {
        let got = two64r(64)
        let want = 16 as int64
        if want != got {
            t.common.errorf("64>>1>>1 == %d, want %d", got, want)
        }
    }
    {
        let got = two64ur(64)
        let want = 16 as uint64
        if want != got {
            t.common.errorf("64>>1>>1 == %d, want %d", got, want)
        }
    }
    {
        let got = two32l(4)
        let want = 16 as int32
        if want != got {
            t.common.errorf("4<<1<<1 == %d, want %d", got, want)
        }
    }
    {
        let got = two32r(64)
        let want = 16 as int32
        if want != got {
            t.common.errorf("64>>1>>1 == %d, want %d", got, want)
        }
    }
    {
        let got = two32ur(64)
        let want = 16 as uint32
        if want != got {
            t.common.errorf("64>>1>>1 == %d, want %d", got, want)
        }
    }
    {
        let got = two16l(4)
        let want = 16 as int16
        if want != got {
            t.common.errorf("4<<1<<1 == %d, want %d", got, want)
        }
    }
    {
        let got = two16r(64)
        let want = 16 as int16
        if want != got {
            t.common.errorf("64>>1>>1 == %d, want %d", got, want)
        }
    }
    {
        let got = two16ur(64)
        let want = 16 as uint16
        if want != got {
            t.common.errorf("64>>1>>1 == %d, want %d", got, want)
        }
    }
    {
        let got = two8l(4)
        let want = 16 as int8
        if want != got {
            t.common.errorf("4<<1<<1 == %d, want %d", got, want)
        }
    }
    {
        let got = two8r(64)
        let want = 16 as int8
        if want != got {
            t.common.errorf("64>>1>>1 == %d, want %d", got, want)
        }
    }
    {
        let got = two8ur(64)
        let want = 16 as uint8
        if want != got {
            t.common.errorf("64>>1>>1 == %d, want %d", got, want)
        }
    }
}

//go:noinline
function three64l(x: int64) -> int64 {
    return ((x << 3) >> 1) << 2
}

//go:noinline
function three64ul(x: uint64) -> uint64 {
    return ((x << 3) >> 1) << 2
}

//go:noinline
function three64r(x: int64) -> int64 {
    return ((x >> 3) << 1) >> 2
}

//go:noinline
function three64ur(x: uint64) -> uint64 {
    return ((x >> 3) << 1) >> 2
}

//go:noinline
function three32l(x: int32) -> int32 {
    return ((x << 3) >> 1) << 2
}

//go:noinline
function three32ul(x: uint32) -> uint32 {
    return ((x << 3) >> 1) << 2
}

//go:noinline
function three32r(x: int32) -> int32 {
    return ((x >> 3) << 1) >> 2
}

//go:noinline
function three32ur(x: uint32) -> uint32 {
    return ((x >> 3) << 1) >> 2
}

//go:noinline
function three16l(x: int16) -> int16 {
    return ((x << 3) >> 1) << 2
}

//go:noinline
function three16ul(x: uint16) -> uint16 {
    return ((x << 3) >> 1) << 2
}

//go:noinline
function three16r(x: int16) -> int16 {
    return ((x >> 3) << 1) >> 2
}

//go:noinline
function three16ur(x: uint16) -> uint16 {
    return ((x >> 3) << 1) >> 2
}

//go:noinline
function three8l(x: int8) -> int8 {
    return ((x << 3) >> 1) << 2
}

//go:noinline
function three8ul(x: uint8) -> uint8 {
    return ((x << 3) >> 1) << 2
}

//go:noinline
function three8r(x: int8) -> int8 {
    return ((x >> 3) << 1) >> 2
}

//go:noinline
function three8ur(x: uint8) -> uint8 {
    return ((x >> 3) << 1) >> 2
}

export function test_shift_combine3(mutable t: &testing::T) {
    {
        let got = three64l(4)
        let want = 64 as int64
        if want != got {
            t.common.errorf("4<<1<<1 == %d, want %d", got, want)
        }
    }
    {
        let got = three64ul(4)
        let want = 64 as uint64
        if want != got {
            t.common.errorf("4<<1<<1 == %d, want %d", got, want)
        }
    }
    {
        let got = three64r(64)
        let want = 4 as int64
        if want != got {
            t.common.errorf("64>>1>>1 == %d, want %d", got, want)
        }
    }
    {
        let got = three64ur(64)
        let want = 4 as uint64
        if want != got {
            t.common.errorf("64>>1>>1 == %d, want %d", got, want)
        }
    }
    {
        let got = three32l(4)
        let want = 64 as int32
        if want != got {
            t.common.errorf("4<<1<<1 == %d, want %d", got, want)
        }
    }
    {
        let got = three32ul(4)
        let want = 64 as uint32
        if want != got {
            t.common.errorf("4<<1<<1 == %d, want %d", got, want)
        }
    }
    {
        let got = three32r(64)
        let want = 4 as int32
        if want != got {
            t.common.errorf("64>>1>>1 == %d, want %d", got, want)
        }
    }
    {
        let got = three32ur(64)
        let want = 4 as uint32
        if want != got {
            t.common.errorf("64>>1>>1 == %d, want %d", got, want)
        }
    }
    {
        let got = three16l(4)
        let want = 64 as int16
        if want != got {
            t.common.errorf("4<<1<<1 == %d, want %d", got, want)
        }
    }
    {
        let got = three16ul(4)
        let want = 64 as uint16
        if want != got {
            t.common.errorf("4<<1<<1 == %d, want %d", got, want)
        }
    }
    {
        let got = three16r(64)
        let want = 4 as int16
        if want != got {
            t.common.errorf("64>>1>>1 == %d, want %d", got, want)
        }
    }
    {
        let got = three16ur(64)
        let want = 4 as uint16
        if want != got {
            t.common.errorf("64>>1>>1 == %d, want %d", got, want)
        }
    }
    {
        let got = three8l(4)
        let want = 64 as int8
        if want != got {
            t.common.errorf("4<<1<<1 == %d, want %d", got, want)
        }
    }
    {
        let got = three8ul(4)
        let want = 64 as uint8
        if want != got {
            t.common.errorf("4<<1<<1 == %d, want %d", got, want)
        }
    }
    {
        let got = three8r(64)
        let want = 4 as int8
        if want != got {
            t.common.errorf("64>>1>>1 == %d, want %d", got, want)
        }
    }
    {
        let got = three8ur(64)
        let want = 4 as uint8
        if want != got {
            t.common.errorf("64>>1>>1 == %d, want %d", got, want)
        }
    }
}

let one64: int64 = 1

let one64u: uint64 = 1

let one32: int32 = 1

let one32u: uint32 = 1

let one16: int16 = 1

let one16u: uint16 = 1

let one8: int8 = 1

let one8u: uint8 = 1

export function test_shift_large_combine(mutable t: &testing::T) {
    let n: uint64 = 0x8000000000000000
    if one64 << n << n == 1 {
        t.common.errorf("shift overflow mishandled")
    }
    if one64 >> n >> n == 1 {
        t.common.errorf("shift overflow mishandled")
    }
    if one64u >> n >> n == 1 {
        t.common.errorf("shift overflow mishandled")
    }
    if one32 << n << n == 1 {
        t.common.errorf("shift overflow mishandled")
    }
    if one32 >> n >> n == 1 {
        t.common.errorf("shift overflow mishandled")
    }
    if one32u >> n >> n == 1 {
        t.common.errorf("shift overflow mishandled")
    }
    if one16 << n << n == 1 {
        t.common.errorf("shift overflow mishandled")
    }
    if one16 >> n >> n == 1 {
        t.common.errorf("shift overflow mishandled")
    }
    if one16u >> n >> n == 1 {
        t.common.errorf("shift overflow mishandled")
    }
    if one8 << n << n == 1 {
        t.common.errorf("shift overflow mishandled")
    }
    if one8 >> n >> n == 1 {
        t.common.errorf("shift overflow mishandled")
    }
    if one8u >> n >> n == 1 {
        t.common.errorf("shift overflow mishandled")
    }
}

export function test_shift_large_combine3(mutable t: &testing::T) {
    let n: uint64 = 0x8000000000000001
    if ((one64 << n) >> 2) << n == 1 {
        t.common.errorf("shift overflow mishandled")
    }
    if ((one64u << n) >> 2) << n == 1 {
        t.common.errorf("shift overflow mishandled")
    }
    if ((one64 >> n) << 2) >> n == 1 {
        t.common.errorf("shift overflow mishandled")
    }
    if ((one64u >> n) << 2) >> n == 1 {
        t.common.errorf("shift overflow mishandled")
    }
    if ((one32 << n) >> 2) << n == 1 {
        t.common.errorf("shift overflow mishandled")
    }
    if ((one32u << n) >> 2) << n == 1 {
        t.common.errorf("shift overflow mishandled")
    }
    if ((one32 >> n) << 2) >> n == 1 {
        t.common.errorf("shift overflow mishandled")
    }
    if ((one32u >> n) << 2) >> n == 1 {
        t.common.errorf("shift overflow mishandled")
    }
    if ((one16 << n) >> 2) << n == 1 {
        t.common.errorf("shift overflow mishandled")
    }
    if ((one16u << n) >> 2) << n == 1 {
        t.common.errorf("shift overflow mishandled")
    }
    if ((one16 >> n) << 2) >> n == 1 {
        t.common.errorf("shift overflow mishandled")
    }
    if ((one16u >> n) << 2) >> n == 1 {
        t.common.errorf("shift overflow mishandled")
    }
    if ((one8 << n) >> 2) << n == 1 {
        t.common.errorf("shift overflow mishandled")
    }
    if ((one8u << n) >> 2) << n == 1 {
        t.common.errorf("shift overflow mishandled")
    }
    if ((one8 >> n) << 2) >> n == 1 {
        t.common.errorf("shift overflow mishandled")
    }
    if ((one8u >> n) << 2) >> n == 1 {
        t.common.errorf("shift overflow mishandled")
    }
}

export function test_shift_generic(mutable t: &testing::T) {
    for test in [struct { value_width: integer, signed: boolean, shift_width: integer, left: boolean, f: any } {
        value_width: 64,
        signed: true,
        shift_width: 64,
        left: true,
        f: function(n: int64, s: uint64) -> int64 {
            return n << s
        },
    }, struct { value_width: integer, signed: boolean, shift_width: integer, left: boolean, f: any } {
        value_width: 64,
        signed: true,
        shift_width: 64,
        left: false,
        f: function(n: int64, s: uint64) -> int64 {
            return n >> s
        },
    }, struct { value_width: integer, signed: boolean, shift_width: integer, left: boolean, f: any } {
        value_width: 64,
        signed: false,
        shift_width: 64,
        left: false,
        f: function(n: uint64, s: uint64) -> uint64 {
            return n >> s
        },
    }, struct { value_width: integer, signed: boolean, shift_width: integer, left: boolean, f: any } {
        value_width: 64,
        signed: true,
        shift_width: 32,
        left: true,
        f: function(n: int64, s: uint32) -> int64 {
            return n << s
        },
    }, struct { value_width: integer, signed: boolean, shift_width: integer, left: boolean, f: any } {
        value_width: 64,
        signed: true,
        shift_width: 32,
        left: false,
        f: function(n: int64, s: uint32) -> int64 {
            return n >> s
        },
    }, struct { value_width: integer, signed: boolean, shift_width: integer, left: boolean, f: any } {
        value_width: 64,
        signed: false,
        shift_width: 32,
        left: false,
        f: function(n: uint64, s: uint32) -> uint64 {
            return n >> s
        },
    }, struct { value_width: integer, signed: boolean, shift_width: integer, left: boolean, f: any } {
        value_width: 64,
        signed: true,
        shift_width: 16,
        left: true,
        f: function(n: int64, s: uint16) -> int64 {
            return n << s
        },
    }, struct { value_width: integer, signed: boolean, shift_width: integer, left: boolean, f: any } {
        value_width: 64,
        signed: true,
        shift_width: 16,
        left: false,
        f: function(n: int64, s: uint16) -> int64 {
            return n >> s
        },
    }, struct { value_width: integer, signed: boolean, shift_width: integer, left: boolean, f: any } {
        value_width: 64,
        signed: false,
        shift_width: 16,
        left: false,
        f: function(n: uint64, s: uint16) -> uint64 {
            return n >> s
        },
    }, struct { value_width: integer, signed: boolean, shift_width: integer, left: boolean, f: any } {
        value_width: 64,
        signed: true,
        shift_width: 8,
        left: true,
        f: function(n: int64, s: uint8) -> int64 {
            return n << s
        },
    }, struct { value_width: integer, signed: boolean, shift_width: integer, left: boolean, f: any } {
        value_width: 64,
        signed: true,
        shift_width: 8,
        left: false,
        f: function(n: int64, s: uint8) -> int64 {
            return n >> s
        },
    }, struct { value_width: integer, signed: boolean, shift_width: integer, left: boolean, f: any } {
        value_width: 64,
        signed: false,
        shift_width: 8,
        left: false,
        f: function(n: uint64, s: uint8) -> uint64 {
            return n >> s
        },
    }, struct { value_width: integer, signed: boolean, shift_width: integer, left: boolean, f: any } {
        value_width: 32,
        signed: true,
        shift_width: 64,
        left: true,
        f: function(n: int32, s: uint64) -> int32 {
            return n << s
        },
    }, struct { value_width: integer, signed: boolean, shift_width: integer, left: boolean, f: any } {
        value_width: 32,
        signed: true,
        shift_width: 64,
        left: false,
        f: function(n: int32, s: uint64) -> int32 {
            return n >> s
        },
    }, struct { value_width: integer, signed: boolean, shift_width: integer, left: boolean, f: any } {
        value_width: 32,
        signed: false,
        shift_width: 64,
        left: false,
        f: function(n: uint32, s: uint64) -> uint32 {
            return n >> s
        },
    }, struct { value_width: integer, signed: boolean, shift_width: integer, left: boolean, f: any } {
        value_width: 32,
        signed: true,
        shift_width: 32,
        left: true,
        f: function(n: int32, s: uint32) -> int32 {
            return n << s
        },
    }, struct { value_width: integer, signed: boolean, shift_width: integer, left: boolean, f: any } {
        value_width: 32,
        signed: true,
        shift_width: 32,
        left: false,
        f: function(n: int32, s: uint32) -> int32 {
            return n >> s
        },
    }, struct { value_width: integer, signed: boolean, shift_width: integer, left: boolean, f: any } {
        value_width: 32,
        signed: false,
        shift_width: 32,
        left: false,
        f: function(n: uint32, s: uint32) -> uint32 {
            return n >> s
        },
    }, struct { value_width: integer, signed: boolean, shift_width: integer, left: boolean, f: any } {
        value_width: 32,
        signed: true,
        shift_width: 16,
        left: true,
        f: function(n: int32, s: uint16) -> int32 {
            return n << s
        },
    }, struct { value_width: integer, signed: boolean, shift_width: integer, left: boolean, f: any } {
        value_width: 32,
        signed: true,
        shift_width: 16,
        left: false,
        f: function(n: int32, s: uint16) -> int32 {
            return n >> s
        },
    }, struct { value_width: integer, signed: boolean, shift_width: integer, left: boolean, f: any } {
        value_width: 32,
        signed: false,
        shift_width: 16,
        left: false,
        f: function(n: uint32, s: uint16) -> uint32 {
            return n >> s
        },
    }, struct { value_width: integer, signed: boolean, shift_width: integer, left: boolean, f: any } {
        value_width: 32,
        signed: true,
        shift_width: 8,
        left: true,
        f: function(n: int32, s: uint8) -> int32 {
            return n << s
        },
    }, struct { value_width: integer, signed: boolean, shift_width: integer, left: boolean, f: any } {
        value_width: 32,
        signed: true,
        shift_width: 8,
        left: false,
        f: function(n: int32, s: uint8) -> int32 {
            return n >> s
        },
    }, struct { value_width: integer, signed: boolean, shift_width: integer, left: boolean, f: any } {
        value_width: 32,
        signed: false,
        shift_width: 8,
        left: false,
        f: function(n: uint32, s: uint8) -> uint32 {
            return n >> s
        },
    }, struct { value_width: integer, signed: boolean, shift_width: integer, left: boolean, f: any } {
        value_width: 16,
        signed: true,
        shift_width: 64,
        left: true,
        f: function(n: int16, s: uint64) -> int16 {
            return n << s
        },
    }, struct { value_width: integer, signed: boolean, shift_width: integer, left: boolean, f: any } {
        value_width: 16,
        signed: true,
        shift_width: 64,
        left: false,
        f: function(n: int16, s: uint64) -> int16 {
            return n >> s
        },
    }, struct { value_width: integer, signed: boolean, shift_width: integer, left: boolean, f: any } {
        value_width: 16,
        signed: false,
        shift_width: 64,
        left: false,
        f: function(n: uint16, s: uint64) -> uint16 {
            return n >> s
        },
    }, struct { value_width: integer, signed: boolean, shift_width: integer, left: boolean, f: any } {
        value_width: 16,
        signed: true,
        shift_width: 32,
        left: true,
        f: function(n: int16, s: uint32) -> int16 {
            return n << s
        },
    }, struct { value_width: integer, signed: boolean, shift_width: integer, left: boolean, f: any } {
        value_width: 16,
        signed: true,
        shift_width: 32,
        left: false,
        f: function(n: int16, s: uint32) -> int16 {
            return n >> s
        },
    }, struct { value_width: integer, signed: boolean, shift_width: integer, left: boolean, f: any } {
        value_width: 16,
        signed: false,
        shift_width: 32,
        left: false,
        f: function(n: uint16, s: uint32) -> uint16 {
            return n >> s
        },
    }, struct { value_width: integer, signed: boolean, shift_width: integer, left: boolean, f: any } {
        value_width: 16,
        signed: true,
        shift_width: 16,
        left: true,
        f: function(n: int16, s: uint16) -> int16 {
            return n << s
        },
    }, struct { value_width: integer, signed: boolean, shift_width: integer, left: boolean, f: any } {
        value_width: 16,
        signed: true,
        shift_width: 16,
        left: false,
        f: function(n: int16, s: uint16) -> int16 {
            return n >> s
        },
    }, struct { value_width: integer, signed: boolean, shift_width: integer, left: boolean, f: any } {
        value_width: 16,
        signed: false,
        shift_width: 16,
        left: false,
        f: function(n: uint16, s: uint16) -> uint16 {
            return n >> s
        },
    }, struct { value_width: integer, signed: boolean, shift_width: integer, left: boolean, f: any } {
        value_width: 16,
        signed: true,
        shift_width: 8,
        left: true,
        f: function(n: int16, s: uint8) -> int16 {
            return n << s
        },
    }, struct { value_width: integer, signed: boolean, shift_width: integer, left: boolean, f: any } {
        value_width: 16,
        signed: true,
        shift_width: 8,
        left: false,
        f: function(n: int16, s: uint8) -> int16 {
            return n >> s
        },
    }, struct { value_width: integer, signed: boolean, shift_width: integer, left: boolean, f: any } {
        value_width: 16,
        signed: false,
        shift_width: 8,
        left: false,
        f: function(n: uint16, s: uint8) -> uint16 {
            return n >> s
        },
    }, struct { value_width: integer, signed: boolean, shift_width: integer, left: boolean, f: any } {
        value_width: 8,
        signed: true,
        shift_width: 64,
        left: true,
        f: function(n: int8, s: uint64) -> int8 {
            return n << s
        },
    }, struct { value_width: integer, signed: boolean, shift_width: integer, left: boolean, f: any } {
        value_width: 8,
        signed: true,
        shift_width: 64,
        left: false,
        f: function(n: int8, s: uint64) -> int8 {
            return n >> s
        },
    }, struct { value_width: integer, signed: boolean, shift_width: integer, left: boolean, f: any } {
        value_width: 8,
        signed: false,
        shift_width: 64,
        left: false,
        f: function(n: uint8, s: uint64) -> uint8 {
            return n >> s
        },
    }, struct { value_width: integer, signed: boolean, shift_width: integer, left: boolean, f: any } {
        value_width: 8,
        signed: true,
        shift_width: 32,
        left: true,
        f: function(n: int8, s: uint32) -> int8 {
            return n << s
        },
    }, struct { value_width: integer, signed: boolean, shift_width: integer, left: boolean, f: any } {
        value_width: 8,
        signed: true,
        shift_width: 32,
        left: false,
        f: function(n: int8, s: uint32) -> int8 {
            return n >> s
        },
    }, struct { value_width: integer, signed: boolean, shift_width: integer, left: boolean, f: any } {
        value_width: 8,
        signed: false,
        shift_width: 32,
        left: false,
        f: function(n: uint8, s: uint32) -> uint8 {
            return n >> s
        },
    }, struct { value_width: integer, signed: boolean, shift_width: integer, left: boolean, f: any } {
        value_width: 8,
        signed: true,
        shift_width: 16,
        left: true,
        f: function(n: int8, s: uint16) -> int8 {
            return n << s
        },
    }, struct { value_width: integer, signed: boolean, shift_width: integer, left: boolean, f: any } {
        value_width: 8,
        signed: true,
        shift_width: 16,
        left: false,
        f: function(n: int8, s: uint16) -> int8 {
            return n >> s
        },
    }, struct { value_width: integer, signed: boolean, shift_width: integer, left: boolean, f: any } {
        value_width: 8,
        signed: false,
        shift_width: 16,
        left: false,
        f: function(n: uint8, s: uint16) -> uint8 {
            return n >> s
        },
    }, struct { value_width: integer, signed: boolean, shift_width: integer, left: boolean, f: any } {
        value_width: 8,
        signed: true,
        shift_width: 8,
        left: true,
        f: function(n: int8, s: uint8) -> int8 {
            return n << s
        },
    }, struct { value_width: integer, signed: boolean, shift_width: integer, left: boolean, f: any } {
        value_width: 8,
        signed: true,
        shift_width: 8,
        left: false,
        f: function(n: int8, s: uint8) -> int8 {
            return n >> s
        },
    }, struct { value_width: integer, signed: boolean, shift_width: integer, left: boolean, f: any } {
        value_width: 8,
        signed: false,
        shift_width: 8,
        left: false,
        f: function(n: uint8, s: uint8) -> uint8 {
            return n >> s
        },
    }] {
        let fv = reflect::value_of(test.f)
        let mutable args: [reflect::Value; 2] = ([reflect::Value; 2])::zero()
        {
            let mutable i = 0
            while i < test.value_width {
                let mutable n: int64 = 1
                {
                    let mutable j = 0
                    while j < i {
                        n <<= 1
                        j += 1
                    }
                }
                args[0] = reflect::value_of(n).convert(fv.type().in(0))
                {
                    let mutable s = 0
                    while s <= test.shift_width {
                        args[1] = reflect::value_of(s).convert(fv.type().in(1))
                        let mutable r = n
                        let mutable op: string = ""
                        when {
                            test.left => {
                                op = "<<"
                                {
                                    let mutable j = 0
                                    while j < s {
                                        r <<= 1
                                        j += 1
                                    }
                                }
                                when test.value_width is {
                                    32 => {
                                        r = r as int32 as int64
                                    }
                                    16 => {
                                        r = r as int16 as int64
                                    }
                                    8 => {
                                        r = r as int8 as int64
                                    }
                                }
                            }
                            test.signed => {
                                op = ">>"
                                when test.value_width is {
                                    32 => {
                                        r = r as int32 as int64
                                    }
                                    16 => {
                                        r = r as int16 as int64
                                    }
                                    8 => {
                                        r = r as int8 as int64
                                    }
                                }
                                {
                                    let mutable j = 0
                                    while j < s {
                                        r >>= 1
                                        j += 1
                                    }
                                }
                            }
                            _ => {
                                op = ">>>"
                                {
                                    let mutable j = 0
                                    while j < s {
                                        r = ((r as uint64) >> 1) as int64
                                        j += 1
                                    }
                                }
                            }
                        }
                        let res = fv.call(args[..])[0].convert(reflect::value_of(r).type())
                        if res.int() != r {
                            t.common.errorf("%s%dx%d(%x,%x)=%x, want %x", op, test.value_width, test.shift_width, n, s, res.int(), r)
                        }
                        s += 1
                    }
                }
                i += 1
            }
        }
    }
}

let mutable shift_sink64: int64 = 0

export function benchmark_shift_arithmetic_right(b: &testing::B) {
    let mutable x = shift_sink64
    {
        let mutable i = 0
        while i < b.n {
            x = x >> (i & 63)
            i += 1
        }
    }
    shift_sink64 = x
}

//go:noinline
function incorrect_rotate1(x: uint64, c: uint64) -> uint64 {
    return (x << c) | (x >> (64 - c))
}

//go:noinline
function incorrect_rotate2(x: uint64) -> uint64 {
    let c: uint64 = 66
    return (x << c) | (x >> (64 - c))
}

export function test_incorrect_rotate(mutable t: &testing::T) {
    {
        let got = incorrect_rotate1(1, 66)
        if got != 0 {
            t.common.errorf("got %x want 0", got)
        }
    }
    {
        let got = incorrect_rotate2(1)
        if got != 0 {
            t.common.errorf("got %x want 0", got)
        }
    }
}

//go:noinline
function variable_shift_overflow64x8(x: int64, y: uint8, z: uint8) -> (int64, int64, int64) {
    return (x >> (y + z), x << (y + z), ((x as uint64) >> (y + z)) as int64)
}

//go:noinline
function variable_shift_overflow32x8(x: int32, y: uint8, z: uint8) -> (int32, int32, int32) {
    return (x >> (y + z), x << (y + z), ((x as uint32) >> (y + z)) as int32)
}

//go:noinline
function variable_shift_overflow16x8(x: int16, y: uint8, z: uint8) -> (int16, int16, int16) {
    return (x >> (y + z), x << (y + z), ((x as uint16) >> (y + z)) as int16)
}

//go:noinline
function variable_shift_overflow8x8(x: int8, y: uint8, z: uint8) -> (int8, int8, int8) {
    return (x >> (y + z), x << (y + z), ((x as uint8) >> (y + z)) as int8)
}

//go:noinline
function variable_shift_overflow64x16(x: int64, y: uint16, z: uint16) -> (int64, int64, int64) {
    return (x >> (y + z), x << (y + z), ((x as uint64) >> (y + z)) as int64)
}

//go:noinline
function variable_shift_overflow32x16(x: int32, y: uint16, z: uint16) -> (int32, int32, int32) {
    return (x >> (y + z), x << (y + z), ((x as uint32) >> (y + z)) as int32)
}

//go:noinline
function variable_shift_overflow16x16(x: int16, y: uint16, z: uint16) -> (int16, int16, int16) {
    return (x >> (y + z), x << (y + z), ((x as uint16) >> (y + z)) as int16)
}

//go:noinline
function variable_shift_overflow8x16(x: int8, y: uint16, z: uint16) -> (int8, int8, int8) {
    return (x >> (y + z), x << (y + z), ((x as uint8) >> (y + z)) as int8)
}

//go:noinline
function make_u8(x: uint64) -> uint8 {
    return x as uint8
}

//go:noinline
function make_u16(x: uint64) -> uint16 {
    return x as uint16
}

export function test_shift_overflow(mutable t: &testing::T) {
    {
        let (v, w, z) = variable_shift_overflow64x8(-64, make_u8(255), 2)
        if v != -32 or w != -128 or z != 0x7fffffffffffffe0 {
            t.common.errorf("got %d %d 0x%x, expected -32 -128 0x7fffffffffffffe0", v, w, z)
        }
    }
    {
        let (v, w, z) = variable_shift_overflow32x8(-64, make_u8(255), 2)
        if v != -32 or w != -128 or z != 0x7fffffe0 {
            t.common.errorf("got %d %d 0x%x, expected -32 -128 0x7fffffe0", v, w, z)
        }
    }
    {
        let (v, w, z) = variable_shift_overflow16x8(-64, make_u8(255), 2)
        if v != -32 or w != -128 or z != 0x7fe0 {
            t.common.errorf("got %d %d 0x%x, expected -32 -128 0x7fe0", v, w, z)
        }
    }
    {
        let (v, w, z) = variable_shift_overflow8x8(-64, make_u8(255), 2)
        if v != -32 or w != -128 or z != 0x60 {
            t.common.errorf("got %d %d 0x%x, expected -32 -128 0x60", v, w, z)
        }
    }
    {
        let (v, w, z) = variable_shift_overflow64x16(-64, make_u16(0xffff), 2)
        if v != -32 or w != -128 or z != 0x7fffffffffffffe0 {
            t.common.errorf("got %d %d 0x%x, expected -32 -128 0x7fffffffffffffe0", v, w, z)
        }
    }
    {
        let (v, w, z) = variable_shift_overflow32x16(-64, make_u16(0xffff), 2)
        if v != -32 or w != -128 or z != 0x7fffffe0 {
            t.common.errorf("got %d %d 0x%x, expected -32 -128 0x7fffffe0,", v, w, z)
        }
    }
    {
        let (v, w, z) = variable_shift_overflow16x16(-64, make_u16(0xffff), 2)
        if v != -32 or w != -128 or z != 0x7fe0 {
            t.common.errorf("got %d %d 0x%x, expected -32 -128 0x7fe0", v, w, z)
        }
    }
    {
        let (v, w, z) = variable_shift_overflow8x16(-64, make_u16(0xffff), 2)
        if v != -32 or w != -128 or z != 0x60 {
            t.common.errorf("got %d %d 0x%x, expected -32 -128 0x60", v, w, z)
        }
    }
}

//go:noinline
function lsh64s(n: int64, k: integer) -> int64 {
    return n << k
}

//go:noinline
function lsh64u(n: uint64, k: integer) -> uint64 {
    return n << k
}

//go:noinline
function lsh32s(n: int32, k: integer) -> int32 {
    return n << k
}

//go:noinline
function lsh32u(n: uint32, k: integer) -> uint32 {
    return n << k
}

//go:noinline
function lsh16s(n: int16, k: integer) -> int16 {
    return n << k
}

//go:noinline
function lsh16u(n: uint16, k: integer) -> uint16 {
    return n << k
}

//go:noinline
function lsh8s(n: int8, k: integer) -> int8 {
    return n << k
}

//go:noinline
function lsh8u(n: uint8, k: integer) -> uint8 {
    return n << k
}

//go:noinline
function rsh64s(n: int64, k: integer) -> int64 {
    return n >> k
}

//go:noinline
function rsh64u(n: uint64, k: integer) -> uint64 {
    return n >> k
}

//go:noinline
function rsh32s(n: int32, k: integer) -> int32 {
    return n >> k
}

//go:noinline
function rsh32u(n: uint32, k: integer) -> uint32 {
    return n >> k
}

//go:noinline
function rsh16s(n: int16, k: integer) -> int16 {
    return n >> k
}

//go:noinline
function rsh16u(n: uint16, k: integer) -> uint16 {
    return n >> k
}

//go:noinline
function rsh8s(n: int8, k: integer) -> int8 {
    return n >> k
}

//go:noinline
function rsh8u(n: uint8, k: integer) -> uint8 {
    return n >> k
}

export function test_over_shift_left(mutable t: &testing::T) {
    for f in [
        reflect::value_of(lsh64s), reflect::value_of(lsh64u), reflect::value_of(lsh32s),
        reflect::value_of(lsh32u), reflect::value_of(lsh16s), reflect::value_of(lsh16u),
        reflect::value_of(lsh8s), reflect::value_of(lsh8u)
    ] {
        let typ = f.type().in(0)
        let one = reflect::value_of(1).convert(typ)
        let zero = reflect::value_of(0).convert(typ).interface()
        {
            let mutable k = 0
            while k < 100 {
                let got = f.call([one, reflect::value_of(k)])[0].interface()
                if k >= (typ.size() * 8) as integer {
                    if got != zero {
                        t.common.errorf("shifted to zero prematurely: %s %d %v", typ, k, got)
                    }
                } else {
                    if got == zero {
                        t.common.errorf("shift doesn't result in zero: %s %d %v", typ, k, got)
                    }
                }
                k += 1
            }
        }
    }
}

export function test_over_shift_right_u(mutable t: &testing::T) {
    for f in [reflect::value_of(rsh64u), reflect::value_of(rsh32u), reflect::value_of(rsh16u), reflect::value_of(rsh8u)] {
        let typ = f.type().in(0)
        let max = reflect::value_of((1 as uint64) << (typ.size() * 8 - 1)).convert(typ)
        let zero = reflect::value_of(0).convert(typ).interface()
        {
            let mutable k = 0
            while k < 100 {
                let got = f.call([max, reflect::value_of(k)])[0].interface()
                if k >= (typ.size() * 8) as integer {
                    if got != zero {
                        t.common.errorf("shifted to zero prematurely: %s %d %v", typ, k, got)
                    }
                } else {
                    if got == zero {
                        t.common.errorf("shift doesn't result in zero: %s %d %v", typ, k, got)
                    }
                }
                k += 1
            }
        }
    }
}

export function test_over_shift_right_s(mutable t: &testing::T) {
    for f in [reflect::value_of(rsh64s), reflect::value_of(rsh32s), reflect::value_of(rsh16s), reflect::value_of(rsh8s)] {
        let typ = f.type().in(0)
        let max_int = reflect::value_of(((1 as int64) << (typ.size() * 8 - 1)) - 1).convert(typ)
        let zero = reflect::value_of(0).convert(typ).interface()
        {
            let mutable k = 0
            while k < 100 {
                let got = f.call([max_int, reflect::value_of(k)])[0].interface()
                if k < ((typ.size() * 8) as integer) - 1 {
                    if got == zero {
                        t.common.errorf("shifted to zero prematurely: %s %d %v", typ, k, got)
                    }
                } else {
                    if got != zero {
                        t.common.errorf("shift doesn't result in zero: %s %d %v", typ, k, got)
                    }
                }
                k += 1
            }
        }
        let min_int = reflect::value_of((1 as int64) << (typ.size() * 8 - 1)).convert(typ)
        let neg_one = reflect::value_of(-1).convert(typ).interface()
        {
            let mutable k = 0
            while k < 100 {
                let got = f.call([min_int, reflect::value_of(k)])[0].interface()
                if k < ((typ.size() * 8) as integer) - 1 {
                    if got == neg_one {
                        t.common.errorf("shifted to negative one prematurely: %s %d %v", typ, k, got)
                    }
                } else {
                    if got != neg_one {
                        t.common.errorf("shift doesn't result in negative one: %s %d %v", typ, k, got)
                    }
                }
                k += 1
            }
        }
    }
}

export function test_neg_shifts(t: &testing::T) {
    {
        let mutable i = 0
        while i < bits::UINT_SIZE {
            let k = -1 << i
            should_panic(function() {
                lsh64s(0, k)
            })
            should_panic(function() {
                lsh64u(0, k)
            })
            should_panic(function() {
                lsh32s(0, k)
            })
            should_panic(function() {
                lsh32u(0, k)
            })
            should_panic(function() {
                lsh16s(0, k)
            })
            should_panic(function() {
                lsh16u(0, k)
            })
            should_panic(function() {
                lsh8s(0, k)
            })
            should_panic(function() {
                lsh8u(0, k)
            })
            should_panic(function() {
                rsh64s(0, k)
            })
            should_panic(function() {
                rsh64u(0, k)
            })
            should_panic(function() {
                rsh32s(0, k)
            })
            should_panic(function() {
                rsh32u(0, k)
            })
            should_panic(function() {
                rsh16s(0, k)
            })
            should_panic(function() {
                rsh16u(0, k)
            })
            should_panic(function() {
                rsh8s(0, k)
            })
            should_panic(function() {
                rsh8u(0, k)
            })
            i += 1
        }
    }
}

function should_panic(f: () -> unit) {
    defer function() {
        if recover() == nil {
            panic("not panicking")
        }
    }()
    f()
}
