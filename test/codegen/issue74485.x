// asmcheck
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/issue74485.x
module codegen

function div_uint64(b: uint64) -> uint64 {
    return b / 9223372036854775808
}

function div_uint32(b: uint32) -> uint32 {
    return b / 2147483648
}

function div_uint16(b: uint16) -> uint16 {
    return b / 32768
}

function div_uint8(b: uint8) -> uint8 {
    return b / 128
}

function mod_uint64(b: uint64) -> uint64 {
    return b % 9223372036854775808
}

function mod_uint32(b: uint32) -> uint32 {
    return b % 2147483648
}

function mod_uint16(b: uint16) -> uint16 {
    return b % 32768
}

function mod_uint8(b: uint8) -> uint8 {
    return b % 128
}
