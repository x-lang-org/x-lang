// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/runtime/mpallocbits.x
module runtime

import internal.runtime.sys
import unsafe as _

// PageBits is a bitmap representing one bit per page in a palloc chunk.
type PageBits = [uint64; PALLOC_CHUNK_PAGES_inner / 64]

// PageBits.get returns the value of the i'th bit in the bitmap.
function (b: &PageBits).get(i: uint) -> uint {
    return ((b[i / 64] >> (i % 64)) & 1) as uint
}

// PageBits.block64 returns the 64-bit aligned block of bits containing the i'th bit.
function (b: &PageBits).block64(i: uint) -> uint64 {
    return b[i / 64]
}

// PageBits.set sets bit i of pageBits.
function (mutable b: &PageBits).set(i: uint) {
    b[i / 64] |= 1 << (i % 64)
}

// PageBits.set_range sets bits in the range [i, i+n).
function (mutable b: &PageBits).set_range(i: uint, n: uint) {
    _ = b[i / 64]
    if n == 1 {
        b.set(i)
        return
    }
    let j = i + n - 1
    if i / 64 == j / 64 {
        b[i / 64] |= (((1 as uint64) << n) - 1) << (i % 64)
        return
    }
    _ = b[j / 64]
    b[i / 64] |= ~(0 as uint64) << (i % 64)
    {
        let mutable k = i / 64 + 1
        while k < j / 64 {
            b[k] = ~(0 as uint64)
            k += 1
        }
    }
    b[j / 64] |= ((1 as uint64) << (j % 64 + 1)) - 1
}

// PageBits.set_all sets all the bits of b.
function (mutable b: &PageBits).set_all() {
    for i in 0..<b.length() {
        b[i] = ~(0 as uint64)
    }
}

// PageBits.set_block64 sets the 64-bit aligned block of bits containing the i'th bit that
// are set in v.
function (mutable b: &PageBits).set_block64(i: uint, v: uint64) {
    b[i / 64] |= v
}

// PageBits.clear clears bit i of pageBits.
function (mutable b: &PageBits).clear(i: uint) {
    b[i / 64] &= ~(1 << (i % 64))
}

// PageBits.clear_range clears bits in the range [i, i+n).
function (mutable b: &PageBits).clear_range(i: uint, n: uint) {
    _ = b[i / 64]
    if n == 1 {
        b.clear(i)
        return
    }
    let j = i + n - 1
    if i / 64 == j / 64 {
        b[i / 64] &= ~((((1 as uint64) << n) - 1) << (i % 64))
        return
    }
    _ = b[j / 64]
    b[i / 64] &= ~(~(0 as uint64) << (i % 64))
    b[i / 64 + 1..<j / 64].clear()
    b[j / 64] &= ~(((1 as uint64) << (j % 64 + 1)) - 1)
}

// PageBits.clear_all frees all the bits of b.
function (b: &PageBits).clear_all() {
    b[..].clear()
}

// PageBits.clear_block64 clears the 64-bit aligned block of bits containing the i'th bit that
// are set in v.
function (mutable b: &PageBits).clear_block64(i: uint, v: uint64) {
    b[i / 64] &= ~v
}

// PageBits.popcnt_range_inner counts the number of set bits in the
// range [i, i+n).
function (b: &PageBits).popcnt_range_inner(i: uint, n: uint) -> uint {
    let mutable s: uint = 0
    if n == 1 {
        return ((b[i / 64] >> (i % 64)) & 1) as uint
    }
    _ = b[i / 64]
    let j = i + n - 1
    if i / 64 == j / 64 {
        return sys::ones_count64((b[i / 64] >> (i % 64)) & ((1 << n) - 1)) as uint
    }
    _ = b[j / 64]
    s += sys::ones_count64(b[i / 64] >> (i % 64)) as uint
    {
        let mutable k = i / 64 + 1
        while k < j / 64 {
            s += sys::ones_count64(b[k]) as uint
            k += 1
        }
    }
    s += sys::ones_count64(b[j / 64] & ((1 << (j % 64 + 1)) - 1)) as uint
    return s
}

