// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (amd64 && !goexperiment.simd) || arm64 || 386

// Translated from go1.27.5 src/internal/runtime/maps/memhash_aes_asm.go
module maps

import unsafe

const MEM_HASH_USES_VAES = false

// stabs for assembly implementations
//go:noescape
extern function mem_hash_aes(p: unsafe::Pointer, h: uintptr, s: uintptr) -> uintptr

//go:noescape
extern function mem_hash32_aes(k: uint32, h: uintptr) -> uintptr

//go:noescape
extern function mem_hash64_aes(k: uint64, h: uintptr) -> uintptr
