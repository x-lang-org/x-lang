// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Green Tea mark algorithm
//
// The core idea behind Green Tea is simple: achieve better locality during
// mark/scan by delaying scanning so that we can accumulate objects to scan
// within the same span, then scan the objects that have accumulated on the
// span all together.
//
// By batching objects this way, we increase the chance that adjacent objects
// will be accessed, amortize the cost of accessing object metadata, and create
// better opportunities for prefetching. We can take this even further and
// optimize the scan loop by size class (not yet completed) all the way to the
// point of applying SIMD techniques to really tear through the heap.
//
// Naturally, this depends on being able to create opportunities to batch objects
// together. The basic idea here is to have two sets of mark bits. One set is the
// regular set of mark bits ("marks"), while the other essentially says that the
// objects have been scanned already ("scans"). When we see a pointer for the first
// time we set its mark and enqueue its span. We track these spans in work queues
// with a FIFO policy, unlike workbufs which have a LIFO policy. Empirically, a
// FIFO policy appears to work best for accumulating objects to scan on a span.
// Later, when we dequeue the span, we find both the union and intersection of the
// mark and scan bitsets. The union is then written back into the scan bits, while
// the intersection is used to decide which objects need scanning, such that the GC
// is still precise.
//
// Below is the bulk of the implementation, focusing on the worst case
// for locality, small objects. Specifically, those that are smaller than
// a few cache lines in size and whose metadata is stored the same way (at the
// end of the span).
//x:build goexperiment.greenteagc

// X 0.0.1 — src/runtime/mgcmark_greenteagc.x
module runtime

import internal.goarch
import internal.runtime.atomic
import internal.runtime.gc as gc_pkg
import internal.runtime.gc.scan
import internal.runtime.sys
import unsafe

const DOUBLE_CHECK_GREEN_TEA = false

// SpanInlineMarkBits are mark bits that are inlined into the span
// itself. gcUsesSpanInlineMarkBits may be used to check if objects
// of a particular size use inline mark bits.
// Inline mark bits are a little bit more than just mark bits. They
// consist of two parts: scans and marks. Marks are like pre-mark
// bits. They're set once a pointer to an object is discovered for
// the first time. The marks allow us to scan many objects in bulk
// if we queue the whole span for scanning. Before we scan such objects
// in bulk, we copy the marks to the scans, computing a diff along the
// way. The resulting bitmap tells us which objects we should scan.
// The inlineMarkBits also hold state sufficient for scanning any
// object in the span, as well as state for acquiring ownership of
// the span for queuing. This avoids the need to look at the mspan when
// scanning.
struct SpanInlineMarkBits {
    scans: [uint8; 63],
    owned: SpanScanOwnership,
    marks: [uint8; 63],
    class: SpanClass,
}

// SpanScanOwnership indicates whether some thread has acquired
// the span for scanning, and whether there has been one or more
// attempts to acquire the span. The latter information helps to
// fast-track span scans that only apply to a single mark, skipping
// the relatively costly merge-and-diff process for scans and marks
// by allowing one to just set the mark directly.
type SpanScanOwnership = uint8

const SPAN_SCAN_UNOWNED: SpanScanOwnership = 0

const SPAN_SCAN_ONE_MARK = 2

const SPAN_SCAN_MANY_MARK = 4

// SpanScanOwnership.load atomically loads from a pointer to a spanScanOwnership.
function (o: &SpanScanOwnership).load() -> SpanScanOwnership {
    return atomic::load8(o as unsafe::Pointer as &uint8) as SpanScanOwnership
}

function (o: &SpanScanOwnership).or(v: SpanScanOwnership) -> SpanScanOwnership {
    let o32 = ((o as unsafe::Pointer as uintptr) & ~(0b11 as uintptr)) as unsafe::Pointer as &uint32
    let mutable off = ((o as unsafe::Pointer as uintptr) & 0b11) * 8
    if goarch::BIG_ENDIAN {
        off = 32 - off - 8
    }
    return (atomic::or32(o32, (v as uint32) << off) >> off) as SpanScanOwnership
}

function (mutable imb: &SpanInlineMarkBits).init(class_val: SpanClass, needzero: boolean) {
    if imb == nil {
        throw("runtime: span inline mark bits nil?")
    }
    if needzero {
        memclr_no_heap_pointers_inner(imb as unsafe::Pointer, unsafe::sizeof(SpanInlineMarkBits {}))
    }
    imb.class = class_val
}

// SpanInlineMarkBits.try_acquire attempts to acquire the span for scanning. On success, the caller
// must queue the span for scanning or scan the span immediately.
function (mutable imb: &SpanInlineMarkBits).try_acquire() -> boolean {
    when imb.owned.load() is {
        SPAN_SCAN_UNOWNED => {
            if imb.owned.or(SPAN_SCAN_ONE_MARK) == SPAN_SCAN_UNOWNED {
                return true
            }
            {
                return imb.owned.or(SPAN_SCAN_MANY_MARK) == SPAN_SCAN_UNOWNED
            }
        }
        SPAN_SCAN_ONE_MARK => {
            return imb.owned.or(SPAN_SCAN_MANY_MARK) == SPAN_SCAN_UNOWNED
        }
    }
    return false
}

