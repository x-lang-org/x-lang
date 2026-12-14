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

//go:linkname mem_hash32_aes internal/runtime/maps.memHash32AES
function mem_hash32_aes(k: uint32, h: uintptr) -> uintptr {
    panic("memHash32AES not implemented")
}

//go:linkname mem_hash64_aes internal/runtime/maps.memHash64AES
function mem_hash64_aes(k: uint64, h: uintptr) -> uintptr {
    panic("memHash64AES not implemented")
}

//go:linkname mem_hash_aes internal/runtime/maps.memHashAES
function mem_hash_aes(p: unsafe::Pointer, h: uintptr, s: uintptr) -> uintptr {
    panic("memHashAES not implemented")
}

//go:linkname mem_hash internal/runtime/maps.MemHash
export function mem_hash(p: unsafe::Pointer, h: uintptr, s: uintptr) -> uintptr {
    return mem_hash_fallback(p, h, s)
}

//go:linkname mem_hash32 internal/runtime/maps.MemHash32
export function mem_hash32(k: uint32, h: uintptr) -> uintptr {
    return mem_hash32_fallback(k, h)
}

//go:linkname mem_hash64 internal/runtime/maps.MemHash64
export function mem_hash64(k: uint64, h: uintptr) -> uintptr {
    return mem_hash64_fallback(k, h)
}

//go:linkname str_hash internal/runtime/maps.StrHash
export function str_hash(s: string, h: uintptr) -> uintptr {
    return mem_hash_fallback(unsafe::string_data(s) as unsafe::Pointer, h, s.length() as uintptr)
}
