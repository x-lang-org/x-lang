// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Page allocator.
//
// The page allocator manages mapped pages (defined by pageSize, NOT
// physPageSize) for allocation and re-use. It is embedded into mheap.
//
// Pages are managed using a bitmap that is sharded into chunks.
// In the bitmap, 1 means in-use, and 0 means free. The bitmap spans the
// process's address space. Chunks are managed in a sparse-array-style structure
// similar to mheap.arenas, since the bitmap may be large on some systems.
//
// The bitmap is efficiently searched by using a radix tree in combination
// with fast bit-wise intrinsics. Allocation is performed using an address-ordered
// first-fit approach.
//
// Each entry in the radix tree is a summary that describes three properties of
// a particular region of the address space: the number of contiguous free pages
// at the start and end of the region it represents, and the maximum number of
// contiguous free pages found anywhere in that region.
//
// Each level of the radix tree is stored as one contiguous array, which represents
// a different granularity of subdivision of the processes' address space. Thus, this
// radix tree is actually implicit in these large arrays, as opposed to having explicit
// dynamically-allocated pointer-based node structures. Naturally, these arrays may be
// quite large for system with large address spaces, so in these cases they are mapped
// into memory as needed. The leaf summaries of the tree correspond to a bitmap chunk.
//
// The root level (referred to as L0 and index 0 in pageAlloc.summary) has each
// summary represent the largest section of address space (16 GiB on 64-bit systems),
// with each subsequent level representing successively smaller subsections until we
// reach the finest granularity at the leaves, a chunk.
//
// More specifically, each summary in each level (except for leaf summaries)
// represents some number of entries in the following level. For example, each
// summary in the root level may represent a 16 GiB region of address space,
// and in the next level there could be 8 corresponding entries which represent 2
// GiB subsections of that 16 GiB region, each of which could correspond to 8
// entries in the next level which each represent 256 MiB regions, and so on.
//
// Thus, this design only scales to heaps so large, but can always be extended to
// larger heaps by simply adding levels to the radix tree, which mostly costs
// additional virtual address space. The choice of managing large arrays also means
// that a large amount of virtual address space may be reserved by the runtime.

// X 0.0.3 — src/runtime/mpagealloc.x
module runtime

import internal.goarch
import internal.runtime.atomic
import internal.runtime.gc as gc_pkg
import unsafe

// The size of a bitmap chunk, i.e. the amount of bits (that is, pages) to consider
// in the bitmap at once. It is 4MB on most platforms, except on Wasm it is 512KB.
// We use a smaller chuck size on Wasm for the same reason as the smaller arena
// size (see heapArenaBytes).
const PALLOC_CHUNK_PAGES_inner = 1 << LOG_PALLOC_CHUNK_PAGES

const PALLOC_CHUNK_BYTES = PALLOC_CHUNK_PAGES_inner * PAGE_SIZE_inner_2

const LOG_PALLOC_CHUNK_PAGES = 9 * (1 - goarch::IS_WASM) + 6 * goarch::IS_WASM

const LOG_PALLOC_CHUNK_BYTES = LOG_PALLOC_CHUNK_PAGES + gc_pkg::PAGE_SHIFT

// The number of radix bits for each level.
// The value of 3 is chosen such that the block of summaries we need to scan at
// each level fits in 64 bytes (2^3 summaries * 8 bytes per summary), which is
// close to the L1 cache line width on many systems. Also, a value of 3 fits 4 tree
// levels perfectly into the 21-bit pallocBits summary field at the root level.
// The following equation explains how each of the constants relate:
// summaryL0Bits + (summaryLevels-1)*summaryLevelBits + logPallocChunkBytes = heapAddrBits
// summaryLevels is an architecture-dependent value defined in mpagealloc_*.go.
const SUMMARY_LEVEL_BITS = 3

const SUMMARY_L0_BITS = HEAP_ADDR_BITS - LOG_PALLOC_CHUNK_BYTES - (SUMMARY_LEVELS - 1) * SUMMARY_LEVEL_BITS

// PALLOC_CHUNKS_L2_BITS is the number of bits of the chunk index number
// covered by the second level of the chunks map.
// See (*pageAlloc).chunks for more details. Update the documentation
// there should this change.
const PALLOC_CHUNKS_L2_BITS = HEAP_ADDR_BITS - LOG_PALLOC_CHUNK_BYTES - PALLOC_CHUNKS_L1_BITS

