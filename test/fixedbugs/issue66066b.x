// run
// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue66066b.x
module main

//x:noinline
function f32(_: int32, _: int32, _: int32, _: int32, _: int32, _: int32, _: int32, _: int32, _: int32, _: int32, _: int32, _: int32, _: int32, _: int32, _: int32, _: int32, x: int32) -> uint64 {
    return x as uint32 as uint64
}

//x:noinline
function f16(_: int16, _: int16, _: int16, _: int16, _: int16, _: int16, _: int16, _: int16, _: int16, _: int16, _: int16, _: int16, _: int16, _: int16, _: int16, _: int16, x: int16) -> uint64 {
    return x as uint16 as uint64
}

//x:noinline
function f8(_: int8, _: int8, _: int8, _: int8, _: int8, _: int8, _: int8, _: int8, _: int8, _: int8, _: int8, _: int8, _: int8, _: int8, _: int8, _: int8, x: int8) -> uint64 {
    return x as uint8 as uint64
}

//x:noinline
function g32(_: uint32, _: uint32, _: uint32, _: uint32, _: uint32, _: uint32, _: uint32, _: uint32, _: uint32, _: uint32, _: uint32, _: uint32, _: uint32, _: uint32, _: uint32, _: uint32, x: uint32) -> int64 {
    return x as int32 as int64
}

//x:noinline
function g16(_: uint16, _: uint16, _: uint16, _: uint16, _: uint16, _: uint16, _: uint16, _: uint16, _: uint16, _: uint16, _: uint16, _: uint16, _: uint16, _: uint16, _: uint16, _: uint16, x: uint16) -> int64 {
    return x as int16 as int64
}

//x:noinline
function g8(_: uint8, _: uint8, _: uint8, _: uint8, _: uint8, _: uint8, _: uint8, _: uint8, _: uint8, _: uint8, _: uint8, _: uint8, _: uint8, _: uint8, _: uint8, _: uint8, x: uint8) -> int64 {
    return x as int8 as int64
}

function main() {
    {
        let got = f32(0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, -1)
        if got != 0xffffffff {
            println("bad f32", got)
        }
    }
    {
        let got = f16(0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, -1)
        if got != 0xffff {
            println("bad f16", got)
        }
    }
    {
        let got = f8(0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, -1)
        if got != 0xff {
            println("bad f8", got)
        }
    }
    {
        let got = g32(0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0xffffffff)
        if got != -1 {
            println("bad g32", got)
        }
    }
    {
        let got = g16(0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0xffff)
        if got != -1 {
            println("bad g16", got)
        }
    }
    {
        let got = g8(0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0xff)
        if got != -1 {
            println("bad g8", got)
        }
    }
}