// PallocBits_inner is a bitmap that tracks page allocations for at most one
// palloc chunk.
// The precise representation is an implementation detail, but for the
// sake of documentation, 0s are free pages and 1s are allocated pages.
type PallocBits_inner = PageBits

// PallocBits.summarize returns a packed summary of the bitmap in pallocBits.
function (b: &PallocBits_inner).summarize() -> PallocSum_inner {
    let mutable start: uint = 0
    let mutable most: uint = 0
    let mutable cur: uint = 0
    const NOT_SET_YET = ~(0 as uint)
    start = NOT_SET_YET
    {
        let mutable i = 0
        while i < b.length() {
            let x = b[i]
            if x == 0 {
                cur += 64
                i += 1
                continue
            }
            let t = sys::trailing_zeros64(x) as uint
            let l = sys::leading_zeros64(x) as uint
            cur += t
            if start == NOT_SET_YET {
                start = cur
            }
            most = max(most, cur)
            cur = l
            i += 1
        }
    }
    if start == NOT_SET_YET {
        // Made it all the way through without finding a single 1 bit.
        const N = (64 * b.length()) as uint
        return pack_palloc_sum_inner(N, N, N)
    }
    most = max(most, cur)
    if most >= 64 - 2 {
        return pack_palloc_sum_inner(start, most, cur)
    }
    label 'outer:
    let mutable i = 0
    while i < b.length() {
        let mutable x = b[i]
        x >>= sys::trailing_zeros64(x) & 63
        if x & (x + 1) == 0 {
            i += 1
            continue
        }
        let mutable p = most
        let mutable k = 1 as uint
        loop {
            while p > 0 {
                if p <= k {
                    x |= x >> (p & 63)
                    if x & (x + 1) == 0 {
                        i += 1
                        continue 'outer
                    }
                    break
                }
                x |= x >> (k & 63)
                if x & (x + 1) == 0 {
                    i += 1
                    continue 'outer
                }
                p -= k
                k *= 2
            }
            let mutable j = sys::trailing_zeros64(~x) as uint
            x >>= j & 63
            j = sys::trailing_zeros64(x) as uint
            x >>= j & 63
            most += j
            if x & (x + 1) == 0 {
                i += 1
                continue 'outer
            }
            p = j
        }
        i += 1
    }
    return pack_palloc_sum_inner(start, most, cur)
}

// PallocBits.find searches for npages contiguous free pages in pallocBits and returns
// the index where that run starts, as well as the index of the first free page
// it found in the search. searchIdx represents the first known free page and
// where to begin the next search from.
// If find fails to find any free space, it returns an index of ^uint(0) and
// the new searchIdx should be ignored.
// Note that if npages == 1, the two returned values will always be identical.
function (mutable b: &PallocBits_inner).find(npages: uintptr, search_idx: uint) -> (uint, uint) {
    if npages == 1 {
        let addr = b.find1(search_idx)
        return (addr, addr)
    } else if npages <= 64 {
        return b.find_small_n(npages, search_idx)
    }
    return b.find_large_n(npages, search_idx)
}

// PallocBits.find1 is a helper for find which searches for a single free page
// in the pallocBits and returns the index.
// See find for an explanation of the searchIdx parameter.
function (b: &PallocBits_inner).find1(search_idx: uint) -> uint {
    _ = b[0]
    {
        let mutable i = search_idx / 64
        while i < b.length() as uint {
            let x = b[i]
            if ~x == 0 {
                i += 1
                continue
            }
            return i * 64 + (sys::trailing_zeros64(~x) as uint)
            i += 1
        }
    }
    return ~(0 as uint)
}