const PALLOC_CHUNKS_L1_SHIFT = PALLOC_CHUNKS_L2_BITS

const VMA_NAME_PAGE_ALLOC_INDEX = "page alloc index"

//x:linkname max_search_addr runtime.maxSearchAddr
// max_search_addr returns the maximum searchAddr value, which indicates
// that the heap has no free space.
// This function exists just to make it clear that this is the maximum address
// for the page allocator's search space. See maxOffAddr for details.
// It's a function (rather than a variable) because it needs to be
// usable before package runtime's dynamic initialization is complete.
// See #51913 for details.
function max_search_addr() -> OffAddr {
    return max_off_addr
}

// Global chunk index.
// Represents an index into the leaf level of the radix tree.
// Similar to arenaIndex, except instead of arenas, it divides the address
// space into chunks.
type ChunkIdx_inner = uint

//x:linkname chunk_index runtime.chunkIndex
// chunk_index returns the global index of the palloc chunk containing the
// pointer p.
function chunk_index(p: uintptr) -> ChunkIdx_inner {
    return ((p - ARENA_BASE_OFFSET) / PALLOC_CHUNK_BYTES) as ChunkIdx_inner
}

//x:linkname chunk_base runtime.chunkBase
// chunk_base returns the base address of the palloc chunk at index ci.
function chunk_base(ci: ChunkIdx_inner) -> uintptr {
    return (ci as uintptr) * PALLOC_CHUNK_BYTES + ARENA_BASE_OFFSET
}

//x:linkname chunk_page_index runtime.chunkPageIndex
// chunk_page_index computes the index of the page that contains p,
// relative to the chunk which contains p.
function chunk_page_index(p: uintptr) -> uint {
    return (p % PALLOC_CHUNK_BYTES / PAGE_SIZE_inner_2) as uint
}

// ChunkIdx.l1 returns the index into the first level of (*pageAlloc).chunks.
function (i: ChunkIdx_inner).l1() -> uint {
    if PALLOC_CHUNKS_L1_BITS == 0 {
        return 0
    } else {
        return (i as uint) >> PALLOC_CHUNKS_L1_SHIFT
    }
}

// ChunkIdx.l2 returns the index into the second level of (*pageAlloc).chunks.
function (i: ChunkIdx_inner).l2() -> uint {
    if PALLOC_CHUNKS_L1_BITS == 0 {
        return i as uint
    } else {
        return (i as uint) & ((1 << PALLOC_CHUNKS_L2_BITS) - 1)
    }
}

//x:linkname off_addr_to_level_index runtime.offAddrToLevelIndex
// off_addr_to_level_index converts an address in the offset address space
// to the index into summary[level] containing addr.
function off_addr_to_level_index(level: integer, addr: OffAddr) -> integer {
    return ((addr.a - ARENA_BASE_OFFSET) >> level_shift[level]) as integer
}

//x:linkname level_index_to_off_addr runtime.levelIndexToOffAddr
// level_index_to_off_addr converts an index into summary[level] into
// the corresponding address in the offset address space.
function level_index_to_off_addr(level: integer, idx: integer) -> OffAddr {
    return OffAddr { a: ((idx as uintptr) << level_shift[level]) + ARENA_BASE_OFFSET }
}

//x:linkname addrs_to_summary_range runtime.addrsToSummaryRange
// addrs_to_summary_range converts base and limit pointers into a range
// of entries for the given summary level.
// The returned range is inclusive on the lower bound and exclusive on
// the upper bound.
function addrs_to_summary_range(level: integer, base: uintptr, limit: uintptr) -> (integer, integer) {
    let mutable lo: integer = 0
    let mutable hi: integer = 0
    lo = ((base - ARENA_BASE_OFFSET) >> level_shift[level]) as integer
    hi = (((limit - 1 - ARENA_BASE_OFFSET) >> level_shift[level]) as integer) + 1
    return (lo, hi)
}

//x:linkname block_align_summary_range runtime.blockAlignSummaryRange
// block_align_summary_range aligns indices into the given level to that
// level's block width (1 << levelBits[level]). It assumes lo is inclusive
// and hi is exclusive, and so aligns them down and up respectively.
function block_align_summary_range(level: integer, lo: integer, hi: integer) -> (integer, integer) {
    let e = (1 as uintptr) << level_bits[level]
    return (align_down(lo as uintptr, e) as integer, align_up_inner(hi as uintptr, e) as integer)
}