// SpanInlineMarkBits.release releases the span for scanning, allowing another thread to queue the span.
// Returns an upper bound on the number of mark bits set since the span was queued. The
// upper bound is described as "one" (spanScanOneMark) or "many" (spanScanManyMark, with or
// without spanScanOneMark). If the return value indicates only one mark bit was set, the
// caller can be certain that it was the same mark bit that caused the span to get queued.
// Take note of the fact that this is *only* an upper-bound. In particular, it may still
// turn out that only one mark bit was set, even if the return value indicates "many".
function (mutable imb: &SpanInlineMarkBits).release() -> SpanScanOwnership {
    return atomic::xchg8((&imb.owned) as unsafe::Pointer as &uint8, SPAN_SCAN_UNOWNED as uint8) as SpanScanOwnership
}

//x:linkname span_inline_mark_bits_from_base runtime.spanInlineMarkBitsFromBase
// span_inline_mark_bits_from_base returns the spanInlineMarkBits for a span whose start address is base.
// The span must be gcUsesSpanInlineMarkBits(span.elemsize).
function span_inline_mark_bits_from_base(base: uintptr) -> &SpanInlineMarkBits {
    return (base + gc_pkg::PAGE_SIZE - unsafe::sizeof(SpanInlineMarkBits {})) as unsafe::Pointer as &SpanInlineMarkBits
}

// Mspan.init_inline_mark_bits initializes the inlineMarkBits stored at the end of the span.
function (mutable s: &Mspan).init_inline_mark_bits() {
    if DOUBLE_CHECK_GREEN_TEA and not gc_uses_span_inline_mark_bits(s.elemsize) {
        throw("expected span with inline mark bits")
    }
    s.inline_mark_bits().init(s.spanclass, s.needzero != 0)
}

// Mspan.move_inline_marks merges the span's inline mark bits into dst and clears them.
// gcUsesSpanInlineMarkBits(s.elemsize) must be true.
function (mutable s: &Mspan).move_inline_marks(mutable dst: &GcBits) {
    if DOUBLE_CHECK_GREEN_TEA and not gc_uses_span_inline_mark_bits(s.elemsize) {
        throw("expected span with inline mark bits")
    }
    let bytes = div_round_up(s.nelems as uintptr, 8)
    let mutable imb = s.inline_mark_bits()
    let imb_marks = (&imb.marks) as unsafe::Pointer as &gc_pkg::ObjMask
    {
        let mutable i = 0 as uintptr
        while i < bytes {
            let mutable marks = bswap_if_big_endian(imb_marks[i / goarch::PTR_SIZE])
            if i / goarch::PTR_SIZE == ((imb.marks.length() + 1) as uintptr) / goarch::PTR_SIZE - 1 {
                marks &= ~((0xff << ((goarch::PTR_SIZE - 1) * 8)) as uintptr)
            }
            *(dst.bytep(i) as unsafe::Pointer as &uintptr) |= bswap_if_big_endian(marks)
            i += goarch::PTR_SIZE
        }
    }
    if DOUBLE_CHECK_GREEN_TEA and not s.spanclass.noscan() and imb.marks != imb.scans {
        throw("marks don't match scans for span with pointer")
    }
    imb.init(s.spanclass, true)
}

// Mspan.inline_mark_bits returns the inline mark bits for the span.
// gcUsesSpanInlineMarkBits(s.elemsize) must be true.
function (mutable s: &Mspan).inline_mark_bits() -> &SpanInlineMarkBits {
    if DOUBLE_CHECK_GREEN_TEA and not gc_uses_span_inline_mark_bits(s.elemsize) {
        throw("expected span with inline mark bits")
    }
    return span_inline_mark_bits_from_base(s.base())
}

function (mutable s: &Mspan).mark_bits_for_index(obj_index: uintptr) -> MarkBits {
    let mutable bits = MarkBits {}
    if gc_uses_span_inline_mark_bits(s.elemsize) {
        bits.bytep = &s.inline_mark_bits().marks[obj_index / 8]
    } else {
        bits.bytep = s.gcmark_bits.bytep(obj_index / 8)
    }
    bits.mask = (1 as uint8) << (obj_index % 8)
    bits.index = obj_index
    return bits
}

function (mutable s: &Mspan).mark_bits_for_base() -> MarkBits {
    if gc_uses_span_inline_mark_bits(s.elemsize) {
        return MarkBits { bytep: &s.inline_mark_bits().marks[0], mask: 1 as uint8, index: 0 }
    }
    return MarkBits { bytep: &s.gcmark_bits.x, mask: 1 as uint8, index: 0 }
}

// Mspan.scanned_bits_for_index returns a markBits representing the scanned bit
// for objIndex in the inline mark bits.
function (mutable s: &Mspan).scanned_bits_for_index(obj_index: uintptr) -> MarkBits {
    return MarkBits { bytep: &s.inline_mark_bits().scans[obj_index / 8], mask: (1 as uint8) << (obj_index % 8), index: obj_index }
}

//x:linkname gc_uses_span_inline_mark_bits runtime.gcUsesSpanInlineMarkBits
// gc_uses_span_inline_mark_bits returns true if a span holding objects of a certain size
// has inline mark bits. size must be the span's elemsize.
// nosplit because this is called from gcmarknewobject, which is nosplit.
//x:nosplit
function gc_uses_span_inline_mark_bits(size: uintptr) -> boolean {
    return heap_bits_in_span(size) and size >= 16
}

