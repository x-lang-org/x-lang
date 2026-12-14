// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// AMD64-specific hardware-assisted CRC32 algorithms. See crc32.go for a
// description of the interface that each architecture-specific file
// implements.

// Translated from go1.27.5 src/hash/crc32/crc32_amd64.go
module crc32

import internal.cpu
import unsafe

// Offset into internal/cpu records for use in assembly.
const OFFSET_X86_HAS_AVX512_VPCLMULQDQL = unsafe::offsetof(cpu::x86.has_avx512_vpclmulqdq)

//go:linkname castagnoli_sse42 hash/crc32.castagnoliSSE42
// castagnoli_sse42 is defined in crc32_amd64.s and uses the SSE 4.2 CRC32
// instruction.
//go:noescape
extern function castagnoli_sse42(crc: uint32, p: [byte]) -> uint32

//go:linkname castagnoli_sse42_triple hash/crc32.castagnoliSSE42Triple
// castagnoli_sse42_triple is defined in crc32_amd64.s and uses the SSE 4.2 CRC32
// instruction.
//go:noescape
extern function castagnoli_sse42_triple(crc_a: uint32, crc_b: uint32, crc_c: uint32, a: [byte], b: [byte], c: [byte], rounds: uint32) -> (uint32, uint32, uint32)

//go:linkname ieee_clmul hash/crc32.ieeeCLMUL
// ieee_clmul is defined in crc_amd64.s and uses the PCLMULQDQ
// instruction as well as SSE 4.1.
//go:noescape
extern function ieee_clmul(crc: uint32, p: [byte]) -> uint32

const CASTAGNOLI_K1 = 168

const CASTAGNOLI_K2 = 1344

type Sse42Table = [Table; 4]

//go:linkname castagnoli_sse42_table_k1 hash/crc32.castagnoliSSE42TableK1
let mutable castagnoli_sse42_table_k1: &Sse42Table

//go:linkname castagnoli_sse42_table_k2 hash/crc32.castagnoliSSE42TableK2
let mutable castagnoli_sse42_table_k2: &Sse42Table

//go:linkname arch_available_castagnoli hash/crc32.archAvailableCastagnoli
function arch_available_castagnoli() -> boolean {
    return cpu::x86.has_sse42
}

//go:linkname arch_init_castagnoli hash/crc32.archInitCastagnoli
function arch_init_castagnoli() {
    if not cpu::x86.has_sse42 {
        panic("arch-specific Castagnoli not available")
    }
    castagnoli_sse42_table_k1 = &Sse42Table::zero()
    castagnoli_sse42_table_k2 = &Sse42Table::zero()
    let tmp: [byte; CASTAGNOLI_K2] = ([byte; 1344])::zero()
    {
        let mutable b = 0
        while b < 4 {
            {
                let mutable i = 0
                while i < 256 {
                    let val = (i as uint32) << ((b * 8) as uint32)
                    castagnoli_sse42_table_k1[b][i] = castagnoli_sse42(val, tmp[..<CASTAGNOLI_K1])
                    castagnoli_sse42_table_k2[b][i] = castagnoli_sse42(val, tmp[..])
                    i += 1
                }
            }
            b += 1
        }
    }
}

//go:linkname castagnoli_shift hash/crc32.castagnoliShift
// castagnoli_shift computes the CRC32-C of K1 or K2 zeroes (depending on the
// table given) with the given initial crc value. This corresponds to
// CRC(crc, O) in the description in updateCastagnoli.
function castagnoli_shift(table: &Sse42Table, crc: uint32) -> uint32 {
    return table[3][crc >> 24] ^ table[2][(crc >> 16) & 0xFF] ^ table[1][(crc >> 8) & 0xFF] ^ table[0][crc & 0xFF]
}

//go:linkname arch_update_castagnoli hash/crc32.archUpdateCastagnoli
function arch_update_castagnoli(mutable crc: uint32, mutable p: [byte]) -> uint32 {
    if not cpu::x86.has_sse42 {
        panic("not available")
    }
    crc = ~crc
    if p.length() >= CASTAGNOLI_K1 * 3 {
        let mutable delta = (((&p[0]) as unsafe::Pointer as uintptr) & 7) as integer
        if delta != 0 {
            delta = 8 - delta
            crc = castagnoli_sse42(crc, p[..<delta])
            p = p[delta..]
        }
    }
    while p.length() >= CASTAGNOLI_K2 * 3 {
        let (crc_a, crc_b, crc_c) = castagnoli_sse42_triple(crc, 0, 0, p, p[CASTAGNOLI_K2..], p[CASTAGNOLI_K2 * 2..], CASTAGNOLI_K2 / 24)
        let crc_ab = castagnoli_shift(castagnoli_sse42_table_k2, crc_a) ^ crc_b
        crc = castagnoli_shift(castagnoli_sse42_table_k2, crc_ab) ^ crc_c
        p = p[CASTAGNOLI_K2 * 3..]
    }
    while p.length() >= CASTAGNOLI_K1 * 3 {
        let (crc_a, crc_b, crc_c) = castagnoli_sse42_triple(crc, 0, 0, p, p[CASTAGNOLI_K1..], p[CASTAGNOLI_K1 * 2..], CASTAGNOLI_K1 / 24)
        let crc_ab = castagnoli_shift(castagnoli_sse42_table_k1, crc_a) ^ crc_b
        crc = castagnoli_shift(castagnoli_sse42_table_k1, crc_ab) ^ crc_c
        p = p[CASTAGNOLI_K1 * 3..]
    }
    crc = castagnoli_sse42(crc, p)
    return ~crc
}

//go:linkname arch_available_ieee hash/crc32.archAvailableIEEE
function arch_available_ieee() -> boolean {
    return cpu::x86.has_pclmulqdq and cpu::x86.has_sse41
}

//go:linkname arch_ieee_table8 hash/crc32.archIeeeTable8
let mutable arch_ieee_table8: &Slicing8Table

//go:linkname arch_init_ieee hash/crc32.archInitIEEE
function arch_init_ieee() {
    if not cpu::x86.has_pclmulqdq or not cpu::x86.has_sse41 {
        panic("not available")
    }
    arch_ieee_table8 = slicing_make_table(IEEE)
}

//go:linkname arch_update_ieee hash/crc32.archUpdateIEEE
function arch_update_ieee(mutable crc: uint32, mutable p: [byte]) -> uint32 {
    if not cpu::x86.has_pclmulqdq or not cpu::x86.has_sse41 {
        panic("not available")
    }
    if p.length() >= 64 {
        let left = p.length() & 15
        let do = p.length() - left
        crc = ~ieee_clmul(~crc, p[..<do])
        p = p[do..]
    }
    if p.length() == 0 {
        return crc
    }
    return slicing_update(crc, arch_ieee_table8, p)
}