struct PageAlloc_inner {
    summary: [[PallocSum_inner]; SUMMARY_LEVELS],
    chunks: [&[PallocData_inner; 1 << PALLOC_CHUNKS_L2_BITS]; 1 << PALLOC_CHUNKS_L1_BITS],
    search_addr: OffAddr,
    start: ChunkIdx_inner,
    end: ChunkIdx_inner,
    in_use_field: AddrRanges_inner,
    scav: struct { index: ScavengeIndex_inner, released_bg: atomic::Uintptr, released_eager: atomic::Uintptr },
    mheap_lock: &Mutex_inner,
    sys_stat: &SysMemStat,
    summary_mapped_ready: uintptr,
    chunk_huge_pages: boolean,
    test: boolean,
}

function (mutable p: &PageAlloc_inner).init(mheap_lock: &Mutex_inner, sys_stat: &SysMemStat, test: boolean) {
    if level_log_pages[0] > LOG_MAX_PACKED_VALUE {
        print("runtime: root level max pages = ", 1 << level_log_pages[0], "\n")
        print("runtime: summary max pages = ", MAX_PACKED_VALUE, "\n")
        throw("root level max pages doesn't fit in summary")
    }
    p.sys_stat = sys_stat
    p.in_use_field.init(sys_stat)
    p.sys_init(test)
    p.search_addr = max_search_addr()
    p.mheap_lock = mheap_lock
    p.summary_mapped_ready += p.scav.index.init(test, sys_stat)
    p.test = test
}

// PageAlloc.try_chunk_of returns the bitmap data for the given chunk.
// Returns nil if the chunk data has not been mapped.
function (p: &PageAlloc_inner).try_chunk_of(ci: ChunkIdx_inner) -> &PallocData_inner {
    let mutable l2 = p.chunks[ci.l1()]
    if l2 == nil {
        return nil
    }
    return &l2[ci.l2()]
}

// PageAlloc.chunk_of returns the chunk at the given chunk index.
// The chunk index must be valid or this method may throw.
function (mutable p: &PageAlloc_inner).chunk_of(ci: ChunkIdx_inner) -> &PallocData_inner {
    return &p.chunks[ci.l1()][ci.l2()]
}

// PageAlloc.grow sets up the metadata for the address range [base, base+size).
// It may allocate metadata, in which case *p.sysStat will be updated.
// p.mheapLock must be held.
function (mutable p: &PageAlloc_inner).grow(mutable base: uintptr, size: uintptr) {
    assert_lock_held(p.mheap_lock)
    let limit = align_up_inner(base + size, PALLOC_CHUNK_BYTES)
    base = align_down(base, PALLOC_CHUNK_BYTES)
    p.sys_grow(base, limit)
    p.summary_mapped_ready += p.scav.index.grow(base, limit, p.sys_stat)
    let first_growth = p.start == 0
    let start = chunk_index(base)
    let end = chunk_index(limit)
    if first_growth or start < p.start {
        p.start = start
    }
    if end > p.end {
        p.end = end
    }
    p.in_use_field.add(make_addr_range_inner(base, limit))
    {
        let b = OffAddr { a: base }
        if b.less_than(p.search_addr) {
            p.search_addr = b
        }
    }
    {
        let mutable c = chunk_index(base)
        while c < chunk_index(limit) {
            if p.chunks[c.l1()] == nil {
                // Create the necessary l2 entry.
                const L2_SIZE = unsafe::sizeof(*p.chunks[0])
                let r = sys_alloc(L2_SIZE, p.sys_stat, VMA_NAME_PAGE_ALLOC_INDEX)
                if r == nil {
                    throw("pageAlloc: out of memory")
                }
                if not p.test {
                    if p.chunk_huge_pages {
                        sys_huge_page(r, L2_SIZE)
                    } else {
                        sys_no_huge_page(r, L2_SIZE)
                    }
                }
                *((&p.chunks[c.l1()]) as unsafe::Pointer as &uintptr) = r as uintptr
            }
            p.chunk_of(c).scavenged_field.set_range(0, PALLOC_CHUNK_PAGES_inner)
            c += 1
        }
    }
    p.update(base, size / PAGE_SIZE_inner_2, true, false)
}