//x:linkname try_defer_to_span_scan runtime.tryDeferToSpanScan
// try_defer_to_span_scan tries to queue p on the span it points to, if it
// points to a small object span (gcUsesSpanQueue size).
function try_defer_to_span_scan(p: uintptr, mutable gcw: &GcWork) -> boolean {
    if use_checkmark {
        return false
    }
    let ha = heap_arena_of(p)
    if ha == nil {
        return false
    }
    let page_idx = p / PAGE_SIZE_inner_2 / 8 % (ha.page_in_use.length() as uintptr)
    let page_mask = (1 << (p / PAGE_SIZE_inner_2 % 8)) as byte
    if ha.page_use_span_inline_mark_bits[page_idx] & page_mask == 0 {
        return false
    }
    let base = align_down(p, gc_pkg::PAGE_SIZE)
    let mutable q = span_inline_mark_bits_from_base(base)
    let obj_index = ((((p - base) as uint64) * (gc_pkg::size_class_to_div_magic[q.class.sizeclass()] as uint64)) >> 32) as uint16
    let idx = obj_index / 8
    let mask = (1 as uint8) << (obj_index % 8)
    if atomic::load8(&q.marks[idx]) & mask != 0 {
        return true
    }
    atomic::or8(&q.marks[idx], mask)
    if q.class.noscan() {
        gcw.bytes_marked += gc_pkg::size_class_to_size[q.class.sizeclass()] as uint64
        return true
    }
    if q.try_acquire() {
        if gcw.spanq.put(make_obj_ptr(base, obj_index)) {
            if gcphase == G_CMARK {
                if not work.spanq_mask.read(gcw.id as uint32) {
                    work.spanq_mask.set(gcw.id)
                }
                gcw.may_need_worker = true
            }
            gcw.flushed_work = true
        }
    }
    return true
}

// GcWork.try_get_span_fast attempts to get an entire span to scan.
function (mutable w: &GcWork).try_get_span_fast() -> Objptr {
    return w.spanq.try_get_fast()
}

// GcWork.try_get_span attempts to get an entire span to scan.
function (mutable w: &GcWork).try_get_span() -> Objptr {
    {
        let s = w.spanq.try_get_fast()
        if s != 0 {
            return s
        }
    }
    {
        let s = w.spanq.steal(&w.spanq)
        if s != 0 {
            return s
        }
    }
    if work.spanq_mask.read(w.id as uint32) {
        work.spanq_mask.clear(w.id)
    }
    return 0
}

// SpanQueue is a P-local stealable span queue.
struct SpanQueue {
    head: uint32,
    tail: uint32,
    ring: [Objptr; 256],
    puts_since_drain: integer,
    chain: struct { head: &SpanSPMC, tail: atomic::UnsafePointer },
}

// SpanQueue.put_fast tries to put s onto the queue, but may fail if it's full.
function (mutable q: &SpanQueue).put_fast(s: Objptr) -> boolean {
    if q.tail - q.head == q.ring.length() as uint32 {
        return false
    }
    q.ring[q.tail % (q.ring.length() as uint32)] = s
    q.tail += 1
    return true
}

// SpanQueue.put puts s onto the queue.
// Returns whether the caller should spin up a new worker.
function (mutable q: &SpanQueue).put(s: Objptr) -> boolean {
    // SPILL_PERIOD defines how often to check if we should
    // spill some spans, counted in the number of calls to put.
    const SPILL_PERIOD = 64
    // SPILL_MAX defines, at most, how many spans to drain with
    // each spill.
    const SPILL_MAX = 16
    if q.put_fast(s) {
        q.puts_since_drain += 1
        if q.puts_since_drain >= SPILL_PERIOD {
            q.puts_since_drain = 0
            let n = min((q.tail - q.head) / 2, SPILL_MAX)
            if n > 4 and q.chain_empty() {
                q.drain(n)
                return true
            }
        }
        return false
    }
    q.drain((q.ring.length() as uint32) / 2)
    if not q.put_fast(s) {
        throw("failed putFast after drain")
    }
    return true
}

// SpanQueue.flush publishes all spans in the local queue to the spmc chain.
function (mutable q: &SpanQueue).flush() {
    let n = q.tail - q.head
    if n == 0 {
        return
    }
    q.drain(n)
}

// SpanQueue.empty returns true if there's no more work on the queue.
// Not thread-safe. Must only be called by the owner of q.
function (mutable q: &SpanQueue).empty() -> boolean {
    if q.tail - q.head > 0 {
        return false
    }
    return q.chain_empty()
}

// SpanQueue.chain_empty returns true if the spmc chain is empty.
// Thread-safe.
function (mutable q: &SpanQueue).chain_empty() -> boolean {
    let mutable r = q.chain.tail.load() as &SpanSPMC
    while r != nil {
        if not r.empty() {
            return false
        }
        r = r.prev.load() as &SpanSPMC
    }
    return true
}

// SpanQueue.drain publishes n spans from the local queue to the spmc chain.
function (mutable q: &SpanQueue).drain(n: uint32) {
    q.puts_since_drain = 0
    if q.chain.head == nil {
        let r = new_span_spmc(1024)
        q.chain.head = r
        q.chain.tail.store_no_wb(r as unsafe::Pointer)
    }
    if q.try_drain(q.chain.head, n) {
        return
    }
    // Double the size of the next one, up to a maximum.
    // We double each time so we can avoid taking this slow path
    // in the future, which involves a global lock. Ideally we want
    // to hit a steady-state where the deepest any queue goes during
    // a mark phase can fit in the ring.
    // However, we still set a maximum on this. We set the maximum
    // to something large to amortize the cost of lock acquisition, but
    // still at a reasonable size for big heaps and/or a lot of Ps (which
    // tend to be correlated).
    // It's not too bad to burn relatively large-but-fixed amounts of per-P
    // memory if we need to deal with really, really deep queues, since the
    // constants of proportionality are small. Simultaneously, we want to
    // avoid a situation where a single worker ends up queuing O(heap)
    // work and then forever retains a queue of that size.
    const MAX_CAP = (1 << 20) / goarch::PTR_SIZE
    let mutable new_cap = q.chain.head.cap * 2
    if new_cap > MAX_CAP {
        new_cap = MAX_CAP
    }
    let new_head = new_span_spmc(new_cap)
    if not q.try_drain(new_head, n) {
        throw("failed to put span on newly-allocated spanSPMC")
    }
    q.chain.head.prev.store_no_wb(new_head as unsafe::Pointer)
    q.chain.head = new_head
}

