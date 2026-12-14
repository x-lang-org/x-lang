// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build 386 || amd64

// Translated from go1.27.5 src/internal/cpu/datacache_x86.go
module cpu

import unsafe as _

//go:linkname data_cache_sizes internal/cpu.DataCacheSizes
// data_cache_sizes returns the size of each data cache from lowest
// level in the hierarchy to highest.
// Unlike other parts of this package's public API, it is not safe
// to reference early in runtime initialization because it allocates.
// It's intended for testing only.
export function data_cache_sizes() -> [uintptr] {
    let (max_function_information, ebx0, ecx0, edx0) = cpuid(0, 0)
    if max_function_information < 1 {
        return nil
    }
    when {
        ebx0 == 0x756E6547 and ecx0 == 0x6C65746E and edx0 == 0x49656E69 => {
            return get_data_cache_sizes_intel(max_function_information)
        }
        ebx0 == 0x68747541 and ecx0 == 0x444D4163 and edx0 == 0x69746E65 => {
            return get_data_cache_sizes_amd()
        }
    }
    return nil
}

//go:linkname extract_bits internal/cpu.extractBits
function extract_bits(arg: uint32, l: integer, r: integer) -> uint32 {
    if l > r {
        panic("bad bit range")
    }
    return (arg >> l) & ((1 << (r - l + 1)) - 1)
}

//go:linkname get_data_cache_sizes_intel internal/cpu.getDataCacheSizesIntel
function get_data_cache_sizes_intel(max_id: uint32) -> [uintptr] {
    const NO_CACHE = 0
    const DATA_CACHE = 1
    const INSTRUCTION_CACHE = 2
    const UNIFIED_CACHE = 3
    if max_id < 4 {
        return nil
    }
    let mutable caches: [uintptr] = nil
    {
        let mutable i = 0 as uint32
        while i < 0xFFFF {
            let (eax, ebx, ecx, _) = cpuid(4, i)
            let cache_type = eax & 0xF
            if cache_type == 0 {
                break
            }
            if not (cache_type == DATA_CACHE or cache_type == UNIFIED_CACHE) {
                i += 1
                continue
            }
            let level = (eax >> 5) & 0x7
            let line_size = extract_bits(ebx, 0, 11) + 1
            let partitions = extract_bits(ebx, 12, 21) + 1
            let ways = extract_bits(ebx, 22, 31) + 1
            let sets = (ecx as uint64) + 1
            let size = ((ways * partitions * line_size) as uint64) * sets
            caches = caches.appending(size as uintptr)
            if level != caches.length() as uint32 {
                panic("expected levels to be in order and for there to be one data/unified cache per level")
            }
            i += 1
        }
    }
    return caches
}

//go:linkname get_data_cache_sizes_amd internal/cpu.getDataCacheSizesAMD
function get_data_cache_sizes_amd() -> [uintptr] {
    let (max_extended_function_information, _, _, _) = cpuid(0x80000000, 0)
    if max_extended_function_information < 0x80000006 {
        return nil
    }
    let mutable caches: [uintptr] = nil
    let (_, _, ecx5, _) = cpuid(0x80000005, 0)
    let (_, _, ecx6, edx6) = cpuid(0x80000006, 0)
    let l1d_size = (extract_bits(ecx5, 24, 31) << 10) as uintptr
    caches = caches.appending(l1d_size)
    {
        let l2_assoc = extract_bits(ecx6, 12, 15)
        if l2_assoc == 0 {
            return caches
        }
    }
    let l2_size = (extract_bits(ecx6, 16, 31) << 10) as uintptr
    caches = caches.appending(l2_size)
    {
        let l3_assoc = extract_bits(edx6, 12, 15)
        if l3_assoc == 0 {
            return caches
        }
    }
    let l3_size = (extract_bits(edx6, 18, 31) * (512 << 10)) as uintptr
    caches = caches.appending(l3_size)
    return caches
}
