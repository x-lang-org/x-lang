// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build amd64 && goexperiment.simd

// Translated from go1.27.5 src/internal/runtime/maps/memhash_aes_simd.go
module maps

import simd.archsimd
import unsafe

const MEM_HASH_USES_VAES = true

//go:linkname mem_hash32_aes internal/runtime/maps.memHash32AES
function mem_hash32_aes(k: uint32, seed: uintptr) -> uintptr {
    let mutable state = archsimd::Uint64x2 {}
    state = state.set_elem(0, seed as uint64).set_elem(1, k as uint64)
    let hash = state.as_uint8x16().aes_encrypt_one_round(archsimd::load_uint32x4_array((&aeskeysched[0]) as unsafe::Pointer as &[uint32; 4])).aes_encrypt_one_round(archsimd::load_uint32x4_array((&aeskeysched[16]) as unsafe::Pointer as &[uint32; 4])).aes_encrypt_one_round(archsimd::load_uint32x4_array((&aeskeysched[32]) as unsafe::Pointer as &[uint32; 4])).as_uint64x2().get_elem(0)
    return hash as uintptr
}

//go:linkname mem_hash64_aes internal/runtime/maps.memHash64AES
function mem_hash64_aes(k: uint64, seed: uintptr) -> uintptr {
    let mutable state = archsimd::Uint64x2 {}
    state = state.set_elem(0, seed as uint64).set_elem(1, k)
    let hash = state.as_uint8x16().aes_encrypt_one_round(archsimd::load_uint32x4_array((&aeskeysched[0]) as unsafe::Pointer as &[uint32; 4])).aes_encrypt_one_round(archsimd::load_uint32x4_array((&aeskeysched[16]) as unsafe::Pointer as &[uint32; 4])).aes_encrypt_one_round(archsimd::load_uint32x4_array((&aeskeysched[32]) as unsafe::Pointer as &[uint32; 4])).as_uint64x2().get_elem(0)
    return hash as uintptr
}

//go:linkname mem_hash_aes internal/runtime/maps.memHashAES
// TODO: memHashAES is quite large.
// So there is no point in rewriting it using simd intrinsics, since it won't be inlinable.
// Maybe in future we can do it for better maitanability.
//go:noescape
extern function mem_hash_aes(p: unsafe::Pointer, h: uintptr, s: uintptr) -> uintptr
