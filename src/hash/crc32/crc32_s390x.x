// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/hash/crc32/crc32_s390x.go
module crc32

import internal.cpu
import unsafe as _

const VX_MIN_LEN = 64

const VX_ALIGN_MASK = 15

//go:linkname has_vx hash/crc32.hasVX
// has_vx reports whether the machine has the z/Architecture
// vector facility installed and enabled.
let has_vx = cpu::s390_x.has_vx

//go:linkname vectorized_castagnoli hash/crc32.vectorizedCastagnoli
// vectorized_castagnoli implements CRC32 using vector instructions.
// It is defined in crc32_s390x.s.
//go:noescape
extern function vectorized_castagnoli(crc: uint32, p: [byte]) -> uint32

//go:linkname vectorized_ieee hash/crc32.vectorizedIEEE
// vectorized_ieee implements CRC32 using vector instructions.
// It is defined in crc32_s390x.s.
//go:noescape
extern function vectorized_ieee(crc: uint32, p: [byte]) -> uint32

//go:linkname arch_available_castagnoli hash/crc32.archAvailableCastagnoli
function arch_available_castagnoli() -> boolean {
    return has_vx
}

//go:linkname arch_castagnoli_table8 hash/crc32.archCastagnoliTable8
let mutable arch_castagnoli_table8: &Slicing8Table

//go:linkname arch_init_castagnoli hash/crc32.archInitCastagnoli
function arch_init_castagnoli() {
    if not has_vx {
        panic("not available")
    }
    arch_castagnoli_table8 = slicing_make_table(CASTAGNOLI)
}

//go:linkname arch_update_castagnoli hash/crc32.archUpdateCastagnoli
// arch_update_castagnoli calculates the checksum of p using
// vectorizedCastagnoli.
function arch_update_castagnoli(mutable crc: uint32, mutable p: [byte]) -> uint32 {
    if not has_vx {
        panic("not available")
    }
    if p.length() >= VX_MIN_LEN {
        let aligned = p.length() & ~VX_ALIGN_MASK
        crc = vectorized_castagnoli(crc, p[..<aligned])
        p = p[aligned..]
    }
    if p.length() == 0 {
        return crc
    }
    return slicing_update(crc, arch_castagnoli_table8, p)
}

//go:linkname arch_available_ieee hash/crc32.archAvailableIEEE
function arch_available_ieee() -> boolean {
    return has_vx
}

//go:linkname arch_ieee_table8 hash/crc32.archIeeeTable8
let mutable arch_ieee_table8: &Slicing8Table

//go:linkname arch_init_ieee hash/crc32.archInitIEEE
function arch_init_ieee() {
    if not has_vx {
        panic("not available")
    }
    arch_ieee_table8 = slicing_make_table(IEEE)
}

//go:linkname arch_update_ieee hash/crc32.archUpdateIEEE
// arch_update_ieee calculates the checksum of p using vectorizedIEEE.
function arch_update_ieee(mutable crc: uint32, mutable p: [byte]) -> uint32 {
    if not has_vx {
        panic("not available")
    }
    if p.length() >= VX_MIN_LEN {
        let aligned = p.length() & ~VX_ALIGN_MASK
        crc = vectorized_ieee(crc, p[..<aligned])
        p = p[aligned..]
    }
    if p.length() == 0 {
        return crc
    }
    return slicing_update(crc, arch_ieee_table8, p)
}
