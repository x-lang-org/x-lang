// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Simple not-in-heap bump-pointer traceRegion allocator.

// X 0.0.3 — src/runtime/traceregion.x
module runtime

import internal.runtime.atomic
import internal.runtime.sys
import unsafe

// TraceRegionAlloc is a thread-safe region allocator.
// It holds a linked list of traceRegionAllocBlock.
struct TraceRegionAlloc {
    lock: Mutex_inner,
    dropping: atomic::Bool,
    current: atomic::UnsafePointer,
    full: &TraceRegionAllocBlock,
}

// TraceRegionAllocBlock is a block in traceRegionAlloc.
// traceRegionAllocBlock is allocated from non-GC'd memory, so it must not
// contain heap pointers. Writes to pointers to traceRegionAllocBlocks do
// not need write barriers.
struct TraceRegionAllocBlock {
    _: sys::NotInHeap,
    trace_region_alloc_block_header: TraceRegionAllocBlockHeader,
    data: [byte; TRACE_REGION_ALLOC_BLOCK_DATA],
}

struct TraceRegionAllocBlockHeader {
    next: &TraceRegionAllocBlock,
    off: atomic::Uintptr,
}

const TRACE_REGION_ALLOC_BLOCK_DATA = (64 << 10) - unsafe::sizeof(TraceRegionAllocBlockHeader {})

// TraceRegionAlloc.alloc allocates n-byte block. The block is always aligned to 8 bytes, regardless of platform.
function (mutable a: &TraceRegionAlloc).alloc(mutable n: uintptr) -> &NotInHeap {
    n = align_up_inner(n, 8)
    if n > TRACE_REGION_ALLOC_BLOCK_DATA {
        throw("traceRegion: alloc too large")
    }
    if a.dropping.load() {
        throw("traceRegion: alloc with concurrent drop")
    }
    let mutable block = a.current.load() as &TraceRegionAllocBlock
    if block != nil {
        let r = block.trace_region_alloc_block_header.off.add(n)
        if r <= block.data.length() as uintptr {
            return (&block.data[r - n]) as unsafe::Pointer as &NotInHeap
        }
    }
    let mutable x: &NotInHeap = nil
    systemstack(function() {
        lock_inner(&a.lock)
        block = a.current.load() as &TraceRegionAllocBlock
        if block != nil {
            let r = block.trace_region_alloc_block_header.off.add(n)
            if r <= block.data.length() as uintptr {
                unlock_inner(&a.lock)
                x = (&block.data[r - n]) as unsafe::Pointer as &NotInHeap
                return
            }
            block.trace_region_alloc_block_header.next = a.full
            a.full = block
        }
        block = sys_alloc(unsafe::sizeof(TraceRegionAllocBlock {}), &memstats.other_sys, "trace arena alloc") as &TraceRegionAllocBlock
        if block == nil {
            throw("traceRegion: out of memory")
        }
        block.trace_region_alloc_block_header.off.store(n)
        x = (&block.data[0]) as unsafe::Pointer as &NotInHeap
        a.current.store_no_wb(block as unsafe::Pointer)
        unlock_inner(&a.lock)
    })
    return x
}

// TraceRegionAlloc.drop frees all previously allocated memory and resets the allocator.
// drop is not safe to call concurrently with other calls to drop or with calls to alloc. The caller
// must ensure that it is not possible for anything else to be using the same structure.
function (mutable a: &TraceRegionAlloc).drop() {
    a.dropping.store(true)
    while a.full != nil {
        let block = a.full
        a.full = block.trace_region_alloc_block_header.next
        sys_free(block as unsafe::Pointer, unsafe::sizeof(TraceRegionAllocBlock {}), &memstats.other_sys)
    }
    {
        let current = a.current.load()
        if current != nil {
            sys_free(current, unsafe::sizeof(TraceRegionAllocBlock {}), &memstats.other_sys)
            a.current.store_no_wb(nil)
        }
    }
    a.dropping.store(false)
}
