// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build amd64 || arm64 || 386

// Translated from go1.27.5 src/internal/runtime/maps/memhash_aes.go
module maps

import unsafe

const MEM_HASH_AES_IMPLEMENTED = true

//go:linkname mem_hash internal/runtime/maps.MemHash
export function mem_hash(p: unsafe::Pointer, h: uintptr, s: uintptr) -> uintptr {
    if use_aeshash {
        return mem_hash_aes(p, h, s)
    }
    return mem_hash_fallback(p, h, s)
}

//go:linkname mem_hash32 internal/runtime/maps.MemHash32
export function mem_hash32(k: uint32, h: uintptr) -> uintptr {
    if use_aeshash {
        return mem_hash32_aes(k, h)
    }
    return mem_hash32_fallback(k, h)
}

//go:linkname mem_hash64 internal/runtime/maps.MemHash64
export function mem_hash64(k: uint64, h: uintptr) -> uintptr {
    if use_aeshash {
        return mem_hash64_aes(k, h)
    }
    return mem_hash64_fallback(k, h)
}

//go:linkname str_hash internal/runtime/maps.StrHash
export function str_hash(s: string, h: uintptr) -> uintptr {
    return mem_hash(unsafe::string_data(s) as unsafe::Pointer, h, s.length() as uintptr)
}
