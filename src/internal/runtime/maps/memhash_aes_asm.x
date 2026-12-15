// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build (amd64 && !goexperiment.simd) || arm64 || 386

// X 0.0.3 — src/internal/runtime/maps/memhash_aes_asm.x
module maps

import unsafe

const MEM_HASH_USES_VAES = false

//x:linkname mem_hash_aes internal/runtime/maps.memHashAES
// stabs for assembly implementations
//x:noescape
extern function mem_hash_aes(p: unsafe::Pointer, h: uintptr, s: uintptr) -> uintptr

//x:linkname mem_hash32_aes internal/runtime/maps.memHash32AES
//x:noescape
extern function mem_hash32_aes(k: uint32, h: uintptr) -> uintptr

//x:linkname mem_hash64_aes internal/runtime/maps.memHash64AES
//x:noescape
extern function mem_hash64_aes(k: uint64, h: uintptr) -> uintptr