// SpanQueue.try_drain attempts to drain n spans from q's local queue to the chain.
// Returns whether it succeeded.
function (mutable q: &SpanQueue).try_drain(mutable r: &SpanSPMC, n: uint32) -> boolean {
    if q.head + n > q.tail {
        throw("attempt to drain too many elements")
    }
    let h = r.head.load()
    let t = r.tail.load()
    let rn = t - h
    if rn + n <= r.cap {
        {
            let mutable i = 0 as uint32
            while i < n {
                *r.slot(t + i) = q.ring[(q.head + i) % (q.ring.length() as uint32)]
                i += 1
            }
        }
        r.tail.store(t + n)
        q.head += n
        return true
    }
    return false
}

// SpanQueue.try_get_fast attempts to get a span from the local queue, but may fail if it's empty,
// returning false.
function (mutable q: &SpanQueue).try_get_fast() -> Objptr {
    if q.tail - q.head == 0 {
        return 0
    }
    let s = q.ring[q.head % (q.ring.length() as uint32)]
    q.head += 1
    return s
}

// SpanQueue.steal takes some spans from the ring chain of another span queue.
// q == q2 is OK.
function (mutable q: &SpanQueue).steal(mutable q2: &SpanQueue) -> Objptr {
    let mutable r = q2.chain.tail.load() as &SpanSPMC
    if r == nil {
        return 0
    }
    loop {
        let r2 = r.prev.load() as &SpanSPMC
        {
            let s = q.refill(r)
            if s != 0 {
                return s
            }
        }
        if r2 == nil {
            return 0
        }
        if q2.chain.tail.compare_and_swap_no_wb(r as unsafe::Pointer, r2 as unsafe::Pointer) {
            r.dead.store(true)
        }
        r = r2
    }
}

// SpanQueue.refill takes some spans from r and puts them into q's local queue.
// One span is removed from the stolen spans and returned on success.
// Failure to steal returns a zero objptr.
// steal is thread-safe with respect to r.
function (mutable q: &SpanQueue).refill(mutable r: &SpanSPMC) -> Objptr {
    if q.tail - q.head != 0 {
        throw("steal with local work available")
    }
    let mutable n: uint32 = 0
    loop {
        let h = r.head.load()
        let t = r.tail.load()
        n = t - h
        n = n - n / 2
        if n == 0 {
            return 0
        }
        if n > r.cap {
            continue
        }
        n = min(n, (q.ring.length() / 2) as uint32)
        {
            let mutable i = 0 as uint32
            while i < n {
                q.ring[i] = *r.slot(h + i)
                i += 1
            }
        }
        if r.head.compare_and_swap(h, h + n) {
            break
        }
    }
    q.head = 0
    q.tail = n
    return q.try_get_fast()
}

// SpanQueue.destroy frees all chains in an empty spanQueue.
// Preconditions:
// - World is stopped.
// - GC is outside of the mark phase.
// - (Therefore) the queue is empty.
function (mutable q: &SpanQueue).destroy() {
    assert_world_stopped()
    if gcphase != G_COFF {
        throw("spanQueue.destroy during the mark phase")
    }
    if not q.empty() {
        throw("spanQueue.destroy on non-empty queue")
    }
    lock_inner(&work.span_spm_cs.lock)
    {
        let mutable r = q.chain.tail.load() as &SpanSPMC
        while r != nil {
            work.span_spm_cs.list.remove(r as unsafe::Pointer)
            r.deinit()
            mheap_.span_spmc_alloc.free(r as unsafe::Pointer)
            r = r.prev.load() as &SpanSPMC
        }
    }
    q.chain.head = nil
    q.chain.tail.store(nil)
    q.puts_since_drain = 0
    unlock_inner(&work.span_spm_cs.lock)
}

// SpanSPMC is a ring buffer of objptrs that represent spans.
// Accessed without a lock.
// Single-producer, multi-consumer. The only producer is the P that owns this
// queue, but any other P may consume from it.
// ## Invariants for memory management
// 1. All spanSPMCs are allocated from mheap_.spanSPMCAlloc.
// 2. All allocated spanSPMCs must be on the work.spanSPMCs list.
// 3. spanSPMCs may only be allocated if gcphase != _GCoff.
// 4. spanSPMCs may only be deallocated if gcphase == _GCoff.
// Invariants (3) and (4) ensure that we do not need to concern ourselves with
// tricky reuse issues that stem from not knowing when a thread is truly done
// with a spanSPMC. For example, two threads could load the same spanSPMC from
// the tail of the chain. One thread is then paused while the other steals the
// last few elements off of it. It's not safe to free at that point since the
// other thread will still inspect that spanSPMC, and we have no way of knowing
// without more complex and/or heavyweight synchronization.
// Instead, we rely on the global synchronization inherent to GC phases, and
// the fact that spanSPMCs are only ever used during the mark phase, to ensure
// memory safety. This means we temporarily waste some memory, but it's only
// until the end of the mark phase.
struct SpanSPMC {
    _: sys::NotInHeap,
    allnode: ListNodeManual_inner,
    dead: atomic::Bool,
    prev: atomic::UnsafePointer,
    head: atomic::Uint32,
    tail: atomic::Uint32,
    cap: uint32,
    ring: &Objptr,
}

