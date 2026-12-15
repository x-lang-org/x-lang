// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/runtime/mcache.x
module runtime

import internal.runtime.atomic
import internal.runtime.gc as gc_pkg
import internal.runtime.sys
import unsafe

// Per-thread (in Go, per-P) cache for small objects.
// This includes a small object cache and local allocation stats.
// No locking needed because it is per-thread (per-P).
// mcaches are allocated from non-GC'd memory, so any heap pointers
// must be specially handled.
struct Mcache {
    _: sys::NotInHeap,
    next_sample: int64,
    mem_prof_rate: integer,
    scan_alloc: uintptr,
    tiny: uintptr,
    tinyoffset: uintptr,
    tiny_allocs: uintptr,
    alloc: [&Mspan; NUM_SPAN_CLASSES],
    reusable_noscan: [Gclinkptr; NUM_SPAN_CLASSES],
    stackcache: [Stackfreelist; NUM_STACK_ORDERS],
    flush_gen: atomic::Uint32,
}

// A gclink is a node in a linked list of blocks, like mlink,
// but it is opaque to the garbage collector.
// The GC does not trace the pointers during collection,
// and the compiler does not emit write barriers for assignments
// of gclinkptr values. Code should store references to gclinks
// as gclinkptr, not as *gclink.
struct Gclink {
    next: Gclinkptr,
}

// A gclinkptr is a pointer to a gclink, but it is opaque
// to the garbage collector.
type Gclinkptr = uintptr

// Gclinkptr.ptr returns the *gclink form of p.
// The result should be used for accessing fields, not stored
// in other data structures.
function (p: Gclinkptr).ptr() -> &Gclink {
    return p as unsafe::Pointer as &Gclink
}

struct Stackfreelist {
    list: Gclinkptr,
    size: uintptr,
}

// dummy mspan that contains no free objects.
let mutable emptymspan: Mspan

function allocmcache() -> &Mcache {
    let mutable c: &Mcache = nil
    systemstack(function() {
        lock_inner(&mheap_.lock)
        c = mheap_.cachealloc.alloc() as &Mcache
        c.flush_gen.store(mheap_.sweepgen)
        unlock_inner(&mheap_.lock)
    })
    for i in 0..<c.alloc.length() {
        c.alloc[i] = &emptymspan
    }
    c.next_sample = next_sample()
    return c
}

// freemcache releases resources associated with this
// mcache and puts the object onto a free list.
// In some cases there is no way to simply release
// resources, such as statistics, so donate them to
// a different mcache (the recipient).
function freemcache(mutable c: &Mcache) {
    systemstack(function() {
        c.release_all()
        stackcache_clear(c)
        lock_inner(&mheap_.lock)
        mheap_.cachealloc.free(c as unsafe::Pointer)
        unlock_inner(&mheap_.lock)
    })
}

//x:linkname get_m_cache runtime.getMCache
// get_m_cache is a convenience function which tries to obtain an mcache.
// Returns nil if we're not bootstrapping or we don't have a P. The caller's
// P must not change, so we must be in a non-preemptible state.
function get_m_cache(mp: &M_inner) -> &Mcache {
    let pp = mp.p.ptr()
    let mutable c: &Mcache = nil
    if pp == nil {
        c = mcache0
    } else {
        c = pp.mcache
    }
    return c
}

// Mcache.refill acquires a new span of span class spc for c. This span will
// have at least one free object. The current span in c must be full.
// Must run in a non-preemptible context since otherwise the owner of
// c could change.
function (mutable c: &Mcache).refill(spc: SpanClass) {
    let mutable s = c.alloc[spc]
    if s.alloc_count != s.nelems {
        throw("refill of span with free space remaining")
    }
    if spc == TINY_SPAN_CLASS {
        c.reusable_noscan[spc] = 0
    }
    if c.reusable_noscan[spc] != 0 {
        throw("refill of span with reusable pointers remaining on pointer free list")
    }
    if s != &emptymspan {
        if s.sweepgen != mheap_.sweepgen + 3 {
            throw("bad sweepgen in refill")
        }
        mheap_.central[spc].mcentral.uncache_span(s)
        let mutable stats = memstats.heap_stats.acquire()
        let slots_used = (s.alloc_count as int64) - (s.alloc_count_before_cache as int64)
        atomic::xadd64(&stats.small_alloc_count[spc.sizeclass()], slots_used)
        if spc == TINY_SPAN_CLASS {
            atomic::xadd64(&stats.tiny_alloc_count, c.tiny_allocs as int64)
            c.tiny_allocs = 0
        }
        memstats.heap_stats.release()
        let bytes_allocated = slots_used * (s.elemsize as int64)
        gc_controller.total_alloc.add(bytes_allocated)
        s.alloc_count_before_cache = 0
    }
    s = mheap_.central[spc].mcentral.cache_span()
    if s == nil {
        throw("out of memory")
    }
    if s.alloc_count == s.nelems {
        throw("span has no free space")
    }
    s.sweepgen = mheap_.sweepgen + 3
    s.alloc_count_before_cache = s.alloc_count
    let used_bytes = (s.alloc_count as uintptr) * s.elemsize
    gc_controller.update(((s.npages * PAGE_SIZE_inner_2) as int64) - (used_bytes as int64), c.scan_alloc as int64)
    c.scan_alloc = 0
    c.alloc[spc] = s
}