// PageAlloc.enable_chunk_huge_pages enables huge pages for the chunk bitmap mappings (disabled by default).
// This function is idempotent.
// A note on latency: for sufficiently small heaps (<10s of GiB) this function will take constant
// time, but may take time proportional to the size of the mapped heap beyond that.
// The heap lock must not be held over this operation, since it will briefly acquire
// the heap lock.
// Must be called on the system stack because it acquires the heap lock.
//x:systemstack
function (mutable p: &PageAlloc_inner).enable_chunk_huge_pages() {
    lock_inner(&mheap_.lock)
    if p.chunk_huge_pages {
        unlock_inner(&mheap_.lock)
        return
    }
    p.chunk_huge_pages = true
    let mutable in_use = AddrRanges_inner {}
    in_use.sys_stat = p.sys_stat
    p.in_use_field.clone_into(&in_use)
    unlock_inner(&mheap_.lock)
    for r in p.in_use_field.ranges {
        {
            let mutable i = chunk_index(r.base.addr()).l1()
            while i < chunk_index(r.limit.addr() - 1).l1() {
                sys_huge_page(p.chunks[i] as unsafe::Pointer, unsafe::sizeof(*p.chunks[0]))
                i += 1
            }
        }
    }
}

// PageAlloc.update updates heap metadata. It must be called each time the bitmap
// is updated.
// If contig is true, update does some optimizations assuming that there was
// a contiguous allocation or free between addr and addr+npages. alloc indicates
// whether the operation performed was an allocation or a free.
// p.mheapLock must be held.
function (mutable p: &PageAlloc_inner).update(base: uintptr, npages: uintptr, contig: boolean, alloc: boolean) {
    assert_lock_held(p.mheap_lock)
    let limit = base + npages * PAGE_SIZE_inner_2 - 1
    let sc = chunk_index(base)
    let ec = chunk_index(limit)
    if sc == ec {
        let x = p.summary[p.summary.length() - 1][sc]
        let y = p.chunk_of(sc).palloc_bits_field.summarize()
        if x == y {
            return
        }
        p.summary[p.summary.length() - 1][sc] = y
    } else if contig {
        let mutable summary = p.summary[p.summary.length() - 1]
        summary[sc] = p.chunk_of(sc).palloc_bits_field.summarize()
        let mutable whole = p.summary[p.summary.length() - 1][sc + 1..<ec]
        if alloc {
            whole.clear()
        } else {
            for i in 0..<whole.length() {
                whole[i] = FREE_CHUNK_SUM
            }
        }
        summary[ec] = p.chunk_of(ec).palloc_bits_field.summarize()
    } else {
        let mutable summary = p.summary[p.summary.length() - 1]
        {
            let mutable c = sc
            while c <= ec {
                summary[c] = p.chunk_of(c).palloc_bits_field.summarize()
                c += 1
            }
        }
    }
    let mutable changed = true
    {
        let mutable l = p.summary.length() - 2
        while l >= 0 and changed {
            changed = false
            let log_entries_per_block = level_bits[l + 1]
            let log_max_pages = level_log_pages[l + 1]
            let (lo, hi) = addrs_to_summary_range(l, base, limit + 1)
            {
                let mutable i = lo
                while i < hi {
                    let children = p.summary[l + 1][i << log_entries_per_block..<(i + 1) << log_entries_per_block]
                    let sum = merge_summaries(children, log_max_pages)
                    let old = p.summary[l][i]
                    if old != sum {
                        changed = true
                        p.summary[l][i] = sum
                    }
                    i += 1
                }
            }
            l -= 1
        }
    }
}