//x:linkname new_span_spmc runtime.newSpanSPMC
// new_span_spmc allocates and initializes a new spmc with the provided capacity.
// newSpanSPMC may override the capacity with a larger one if the provided one would
// waste memory.
function new_span_spmc(mutable cap: uint32) -> &SpanSPMC {
    lock_inner(&work.span_spm_cs.lock)
    let mutable r = mheap_.span_spmc_alloc.alloc() as &SpanSPMC
    work.span_spm_cs.list.push(r as unsafe::Pointer)
    unlock_inner(&work.span_spm_cs.lock)
    let page_cap = (phys_page_size_inner / goarch::PTR_SIZE) as uint32
    if cap < page_cap {
        cap = page_cap
    }
    if cap & (cap - 1) != 0 {
        throw("spmc capacity must be a power of 2")
    }
    r.cap = cap
    let ring = sys_alloc((cap as uintptr) * unsafe::sizeof(0 as Objptr), &memstats.gc_misc_sys, "GC span queue")
    atomic::storep_no_wb((&r.ring) as unsafe::Pointer, ring)
    return r
}

// SpanSPMC.empty returns true if the spmc is empty.
// empty is thread-safe.
function (mutable r: &SpanSPMC).empty() -> boolean {
    let h = r.head.load()
    let t = r.tail.load()
    return t == h
}

// SpanSPMC.deinit frees any resources the spanSPMC is holding onto and zeroes it.
function (mutable r: &SpanSPMC).deinit() {
    sys_free(r.ring as unsafe::Pointer, (r.cap as uintptr) * unsafe::sizeof(0 as Objptr), &memstats.gc_misc_sys)
    r.ring = nil
    r.dead.store(false)
    r.prev.store_no_wb(nil)
    r.head.store(0)
    r.tail.store(0)
    r.cap = 0
    r.allnode = ListNodeManual_inner {}
}

// SpanSPMC.slot returns a pointer to slot i%r.cap.
function (r: &SpanSPMC).slot(i: uint32) -> &Objptr {
    let idx = (i & (r.cap - 1)) as uintptr
    return unsafe::add(r.ring as unsafe::Pointer, idx * unsafe::sizeof(0 as Objptr)) as &Objptr
}

//x:linkname free_dead_span_spm_cs runtime.freeDeadSpanSPMCs
// free_dead_span_spm_cs frees dead spanSPMCs back to the OS.
function free_dead_span_spm_cs() {
    lock_inner(&work.span_spm_cs.lock)
    if gcphase != G_COFF or work.span_spm_cs.list.empty() {
        unlock_inner(&work.span_spm_cs.lock)
        return
    }
    let mutable r = work.span_spm_cs.list.head() as &SpanSPMC
    while r != nil {
        let next = r.allnode.next as unsafe::Pointer as &SpanSPMC
        if r.dead.load() {
            work.span_spm_cs.list.remove(r as unsafe::Pointer)
            r.deinit()
            mheap_.span_spmc_alloc.free(r as unsafe::Pointer)
        }
        r = next
    }
    unlock_inner(&work.span_spm_cs.lock)
}

// GcWork.try_steal_span attempts to steal a span from another P's local queue.
// Returns a non-zero objptr on success.
function (mutable w: &GcWork).try_steal_span() -> Objptr {
    let pp = getg_inner().m.p.ptr()
    {
        let mutable enum_val = steal_order.start(cheaprand_inner())
        while not enum_val.done() {
            if not work.spanq_mask.read(enum_val.position()) {
                enum_val.next()
                continue
            }
            let mutable p2 = allp[enum_val.position()]
            if pp == p2 {
                enum_val.next()
                continue
            }
            {
                let s = w.spanq.steal(&p2.gcw.spanq)
                if s != 0 {
                    return s
                }
            }
            work.spanq_mask.clear(enum_val.position() as int32)
            enum_val.next()
        }
    }
    return 0
}

// Objptr consists of a span base and the index of the object in the span.
type Objptr = uintptr

//x:linkname make_obj_ptr runtime.makeObjPtr
// make_obj_ptr creates an objptr from a span base address and an object index.
function make_obj_ptr(span_base: uintptr, obj_index: uint16) -> Objptr {
    if DOUBLE_CHECK_GREEN_TEA and span_base & ((1 << gc_pkg::PAGE_SHIFT) - 1) != 0 {
        throw("created objptr with address that is incorrectly aligned")
    }
    return (span_base | (obj_index as uintptr)) as Objptr
}

function (p: Objptr).span_base() -> uintptr {
    return (p as uintptr) & ~(((1 << gc_pkg::PAGE_SHIFT) - 1) as uintptr)
}

function (p: Objptr).obj_index() -> uint16 {
    return (p as uint16) & ((1 << gc_pkg::PAGE_SHIFT) - 1)
}

