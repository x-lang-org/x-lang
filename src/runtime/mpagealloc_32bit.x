// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build 386 || arm || mips || mipsle || wasm || (gccgo && (ppc || s390))
// wasm is a treated as a 32-bit architecture for the purposes of the page
// allocator, even though it has 64-bit pointers. This is because any wasm
// pointer always has its top 32 bits as zero, so the effective heap address
// space is only 2^32 bytes in size (see heapAddrBits).

// X 0.0.2 — src/runtime/mpagealloc_32bit.x
module runtime

import unsafe

// The number of levels in the radix tree.
const SUMMARY_LEVELS = 4

// Constants for testing.
const PAGE_ALLOC32_BIT = 1

const PAGE_ALLOC64_BIT_inner = 0

// Number of bits needed to represent all indices into the L1 of the
// chunks map.
// See (*pageAlloc).chunks for more details. Update the documentation
// there should this number change.
const PALLOC_CHUNKS_L1_BITS = 0

//x:linkname level_bits runtime.levelBits
// See comment in mpagealloc_64bit.go.
let level_bits = ([uint; SUMMARY_LEVELS]) { SUMMARY_L0_BITS, SUMMARY_LEVEL_BITS, SUMMARY_LEVEL_BITS, SUMMARY_LEVEL_BITS }

//x:linkname level_shift runtime.levelShift
// See comment in mpagealloc_64bit.go.
let level_shift = ([uint; SUMMARY_LEVELS]) { HEAP_ADDR_BITS - SUMMARY_L0_BITS, HEAP_ADDR_BITS - SUMMARY_L0_BITS - 1 * SUMMARY_LEVEL_BITS, HEAP_ADDR_BITS - SUMMARY_L0_BITS - 2 * SUMMARY_LEVEL_BITS, HEAP_ADDR_BITS - SUMMARY_L0_BITS - 3 * SUMMARY_LEVEL_BITS }

//x:linkname level_log_pages runtime.levelLogPages
// See comment in mpagealloc_64bit.go.
let level_log_pages = ([uint; SUMMARY_LEVELS]) { LOG_PALLOC_CHUNK_PAGES + 3 * SUMMARY_LEVEL_BITS, LOG_PALLOC_CHUNK_PAGES + 2 * SUMMARY_LEVEL_BITS, LOG_PALLOC_CHUNK_PAGES + 1 * SUMMARY_LEVEL_BITS, LOG_PALLOC_CHUNK_PAGES }

//x:linkname scavenge_index_array runtime.scavengeIndexArray
// scavenge_index_array is the backing store for p.scav.index.chunks.
// On 32-bit platforms, it's small enough to just be a global.
let mutable scavenge_index_array: [AtomicScavChunkData; (1 << HEAP_ADDR_BITS) / PALLOC_CHUNK_BYTES]

// See mpagealloc_64bit.go for details.
function (mutable p: &PageAlloc_inner).sys_init(test: boolean) {
    let mutable total_size = 0 as uintptr
    {
        let mutable l = 0
        while l < SUMMARY_LEVELS {
            total_size += ((1 as uintptr) << (HEAP_ADDR_BITS - level_shift[l])) * PALLOC_SUM_BYTES_inner
            l += 1
        }
    }
    total_size = align_up_inner(total_size, phys_page_size_inner)
    let mutable reservation = sys_reserve(nil, total_size, "page summary")
    if reservation == nil {
        throw("failed to reserve page summary memory")
    }
    sys_map(reservation, total_size, p.sys_stat, "page summary")
    sys_used(reservation, total_size, total_size)
    p.summary_mapped_ready += total_size
    for (l, shift) in level_shift {
        let entries = 1 << (HEAP_ADDR_BITS - shift)
        let mutable sl = NotInHeapSlice { array: reservation as &NotInHeap, len: 0, cap: entries }
        p.summary[l] = *((&sl) as unsafe::Pointer as &[PallocSum_inner])
        reservation = add(reservation, (entries as uintptr) * PALLOC_SUM_BYTES_inner)
    }
}

// See mpagealloc_64bit.go for details.
function (mutable p: &PageAlloc_inner).sys_grow(base: uintptr, limit: uintptr) {
    if base % PALLOC_CHUNK_BYTES != 0 or limit % PALLOC_CHUNK_BYTES != 0 {
        print("runtime: base = ", base as hex, ", limit = ", limit as hex, "\n")
        throw("sysGrow bounds not aligned to pallocChunkBytes")
    }
    {
        let mutable l = p.summary.length() - 1
        while l >= 0 {
            let (lo, mutable hi) = addrs_to_summary_range(l, base, limit)
            (_, hi) = block_align_summary_range(l, lo, hi)
            if hi > p.summary[l].length() {
                p.summary[l] = p.summary[l][..<hi]
            }
            l -= 1
        }
    }
}

// ScavengeIndex.sys_init initializes the scavengeIndex' chunks array.
// Returns the amount of memory added to sysStat.
function (mutable s: &ScavengeIndex_inner).sys_init(test: boolean, sys_stat: &SysMemStat) -> uintptr {
    let mutable mapped_ready: uintptr = 0
    if test {
        let scav_index_size = (scavenge_index_array.length() as uintptr) * unsafe::sizeof(AtomicScavChunkData {})
        s.chunks = (sys_alloc(scav_index_size, sys_stat, VMA_NAME_PAGE_ALLOC_INDEX) as &[AtomicScavChunkData; (1 << HEAP_ADDR_BITS) / PALLOC_CHUNK_BYTES])[..]
        mapped_ready = scav_index_size
    } else {
        s.chunks = scavenge_index_array[..]
    }
    s.min.store(1)
    s.max.store(s.chunks.length() as uintptr)
    return mapped_ready
}

// ScavengeIndex.sys_grow is a no-op on 32-bit platforms.
function (s: &ScavengeIndex_inner).sys_grow(base: uintptr, limit: uintptr, sys_stat: &SysMemStat) -> uintptr {
    return 0
}
