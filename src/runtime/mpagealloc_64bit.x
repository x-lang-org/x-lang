// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build amd64 || arm64 || loong64 || mips64 || mips64le || ppc64 || ppc64le || riscv64 || s390x

// X 0.0.2 — src/runtime/mpagealloc_64bit.x
module runtime

import unsafe

// The number of levels in the radix tree.
const SUMMARY_LEVELS = 5

// Constants for testing.
const PAGE_ALLOC32_BIT = 0

const PAGE_ALLOC64_BIT_inner = 1

// Number of bits needed to represent all indices into the L1 of the
// chunks map.
// See (*pageAlloc).chunks for more details. Update the documentation
// there should this number change.
const PALLOC_CHUNKS_L1_BITS = 13

//x:linkname level_bits runtime.levelBits
// level_bits is the number of bits in the radix for a given level in the super summary
// structure.
// The sum of all the entries of levelBits should equal heapAddrBits.
let level_bits = ([uint; SUMMARY_LEVELS]) { SUMMARY_L0_BITS, SUMMARY_LEVEL_BITS, SUMMARY_LEVEL_BITS, SUMMARY_LEVEL_BITS, SUMMARY_LEVEL_BITS }

//x:linkname level_shift runtime.levelShift
// level_shift is the number of bits to shift to acquire the radix for a given level
// in the super summary structure.
// With levelShift, one can compute the index of the summary at level l related to a
// pointer p by doing:
// p >> levelShift[l]
let level_shift = ([uint; SUMMARY_LEVELS]) { HEAP_ADDR_BITS - SUMMARY_L0_BITS, HEAP_ADDR_BITS - SUMMARY_L0_BITS - 1 * SUMMARY_LEVEL_BITS, HEAP_ADDR_BITS - SUMMARY_L0_BITS - 2 * SUMMARY_LEVEL_BITS, HEAP_ADDR_BITS - SUMMARY_L0_BITS - 3 * SUMMARY_LEVEL_BITS, HEAP_ADDR_BITS - SUMMARY_L0_BITS - 4 * SUMMARY_LEVEL_BITS }

//x:linkname level_log_pages runtime.levelLogPages
// level_log_pages is log2 the maximum number of runtime pages in the address space
// a summary in the given level represents.
// The leaf level always represents exactly log2 of 1 chunk's worth of pages.
let level_log_pages = ([uint; SUMMARY_LEVELS]) { LOG_PALLOC_CHUNK_PAGES + 4 * SUMMARY_LEVEL_BITS, LOG_PALLOC_CHUNK_PAGES + 3 * SUMMARY_LEVEL_BITS, LOG_PALLOC_CHUNK_PAGES + 2 * SUMMARY_LEVEL_BITS, LOG_PALLOC_CHUNK_PAGES + 1 * SUMMARY_LEVEL_BITS, LOG_PALLOC_CHUNK_PAGES }

// PageAlloc.sys_init performs architecture-dependent initialization of fields
// in pageAlloc. pageAlloc should be uninitialized except for sysStat
// if any runtime statistic should be updated.
function (mutable p: &PageAlloc_inner).sys_init(test: boolean) {
    for (l, shift) in level_shift {
        let entries = 1 << (HEAP_ADDR_BITS - shift)
        let b = align_up_inner((entries as uintptr) * PALLOC_SUM_BYTES_inner, phys_page_size_inner)
        let r = sys_reserve(nil, b, "page summary")
        if r == nil {
            throw("failed to reserve page summary memory")
        }
        let mutable sl = NotInHeapSlice { array: r as &NotInHeap, len: 0, cap: entries }
        p.summary[l] = *((&sl) as unsafe::Pointer as &[PallocSum_inner])
    }
}