//x:linkname scan_span runtime.scanSpan
// scan_span scans objects indicated marks&^scans and then scans those objects,
// queuing the resulting pointers into gcw.
function scan_span(p: Objptr, mutable gcw: &GcWork) {
    let span_base = p.span_base()
    let mutable imb = span_inline_mark_bits_from_base(span_base)
    let spanclass = imb.class
    if spanclass.noscan() {
        throw("noscan object in scanSpan")
    }
    let elemsize = gc_pkg::size_class_to_size[spanclass.sizeclass()] as uintptr
    if imb.release() == SPAN_SCAN_ONE_MARK {
        let obj_index = p.obj_index()
        let bytep = &imb.scans[obj_index / 8]
        let mask = (1 as uint8) << (obj_index % 8)
        if atomic::load8(bytep) & mask != 0 {
            return
        }
        atomic::or8(bytep, mask)
        gcw.bytes_marked += elemsize as uint64
        if debug.gctrace > 1 {
            gcw.stats[spanclass.sizeclass()].sparse_objs_scanned += 1
        }
        let b = span_base + (obj_index as uintptr) * elemsize
        scan_object_small(span_base, b, elemsize, gcw)
        return
    }
    let div_magic = gc_pkg::size_class_to_div_magic[spanclass.sizeclass()] as uint64
    let mutable usable_span_size = (gc_pkg::PAGE_SIZE - unsafe::sizeof(SpanInlineMarkBits {})) as uint64
    if not spanclass.noscan() {
        usable_span_size -= gc_pkg::PAGE_SIZE / goarch::PTR_SIZE / 8
    }
    let nelems = ((usable_span_size * div_magic) >> 32) as uint16
    let mutable to_scan: gc_pkg::ObjMask = gc_pkg::ObjMask::zero()
    let objs_marked = span_set_scans(span_base, nelems, imb, &to_scan)
    if objs_marked == 0 {
        return
    }
    gcw.bytes_marked += (objs_marked as uint64) * (elemsize as uint64)
    if not scan::has_fast_scan_span_packed() or objs_marked < (nelems / 8) as integer {
        if debug.gctrace > 1 {
            gcw.stats[spanclass.sizeclass()].spans_sparse_scanned += 1
            gcw.stats[spanclass.sizeclass()].span_objs_sparse_scanned += objs_marked as uint64
        }
        scan_objects_small(span_base, elemsize, nelems, gcw, &to_scan)
        return
    }
    let nptrs = scan::scan_span_packed(span_base as unsafe::Pointer, &gcw.ptr_buf[0], &to_scan, spanclass.sizeclass() as uintptr, span_ptr_mask_unsafe(span_base))
    gcw.heap_scan_work += (objs_marked as int64) * (elemsize as int64)
    if debug.gctrace > 1 {
        gcw.stats[spanclass.sizeclass()].spans_dense_scanned += 1
        gcw.stats[spanclass.sizeclass()].span_objs_dense_scanned += objs_marked as uint64
    }
    for p in gcw.ptr_buf[..<nptrs] {
        if not try_defer_to_span_scan(p, gcw) {
            {
                let (obj, span, obj_index) = find_object(p, 0, 0)
                if obj != 0 {
                    greyobject(obj, 0, 0, span, gcw, obj_index)
                }
            }
        }
    }
}

//x:linkname span_set_scans runtime.spanSetScans
// span_set_scans sets any unset mark bits that have their mark bits set in the inline mark bits.
// toScan is populated with bits indicating whether a particular mark bit was set.
// Returns the number of objects marked, which could be zero.
function span_set_scans(span_base: uintptr, nelems: uint16, mutable imb: &SpanInlineMarkBits, mutable to_scan: &gc_pkg::ObjMask) -> integer {
    let (mutable arena, page_idx, page_mask) = page_index_of(span_base)
    if arena.page_marks[page_idx] & page_mask == 0 {
        atomic::or8(&arena.page_marks[page_idx], page_mask)
    }
    let bytes = div_round_up(nelems as uintptr, 8)
    let mutable objs_marked = 0
    let imb_marks = (&imb.marks) as unsafe::Pointer as &gc_pkg::ObjMask
    let mutable imb_scans = (&imb.scans) as unsafe::Pointer as &gc_pkg::ObjMask
    {
        let mutable i = 0 as uintptr
        while i < bytes {
            let mutable scans = atomic::loaduintptr(&imb_scans[i / goarch::PTR_SIZE])
            let mutable marks = imb_marks[i / goarch::PTR_SIZE]
            scans = bswap_if_big_endian(scans)
            marks = bswap_if_big_endian(marks)
            if i / goarch::PTR_SIZE == ((imb.marks.length() + 1) as uintptr) / goarch::PTR_SIZE - 1 {
                scans &= ~((0xff << ((goarch::PTR_SIZE - 1) * 8)) as uintptr)
                marks &= ~((0xff << ((goarch::PTR_SIZE - 1) * 8)) as uintptr)
            }
            let mutable to_grey = marks & ~scans
            to_scan[i / goarch::PTR_SIZE] = to_grey
            if to_grey != 0 {
                to_grey = bswap_if_big_endian(to_grey)
                if goarch::PTR_SIZE == 4 {
                    atomic::or32((&imb_scans[i / goarch::PTR_SIZE]) as unsafe::Pointer as &uint32, to_grey as uint32)
                } else {
                    atomic::or64((&imb_scans[i / goarch::PTR_SIZE]) as unsafe::Pointer as &uint64, to_grey as uint64)
                }
            }
            objs_marked += sys::ones_count64(to_grey as uint64)
            i += goarch::PTR_SIZE
        }
    }
    return objs_marked
}

