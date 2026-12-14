// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/hash/crc32/crc32_ppc64le.go
module crc32

import unsafe

const VEC_MIN_LEN = 16

const VEC_ALIGN_MASK = 15

const CRC_IEEE = 1

const CRC_CAST = 2

//go:noescape
extern function ppc64_slicing_update_by8(crc: uint32, table8: &Slicing8Table, p: [byte]) -> uint32

// this function requires the buffer to be 16 byte aligned and > 16 bytes long.
//go:noescape
extern function vector_crc32(crc: uint32, poly: uint32, p: [byte]) -> uint32

let mutable arch_castagnoli_table8: &Slicing8Table = nil

function arch_init_castagnoli() {
    arch_castagnoli_table8 = slicing_make_table(CASTAGNOLI)
}

function arch_update_castagnoli(mutable crc: uint32, mutable p: [byte]) -> uint32 {
    if p.length() >= 4 * VEC_MIN_LEN {
        if ((&p[0]) as unsafe::Pointer as uintptr as uint64) & (VEC_ALIGN_MASK as uint64) != 0 {
            let align = ((&p[0]) as unsafe::Pointer as uintptr as uint64) & (VEC_ALIGN_MASK as uint64)
            let newlen = VEC_MIN_LEN - align
            crc = ppc64_slicing_update_by8(crc, arch_castagnoli_table8, p[..<newlen])
            p = p[newlen..]
        }
        let aligned = p.length() & ~VEC_ALIGN_MASK
        crc = vector_crc32(crc, CRC_CAST, p[..<aligned])
        p = p[aligned..]
    }
    if p.length() == 0 {
        return crc
    }
    return ppc64_slicing_update_by8(crc, arch_castagnoli_table8, p)
}

function arch_available_ieee() -> boolean {
    return true
}

function arch_available_castagnoli() -> boolean {
    return true
}

let mutable arch_ieee_table8: &Slicing8Table = nil

function arch_init_ieee() {
    arch_ieee_table8 = slicing_make_table(IEEE)
}

// arch_update_ieee calculates the checksum of p using vectorizedIEEE.
function arch_update_ieee(mutable crc: uint32, mutable p: [byte]) -> uint32 {
    if p.length() >= 4 * VEC_MIN_LEN {
        if ((&p[0]) as unsafe::Pointer as uintptr as uint64) & (VEC_ALIGN_MASK as uint64) != 0 {
            let align = ((&p[0]) as unsafe::Pointer as uintptr as uint64) & (VEC_ALIGN_MASK as uint64)
            let newlen = VEC_MIN_LEN - align
            crc = ppc64_slicing_update_by8(crc, arch_ieee_table8, p[..<newlen])
            p = p[newlen..]
        }
        let aligned = p.length() & ~VEC_ALIGN_MASK
        crc = vector_crc32(crc, CRC_IEEE, p[..<aligned])
        p = p[aligned..]
    }
    if p.length() == 0 {
        return crc
    }
    return ppc64_slicing_update_by8(crc, arch_ieee_table8, p)
}
