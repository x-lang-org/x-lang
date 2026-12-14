// run
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file tests the splitting of constants into
// multiple immediates on arm.

// X 0.0.1 — test/armimm.x
module main

import fmt

const C32A = 0x00aa00dd

const C32S = 0x00ffff00

const C64A = 0x00aa00dd55000066

const C64S = 0x00ffff00004fff00

//x:noinline
function add32a(x: uint32) -> uint32 {
    return x + C32A
}

//x:noinline
function add32s(x: uint32) -> uint32 {
    return x + C32S
}

//x:noinline
function sub32a(x: uint32) -> uint32 {
    return x - C32A
}

//x:noinline
function sub32s(x: uint32) -> uint32 {
    return x - C32S
}

//x:noinline
function or32(x: uint32) -> uint32 {
    return x | C32A
}

//x:noinline
function xor32(x: uint32) -> uint32 {
    return x ^ C32A
}

//x:noinline
function subr32a(x: uint32) -> uint32 {
    return C32A - x
}

//x:noinline
function subr32s(x: uint32) -> uint32 {
    return C32S - x
}

//x:noinline
function bic32(x: uint32) -> uint32 {
    return x & ~(C32A as uint32)
}

//x:noinline
function add64a(x: uint64) -> uint64 {
    return x + C64A
}

//x:noinline
function add64s(x: uint64) -> uint64 {
    return x + C64S
}

//x:noinline
function sub64a(x: uint64) -> uint64 {
    return x - C64A
}

//x:noinline
function sub64s(x: uint64) -> uint64 {
    return x - C64S
}

//x:noinline
function or64(x: uint64) -> uint64 {
    return x | C64A
}

//x:noinline
function xor64(x: uint64) -> uint64 {
    return x ^ C64A
}

//x:noinline
function subr64a(x: uint64) -> uint64 {
    return C64A - x
}

//x:noinline
function subr64s(x: uint64) -> uint64 {
    return C64S - x
}

//x:noinline
function bic64(x: uint64) -> uint64 {
    return x & ~(C64A as uint64)
}

function main() {
    test32()
    test64()
}

function test32() {
    let a: uint32 = 0x11111111
    let mutable want: uint32 = 0
    let mutable got: uint32 = 0
    {
        (want, got) = (a + C32A, add32a(a))
        if got != want {
            panic(fmt::sprintf("add32a(%x) = %x, want %x", a, got, want))
        }
    }
    {
        (want, got) = (a + C32S, add32s(a))
        if got != want {
            panic(fmt::sprintf("add32s(%x) = %x, want %x", a, got, want))
        }
    }
    {
        (want, got) = (a - C32A, sub32a(a))
        if got != want {
            panic(fmt::sprintf("sub32a(%x) = %x, want %x", a, got, want))
        }
    }
    {
        (want, got) = (a - C32S, sub32s(a))
        if got != want {
            panic(fmt::sprintf("sub32s(%x) = %x, want %x", a, got, want))
        }
    }
    {
        (want, got) = (a | C32A, or32(a))
        if got != want {
            panic(fmt::sprintf("or32(%x) = %x, want %x", a, got, want))
        }
    }
    {
        (want, got) = (a ^ C32A, xor32(a))
        if got != want {
            panic(fmt::sprintf("xor32(%x) = %x, want %x", a, got, want))
        }
    }
    {
        (want, got) = (C32A - a, subr32a(a))
        if got != want {
            panic(fmt::sprintf("subr32a(%x) = %x, want %x", a, got, want))
        }
    }
    {
        (want, got) = (C32S - a, subr32s(a))
        if got != want {
            panic(fmt::sprintf("subr32s(%x) = %x, want %x", a, got, want))
        }
    }
    {
        (want, got) = (a & ~(C32A as uint32), bic32(a))
        if got != want {
            panic(fmt::sprintf("bic32(%x) = %x, want %x", a, got, want))
        }
    }
}

function test64() {
    let a: uint64 = 0x1111111111111111
    let mutable want: uint64 = 0
    let mutable got: uint64 = 0
    {
        (want, got) = (a + C64A, add64a(a))
        if got != want {
            panic(fmt::sprintf("add64a(%x) = %x, want %x", a, got, want))
        }
    }
    {
        (want, got) = (a + C64S, add64s(a))
        if got != want {
            panic(fmt::sprintf("add64s(%x) = %x, want %x", a, got, want))
        }
    }
    {
        (want, got) = (a - C64A, sub64a(a))
        if got != want {
            panic(fmt::sprintf("sub64a(%x) = %x, want %x", a, got, want))
        }
    }
    {
        (want, got) = (a - C64S, sub64s(a))
        if got != want {
            panic(fmt::sprintf("sub64s(%x) = %x, want %x", a, got, want))
        }
    }
    {
        (want, got) = (a | C64A, or64(a))
        if got != want {
            panic(fmt::sprintf("or64(%x) = %x, want %x", a, got, want))
        }
    }
    {
        (want, got) = (a ^ C64A, xor64(a))
        if got != want {
            panic(fmt::sprintf("xor64(%x) = %x, want %x", a, got, want))
        }
    }
    {
        (want, got) = (C64A - a, subr64a(a))
        if got != want {
            panic(fmt::sprintf("subr64a(%x) = %x, want %x", a, got, want))
        }
    }
    {
        (want, got) = (C64S - a, subr64s(a))
        if got != want {
            panic(fmt::sprintf("subr64s(%x) = %x, want %x", a, got, want))
        }
    }
    {
        (want, got) = (a & ~(C64A as uint64), bic64(a))
        if got != want {
            panic(fmt::sprintf("bic64(%x) = %x, want %x", a, got, want))
        }
    }
}