//x:linkname scan_object_small runtime.scanObjectSmall
function scan_object_small(span_base: uintptr, b: uintptr, obj_size: uintptr, mutable gcw: &GcWork) {
    let (hbits_base, _) = span_heap_bits_range(span_base, gc_pkg::PAGE_SIZE, obj_size)
    let hbits = hbits_base as unsafe::Pointer as &byte
    let mutable ptr_bits = extract_heap_bits_small(hbits, span_base, b, obj_size)
    gcw.heap_scan_work += (sys::len64(ptr_bits as uint64) * goarch::PTR_SIZE) as int64
    let mutable nptrs = 0
    let n = sys::ones_count64(ptr_bits as uint64)
    for _ in 0..<n {
        let k = sys::trailing_zeros64(ptr_bits as uint64)
        ptr_bits &= ~(1 << k)
        let addr = b + (k as uintptr) * goarch::PTR_SIZE
        sys::prefetch(addr)
        gcw.ptr_buf[nptrs] = addr
        nptrs += 1
    }
    for p in gcw.ptr_buf[..<nptrs] {
        p = *(p as unsafe::Pointer as &uintptr)
        if p == 0 {
            continue
        }
        if not try_defer_to_span_scan(p, gcw) {
            {
                let (obj, span, obj_index) = find_object(p, 0, 0)
                if obj != 0 {
                    greyobject(obj, 0, 0, span, gcw, obj_index)
                }
            }
        }
    }
}

//x:linkname scan_objects_small runtime.scanObjectsSmall
function scan_objects_small(base: uintptr, obj_size: uintptr, elems: uint16, mutable gcw: &GcWork, scans: &gc_pkg::ObjMask) {
    let mutable nptrs = 0
    for (i, bits) in scans {
        if i * (goarch::PTR_SIZE * 8) > elems as integer {
            break
        }
        let n = sys::ones_count64(bits as uint64)
        let (hbits_base, _) = span_heap_bits_range(base, gc_pkg::PAGE_SIZE, obj_size)
        let hbits = hbits_base as unsafe::Pointer as &byte
        for _ in 0..<n {
            let j = sys::trailing_zeros64(bits as uint64)
            bits &= ~(1 << j)
            let b = base + ((i * (goarch::PTR_SIZE * 8) + j) as uintptr) * obj_size
            let mutable ptr_bits = extract_heap_bits_small(hbits, base, b, obj_size)
            gcw.heap_scan_work += (sys::len64(ptr_bits as uint64) * goarch::PTR_SIZE) as int64
            let n = sys::ones_count64(ptr_bits as uint64)
            for _ in 0..<n {
                let k = sys::trailing_zeros64(ptr_bits as uint64)
                ptr_bits &= ~(1 << k)
                let addr = b + (k as uintptr) * goarch::PTR_SIZE
                sys::prefetch(addr)
                gcw.ptr_buf[nptrs] = addr
                nptrs += 1
            }
        }
    }
    for p in gcw.ptr_buf[..<nptrs] {
        p = *(p as unsafe::Pointer as &uintptr)
        if p == 0 {
            continue
        }
        if not try_defer_to_span_scan(p, gcw) {
            {
                let (obj, span, obj_index) = find_object(p, 0, 0)
                if obj != 0 {
                    greyobject(obj, 0, 0, span, gcw, obj_index)
                }
            }
        }
    }
}

//x:linkname extract_heap_bits_small runtime.extractHeapBitsSmall
function extract_heap_bits_small(hbits: &byte, span_base: uintptr, addr: uintptr, elemsize: uintptr) -> uintptr {
    let i = (addr - span_base) / goarch::PTR_SIZE / PTR_BITS
    let j = (addr - span_base) / goarch::PTR_SIZE % PTR_BITS
    let bits = elemsize / goarch::PTR_SIZE
    let word0 = addb(hbits, goarch::PTR_SIZE * (i + 0)) as unsafe::Pointer as &uintptr
    let word1 = addb(hbits, goarch::PTR_SIZE * (i + 1)) as unsafe::Pointer as &uintptr
    let mutable read: uintptr = 0
    if j + bits > PTR_BITS {
        let bits0 = PTR_BITS - j
        let bits1 = bits - bits0
        read = *word0 >> j
        read |= (*word1 & ((1 << bits1) - 1)) << bits0
    } else {
        read = (*word0 >> j) & ((1 << bits) - 1)
    }
    return read
}

//x:linkname span_ptr_mask_unsafe runtime.spanPtrMaskUnsafe
// span_ptr_mask_unsafe returns the pointer mask for a span with inline mark bits.
// The caller must ensure spanBase is the base of a span that:
// - 1 page in size,
// - Uses inline mark bits,
// - Contains pointers.
function span_ptr_mask_unsafe(span_base: uintptr) -> &gc_pkg::PtrMask {
    let base = span_base + gc_pkg::PAGE_SIZE - unsafe::sizeof(gc_pkg::PtrMask::zero()) - unsafe::sizeof(SpanInlineMarkBits {})
    return base as unsafe::Pointer as &gc_pkg::PtrMask
}

struct SizeClassScanStats {
    spans_dense_scanned: uint64,
    span_objs_dense_scanned: uint64,
    spans_sparse_scanned: uint64,
    span_objs_sparse_scanned: uint64,
    sparse_objs_scanned: uint64,
}