// PageAlloc.alloc_range marks the range of memory [base, base+npages*pageSize) as
// allocated. It also updates the summaries to reflect the newly-updated
// bitmap.
// Returns the amount of scavenged memory in bytes present in the
// allocated range.
// p.mheapLock must be held.
function (mutable p: &PageAlloc_inner).alloc_range(base: uintptr, npages: uintptr) -> uintptr {
    assert_lock_held(p.mheap_lock)
    let limit = base + npages * PAGE_SIZE_inner_2 - 1
    let sc = chunk_index(base)
    let ec = chunk_index(limit)
    let si = chunk_page_index(base)
    let ei = chunk_page_index(limit)
    let mutable scav = 0 as uint
    if sc == ec {
        let mutable chunk = p.chunk_of(sc)
        scav += chunk.scavenged_field.popcnt_range_inner(si, ei + 1 - si)
        chunk.alloc_range_inner(si, ei + 1 - si)
        p.scav.index.alloc(sc, ei + 1 - si)
    } else {
        let mutable chunk = p.chunk_of(sc)
        scav += chunk.scavenged_field.popcnt_range_inner(si, PALLOC_CHUNK_PAGES_inner - si)
        chunk.alloc_range_inner(si, PALLOC_CHUNK_PAGES_inner - si)
        p.scav.index.alloc(sc, PALLOC_CHUNK_PAGES_inner - si)
        {
            let mutable c = sc + 1
            while c < ec {
                let mutable chunk = p.chunk_of(c)
                scav += chunk.scavenged_field.popcnt_range_inner(0, PALLOC_CHUNK_PAGES_inner)
                chunk.alloc_all()
                p.scav.index.alloc(c, PALLOC_CHUNK_PAGES_inner)
                c += 1
            }
        }
        chunk = p.chunk_of(ec)
        scav += chunk.scavenged_field.popcnt_range_inner(0, ei + 1)
        chunk.alloc_range_inner(0, ei + 1)
        p.scav.index.alloc(ec, ei + 1)
    }
    p.update(base, npages, true, true)
    return (scav as uintptr) * PAGE_SIZE_inner_2
}

// PageAlloc.find_mapped_addr returns the smallest mapped offAddr that is
// >= addr. That is, if addr refers to mapped memory, then it is
// returned. If addr is higher than any mapped region, then
// it returns maxOffAddr.
// p.mheapLock must be held.
function (mutable p: &PageAlloc_inner).find_mapped_addr(addr: OffAddr) -> OffAddr {
    assert_lock_held(p.mheap_lock)
    let ai = arena_index(addr.addr())
    if p.test or mheap_.arenas[ai.l1()] == nil or mheap_.arenas[ai.l1()][ai.l2()] == nil {
        let (v_addr, ok) = p.in_use_field.find_addr_greater_equal(addr.addr())
        if ok {
            return OffAddr { a: v_addr }
        } else {
            return max_off_addr
        }
    }
    return addr
}

