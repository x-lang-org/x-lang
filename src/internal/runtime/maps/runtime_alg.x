// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/runtime/maps/runtime_alg.go
module maps

import internal.byteorder
import internal.cpu
import internal.goarch
import unsafe

//go:linkname use_aeshash internal/runtime/maps.UseAeshash
// runtime variable to check if the processor we're running on
// actually supports the instructions used by the AES-based
// hash implementation.
export let mutable use_aeshash: boolean

const HASH_RANDOM_BYTES = goarch::PTR_SIZE / 4 * 64

// used to seed the hash function
let mutable aeskeysched: [byte; HASH_RANDOM_BYTES]

// used in hash{32,64}.go to seed the hash function
let mutable hashkey: [uintptr; 4]

//go:linkname alg_init internal/runtime/maps.AlgInit
export function alg_init() {
    for i in 0..<hashkey.length() {
        hashkey[i] = bootstrap_rand() as uintptr
    }
    if (goarch::GOARCH == "386" or goarch::GOARCH == "amd64") and cpu::x86.has_aes and cpu::x86.has_ssse3 and cpu::x86.has_sse41 {
        if not check_masks_and_shifts_alignment() {
            fatal("maps: global variables for AES hashing are not properly aligned!")
        }
        init_alg_aes()
        if MEM_HASH_USES_VAES {
            use_aeshash = cpu::x86.has_avx
        }
        return
    }
    if goarch::GOARCH == "arm64" and cpu::arm64.has_aes {
        init_alg_aes()
        return
    }
}

//go:linkname init_alg_aes internal/runtime/maps.initAlgAES
function init_alg_aes() {
    use_aeshash = true
    let mutable key = (&aeskeysched) as unsafe::Pointer as &[uint64; HASH_RANDOM_BYTES / 8]
    for i in 0..<key.length() {
        key[i] = bootstrap_rand()
    }
}

//go:nosplit
function add(p: unsafe::Pointer, x: uintptr) -> unsafe::Pointer {
    return ((p as uintptr) + x) as unsafe::Pointer
}

//go:linkname read_unaligned32 internal/runtime/maps.readUnaligned32
// Note: These routines perform the read with a native endianness.
function read_unaligned32(p: unsafe::Pointer) -> uint32 {
    let q = p as &[byte; 4]
    if goarch::BIG_ENDIAN {
        return byteorder::be_uint32(q[..])
    }
    return byteorder::le_uint32(q[..])
}

//go:linkname read_unaligned64 internal/runtime/maps.readUnaligned64
function read_unaligned64(p: unsafe::Pointer) -> uint64 {
    let q = p as &[byte; 8]
    if goarch::BIG_ENDIAN {
        return byteorder::be_uint64(q[..])
    }
    return byteorder::le_uint64(q[..])
}