// Mcache.alloc_large allocates a span for a large object.
function (c: &Mcache).alloc_large(size: uintptr, noscan: boolean) -> &Mspan {
    if size + PAGE_SIZE_inner_2 < size {
        throw("out of memory")
    }
    let mutable npages = size >> gc_pkg::PAGE_SHIFT
    if size & PAGE_MASK != 0 {
        npages += 1
    }
    deduct_sweep_credit(npages * PAGE_SIZE_inner_2, npages)
    let spc = make_span_class(0, noscan)
    let mutable s = mheap_.alloc(npages, spc)
    if s == nil {
        throw("out of memory")
    }
    let mutable stats = memstats.heap_stats.acquire()
    atomic::xadd64(&stats.large_alloc, (npages * PAGE_SIZE_inner_2) as int64)
    atomic::xadd64(&stats.large_alloc_count, 1)
    memstats.heap_stats.release()
    gc_controller.total_alloc.add((npages * PAGE_SIZE_inner_2) as int64)
    gc_controller.update((s.npages * PAGE_SIZE_inner_2) as int64, 0)
    mheap_.central[spc].mcentral.full_swept(mheap_.sweepgen).push(s)
    s.limit = s.base() + size
    s.init_heap_bits()
    return s
}

function (mutable c: &Mcache).release_all() {
    let scan_alloc = c.scan_alloc as int64
    c.scan_alloc = 0
    let sg = mheap_.sweepgen
    let mutable d_heap_live = 0 as int64
    for i in 0..<c.alloc.length() {
        let mutable s = c.alloc[i]
        if s != &emptymspan {
            let slots_used = (s.alloc_count as int64) - (s.alloc_count_before_cache as int64)
            s.alloc_count_before_cache = 0
            let mutable stats = memstats.heap_stats.acquire()
            atomic::xadd64(&stats.small_alloc_count[(i as SpanClass).sizeclass()], slots_used)
            memstats.heap_stats.release()
            gc_controller.total_alloc.add(slots_used * (s.elemsize as int64))
            if s.sweepgen != sg + 1 {
                d_heap_live -= ((s.nelems - s.alloc_count) as int64) * (s.elemsize as int64)
            }
            mheap_.central[i].mcentral.uncache_span(s)
            c.alloc[i] = &emptymspan
        }
    }
    c.tiny = 0
    c.tinyoffset = 0
    let mutable stats = memstats.heap_stats.acquire()
    atomic::xadd64(&stats.tiny_alloc_count, c.tiny_allocs as int64)
    c.tiny_allocs = 0
    memstats.heap_stats.release()
    c.reusable_noscan[..].clear()
    gc_controller.update(d_heap_live, scan_alloc)
}

// Mcache.prepare_for_sweep flushes c if the system has entered a new sweep phase
// since c was populated. This must happen between the sweep phase
// starting and the first allocation from c.
function (mutable c: &Mcache).prepare_for_sweep() {
    let sg = mheap_.sweepgen
    let flush_gen = c.flush_gen.load()
    if flush_gen == sg {
        return
    } else if flush_gen != sg - 2 {
        println("bad flushGen", flush_gen, "in prepareForSweep; sweepgen", sg)
        throw("bad flushGen")
    }
    c.release_all()
    stackcache_clear(c)
    c.flush_gen.store(mheap_.sweepgen)
}

// Mcache.add_reusable_noscan adds a noscan object pointer to the reusable pointer free list
// for a span class.
function (mutable c: &Mcache).add_reusable_noscan(spc: SpanClass, ptr: uintptr) {
    if not RUNTIME_FREEGC_ENABLED_inner {
        return
    }
    let v = ptr as Gclinkptr
    v.ptr().next = c.reusable_noscan[spc]
    c.reusable_noscan[spc] = v
}

// Mcache.has_reusable_noscan reports whether there is a reusable object available for
// a noscan spc.
function (c: &Mcache).has_reusable_noscan(spc: SpanClass) -> boolean {
    if not RUNTIME_FREEGC_ENABLED_inner {
        return false
    }
    return c.reusable_noscan[spc] != 0
}
