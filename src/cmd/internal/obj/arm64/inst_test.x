// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/obj/arm64/inst_test.go
module arm64

import math.bits
import testing
import cmd.internal.obj
import unsafe as _

//go:linkname decode_logical_imm_arr_encoding cmd/internal/obj/arm64.decodeLogicalImmArrEncoding
// decode_logical_imm_arr_encoding is translated from DecodeBitMasks in ARM64
// ASL. It implements the decoding logic of imm13 defined by ARM64 specification.
function decode_logical_imm_arr_encoding(imm13: uint32, arr: uint32) -> (uint64, boolean) {
    let n = (imm13 >> 12) & 1
    let immr = (imm13 >> 6) & 0x3F
    let imms = imm13 & 0x3F
    let not_imms = ~imms & 0x3F
    let combined = (n << 6) | not_imms
    if combined <= 1 {
        return (0, false)
    }
    let len_val = bits::len32(combined as uint32) - 1
    let esize = (1 << len_val) as uint64
    let levels = ((1 << len_val) - 1) as uint32
    if imms & levels == levels {
        return (0, false)
    }
    let s = (imms & levels) as uint64
    let mutable r = (immr & levels) as uint64
    let welem = ((1 as uint64) << (s + 1)) - 1
    let mutable rotated = welem
    let mutable mask = ((1 as uint64) << esize) - 1
    if r > 0 {
        r %= esize
        rotated = ((welem >> r) | (welem << (esize - r))) & mask
    }
    let mutable wmask = 0 as uint64
    {
        let mutable i = 0 as uint64
        while i < 64 {
            wmask |= rotated << i
            i += esize
        }
    }
    let mutable m: uint64 = 0
    when arr is {
        ARNG_B => {
            m = 8
        }
        ARNG_H => {
            m = 16
        }
        ARNG_S => {
            m = 32
        }
        ARNG_D => {
            m = 64
        }
        _ => {
            return (0, false)
        }
    }
    mask = ((1 as uint64) << m) - 1
    return (wmask & mask, true)
}

//go:linkname fuzz_logical_imm_arr_encoding cmd/internal/obj/arm64.FuzzLogicalImmArrEncoding
export function fuzz_logical_imm_arr_encoding(mutable f: &testing::F) {
    f.add(0x55 as uint64, ARNG_B as uint32)
    f.add(0xAA as uint64, ARNG_B as uint32)
    f.add(0x0F as uint64, ARNG_B as uint32)
    f.add(0x0101 as uint64, ARNG_H as uint32)
    f.add(0x00FF as uint64, ARNG_H as uint32)
    f.add(0x0000FFFF as uint64, ARNG_S as uint32)
    f.add(0x55555555 as uint64, ARNG_S as uint32)
    f.add(0x0000FFFF as uint64, ARNG_D as uint32)
    f.add(0x0101010101010101 as uint64, ARNG_D as uint32)
    f.fuzz(function(mutable t: &testing::T, v: uint64, arr: uint32) {
        if arr != ARNG_B and arr != ARNG_H and arr != ARNG_S and arr != ARNG_D {
            return
        }
        let adjacent_addr = &obj::Addr { type: obj::TYPE_REG, reg: (REG_ZARNG as int16) + 0 + ((arr as int16) << 5) }
        let (encoded, mutable ok) = encode_logical_imm_arr_encoding(v, adjacent_addr)
        if not ok {
            return
        }
        let imm13 = encoded >> 5
        let mutable decoded: uint64 = 0
        (decoded, ok) = decode_logical_imm_arr_encoding(imm13, arr)
        if not ok {
            t.errorf("Failed to decode imm13=0x%x arr=%d", imm13, arr)
            return
        }
        let mutable mask: uint64 = 0
        when arr is {
            ARNG_B => {
                mask = 0xFF
            }
            ARNG_H => {
                mask = 0xFFFF
            }
            ARNG_S => {
                mask = 0xFFFFFFFF
            }
            ARNG_D => {
                mask = 0xFFFFFFFFFFFFFFFF
            }
        }
        let expected = v & mask
        if decoded != expected {
            t.errorf("Fuzz roundtrip failed for v=0x%x arr=%d. Expected 0x%x, got 0x%x (imm13=0x%x)", v, arr, expected, decoded, imm13)
        }
    })
}