// PageAlloc.find searches for the first (address-ordered) contiguous free region of
// npages in size and returns a base address for that region.
// It uses p.searchAddr to prune its search and assumes that no palloc chunks
// below chunkIndex(p.searchAddr) contain any free memory at all.
// find also computes and returns a candidate p.searchAddr, which may or
// may not prune more of the address space than p.searchAddr already does.
// This candidate is always a valid p.searchAddr.
// find represents the slow path and the full radix tree search.
// Returns a base address of 0 on failure, in which case the candidate
// searchAddr returned is invalid and must be ignored.
// p.mheapLock must be held.
function (mutable p: &PageAlloc_inner).find(npages: uintptr) -> (uintptr, OffAddr) {
    assert_lock_held(p.mheap_lock)
    let mutable i = 0
    let mutable first_free = struct { base: OffAddr, bound: OffAddr } { base: min_off_addr, bound: max_off_addr }
    let found_free = function(addr: OffAddr, size: uintptr) {
        if first_free.base.less_equal(addr) and addr.add(size - 1).less_equal(first_free.bound) {
            first_free.base = addr
            first_free.bound = addr.add(size - 1)
        } else if not (addr.add(size - 1).less_than(first_free.base) or first_free.bound.less_than(addr)) {
            print("runtime: addr = ", addr.addr() as hex, ", size = ", size, "\n")
            print("runtime: base = ", first_free.base.addr() as hex, ", bound = ", first_free.bound.addr() as hex, "\n")
            throw("range partially overlaps")
        }
    }
    let mutable last_sum = pack_palloc_sum_inner(0, 0, 0)
    let mutable last_sum_idx = -1
    label 'next_level:
    let mutable l = 0
    while l < p.summary.length() {
        let entries_per_block = 1 << level_bits[l]
        let log_max_pages = level_log_pages[l]
        i <<= level_bits[l]
        let entries = p.summary[l][i..<i + entries_per_block]
        let mutable j0 = 0
        {
            let search_idx = off_addr_to_level_index(l, p.search_addr)
            if search_idx & ~(entries_per_block - 1) == i {
                j0 = search_idx & (entries_per_block - 1)
            }
        }
        let mutable base: uint = 0
        let mutable size: uint = 0
        {
            let mutable j = j0
            while j < entries.length() {
                let sum = entries[j]
                if sum == 0 {
                    size = 0
                    j += 1
                    continue
                }
                found_free(level_index_to_off_addr(l, i + j), ((1 as uintptr) << log_max_pages) * PAGE_SIZE_inner_2)
                let s = sum.start()
                if size + s >= npages as uint {
                    if size == 0 {
                        base = (j as uint) << log_max_pages
                    }
                    size += s
                    break
                }
                if sum.max() >= npages as uint {
                    i += j
                    last_sum_idx = i
                    last_sum = sum
                    l += 1
                    continue 'next_level
                }
                if size == 0 or s < 1 << log_max_pages {
                    size = sum.end()
                    base = (((j + 1) as uint) << log_max_pages) - size
                    j += 1
                    continue
                }
                size += 1 << log_max_pages
                j += 1
            }
        }
        if size >= npages as uint {
            let addr = level_index_to_off_addr(l, i).add((base as uintptr) * PAGE_SIZE_inner_2).addr()
            return (addr, p.find_mapped_addr(first_free.base))
        }
        if l == 0 {
            return (0, max_search_addr())
        }
        print("runtime: summary[", l - 1, "][", last_sum_idx, "] = ", last_sum.start(), ", ", last_sum.max(), ", ", last_sum.end(), "\n")
        print("runtime: level = ", l, ", npages = ", npages, ", j0 = ", j0, "\n")
        print("runtime: p.searchAddr = ", p.search_addr.addr() as hex, ", i = ", i, "\n")
        print("runtime: levelShift[level] = ", level_shift[l], ", levelBits[level] = ", level_bits[l], "\n")
        {
            let mutable j = 0
            while j < entries.length() {
                let sum = entries[j]
                print("runtime: summary[", l, "][", i + j, "] = (", sum.start(), ", ", sum.max(), ", ", sum.end(), ")\n")
                j += 1
            }
        }
        throw("bad summary data")
        l += 1
    }
    let ci = i as ChunkIdx_inner
    let (j, search_idx) = p.chunk_of(ci).palloc_bits_field.find(npages, 0)
    if j == ~(0 as uint) {
        let sum = p.summary[p.summary.length() - 1][i]
        print("runtime: summary[", p.summary.length() - 1, "][", i, "] = (", sum.start(), ", ", sum.max(), ", ", sum.end(), ")\n")
        print("runtime: npages = ", npages, "\n")
        throw("bad summary data")
    }
    let addr = chunk_base(ci) + (j as uintptr) * PAGE_SIZE_inner_2
    let search_addr = chunk_base(ci) + (search_idx as uintptr) * PAGE_SIZE_inner_2
    found_free(OffAddr { a: search_addr }, chunk_base(ci + 1) - search_addr)
    return (addr, p.find_mapped_addr(first_free.base))
}

// PageAlloc.alloc_inner allocates npages worth of memory from the page heap, returning the base
// address for the allocation and the amount of scavenged memory in bytes
// contained in the region [base address, base address + npages*pageSize).
// Returns a 0 base address on failure, in which case other returned values
// should be ignored.
// p.mheapLock must be held.
// Must run on the system stack because p.mheapLock must be held.
//x:systemstack
function (mutable p: &PageAlloc_inner).alloc_inner(npages: uintptr) -> (uintptr, uintptr) {
    let mutable addr: uintptr = 0
    let mutable scav: uintptr = 0
    assert_lock_held(p.mheap_lock)
    if chunk_index(p.search_addr.addr()) >= p.end {
        return (0, 0)
    }
    let mutable search_addr = min_off_addr
    if PALLOC_CHUNK_PAGES_inner - chunk_page_index(p.search_addr.addr()) >= npages as uint {
        let i = chunk_index(p.search_addr.addr())
        {
            let max = p.summary[p.summary.length() - 1][i].max()
            if max >= npages as uint {
                let (j, search_idx) = p.chunk_of(i).palloc_bits_field.find(npages, chunk_page_index(p.search_addr.addr()))
                if j == ~(0 as uint) {
                    print("runtime: max = ", max, ", npages = ", npages, "\n")
                    print("runtime: searchIdx = ", chunk_page_index(p.search_addr.addr()), ", p.searchAddr = ", p.search_addr.addr() as hex, "\n")
                    throw("bad summary data")
                }
                addr = chunk_base(i) + (j as uintptr) * PAGE_SIZE_inner_2
                search_addr = OffAddr { a: chunk_base(i) + (search_idx as uintptr) * PAGE_SIZE_inner_2 }
                jump 'found
            }
        }
    }
    (addr, search_addr) = p.find(npages)
    if addr == 0 {
        if npages == 1 {
            p.search_addr = max_search_addr()
        }
        return (0, 0)
    }
    label 'found:
    scav = p.alloc_range(addr, npages)
    if p.search_addr.less_than(search_addr) {
        p.search_addr = search_addr
    }
    return (addr, scav)
}

