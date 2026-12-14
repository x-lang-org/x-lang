// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Hashing algorithm inspired by
// wyhash: https://github.com/wangyi-fudan/wyhash
//go:build amd64 || arm64 || loong64 || mips64 || mips64le || ppc64 || ppc64le || riscv64 || s390x

// Translated from go1.27.5 src/internal/runtime/maps/runtime_hash64.go
module maps

import math.bits
import unsafe

const M5 = 0x1d8e4e27c47d124f

//go:linkname mem_hash_fallback internal/runtime/maps.memHashFallback
function mem_hash_fallback(mutable p: unsafe::Pointer, mutable seed: uintptr, s: uintptr) -> uintptr {
    let mutable a: uintptr = 0
    let mutable b: uintptr = 0
    seed ^= hashkey[0]
    when {
        s == 0 => {
            return seed
        }
        s < 4 => {
            a = (*(p as &byte)) as uintptr
            a |= ((*(add(p, s >> 1) as &byte)) as uintptr) << 8
            a |= ((*(add(p, s - 1) as &byte)) as uintptr) << 16
        }
        s == 4 => {
            a = r4(p)
            b = a
        }
        s < 8 => {
            a = r4(p)
            b = r4(add(p, s - 4))
        }
        s == 8 => {
            a = r8(p)
            b = a
        }
        s <= 16 => {
            a = r8(p)
            b = r8(add(p, s - 8))
        }
        _ => {
            let mutable l = s
            if l > 48 {
                let mutable seed1 = seed
                let mutable seed2 = seed
                while l > 48 {
                    seed = mix(r8(p) ^ hashkey[1], r8(add(p, 8)) ^ seed)
                    seed1 = mix(r8(add(p, 16)) ^ hashkey[2], r8(add(p, 24)) ^ seed1)
                    seed2 = mix(r8(add(p, 32)) ^ hashkey[3], r8(add(p, 40)) ^ seed2)
                    p = add(p, 48)
                    l -= 48
                }
                seed ^= seed1 ^ seed2
            }
            while l > 16 {
                seed = mix(r8(p) ^ hashkey[1], r8(add(p, 8)) ^ seed)
                p = add(p, 16)
                l -= 16
            }
            a = r8(add(p, l - 16))
            b = r8(add(p, l - 8))
        }
    }
    return mix(M5 ^ s, mix(a ^ hashkey[1], b ^ seed))
}

//go:linkname mem_hash32_fallback internal/runtime/maps.memHash32Fallback
function mem_hash32_fallback(k: uint32, seed: uintptr) -> uintptr {
    let a = k as uintptr
    return mix(M5 ^ 4, mix(a ^ hashkey[1], a ^ seed ^ hashkey[0]))
}

//go:linkname mem_hash64_fallback internal/runtime/maps.memHash64Fallback
function mem_hash64_fallback(k: uint64, seed: uintptr) -> uintptr {
    let a = k as uintptr
    return mix(M5 ^ 8, mix(a ^ hashkey[1], a ^ seed ^ hashkey[0]))
}

function mix(a: uintptr, b: uintptr) -> uintptr {
    let (hi, lo) = bits::mul64(a as uint64, b as uint64)
    return (hi ^ lo) as uintptr
}

function r4(p: unsafe::Pointer) -> uintptr {
    return read_unaligned32(p) as uintptr
}

function r8(p: unsafe::Pointer) -> uintptr {
    return read_unaligned64(p) as uintptr
}