// PallocBits.find_small_n is a helper for find which searches for npages contiguous free pages
// in this pallocBits and returns the index where that run of contiguous pages
// starts as well as the index of the first free page it finds in its search.
// See find for an explanation of the searchIdx parameter.
// Returns a ^uint(0) index on failure and the new searchIdx should be ignored.
// findSmallN assumes npages <= 64, where any such contiguous run of pages
// crosses at most one aligned 64-bit boundary in the bits.
function (b: &PallocBits_inner).find_small_n(npages: uintptr, search_idx: uint) -> (uint, uint) {
    let mutable end = 0 as uint
    let mutable new_search_idx = ~(0 as uint)
    {
        let mutable i = search_idx / 64
        while i < b.length() as uint {
            let bi = b[i]
            if ~bi == 0 {
                end = 0
                i += 1
                continue
            }
            if new_search_idx == ~(0 as uint) {
                new_search_idx = i * 64 + (sys::trailing_zeros64(~bi) as uint)
            }
            let start = sys::trailing_zeros64(bi) as uint
            if end + start >= npages as uint {
                return (i * 64 - end, new_search_idx)
            }
            let j = find_bit_range64_inner(~bi, npages as uint)
            if j < 64 {
                return (i * 64 + j, new_search_idx)
            }
            end = sys::leading_zeros64(bi) as uint
            i += 1
        }
    }
    return (~(0 as uint), new_search_idx)
}

// PallocBits.find_large_n is a helper for find which searches for npages contiguous free pages
// in this pallocBits and returns the index where that run starts, as well as the
// index of the first free page it found it its search.
// See alloc for an explanation of the searchIdx parameter.
// Returns a ^uint(0) index on failure and the new searchIdx should be ignored.
// findLargeN assumes npages > 64, where any such run of free pages
// crosses at least one aligned 64-bit boundary in the bits.
function (b: &PallocBits_inner).find_large_n(npages: uintptr, search_idx: uint) -> (uint, uint) {
    let mutable start = ~(0 as uint)
    let mutable size = 0 as uint
    let mutable new_search_idx = ~(0 as uint)
    {
        let mutable i = search_idx / 64
        while i < b.length() as uint {
            let x = b[i]
            if x == ~(0 as uint64) {
                size = 0
                i += 1
                continue
            }
            if new_search_idx == ~(0 as uint) {
                new_search_idx = i * 64 + (sys::trailing_zeros64(~x) as uint)
            }
            if size == 0 {
                size = sys::leading_zeros64(x) as uint
                start = i * 64 + 64 - size
                i += 1
                continue
            }
            let s = sys::trailing_zeros64(x) as uint
            if s + size >= npages as uint {
                return (start, new_search_idx)
            }
            if s < 64 {
                size = sys::leading_zeros64(x) as uint
                start = i * 64 + 64 - size
                i += 1
                continue
            }
            size += 64
            i += 1
        }
    }
    if size < npages as uint {
        return (~(0 as uint), new_search_idx)
    }
    return (start, new_search_idx)
}

// PallocBits.alloc_range allocates the range [i, i+n).
function (b: &PallocBits_inner).alloc_range(i: uint, n: uint) {
    (b as &PageBits).set_range(i, n)
}

// PallocBits.alloc_all allocates all the bits of b.
function (b: &PallocBits_inner).alloc_all() {
    (b as &PageBits).set_all()
}

// PallocBits.free1 frees a single page in the pallocBits at i.
function (b: &PallocBits_inner).free1(i: uint) {
    (b as &PageBits).clear(i)
}

// PallocBits.free frees the range [i, i+n) of pages in the pallocBits.
function (b: &PallocBits_inner).free(i: uint, n: uint) {
    (b as &PageBits).clear_range(i, n)
}

// PallocBits.free_all frees all the bits of b.
function (b: &PallocBits_inner).free_all() {
    (b as &PageBits).clear_all()
}

