// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/bytealg/bytealg.go
module bytealg

import internal.cpu
import unsafe

const OFFSET_PPC64_HAS_POWER9 = unsafe::offsetof(cpu::ppc64.is_power9)

const OFFSET_RISCV64_HAS_V = unsafe::offsetof(cpu::riscv64.has_v)

const OFFSET_LOONG64_HAS_LSX = unsafe::offsetof(cpu::loong64.has_lsx)

const OFFSET_LOONG64_HAS_LASX = unsafe::offsetof(cpu::loong64.has_lasx)

const OFFSET_S390X_HAS_VX = unsafe::offsetof(cpu::s390_x.has_vx)

const OFFSET_X86_HAS_SSE42 = unsafe::offsetof(cpu::x86.has_sse42)

const OFFSET_X86_HAS_AVX2 = unsafe::offsetof(cpu::x86.has_avx2)

const OFFSET_X86_HAS_POPCNT = unsafe::offsetof(cpu::x86.has_popcnt)

//go:linkname max_len internal/bytealg.MaxLen
// max_len is the maximum length of the string to be searched for (argument b) in Index.
// If MaxLen is not 0, make sure MaxLen >= 4.
export let mutable max_len: integer

// PRIME_RK is the prime base used in Rabin-Karp algorithm.
const PRIME_RK = 16777619

// hash_str returns the hash and the appropriate multiplicative
// factor for use in Rabin-Karp algorithm.
function hash_str<T: string | [byte]>(sep: T) -> (uint32, uint32) {
    let mutable hash = 0 as uint32
    {
        let mutable i = 0
        while i < sep.length() {
            hash = hash * PRIME_RK + (sep[i] as uint32)
            i += 1
        }
    }
    let mutable pow: uint32 = 1
    let mutable sq: uint32 = PRIME_RK
    {
        let mutable i = sep.length()
        while i > 0 {
            if i & 1 != 0 {
                pow *= sq
            }
            sq *= sq
            i >>= 1
        }
    }
    return (hash, pow)
}

// hash_str_rev returns the hash of the reverse of sep and the
// appropriate multiplicative factor for use in Rabin-Karp algorithm.
function hash_str_rev<T: string | [byte]>(sep: T) -> (uint32, uint32) {
    let mutable hash = 0 as uint32
    {
        let mutable i = sep.length() - 1
        while i >= 0 {
            hash = hash * PRIME_RK + (sep[i] as uint32)
            i -= 1
        }
    }
    let mutable pow: uint32 = 1
    let mutable sq: uint32 = PRIME_RK
    {
        let mutable i = sep.length()
        while i > 0 {
            if i & 1 != 0 {
                pow *= sq
            }
            sq *= sq
            i >>= 1
        }
    }
    return (hash, pow)
}

// index_rabin_karp uses the Rabin-Karp search algorithm to return the index of the
// first occurrence of sep in s, or -1 if not present.
export function index_rabin_karp<T: string | [byte]>(s: T, sep: T) -> integer {
    let (hashss, pow) = hash_str(sep)
    let n = sep.length()
    let mutable h: uint32 = 0
    {
        let mutable i = 0
        while i < n {
            h = h * PRIME_RK + (s[i] as uint32)
            i += 1
        }
    }
    if h == hashss and s[..<n] as string == sep as string {
        return 0
    }
    {
        let mutable i = n
        while i < s.length() {
            h *= PRIME_RK
            h += s[i] as uint32
            h -= pow * (s[i - n] as uint32)
            i += 1
            if h == hashss and s[i - n..<i] as string == sep as string {
                return i - n
            }
        }
    }
    return -1
}

// last_index_rabin_karp uses the Rabin-Karp search algorithm to return the last index of the
// occurrence of sep in s, or -1 if not present.
export function last_index_rabin_karp<T: string | [byte]>(s: T, sep: T) -> integer {
    let (hashss, pow) = hash_str_rev(sep)
    let n = sep.length()
    let last = s.length() - n
    let mutable h: uint32 = 0
    {
        let mutable i = s.length() - 1
        while i >= last {
            h = h * PRIME_RK + (s[i] as uint32)
            i -= 1
        }
    }
    if h == hashss and s[last..] as string == sep as string {
        return last
    }
    {
        let mutable i = last - 1
        while i >= 0 {
            h *= PRIME_RK
            h += s[i] as uint32
            h -= pow * (s[i + n] as uint32)
            if h == hashss and s[i..<i + n] as string == sep as string {
                return i
            }
            i -= 1
        }
    }
    return -1
}

//go:linkname make_no_zero internal/bytealg.MakeNoZero
// make_no_zero makes a slice of length n and capacity of at least n Bytes
// without zeroing the bytes (including the bytes between len and cap).
// It is the caller's responsibility to ensure uninitialized bytes
// do not leak to the end user.
export extern function make_no_zero(n: integer) -> [byte]