//x:linkname dump_scan_stats runtime.dumpScanStats
function dump_scan_stats() {
    let mutable spans_dense_scanned: uint64 = 0
    let mutable span_objs_dense_scanned: uint64 = 0
    let mutable spans_sparse_scanned: uint64 = 0
    let mutable span_objs_sparse_scanned: uint64 = 0
    let mutable sparse_objs_scanned: uint64 = 0
    for stats in memstats.last_scan_stats {
        spans_dense_scanned += stats.spans_dense_scanned
        span_objs_dense_scanned += stats.span_objs_dense_scanned
        spans_sparse_scanned += stats.spans_sparse_scanned
        span_objs_sparse_scanned += stats.span_objs_sparse_scanned
        sparse_objs_scanned += stats.sparse_objs_scanned
    }
    let total_objs = sparse_objs_scanned + span_objs_sparse_scanned + span_objs_dense_scanned
    let total_spans = spans_sparse_scanned + spans_dense_scanned
    print("scan: total ", sparse_objs_scanned, "+", span_objs_sparse_scanned, "+", span_objs_dense_scanned, "=", total_objs, " objs")
    print(", ", spans_sparse_scanned, "+", spans_dense_scanned, "=", total_spans, " spans\n")
    for (i, stats) in memstats.last_scan_stats {
        if stats == (SizeClassScanStats {}) {
            continue
        }
        let total_objs = stats.sparse_objs_scanned + stats.span_objs_sparse_scanned + stats.span_objs_dense_scanned
        let total_spans = stats.spans_sparse_scanned + stats.spans_dense_scanned
        if i == 0 {
            print("scan: class L ")
        } else {
            print("scan: class ", gc_pkg::size_class_to_size[i], "B ")
        }
        print(stats.sparse_objs_scanned, "+", stats.span_objs_sparse_scanned, "+", stats.span_objs_dense_scanned, "=", total_objs, " objs")
        print(", ", stats.spans_sparse_scanned, "+", stats.spans_dense_scanned, "=", total_spans, " spans\n")
    }
}

function (w: &GcWork).flush_scan_stats(mutable dst: &[SizeClassScanStats; gc_pkg::NUM_SIZE_CLASSES]) {
    for i in 0..<w.stats.length() {
        dst[i].spans_dense_scanned += w.stats[i].spans_dense_scanned
        dst[i].span_objs_dense_scanned += w.stats[i].span_objs_dense_scanned
        dst[i].spans_sparse_scanned += w.stats[i].spans_sparse_scanned
        dst[i].span_objs_sparse_scanned += w.stats[i].span_objs_sparse_scanned
        dst[i].sparse_objs_scanned += w.stats[i].sparse_objs_scanned
    }
    w.stats[..].clear()
}

//x:linkname gc_mark_work_available runtime.gcMarkWorkAvailable
// gc_mark_work_available reports whether there's any non-local work available to do.
// This is a heavyweight check and must only be used for correctness, not
// as a hint.
function gc_mark_work_available() -> boolean {
    if not work.full.empty() {
        return true
    }
    if work.markroot_next.load() < work.markroot_jobs.load() {
        return true
    }
    if work.spanq_mask.any() {
        return true
    }
    return false
}

//x:linkname scan_object runtime.scanObject
// scan_object scans the object starting at b, adding pointers to gcw.
// b must point to the beginning of a heap object or an oblet.
// scanObject consults the GC bitmap for the pointer mask and the
// spans for the size of the object.
// Used only for !gcUsesSpanInlineMarkBits spans, but supports all
// object sizes and is safe to be called on all heap objects.
//x:nowritebarrier
function scan_object(b: uintptr, mutable gcw: &GcWork) {
    sys::prefetch(b)
    let mutable s = span_of_unchecked(b)
    let mutable n = s.elemsize
    if n == 0 {
        throw("scanObject n == 0")
    }
    if s.spanclass.noscan() {
        throw("scanObject of a noscan object")
    }
    let mutable tp = TypePointers {}
    if n > MAX_OBLET_BYTES {
        if b == s.base() {
            {
                let mutable oblet = b + MAX_OBLET_BYTES
                while oblet < s.base() + s.elemsize {
                    if not gcw.put_obj_fast(oblet) {
                        gcw.put_obj(oblet)
                    }
                    oblet += MAX_OBLET_BYTES
                }
            }
        }
        n = s.base() + s.elemsize - b
        n = min(n, MAX_OBLET_BYTES)
        tp = s.type_pointers_of_unchecked(s.base())
        tp = tp.fast_forward(b - tp.addr, b + n)
    } else {
        tp = s.type_pointers_of_unchecked(b)
    }
    let mutable scan_size: uintptr = 0
    loop {
        let mutable addr: uintptr = 0
        {
            (tp, addr) = tp.next_fast()
            if addr == 0 {
                {
                    (tp, addr) = tp.next(b + n)
                    if addr == 0 {
                        break
                    }
                }
            }
        }
        scan_size = addr - b + goarch::PTR_SIZE
        let obj = *(addr as unsafe::Pointer as &uintptr)
        if obj != 0 and obj - b >= n {
            if not try_defer_to_span_scan(obj, gcw) {
                {
                    let (obj, span, obj_index) = find_object(obj, b, addr - b)
                    if obj != 0 {
                        greyobject(obj, b, addr - b, span, gcw, obj_index)
                    }
                }
            }
        }
    }
    gcw.bytes_marked += n as uint64
    gcw.heap_scan_work += scan_size as int64
    if debug.gctrace > 1 {
        gcw.stats[s.spanclass.sizeclass()].sparse_objs_scanned += 1
    }
}