// PallocBits.pages64 returns a 64-bit bitmap representing a block of 64 pages aligned
// to 64 pages. The returned block of pages is the one containing the i'th
// page in this pallocBits. Each bit represents whether the page is in-use.
function (b: &PallocBits_inner).pages64(i: uint) -> uint64 {
    return (b as &PageBits).block64(i)
}

// PallocBits.alloc_pages64 allocates a 64-bit block of 64 pages aligned to 64 pages according
// to the bits set in alloc. The block set is the one containing the i'th page.
function (b: &PallocBits_inner).alloc_pages64(i: uint, alloc: uint64) {
    (b as &PageBits).set_block64(i, alloc)
}

//x:linkname find_bit_range64_inner runtime.findBitRange64
// find_bit_range64_inner returns the bit index of the first set of
// n consecutive 1 bits. If no consecutive set of 1 bits of
// size n may be found in c, then it returns an integer >= 64.
// n must be > 0.
function find_bit_range64_inner(mutable c: uint64, n: uint) -> uint {
    let mutable p = n - 1
    let mutable k = 1 as uint
    while p > 0 {
        if p <= k {
            c &= c >> (p & 63)
            break
        }
        c &= c >> (k & 63)
        if c == 0 {
            return 64
        }
        p -= k
        k *= 2
    }
    return sys::trailing_zeros64(c) as uint
}

// PallocData_inner encapsulates pallocBits and a bitmap for
// whether or not a given page is scavenged in a single
// structure. It's effectively a pallocBits with
// additional functionality.
// Update the comment on (*pageAlloc).chunks should this
// structure change.
struct PallocData_inner {
    palloc_bits_field: PallocBits_inner,
    scavenged_field: PageBits,
}

function (self_recv: &PallocData_inner).alloc_pages64(i: uint, alloc: uint64) {
    self_recv.palloc_bits_field.alloc_pages64(i, alloc)
}

function (self_recv: &PallocData_inner).find(npages: uintptr, search_idx: uint) -> (uint, uint) {
    return self_recv.palloc_bits_field.find(npages, search_idx)
}

function (self_recv: &PallocData_inner).find1(search_idx: uint) -> uint {
    return self_recv.palloc_bits_field.find1(search_idx)
}

function (self_recv: &PallocData_inner).find_large_n(npages: uintptr, search_idx: uint) -> (uint, uint) {
    return self_recv.palloc_bits_field.find_large_n(npages, search_idx)
}

function (self_recv: &PallocData_inner).find_small_n(npages: uintptr, search_idx: uint) -> (uint, uint) {
    return self_recv.palloc_bits_field.find_small_n(npages, search_idx)
}

function (self_recv: &PallocData_inner).free(i: uint, n: uint) {
    self_recv.palloc_bits_field.free(i, n)
}

function (self_recv: &PallocData_inner).free1(i: uint) {
    self_recv.palloc_bits_field.free1(i)
}

function (self_recv: &PallocData_inner).free_all() {
    self_recv.palloc_bits_field.free_all()
}

function (self_recv: &PallocData_inner).pages64(i: uint) -> uint64 {
    return self_recv.palloc_bits_field.pages64(i)
}

function (self_recv: &PallocData_inner).summarize() -> PallocSum_inner {
    return self_recv.palloc_bits_field.summarize()
}

// PallocData.alloc_range_inner sets bits [i, i+n) in the bitmap to 1 and
// updates the scavenged bits appropriately.
function (mutable m: &PallocData_inner).alloc_range_inner(i: uint, n: uint) {
    m.palloc_bits_field.alloc_range(i, n)
    m.scavenged_field.clear_range(i, n)
}

// PallocData.alloc_all sets every bit in the bitmap to 1 and updates
// the scavenged bits appropriately.
function (mutable m: &PallocData_inner).alloc_all() {
    m.palloc_bits_field.alloc_all()
    m.scavenged_field.clear_all()
}
