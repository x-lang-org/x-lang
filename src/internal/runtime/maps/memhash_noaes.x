// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !(amd64 || arm64 || 386)

// Translated from go1.27.5 src/internal/runtime/maps/memhash_noaes.go
module maps

import unsafe

// AES hashing not implemented for these architectures
const MEM_HASH_AES_IMPLEMENTED = false

const MEM_HASH_USES_VAES = false

function mem_hash32_aes(k: uint32, h: uintptr) -> uintptr {
    panic("memHash32AES not implemented")
}

function mem_hash64_aes(k: uint64, h: uintptr) -> uintptr {
    panic("memHash64AES not implemented")
}

function mem_hash_aes(p: unsafe::Pointer, h: uintptr, s: uintptr) -> uintptr {
    panic("memHashAES not implemented")
}

export function mem_hash(p: unsafe::Pointer, h: uintptr, s: uintptr) -> uintptr {
    return mem_hash_fallback(p, h, s)
}

export function mem_hash32(k: uint32, h: uintptr) -> uintptr {
    return mem_hash32_fallback(k, h)
}

export function mem_hash64(k: uint64, h: uintptr) -> uintptr {
    return mem_hash64_fallback(k, h)
}

export function str_hash(s: string, h: uintptr) -> uintptr {
    return mem_hash_fallback(unsafe::string_data(s) as unsafe::Pointer, h, s.length() as uintptr)
}
