// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// ARM64-specific hardware-assisted CRC32 algorithms. See crc32.go for a
// description of the interface that each architecture-specific file
// implements.

// Translated from go1.27.5 src/hash/crc32/crc32_arm64.go
module crc32

import internal.cpu

extern function castagnoli_update(crc: uint32, p: [byte]) -> uint32

extern function ieee_update(crc: uint32, p: [byte]) -> uint32

function arch_available_castagnoli() -> boolean {
    return cpu::arm64.has_crc32
}

function arch_init_castagnoli() {
    if not cpu::arm64.has_crc32 {
        panic("arch-specific crc32 instruction for Castagnoli not available")
    }
}

function arch_update_castagnoli(crc: uint32, p: [byte]) -> uint32 {
    if not cpu::arm64.has_crc32 {
        panic("arch-specific crc32 instruction for Castagnoli not available")
    }
    return ~castagnoli_update(~crc, p)
}

function arch_available_ieee() -> boolean {
    return cpu::arm64.has_crc32
}

function arch_init_ieee() {
    if not cpu::arm64.has_crc32 {
        panic("arch-specific crc32 instruction for IEEE not available")
    }
}

function arch_update_ieee(crc: uint32, p: [byte]) -> uint32 {
    if not cpu::arm64.has_crc32 {
        panic("arch-specific crc32 instruction for IEEE not available")
    }
    return ~ieee_update(~crc, p)
}
