// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/cpu/cpu_arm64.go
module cpu

import unsafe as _

// CACHE_LINE_PAD_SIZE is used to prevent false sharing of cache lines.
// We choose 128 because Apple Silicon, a.k.a. M1, has 128-byte cache line size.
// It doesn't cost much and is much more future-proof.
export const CACHE_LINE_PAD_SIZE = 128

function doinit() {
    options = [
        Option { name: "aes", feature: &arm64.has_aes },
        Option { name: "pmull", feature: &arm64.has_pmull },
        Option { name: "sha1", feature: &arm64.has_sha1 },
        Option { name: "sha2", feature: &arm64.has_sha2 },
        Option { name: "sha512", feature: &arm64.has_sha512 },
        Option { name: "sha3", feature: &arm64.has_sha3 },
        Option { name: "crc32", feature: &arm64.has_crc32 },
        Option { name: "atomics", feature: &arm64.has_atomics },
        Option { name: "cpuid", feature: &arm64.has_cpuid },
        Option { name: "isNeoverse", feature: &arm64.is_neoverse }
    ]
    os_init()
}

extern function getisar0() -> uint64

extern function getisar1() -> uint64

extern function getpfr0() -> uint64

//go:linkname get_midr internal/cpu.getMIDR
extern function get_midr() -> uint64

//go:linkname extract_bits internal/cpu.extractBits
function extract_bits(data: uint64, start: uint, end: uint) -> uint {
    return ((data >> start) as uint) & ((1 << (end - start + 1)) - 1)
}

//go:linkname parse_arm64_system_registers internal/cpu.parseARM64SystemRegisters
function parse_arm64_system_registers(isar0: uint64, isa1: uint64, pfr0: uint64) {
    when extract_bits(isar0, 4, 7) is {
        1 => {
            arm64.has_aes = true
        }
        2 => {
            arm64.has_aes = true
            arm64.has_pmull = true
        }
    }
    when extract_bits(isar0, 8, 11) is {
        1 => {
            arm64.has_sha1 = true
        }
    }
    when extract_bits(isar0, 12, 15) is {
        1 => {
            arm64.has_sha2 = true
        }
        2 => {
            arm64.has_sha2 = true
            arm64.has_sha512 = true
        }
    }
    when extract_bits(isar0, 16, 19) is {
        1 => {
            arm64.has_crc32 = true
        }
    }
    when extract_bits(isar0, 20, 23) is {
        2 => {
            arm64.has_atomics = true
        }
    }
    when extract_bits(isar0, 32, 35) is {
        1 => {
            arm64.has_sha3 = true
        }
    }
    when extract_bits(isa1, 36, 39) is {
        1 => {
            arm64.has_sb = true
        }
    }
    when extract_bits(pfr0, 48, 51) is {
        1 => {
            arm64.has_dit = true
        }
    }
}