// PageAlloc.free_inner returns npages worth of memory starting at base back to the page heap.
// p.mheapLock must be held.
// Must run on the system stack because p.mheapLock must be held.
//x:systemstack
function (mutable p: &PageAlloc_inner).free_inner(base: uintptr, npages: uintptr) {
    assert_lock_held(p.mheap_lock)
    {
        let b = OffAddr { a: base }
        if b.less_than(p.search_addr) {
            p.search_addr = b
        }
    }
    let limit = base + npages * PAGE_SIZE_inner_2 - 1
    if npages == 1 {
        let i = chunk_index(base)
        let pi = chunk_page_index(base)
        p.chunk_of(i).palloc_bits_field.free1(pi)
        p.scav.index.free(i, pi, 1)
    } else {
        let sc = chunk_index(base)
        let ec = chunk_index(limit)
        let si = chunk_page_index(base)
        let ei = chunk_page_index(limit)
        if sc == ec {
            p.chunk_of(sc).palloc_bits_field.free(si, ei + 1 - si)
            p.scav.index.free(sc, si, ei + 1 - si)
        } else {
            p.chunk_of(sc).palloc_bits_field.free(si, PALLOC_CHUNK_PAGES_inner - si)
            p.scav.index.free(sc, si, PALLOC_CHUNK_PAGES_inner - si)
            {
                let mutable c = sc + 1
                while c < ec {
                    p.chunk_of(c).palloc_bits_field.free_all()
                    p.scav.index.free(c, 0, PALLOC_CHUNK_PAGES_inner)
                    c += 1
                }
            }
            p.chunk_of(ec).palloc_bits_field.free(0, ei + 1)
            p.scav.index.free(ec, 0, ei + 1)
        }
    }
    p.update(base, npages, true, false)
}

// PageAlloc.mark_random_padding_pages marks the range of memory [base, base+npages*pageSize]
// as both allocated and scavenged. This is used for randomizing the base heap
// address. Both the alloc and scav bits are set so that the pages are not used
// and so the memory accounting stats are correctly calculated.
// Similar to allocRange, it also updates the summaries to reflect the
// newly-updated bitmap.
// p.mheapLock must be held.
function (mutable p: &PageAlloc_inner).mark_random_padding_pages(base: uintptr, npages: uintptr) {
    assert_lock_held(p.mheap_lock)
    let limit = base + npages * PAGE_SIZE_inner_2 - 1
    let sc = chunk_index(base)
    let ec = chunk_index(limit)
    let si = chunk_page_index(base)
    let ei = chunk_page_index(limit)
    if sc == ec {
        let mutable chunk = p.chunk_of(sc)
        chunk.alloc_range_inner(si, ei + 1 - si)
        p.scav.index.alloc(sc, ei + 1 - si)
        chunk.scavenged_field.set_range(si, ei + 1 - si)
    } else {
        let mutable chunk = p.chunk_of(sc)
        chunk.alloc_range_inner(si, PALLOC_CHUNK_PAGES_inner - si)
        p.scav.index.alloc(sc, PALLOC_CHUNK_PAGES_inner - si)
        chunk.scavenged_field.set_range(si, PALLOC_CHUNK_PAGES_inner - si)
        {
            let mutable c = sc + 1
            while c < ec {
                let mutable chunk = p.chunk_of(c)
                chunk.alloc_all()
                p.scav.index.alloc(c, PALLOC_CHUNK_PAGES_inner)
                chunk.scavenged_field.set_all()
                c += 1
            }
        }
        chunk = p.chunk_of(ec)
        chunk.alloc_range_inner(0, ei + 1)
        p.scav.index.alloc(ec, ei + 1)
        chunk.scavenged_field.set_range(0, ei + 1)
    }
    p.update(base, npages, true, true)
}

const PALLOC_SUM_BYTES_inner = unsafe::sizeof(0 as PallocSum_inner)

