// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/runtime/mpagecache.x
module runtime

import internal.runtime.sys
import unsafe

const PAGE_CACHE_PAGES_inner = 8 * unsafe::sizeof(PageCache_inner {}.cache_field)

// PageCache_inner represents a per-p cache of pages the allocator can
// allocate from without a lock. More specifically, it represents
// a pageCachePages*pageSize chunk of memory with 0 or more free
// pages in it.
struct PageCache_inner {
    base_field: uintptr,
    cache_field: uint64,
    scav_field: uint64,
}

// PageCache.empty_inner reports whether the page cache has no free pages.
function (c: &PageCache_inner).empty_inner() -> boolean {
    return c.cache_field == 0
}

// PageCache.alloc_inner allocates npages from the page cache and is the main entry
// point for allocation.
// Returns a base address and the amount of scavenged memory in the
// allocated region in bytes.
// Returns a base address of zero on failure, in which case the
// amount of scavenged memory should be ignored.
function (mutable c: &PageCache_inner).alloc_inner(npages: uintptr) -> (uintptr, uintptr) {
    if c.cache_field == 0 {
        return (0, 0)
    }
    if npages == 1 {
        let i = sys::trailing_zeros64(c.cache_field) as uintptr
        let scav = (c.scav_field >> i) & 1
        c.cache_field &= ~(1 << i)
        c.scav_field &= ~(1 << i)
        return (c.base_field + i * PAGE_SIZE_inner_2, (scav as uintptr) * PAGE_SIZE_inner_2)
    }
    return c.alloc_n(npages)
}

// PageCache.alloc_n is a helper which attempts to allocate npages worth of pages
// from the cache. It represents the general case for allocating from
// the page cache.
// Returns a base address and the amount of scavenged memory in the
// allocated region in bytes.
function (mutable c: &PageCache_inner).alloc_n(npages: uintptr) -> (uintptr, uintptr) {
    let i = find_bit_range64_inner(c.cache_field, npages as uint)
    if i >= 64 {
        return (0, 0)
    }
    let mask = (((1 as uint64) << npages) - 1) << i
    let scav = sys::ones_count64(c.scav_field & mask)
    c.cache_field &= ~mask
    c.scav_field &= ~mask
    return (c.base_field + ((i * PAGE_SIZE_inner_2) as uintptr), (scav as uintptr) * PAGE_SIZE_inner_2)
}

// PageCache.flush_inner empties out unallocated free pages in the given cache
// into s. Then, it clears the cache, such that empty returns
// true.
// p.mheapLock must be held.
// Must run on the system stack because p.mheapLock must be held.
//x:systemstack
function (mutable c: &PageCache_inner).flush_inner(mutable p: &PageAlloc_inner) {
    assert_lock_held(p.mheap_lock)
    if c.empty_inner() {
        return
    }
    let ci = chunk_index(c.base_field)
    let pi = chunk_page_index(c.base_field)
    {
        let mutable i = 0 as uint
        while i < 64 {
            if c.cache_field & (1 << i) != 0 {
                p.chunk_of(ci).palloc_bits_field.free1(pi + i)
                p.scav.index.free(ci, pi + i, 1)
            }
            if c.scav_field & (1 << i) != 0 {
                p.chunk_of(ci).scavenged_field.set_range(pi + i, 1)
            }
            i += 1
        }
    }
    {
        let b = OffAddr { a: c.base_field }
        if b.less_than(p.search_addr) {
            p.search_addr = b
        }
    }
    p.update(c.base_field, PAGE_CACHE_PAGES_inner, false, false)
    *c = PageCache_inner {}
}

// PageAlloc.alloc_to_cache_inner acquires a pageCachePages-aligned chunk of free pages which
// may not be contiguous, and returns a pageCache structure which owns the
// chunk.
// p.mheapLock must be held.
// Must run on the system stack because p.mheapLock must be held.
//x:systemstack
function (mutable p: &PageAlloc_inner).alloc_to_cache_inner() -> PageCache_inner {
    assert_lock_held(p.mheap_lock)
    if chunk_index(p.search_addr.addr()) >= p.end {
        return PageCache_inner {}
    }
    let mutable c = PageCache_inner {}
    let mutable ci = chunk_index(p.search_addr.addr())
    let mutable chunk: &PallocData_inner = nil
    if p.summary[p.summary.length() - 1][ci] != 0 {
        chunk = p.chunk_of(ci)
        let (j, _) = chunk.palloc_bits_field.find(1, chunk_page_index(p.search_addr.addr()))
        if j == ~(0 as uint) {
            throw("bad summary data")
        }
        c = PageCache_inner { base_field: chunk_base(ci) + align_down(j as uintptr, 64) * PAGE_SIZE_inner_2, cache_field: ~chunk.palloc_bits_field.pages64(j), scav_field: chunk.scavenged_field.block64(j) }
    } else {
        let (addr, _) = p.find(1)
        if addr == 0 {
            p.search_addr = max_search_addr()
            return PageCache_inner {}
        }
        ci = chunk_index(addr)
        chunk = p.chunk_of(ci)
        c = PageCache_inner { base_field: align_down(addr, 64 * PAGE_SIZE_inner_2), cache_field: ~chunk.palloc_bits_field.pages64(chunk_page_index(addr)), scav_field: chunk.scavenged_field.block64(chunk_page_index(addr)) }
    }
    let cpi = chunk_page_index(c.base_field)
    chunk.palloc_bits_field.alloc_pages64(cpi, c.cache_field)
    chunk.scavenged_field.clear_block64(cpi, c.cache_field & c.scav_field)
    p.update(c.base_field, PAGE_CACHE_PAGES_inner, false, true)
    p.scav.index.alloc(ci, sys::ones_count64(c.cache_field) as uint)
    p.search_addr = OffAddr { a: c.base_field + PAGE_SIZE_inner_2 * (PAGE_CACHE_PAGES_inner - 1) }
    return c
}
