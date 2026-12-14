// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Hashing algorithm inspired by
// wyhash: https://github.com/wangyi-fudan/wyhash/blob/ceb019b530e2c1c14d70b79bfa2bc49de7d95bc1/Modern%20Non-Cryptographic%20Hash%20Function%20and%20Pseudorandom%20Number%20Generator.pdf
//go:build 386 || arm || mips || mipsle || wasm || (gccgo && (ppc || s390))

// Translated from go1.27.5 src/internal/runtime/maps/runtime_hash32.go
module maps

import unsafe

//go:linkname mem_hash32_fallback internal/runtime/maps.memHash32Fallback
function mem_hash32_fallback(k: uint32, seed: uintptr) -> uintptr {
    let (mutable a, mutable b) = mix32(seed as uint32, (4 ^ hashkey[0]) as uint32)
    a ^= k
    b ^= k
    (a, b) = mix32(a, b)
    (a, b) = mix32(a, b)
    return (a ^ b) as uintptr
}

//go:linkname mem_hash64_fallback internal/runtime/maps.memHash64Fallback
function mem_hash64_fallback(k: uint64, seed: uintptr) -> uintptr {
    let (mutable a, mutable b) = mix32(seed as uint32, (8 ^ hashkey[0]) as uint32)
    a ^= k as uint32
    b ^= (k >> 32) as uint32
    (a, b) = mix32(a, b)
    (a, b) = mix32(a, b)
    return (a ^ b) as uintptr
}

//go:linkname mem_hash_fallback internal/runtime/maps.memHashFallback
function mem_hash_fallback(mutable p: unsafe::Pointer, seed: uintptr, mutable s: uintptr) -> uintptr {
    let (mutable a, mutable b) = mix32(seed as uint32, (s ^ hashkey[0]) as uint32)
    if s == 0 {
        return (a ^ b) as uintptr
    }
    while s > 8 {
        a ^= read_unaligned32(p)
        b ^= read_unaligned32(add(p, 4))
        (a, b) = mix32(a, b)
        p = add(p, 8)
        s -= 8
    }
    if s >= 4 {
        a ^= read_unaligned32(p)
        b ^= read_unaligned32(add(p, s - 4))
    } else {
        let mutable t = (*(p as &byte)) as uint32
        t |= ((*(add(p, s >> 1) as &byte)) as uint32) << 8
        t |= ((*(add(p, s - 1) as &byte)) as uint32) << 16
        b ^= t
    }
    (a, b) = mix32(a, b)
    (a, b) = mix32(a, b)
    return (a ^ b) as uintptr
}

function mix32(a: uint32, b: uint32) -> (uint32, uint32) {
    let c = ((a ^ (hashkey[1] as uint32)) as uint64) * ((b ^ (hashkey[2] as uint32)) as uint64)
    return (c as uint32, (c >> 32) as uint32)
}