// MAX_PACKED_VALUE is the maximum value that any of the three fields in
// the pallocSum may take on.
const MAX_PACKED_VALUE = 1 << LOG_MAX_PACKED_VALUE

const LOG_MAX_PACKED_VALUE = LOG_PALLOC_CHUNK_PAGES + (SUMMARY_LEVELS - 1) * SUMMARY_LEVEL_BITS

const FREE_CHUNK_SUM = ((PALLOC_CHUNK_PAGES_inner as uint64) | ((PALLOC_CHUNK_PAGES_inner << LOG_MAX_PACKED_VALUE) as uint64) | ((PALLOC_CHUNK_PAGES_inner << (2 * LOG_MAX_PACKED_VALUE)) as uint64)) as PallocSum_inner

// PallocSum_inner is a packed summary type which packs three numbers: start, max,
// and end into a single 8-byte value. Each of these values are a summary of
// a bitmap and are thus counts, each of which may have a maximum value of
// 2^21 - 1, or all three may be equal to 2^21. The latter case is represented
// by just setting the 64th bit.
type PallocSum_inner = uint64

//x:linkname pack_palloc_sum_inner runtime.packPallocSum
// pack_palloc_sum_inner takes a start, max, and end value and produces a pallocSum.
function pack_palloc_sum_inner(start: uint, max: uint, end: uint) -> PallocSum_inner {
    if max == MAX_PACKED_VALUE {
        return (1 << 63) as uint64 as PallocSum_inner
    }
    return (((start as uint64) & (MAX_PACKED_VALUE - 1)) | (((max as uint64) & (MAX_PACKED_VALUE - 1)) << LOG_MAX_PACKED_VALUE) | (((end as uint64) & (MAX_PACKED_VALUE - 1)) << (2 * LOG_MAX_PACKED_VALUE))) as PallocSum_inner
}

// PallocSum.start extracts the start value from a packed sum.
function (p: PallocSum_inner).start() -> uint {
    if (p as uint64) & ((1 << 63) as uint64) != 0 {
        return MAX_PACKED_VALUE
    }
    return ((p as uint64) & (MAX_PACKED_VALUE - 1)) as uint
}

// PallocSum.max extracts the max value from a packed sum.
function (p: PallocSum_inner).max() -> uint {
    if (p as uint64) & ((1 << 63) as uint64) != 0 {
        return MAX_PACKED_VALUE
    }
    return (((p as uint64) >> LOG_MAX_PACKED_VALUE) & (MAX_PACKED_VALUE - 1)) as uint
}

// PallocSum.end extracts the end value from a packed sum.
function (p: PallocSum_inner).end() -> uint {
    if (p as uint64) & ((1 << 63) as uint64) != 0 {
        return MAX_PACKED_VALUE
    }
    return (((p as uint64) >> (2 * LOG_MAX_PACKED_VALUE)) & (MAX_PACKED_VALUE - 1)) as uint
}

// PallocSum.unpack unpacks all three values from the summary.
function (p: PallocSum_inner).unpack() -> (uint, uint, uint) {
    if (p as uint64) & ((1 << 63) as uint64) != 0 {
        return (MAX_PACKED_VALUE, MAX_PACKED_VALUE, MAX_PACKED_VALUE)
    }
    return (((p as uint64) & (MAX_PACKED_VALUE - 1)) as uint, (((p as uint64) >> LOG_MAX_PACKED_VALUE) & (MAX_PACKED_VALUE - 1)) as uint, (((p as uint64) >> (2 * LOG_MAX_PACKED_VALUE)) & (MAX_PACKED_VALUE - 1)) as uint)
}

//x:linkname merge_summaries runtime.mergeSummaries
// merge_summaries merges consecutive summaries which may each represent at
// most 1 << logMaxPagesPerSum pages each together into one.
function merge_summaries(sums: [PallocSum_inner], log_max_pages_per_sum: uint) -> PallocSum_inner {
    let (mutable start, mutable most, mutable end) = sums[0].unpack()
    {
        let mutable i = 1
        while i < sums.length() {
            let (si, mi, ei) = sums[i].unpack()
            if start == (i as uint) << log_max_pages_per_sum {
                start += si
            }
            most = max(most, end + si, mi)
            if ei == 1 << log_max_pages_per_sum {
                end += 1 << log_max_pages_per_sum
            } else {
                end = ei
            }
            i += 1
        }
    }
    return pack_palloc_sum_inner(start, most, end)
}
