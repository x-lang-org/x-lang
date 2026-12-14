// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/mpagecache.go
module runtime

import internal.runtime.sys
import unsafe

const PAGE_CACHE_PAGES = 8 * unsafe::sizeof(PageCache {}.cache)

// PageCache represents a per-p cache of pages the allocator can
// allocate from without a lock. More specifically, it represents
// a pageCachePages*pageSize chunk of memory with 0 or more free
// pages in it.
struct PageCache {
    base: uintptr,
    cache: uint64,
    scav: uint64,
}

// PageCache.empty reports whether the page cache has no free pages.
function (c: &PageCache).empty() -> boolean {
    return c.cache == 0
}

// PageCache.alloc allocates npages from the page cache and is the main entry
// point for allocation.
// Returns a base address and the amount of scavenged memory in the
// allocated region in bytes.
// Returns a base address of zero on failure, in which case the
// amount of scavenged memory should be ignored.
function (mutable c: &PageCache).alloc(npages: uintptr) -> (uintptr, uintptr) {
    if c.cache == 0 {
        return (0, 0)
    }
    if npages == 1 {
        let i = sys::trailing_zeros64(c.cache) as uintptr
        let scav = (c.scav >> i) & 1
        c.cache &= ~(1 << i)
        c.scav &= ~(1 << i)
        return (c.base + i * PAGE_SIZE_inner, (scav as uintptr) * PAGE_SIZE_inner)
    }
    return c.alloc_n(npages)
}

// PageCache.alloc_n is a helper which attempts to allocate npages worth of pages
// from the cache. It represents the general case for allocating from
// the page cache.
// Returns a base address and the amount of scavenged memory in the
// allocated region in bytes.
function (mutable c: &PageCache).alloc_n(npages: uintptr) -> (uintptr, uintptr) {
    let i = find_bit_range64(c.cache, npages as uint)
    if i >= 64 {
        return (0, 0)
    }
    let mask = (((1 as uint64) << npages) - 1) << i
    let scav = sys::ones_count64(c.scav & mask)
    c.cache &= ~mask
    c.scav &= ~mask
    return (c.base + ((i * PAGE_SIZE_inner) as uintptr), (scav as uintptr) * PAGE_SIZE_inner)
}

// PageCache.flush empties out unallocated free pages in the given cache
// into s. Then, it clears the cache, such that empty returns
// true.
// p.mheapLock must be held.
// Must run on the system stack because p.mheapLock must be held.
//go:systemstack
function (mutable c: &PageCache).flush(mutable p: &PageAlloc) {
    assert_lock_held(p.mheap_lock)
    if c.empty() {
        return
    }
    let ci = chunk_index(c.base)
    let pi = chunk_page_index(c.base)
    {
        let mutable i = 0 as uint
        while i < 64 {
            if c.cache & (1 << i) != 0 {
                p.chunk_of(ci).palloc_bits.free1(pi + i)
                p.scav.index.free(ci, pi + i, 1)
            }
            if c.scav & (1 << i) != 0 {
                p.chunk_of(ci).scavenged.set_range(pi + i, 1)
            }
            i += 1
        }
    }
    {
        let b = OffAddr { a: c.base }
        if b.less_than(p.search_addr) {
            p.search_addr = b
        }
    }
    p.update(c.base, PAGE_CACHE_PAGES, false, false)
    *c = PageCache {}
}

// PageAlloc.alloc_to_cache acquires a pageCachePages-aligned chunk of free pages which
// may not be contiguous, and returns a pageCache structure which owns the
// chunk.
// p.mheapLock must be held.
// Must run on the system stack because p.mheapLock must be held.
//go:systemstack
function (mutable p: &PageAlloc).alloc_to_cache() -> PageCache {
    assert_lock_held(p.mheap_lock)
    if chunk_index(p.search_addr.addr()) >= p.end {
        return PageCache {}
    }
    let mutable c = PageCache {}
    let mutable ci = chunk_index(p.search_addr.addr())
    let mutable chunk: &PallocData = nil
    if p.summary[p.summary.length() - 1][ci] != 0 {
        chunk = p.chunk_of(ci)
        let (j, _) = chunk.palloc_bits.find(1, chunk_page_index(p.search_addr.addr()))
        if j == ~(0 as uint) {
            throw("bad summary data")
        }
        c = PageCache { base: chunk_base(ci) + align_down(j as uintptr, 64) * PAGE_SIZE_inner, cache: ~chunk.palloc_bits.pages64(j), scav: chunk.scavenged.block64(j) }
    } else {
        let (addr, _) = p.find(1)
        if addr == 0 {
            p.search_addr = max_search_addr()
            return PageCache {}
        }
        ci = chunk_index(addr)
        chunk = p.chunk_of(ci)
        c = PageCache { base: align_down(addr, 64 * PAGE_SIZE_inner), cache: ~chunk.palloc_bits.pages64(chunk_page_index(addr)), scav: chunk.scavenged.block64(chunk_page_index(addr)) }
    }
    let cpi = chunk_page_index(c.base)
    chunk.palloc_bits.alloc_pages64(cpi, c.cache)
    chunk.scavenged.clear_block64(cpi, c.cache & c.scav)
    p.update(c.base, PAGE_CACHE_PAGES, false, true)
    p.scav.index.alloc(ci, sys::ones_count64(c.cache) as uint)
    p.search_addr = OffAddr { a: c.base + PAGE_SIZE_inner * (PAGE_CACHE_PAGES - 1) }
    return c
}
