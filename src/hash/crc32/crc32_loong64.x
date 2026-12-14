// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// LoongArch64-specific hardware-assisted CRC32 algorithms. See crc32.go for a
// description of the interface that each architecture-specific file
// implements.

// Translated from go1.27.5 src/hash/crc32/crc32_loong64.go
module crc32

import internal.cpu
import unsafe as _

//go:linkname castagnoli_update hash/crc32.castagnoliUpdate
extern function castagnoli_update(crc: uint32, p: [byte]) -> uint32

//go:linkname ieee_update hash/crc32.ieeeUpdate
extern function ieee_update(crc: uint32, p: [byte]) -> uint32

//go:linkname arch_available_castagnoli hash/crc32.archAvailableCastagnoli
function arch_available_castagnoli() -> boolean {
    return cpu::loong64.has_crc32
}

//go:linkname arch_init_castagnoli hash/crc32.archInitCastagnoli
function arch_init_castagnoli() {
    if not cpu::loong64.has_crc32 {
        panic("arch-specific crc32 instruction for Castagnoli not available")
    }
}

//go:linkname arch_update_castagnoli hash/crc32.archUpdateCastagnoli
function arch_update_castagnoli(crc: uint32, p: [byte]) -> uint32 {
    if not cpu::loong64.has_crc32 {
        panic("arch-specific crc32 instruction for Castagnoli not available")
    }
    return ~castagnoli_update(~crc, p)
}

//go:linkname arch_available_ieee hash/crc32.archAvailableIEEE
function arch_available_ieee() -> boolean {
    return cpu::loong64.has_crc32
}

//go:linkname arch_init_ieee hash/crc32.archInitIEEE
function arch_init_ieee() {
    if not cpu::loong64.has_crc32 {
        panic("arch-specific crc32 instruction for IEEE not available")
    }
}

//go:linkname arch_update_ieee hash/crc32.archUpdateIEEE
function arch_update_ieee(crc: uint32, p: [byte]) -> uint32 {
    if not cpu::loong64.has_crc32 {
        panic("arch-specific crc32 instruction for IEEE not available")
    }
    return ~ieee_update(~crc, p)
}