// PageAlloc.sys_grow performs architecture-dependent operations on heap
// growth for the page allocator, such as mapping in new memory
// for summaries. It also updates the length of the slices in
// p.summary.
// base is the base of the newly-added heap memory and limit is
// the first address past the end of the newly-added heap memory.
// Both must be aligned to pallocChunkBytes.
// The caller must update p.start and p.end after calling sysGrow.
function (mutable p: &PageAlloc_inner).sys_grow(base: uintptr, limit: uintptr) {
    if base % PALLOC_CHUNK_BYTES != 0 or limit % PALLOC_CHUNK_BYTES != 0 {
        print("runtime: base = ", base as hex, ", limit = ", limit as hex, "\n")
        throw("sysGrow bounds not aligned to pallocChunkBytes")
    }
    let addr_range_to_summary_range = function(level: integer, r: AddrRange_inner) -> (integer, integer) {
        let (sum_idx_base, sum_idx_limit) = addrs_to_summary_range(level, r.base.addr(), r.limit.addr())
        return block_align_summary_range(level, sum_idx_base, sum_idx_limit)
    }
    let summary_range_to_sum_addr_range = function(level: integer, sum_idx_base: integer, sum_idx_limit: integer) -> AddrRange_inner {
        let base_offset = align_down((sum_idx_base as uintptr) * PALLOC_SUM_BYTES_inner, phys_page_size_inner)
        let limit_offset = align_up_inner((sum_idx_limit as uintptr) * PALLOC_SUM_BYTES_inner, phys_page_size_inner)
        let base = (&p.summary[level][0]) as unsafe::Pointer
        return AddrRange_inner { base: OffAddr { a: add(base, base_offset) as uintptr }, limit: OffAddr { a: add(base, limit_offset) as uintptr } }
    }
    let addr_range_to_sum_addr_range = function(level: integer, r: AddrRange_inner) -> AddrRange_inner {
        let (sum_idx_base, sum_idx_limit) = addr_range_to_summary_range(level, r)
        return summary_range_to_sum_addr_range(level, sum_idx_base, sum_idx_limit)
    }
    let in_use_index = p.in_use_field.find_succ(base)
    for l in 0..<p.summary.length() {
        let (need_idx_base, need_idx_limit) = addr_range_to_summary_range(l, make_addr_range_inner(base, limit))
        if need_idx_limit > p.summary[l].length() {
            p.summary[l] = p.summary[l][..<need_idx_limit]
        }
        let mutable need = summary_range_to_sum_addr_range(l, need_idx_base, need_idx_limit)
        if in_use_index > 0 {
            need = need.subtract(addr_range_to_sum_addr_range(l, p.in_use_field.ranges[in_use_index - 1]))
        }
        if in_use_index < p.in_use_field.ranges.length() {
            need = need.subtract(addr_range_to_sum_addr_range(l, p.in_use_field.ranges[in_use_index]))
        }
        if need.size() == 0 {
            continue
        }
        sys_map(need.base.addr() as unsafe::Pointer, need.size(), p.sys_stat, "page alloc")
        sys_used(need.base.addr() as unsafe::Pointer, need.size(), need.size())
        p.summary_mapped_ready += need.size()
    }
}

// ScavengeIndex.sys_grow increases the index's backing store in response to a heap growth.
// Returns the amount of memory added to sysStat.
function (mutable s: &ScavengeIndex_inner).sys_grow(base: uintptr, limit: uintptr, sys_stat: &SysMemStat) -> uintptr {
    if base % PALLOC_CHUNK_BYTES != 0 or limit % PALLOC_CHUNK_BYTES != 0 {
        print("runtime: base = ", base as hex, ", limit = ", limit as hex, "\n")
        throw("sysGrow bounds not aligned to pallocChunkBytes")
    }
    let sc_size = unsafe::sizeof(AtomicScavChunkData {})
    let have_min = s.min.load()
    let have_max = s.max.load()
    let mutable need_min = align_down(chunk_index(base) as uintptr, phys_page_size_inner / sc_size)
    let mutable need_max = align_up_inner(chunk_index(limit) as uintptr, phys_page_size_inner / sc_size)
    if need_max < have_min {
        need_max = have_min
    }
    if have_max != 0 and need_min > have_max {
        need_min = have_max
    }
    let chunks_base = (&s.chunks[0]) as unsafe::Pointer as uintptr
    let have = make_addr_range_inner(chunks_base + have_min * sc_size, chunks_base + have_max * sc_size)
    let mutable need = make_addr_range_inner(chunks_base + need_min * sc_size, chunks_base + need_max * sc_size)
    need = need.subtract(have)
    if need.size() != 0 {
        sys_map(need.base.addr() as unsafe::Pointer, need.size(), sys_stat, "scavenge index")
        sys_used(need.base.addr() as unsafe::Pointer, need.size(), need.size())
        if have_max == 0 or need_min < have_min {
            s.min.store(need_min)
        }
        if need_max > have_max {
            s.max.store(need_max)
        }
    }
    return need.size()
}

// ScavengeIndex.sys_init initializes the scavengeIndex' chunks array.
// Returns the amount of memory added to sysStat.
function (mutable s: &ScavengeIndex_inner).sys_init(test: boolean, sys_stat: &SysMemStat) -> uintptr {
    let n = ((1 << HEAP_ADDR_BITS) as uintptr) / PALLOC_CHUNK_BYTES
    let nbytes = n * unsafe::sizeof(AtomicScavChunkData {})
    let r = sys_reserve(nil, nbytes, "scavenge index")
    let mutable sl = NotInHeapSlice { array: r as &NotInHeap, len: n as integer, cap: n as integer }
    s.chunks = *((&sl) as unsafe::Pointer as &[AtomicScavChunkData])
    return 0
}
