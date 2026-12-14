// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Garbage collector: sweeping
// The sweeper consists of two different algorithms:
//
// * The object reclaimer finds and frees unmarked slots in spans. It
//   can free a whole span if none of the objects are marked, but that
//   isn't its goal. This can be driven either synchronously by
//   mcentral.cacheSpan for mcentral spans, or asynchronously by
//   sweepone, which looks at all the mcentral lists.
//
// * The span reclaimer looks for spans that contain no marked objects
//   and frees whole spans. This is a separate algorithm because
//   freeing whole spans is the hardest task for the object reclaimer,
//   but is critical when allocating new spans. The entry point for
//   this is mheap_.reclaim and it's driven by a sequential scan of
//   the page marks bitmap in the heap arenas.
//
// Both algorithms ultimately call mspan.sweep, which sweeps a single
// heap span.

// Translated from go1.27.5 src/runtime/mgcsweep.go
module runtime

import internal.runtime.atomic
import unsafe
import internal.abi

let mutable sweep = Sweepdata {}

// State of background sweep.
struct Sweepdata {
    lock: Mutex,
    g: &G,
    parked: boolean,
    active: ActiveSweep,
    central_index: SweepClass,
}

// SweepClass is a spanClass and one bit to represent whether we're currently
// sweeping partial or full spans.
type SweepClass = uint32

const NUM_SWEEP_CLASSES = NUM_SPAN_CLASSES * 2

const SWEEP_CLASS_DONE: SweepClass = (~(0 as uint32)) as SweepClass

function (s: &SweepClass).load() -> SweepClass {
    return atomic::load(s as &uint32) as SweepClass
}

function (mutable s: &SweepClass).update(s_new: SweepClass) {
    let mutable s_old = s.load()
    while s_old < s_new and not atomic::cas(s as &uint32, s_old as uint32, s_new as uint32) {
        s_old = s.load()
    }
}

function (s: &SweepClass).clear() {
    atomic::store(s as &uint32, 0)
}

// SweepClass.split returns the underlying span class as well as
// whether we're interested in the full or partial
// unswept lists for that class, indicated as a boolean
// (true means "full").
function (s: SweepClass).split() -> (SpanClass, boolean) {
    return ((s >> 1) as SpanClass, s & 1 == 0)
}

// Mheap.next_span_for_sweep finds and pops the next span for sweeping from the
// central sweep buffers. It returns ownership of the span to the caller.
// Returns nil if no such span exists.
function (mutable h: &Mheap).next_span_for_sweep() -> &Mspan {
    let sg = h.sweepgen
    {
        let mutable sc = sweep.central_index.load()
        while sc < NUM_SWEEP_CLASSES {
            let (spc, full) = sc.split()
            let mutable c = &h.central[spc].mcentral
            let mutable s: &Mspan = nil
            if full {
                s = c.full_unswept(sg).pop()
            } else {
                s = c.partial_unswept(sg).pop()
            }
            if s != nil {
                sweep.central_index.update(sc)
                return s
            }
            sc += 1
        }
    }
    sweep.central_index.update(SWEEP_CLASS_DONE)
    return nil
}

const SWEEP_DRAINED_MASK = 1 << 31

// ActiveSweep is a type that captures whether sweeping
// is done, and whether there are any outstanding sweepers.
// Every potential sweeper must call begin() before they look
// for work, and end() after they've finished sweeping.
struct ActiveSweep {
    state: atomic::Uint32,
}

// ActiveSweep.begin registers a new sweeper. Returns a sweepLocker
// for acquiring spans for sweeping. Any outstanding sweeper blocks
// sweep termination.
// If the sweepLocker is invalid, the caller can be sure that all
// outstanding sweep work has been drained, so there is nothing left
// to sweep. Note that there may be sweepers currently running, so
// this does not indicate that all sweeping has completed.
// Even if the sweepLocker is invalid, its sweepGen is always valid.
function (mutable a: &ActiveSweep).begin() -> SweepLocker {
    loop {
        let state = a.state.load()
        if state & SWEEP_DRAINED_MASK != 0 {
            return SweepLocker { sweep_gen: mheap_.sweepgen, valid: false }
        }
        if a.state.compare_and_swap(state, state + 1) {
            return SweepLocker { sweep_gen: mheap_.sweepgen, valid: true }
        }
    }
}

// ActiveSweep.end deregisters a sweeper. Must be called once for each time
// begin is called if the sweepLocker is valid.
function (mutable a: &ActiveSweep).end(sl: SweepLocker) {
    if sl.sweep_gen != mheap_.sweepgen {
        throw("sweeper left outstanding across sweep generations")
    }
    loop {
        let state = a.state.load()
        if (state & ~(SWEEP_DRAINED_MASK as uint32)) - 1 >= SWEEP_DRAINED_MASK {
            throw("mismatched begin/end of activeSweep")
        }
        if a.state.compare_and_swap(state, state - 1) {
            if state - 1 != SWEEP_DRAINED_MASK {
                return
            }
            if debug.gcpacertrace > 0 {
                let live = gc_controller.heap_live.load()
                print("pacer: sweep done at heap size ", live >> 20, "MB; allocated ", (live - mheap_.sweep_heap_live_basis) >> 20, "MB during sweep; swept ", mheap_.pages_swept.load(), " pages at ", mheap_.sweep_pages_per_byte, " pages/byte\n")
            }
            gc_cleanups.flush()
            return
        }
    }
}

// ActiveSweep.mark_drained marks the active sweep cycle as having drained
// all remaining work. This is safe to be called concurrently
// with all other methods of activeSweep, though may race.
// Returns true if this call was the one that actually performed
// the mark.
function (mutable a: &ActiveSweep).mark_drained() -> boolean {
    loop {
        let state = a.state.load()
        if state & SWEEP_DRAINED_MASK != 0 {
            return false
        }
        if a.state.compare_and_swap(state, state | SWEEP_DRAINED_MASK) {
            return true
        }
    }
}

// ActiveSweep.sweepers returns the current number of active sweepers.
function (mutable a: &ActiveSweep).sweepers() -> uint32 {
    return a.state.load() & ~(SWEEP_DRAINED_MASK as uint32)
}

// ActiveSweep.is_done returns true if all sweep work has been drained and no more
// outstanding sweepers exist. That is, when the sweep phase is
// completely done.
function (mutable a: &ActiveSweep).is_done() -> boolean {
    return a.state.load() == SWEEP_DRAINED_MASK
}

// ActiveSweep.reset sets up the activeSweep for the next sweep cycle.
// The world must be stopped.
function (mutable a: &ActiveSweep).reset() {
    assert_world_stopped()
    a.state.store(0)
}

// finishsweep_m ensures that all spans are swept.
// The world must be stopped. This ensures there are no sweeps in
// progress.
//go:nowritebarrier
function finishsweep_m() {
    assert_world_stopped()
    while sweepone() != ~(0 as uintptr) {
    }
    if sweep.active.sweepers() != 0 {
        throw("active sweepers found at start of mark phase")
    }
    let sg = mheap_.sweepgen
    for i in 0..<mheap_.central.length() {
        let mutable c = &mheap_.central[i].mcentral
        c.partial_unswept(sg).reset()
        c.full_unswept(sg).reset()
    }
    scavenger.wake()
    next_mark_bit_arena_epoch()
}

function bgsweep(c: Channel<integer>) {
    sweep.g = getg()
    lock_init(&sweep.lock, LOCK_RANK_SWEEP)
    lock(&sweep.lock)
    sweep.parked = true
    c.send(1)
    goparkunlock(&sweep.lock, WAIT_REASON_GC_SWEEP_WAIT, TRACE_BLOCK_GC_SWEEP, 1)
    loop {
        // bgsweep attempts to be a "low priority" task by intentionally
        // yielding time. It's OK if it doesn't run, because tasks allocating
        // memory will sweep and ensure that all spans are swept before the next
        // GC cycle. We really only want to run when we're idle.
        // However, calling Gosched after each span swept produces a tremendous
        // amount of tracing events, sometimes up to 50% of events in a trace. It's
        // also inefficient to call into the scheduler so much because sweeping a
        // single span is in general a very fast operation, taking as little as 30 ns
        // on modern hardware. (See #54767.)
        // As a result, bgsweep sweeps in batches, and only calls into the scheduler
        // at the end of every batch. Furthermore, it only yields its time if there
        // isn't spare idle time available on other cores. If there's available idle
        // time, helping to sweep can reduce allocation latencies by getting ahead of
        // the proportional sweeper and having spans ready to go for allocation.
        const SWEEP_BATCH_SIZE = 10
        let mutable n_swept = 0
        while sweepone() != ~(0 as uintptr) {
            n_swept += 1
            if n_swept % SWEEP_BATCH_SIZE == 0 {
                gosched_if_busy()
            }
        }
        while free_some_wbufs(true) {
            gosched_if_busy()
        }
        free_dead_span_spm_cs()
        lock(&sweep.lock)
        if not is_sweep_done() {
            unlock(&sweep.lock)
            gosched_if_busy()
            continue
        }
        sweep.parked = true
        goparkunlock(&sweep.lock, WAIT_REASON_GC_SWEEP_WAIT, TRACE_BLOCK_GC_SWEEP, 1)
    }
}

// SweepLocker acquires sweep ownership of spans.
struct SweepLocker {
    sweep_gen: uint32,
    valid: boolean,
}

// SweepLocked represents sweep ownership of a span.
struct SweepLocked {
    mspan: &Mspan,
}

function (self_recv: SweepLocked).alloc_bits_for_index(alloc_bit_index: uintptr) -> MarkBits {
    return self_recv.mspan.alloc_bits_for_index(alloc_bit_index)
}

function (self_recv: SweepLocked).base() -> uintptr {
    return self_recv.mspan.base()
}

function (self_recv: SweepLocked).count_alloc() -> integer {
    return self_recv.mspan.count_alloc()
}

function (self_recv: SweepLocked).dec_pin_counter(offset: uintptr) -> boolean {
    return self_recv.mspan.dec_pin_counter(offset)
}

function (self_recv: SweepLocked).divide_by_elem_size(n: uintptr) -> uintptr {
    return self_recv.mspan.divide_by_elem_size(n)
}

function (self_recv: SweepLocked).ensure_swept() {
    self_recv.mspan.ensure_swept()
}

function (self_recv: SweepLocked).get_pinner_bits() -> &PinnerBits {
    return self_recv.mspan.get_pinner_bits()
}

function (self_recv: SweepLocked).heap_bits() -> [uintptr] {
    return self_recv.mspan.heap_bits()
}

function (self_recv: SweepLocked).heap_bits_small_for_addr(addr: uintptr) -> uintptr {
    return self_recv.mspan.heap_bits_small_for_addr(addr)
}

function (self_recv: SweepLocked).in_list() -> boolean {
    return self_recv.mspan.in_list()
}

function (self_recv: SweepLocked).inc_pin_counter(offset: uintptr) {
    self_recv.mspan.inc_pin_counter(offset)
}

function (self_recv: SweepLocked).init(base: uintptr, npages: uintptr) {
    self_recv.mspan.init(base, npages)
}

function (self_recv: SweepLocked).init_heap_bits() {
    self_recv.mspan.init_heap_bits()
}

function (self_recv: SweepLocked).init_inline_mark_bits() {
    self_recv.mspan.init_inline_mark_bits()
}

function (self_recv: SweepLocked).inline_mark_bits() -> &SpanInlineMarkBits {
    return self_recv.mspan.inline_mark_bits()
}

function (self_recv: SweepLocked).is_free(index: uintptr) -> boolean {
    return self_recv.mspan.is_free(index)
}

function (self_recv: SweepLocked).is_free_or_newly_allocated(index: uintptr) -> boolean {
    return self_recv.mspan.is_free_or_newly_allocated(index)
}

function (self_recv: SweepLocked).is_unused_user_arena_chunk() -> boolean {
    return self_recv.mspan.is_unused_user_arena_chunk()
}

function (self_recv: SweepLocked).mark_bits_for_base() -> MarkBits {
    return self_recv.mspan.mark_bits_for_base()
}

function (self_recv: SweepLocked).mark_bits_for_index(obj_index: uintptr) -> MarkBits {
    return self_recv.mspan.mark_bits_for_index(obj_index)
}

function (self_recv: SweepLocked).move_inline_marks(dst: &GcBits) {
    self_recv.mspan.move_inline_marks(dst)
}

function (self_recv: SweepLocked).new_pinner_bits() -> &PinnerBits {
    return self_recv.mspan.new_pinner_bits()
}

function (self_recv: SweepLocked).next_free_index() -> uint16 {
    return self_recv.mspan.next_free_index()
}

function (self_recv: SweepLocked).obj_base(addr: uintptr) -> uintptr {
    return self_recv.mspan.obj_base(addr)
}

function (self_recv: SweepLocked).obj_index(p: uintptr) -> uintptr {
    return self_recv.mspan.obj_index(p)
}

function (self_recv: SweepLocked).pinner_bit_size() -> uintptr {
    return self_recv.mspan.pinner_bit_size()
}

function (self_recv: SweepLocked).refill_alloc_cache(which_byte: uint16) {
    self_recv.mspan.refill_alloc_cache(which_byte)
}

function (self_recv: SweepLocked).refresh_pinner_bits() {
    self_recv.mspan.refresh_pinner_bits()
}

function (self_recv: SweepLocked).report_zombies() {
    self_recv.mspan.report_zombies()
}

function (self_recv: SweepLocked).scanned_bits_for_index(obj_index: uintptr) -> MarkBits {
    return self_recv.mspan.scanned_bits_for_index(obj_index)
}

function (self_recv: SweepLocked).set_pinner_bits(p: &PinnerBits) {
    self_recv.mspan.set_pinner_bits(p)
}

function (self_recv: SweepLocked).set_user_arena_chunk_to_fault() {
    self_recv.mspan.set_user_arena_chunk_to_fault()
}

function (self_recv: SweepLocked).special_find_splice_point(offset: uintptr, kind: byte) -> (&&Special, boolean) {
    return self_recv.mspan.special_find_splice_point(offset, kind)
}

function (self_recv: SweepLocked).type_pointers_of(addr: uintptr, size: uintptr) -> TypePointers {
    return self_recv.mspan.type_pointers_of(addr, size)
}

function (self_recv: SweepLocked).type_pointers_of_type(typ: &abi::Type, addr: uintptr) -> TypePointers {
    return self_recv.mspan.type_pointers_of_type(typ, addr)
}

function (self_recv: SweepLocked).type_pointers_of_unchecked(addr: uintptr) -> TypePointers {
    return self_recv.mspan.type_pointers_of_unchecked(addr)
}

function (self_recv: SweepLocked).user_arena_next_free(typ: &Type, cap: integer) -> unsafe::Pointer {
    return self_recv.mspan.user_arena_next_free(typ, cap)
}

function (self_recv: SweepLocked).write_heap_bits_small(x: uintptr, data_size: uintptr, typ: &Type) -> uintptr {
    return self_recv.mspan.write_heap_bits_small(x, data_size, typ)
}

function (self_recv: SweepLocked).write_user_arena_heap_bits(addr: uintptr) -> WriteUserArenaHeapBits {
    return self_recv.mspan.write_user_arena_heap_bits(addr)
}

// SweepLocker.try_acquire attempts to acquire sweep ownership of span s. If it
// successfully acquires ownership, it blocks sweep completion.
function (l: &SweepLocker).try_acquire(mutable s: &Mspan) -> (SweepLocked, boolean) {
    if not l.valid {
        throw("use of invalid sweepLocker")
    }
    if atomic::load(&s.sweepgen) != l.sweep_gen - 2 {
        return (SweepLocked {}, false)
    }
    if not atomic::cas(&s.sweepgen, l.sweep_gen - 2, l.sweep_gen - 1) {
        return (SweepLocked {}, false)
    }
    return (SweepLocked { mspan: s }, true)
}

// sweepone sweeps some unswept heap span and returns the number of pages returned
// to the heap, or ^uintptr(0) if there was nothing to sweep.
function sweepone() -> uintptr {
    let mutable gp = getg()
    gp.m.locks += 1
    let mutable sl = sweep.active.begin()
    if not sl.valid {
        gp.m.locks -= 1
        return ~(0 as uintptr)
    }
    let mutable npages = ~(0 as uintptr)
    let mutable no_more_work: boolean = false
    loop {
        let mutable s = mheap_.next_span_for_sweep()
        if s == nil {
            no_more_work = sweep.active.mark_drained()
            break
        }
        {
            let state = s.state.get()
            if state != M_SPAN_IN_USE {
                if not (s.sweepgen == sl.sweep_gen or s.sweepgen == sl.sweep_gen + 3) {
                    print("runtime: bad span s.state=", state, " s.sweepgen=", s.sweepgen, " sweepgen=", sl.sweep_gen, "\n")
                    throw("non in-use span in unswept list")
                }
                continue
            }
        }
        {
            let (mutable s, ok) = sl.try_acquire(s)
            if ok {
                npages = s.mspan.npages
                if s.sweep(false) {
                    mheap_.reclaim_credit.add(npages)
                } else {
                    npages = 0
                }
                break
            }
        }
    }
    sweep.active.end(sl)
    if no_more_work {
        if debug.scavtrace > 0 {
            systemstack(function() {
                lock(&mheap_.lock)
                let released_bg = mheap_.pages.scav.released_bg.load()
                let released_eager = mheap_.pages.scav.released_eager.load()
                print_scav_trace(released_bg, released_eager, false)
                mheap_.pages.scav.released_bg.add(-released_bg)
                mheap_.pages.scav.released_eager.add(-released_eager)
                unlock(&mheap_.lock)
            })
        }
        scavenger.ready()
    }
    gp.m.locks -= 1
    return npages
}

// is_sweep_done reports whether all spans are swept.
// Note that this condition may transition from false to true at any
// time as the sweeper runs. It may transition from true to false if a
// GC runs; to prevent that the caller must be non-preemptible or must
// somehow block GC progress.
function is_sweep_done() -> boolean {
    return sweep.active.is_done()
}

// Returns only when span s has been swept.
//go:nowritebarrier
function (mutable s: &Mspan).ensure_swept() {
    let gp = getg()
    if gp.m.locks == 0 and gp.m.mallocing == 0 and gp != gp.m.g0 {
        throw("mspan.ensureSwept: m is not locked")
    }
    let mutable sl = sweep.active.begin()
    if sl.valid {
        {
            let (mutable s, ok) = sl.try_acquire(s)
            if ok {
                s.sweep(false)
                sweep.active.end(sl)
                return
            }
        }
        sweep.active.end(sl)
    }
    loop {
        let spangen = atomic::load(&s.sweepgen)
        if spangen == sl.sweep_gen or spangen == sl.sweep_gen + 3 {
            break
        }
        osyield()
    }
}

// SweepLocked.sweep frees or collects finalizers for blocks not marked in the mark phase.
// It clears the mark bits in preparation for the next GC round.
// Returns true if the span was returned to heap.
// If preserve=true, don't return it to heap nor relink in mcentral lists;
// caller takes care of it.
function (mutable sl: &SweepLocked).sweep(preserve: boolean) -> boolean {
    let gp = getg()
    if gp.m.locks == 0 and gp.m.mallocing == 0 and gp != gp.m.g0 {
        throw("mspan.sweep: m is not locked")
    }
    let mutable s = sl.mspan
    if not preserve {
        sl.mspan = nil
    }
    let sweepgen = mheap_.sweepgen
    {
        let state = s.state.get()
        if state != M_SPAN_IN_USE or s.sweepgen != sweepgen - 1 {
            print("mspan.sweep: state=", state, " sweepgen=", s.sweepgen, " mheap.sweepgen=", sweepgen, "\n")
            throw("mspan.sweep: bad span state")
        }
    }
    let trace = trace_acquire()
    if trace.ok() {
        trace.gc_sweep_span(s.npages * PAGE_SIZE_inner)
        trace_release(trace)
    }
    mheap_.pages_swept.add(s.npages as int64)
    let spc = s.spanclass
    let size = s.elemsize
    let had_specials = s.specials != nil
    let mutable siter = new_specials_iter(s)
    while siter.valid() {
        let obj_index = siter.s.offset / size
        let p = s.base() + obj_index * size
        let mbits = s.mark_bits_for_index(obj_index)
        if not mbits.is_marked() {
            let mutable has_fin_and_revived = false
            let end_offset = p - s.base() + size
            {
                let mutable tmp = siter.s
                while tmp != nil and tmp.offset < end_offset {
                    if tmp.kind == KIND_SPECIAL_FINALIZER {
                        mbits.set_marked_non_atomic()
                        has_fin_and_revived = true
                        break
                    }
                    tmp = tmp.next
                }
            }
            if has_fin_and_revived {
                while siter.valid() and siter.s.offset < end_offset {
                    let special = siter.s
                    let p = s.base() + special.offset
                    if special.kind == KIND_SPECIAL_FINALIZER or special.kind == KIND_SPECIAL_WEAK_HANDLE {
                        siter.unlink_and_next()
                        free_special(special, p as unsafe::Pointer, size)
                    } else {
                        siter.next()
                    }
                }
            } else {
                while siter.valid() and siter.s.offset < end_offset {
                    let special = siter.s
                    let p = s.base() + special.offset
                    siter.unlink_and_next()
                    free_special(special, p as unsafe::Pointer, size)
                }
            }
        } else {
            if siter.s.kind == KIND_SPECIAL_REACHABLE {
                let special = siter.unlink_and_next()
                (special as unsafe::Pointer as &SpecialReachable).reachable = true
                free_special(special, p as unsafe::Pointer, size)
            } else {
                siter.next()
            }
        }
    }
    if had_specials and s.specials == nil {
        span_has_no_specials(s)
    }
    if trace_alloc_free_enabled() or debug.clobberfree != 0 or RACEENABLED or MSANENABLED or ASANENABLED {
        let mutable mbits = s.mark_bits_for_base()
        let mutable abits = s.alloc_bits_for_index(0)
        {
            let mutable i = 0 as uintptr
            while i < s.nelems as uintptr {
                if not mbits.is_marked() and (abits.index < s.freeindex as uintptr or abits.is_marked()) {
                    let x = s.base() + i * s.elemsize
                    if trace_alloc_free_enabled() {
                        let trace = trace_acquire()
                        if trace.ok() {
                            trace.heap_object_free(x)
                            trace_release(trace)
                        }
                    }
                    if debug.clobberfree != 0 {
                        clobberfree(x as unsafe::Pointer, size)
                    }
                    if RACEENABLED and not s.is_user_arena_chunk {
                        racefree(x as unsafe::Pointer, size)
                    }
                    if MSANENABLED and not s.is_user_arena_chunk {
                        msanfree(x as unsafe::Pointer, size)
                    }
                    if ASANENABLED and not s.is_user_arena_chunk {
                        asanpoison(x as unsafe::Pointer, size)
                    }
                    if VALGRINDENABLED and not s.is_user_arena_chunk {
                        valgrind_free(x as unsafe::Pointer)
                    }
                }
                mbits.advance()
                abits.advance()
                i += 1
            }
        }
    }
    if gc_uses_span_inline_mark_bits(s.elemsize) {
        s.move_inline_marks(s.gcmark_bits)
    }
    if s.freeindex < s.nelems {
        let obj = s.freeindex as uintptr
        if (*s.gcmark_bits.bytep(obj / 8) & ~(*s.alloc_bits.bytep(obj / 8))) >> (obj % 8) != 0 {
            s.report_zombies()
        }
        {
            let mutable i = obj / 8 + 1
            while i < div_round_up(s.nelems as uintptr, 8) {
                if *s.gcmark_bits.bytep(i) & ~(*s.alloc_bits.bytep(i)) != 0 {
                    s.report_zombies()
                }
                i += 1
            }
        }
    }
    let nalloc = s.count_alloc() as uint16
    let nfreed = s.alloc_count - nalloc
    if nalloc > s.alloc_count {
        print("runtime: nelems=", s.nelems, " nalloc=", nalloc, " previous allocCount=", s.alloc_count, " nfreed=", nfreed, "\n")
        throw("sweep increased allocation count")
    }
    s.alloc_count = nalloc
    s.freeindex = 0
    s.free_index_for_scan = 0
    if trace_enabled() {
        getg().m.p.ptr().trace.reclaimed += (nfreed as uintptr) * s.elemsize
    }
    s.alloc_bits = s.gcmark_bits
    s.gcmark_bits = new_mark_bits(s.nelems as uintptr)
    if s.pinner_bits != nil {
        s.refresh_pinner_bits()
    }
    s.refill_alloc_cache(0)
    {
        let state = s.state.get()
        if state != M_SPAN_IN_USE or s.sweepgen != sweepgen - 1 {
            print("mspan.sweep: state=", state, " sweepgen=", s.sweepgen, " mheap.sweepgen=", sweepgen, "\n")
            throw("mspan.sweep: bad span state after sweep")
        }
    }
    if s.sweepgen == sweepgen + 1 or s.sweepgen == sweepgen + 3 {
        throw("swept cached span")
    }
    atomic::store(&s.sweepgen, sweepgen)
    if s.is_user_arena_chunk {
        if preserve {
            throw("sweep: tried to preserve a user arena span")
        }
        if nalloc > 0 {
            mheap_.central[spc].mcentral.full_swept(sweepgen).push(s)
            return false
        }
        mheap_.pages_in_use.add(-s.npages)
        s.state.set(M_SPAN_DEAD)
        systemstack(function() {
            if s.list != &mheap_.user_arena.quarantine_list {
                throw("user arena span is on the wrong list")
            }
            lock(&mheap_.lock)
            mheap_.user_arena.quarantine_list.remove(s)
            mheap_.user_arena.ready_list.insert(s)
            unlock(&mheap_.lock)
        })
        return false
    }
    if spc.sizeclass() != 0 {
        if nfreed > 0 {
            s.needzero = 1
            let mutable stats = memstats.heap_stats.acquire()
            atomic::xadd64(&stats.small_free_count[spc.sizeclass()], nfreed as int64)
            memstats.heap_stats.release()
            gc_controller.total_free.add((nfreed as int64) * (s.elemsize as int64))
        }
        if not preserve {
            if nalloc == 0 {
                mheap_.free_span(s)
                return true
            }
            if nalloc == s.nelems {
                mheap_.central[spc].mcentral.full_swept(sweepgen).push(s)
            } else {
                mheap_.central[spc].mcentral.partial_swept(sweepgen).push(s)
            }
        }
    } else if not preserve {
        if nfreed != 0 {
            let mutable stats = memstats.heap_stats.acquire()
            atomic::xadd64(&stats.large_free_count, 1)
            atomic::xadd64(&stats.large_free, size as int64)
            memstats.heap_stats.release()
            gc_controller.total_free.add(size as int64)
            if debug.efence > 0 {
                s.limit = 0
                sys_fault(s.base() as unsafe::Pointer, size)
            } else {
                mheap_.free_span(s)
            }
            return true
        }
        mheap_.central[spc].mcentral.full_swept(sweepgen).push(s)
    }
    return false
}

// Mspan.report_zombies reports any marked but free objects in s and throws.
// This generally means one of the following:
// 1. User code converted a pointer to a uintptr and then back
// unsafely, and a GC ran while the uintptr was the only reference to
// an object.
// 2. User code (or a compiler bug) constructed a bad pointer that
// points to a free slot, often a past-the-end pointer.
// 3. The GC two cycles ago missed a pointer and freed a live object,
// but it was still live in the last cycle, so this GC cycle found a
// pointer to that object and marked it.
function (mutable s: &Mspan).report_zombies() {
    printlock()
    print("runtime: marked free object in span ", s, ", elemsize=", s.elemsize, " freeindex=", s.freeindex, " (bad use of unsafe.Pointer or having race conditions? try -d=checkptr or -race)\n")
    let mutable mbits = s.mark_bits_for_base()
    let mutable abits = s.alloc_bits_for_index(0)
    {
        let mutable i = 0 as uintptr
        while i < s.nelems as uintptr {
            let addr = s.base() + i * s.elemsize
            print(addr as Hex)
            let alloc = i < s.freeindex as uintptr or abits.is_marked()
            if alloc {
                print(" alloc")
            } else {
                print(" free ")
            }
            if mbits.is_marked() {
                print(" marked  ")
            } else {
                print(" unmarked")
            }
            let zombie = mbits.is_marked() and not alloc
            if zombie {
                print(" zombie")
            }
            print("\n")
            if zombie {
                let mutable length = s.elemsize
                if length > 1024 {
                    length = 1024
                }
                hexdump_words(addr, length, nil)
            }
            mbits.advance()
            abits.advance()
            i += 1
        }
    }
    throw("found pointer to free object")
}

// deduct_sweep_credit deducts sweep credit for allocating a span of
// size spanBytes. This must be performed *before* the span is
// allocated to ensure the system has enough credit. If necessary, it
// performs sweeping to prevent going in to debt. If the caller will
// also sweep pages (e.g., for a large allocation), it can pass a
// non-zero callerSweepPages to leave that many pages unswept.
// deductSweepCredit makes a worst-case assumption that all spanBytes
// bytes of the ultimately allocated span will be available for object
// allocation.
// deductSweepCredit is the core of the "proportional sweep" system.
// It uses statistics gathered by the garbage collector to perform
// enough sweeping so that all pages are swept during the concurrent
// sweep phase between GC cycles.
// mheap_ must NOT be locked.
function deduct_sweep_credit(span_bytes: uintptr, caller_sweep_pages: uintptr) {
    if mheap_.sweep_pages_per_byte == 0 {
        return
    }
    let mutable trace = trace_acquire()
    if trace.ok() {
        trace.gc_sweep_start()
        trace_release(trace)
    }
    label 'retry:
    let swept_basis = mheap_.pages_swept_basis.load()
    let live = gc_controller.heap_live.load()
    let live_basis = mheap_.sweep_heap_live_basis
    let mutable new_heap_live = span_bytes
    if live_basis < live {
        new_heap_live += (live - live_basis) as uintptr
    }
    let pages_target = ((mheap_.sweep_pages_per_byte * (new_heap_live as float)) as int64) - (caller_sweep_pages as int64)
    while pages_target > (mheap_.pages_swept.load() - swept_basis) as int64 {
        if sweepone() == ~(0 as uintptr) {
            mheap_.sweep_pages_per_byte = 0
            break
        }
        if mheap_.pages_swept_basis.load() != swept_basis {
            jump 'retry
        }
    }
    trace = trace_acquire()
    if trace.ok() {
        trace.gc_sweep_done()
        trace_release(trace)
    }
}

// clobberfree sets the memory content at x to bad content, for debugging
// purposes.
function clobberfree(x: unsafe::Pointer, size: uintptr) {
    {
        let mutable i = 0 as uintptr
        while i < size {
            *(add(x, i) as &uint32) = 0xdeadbeef
            i += 4
        }
    }
}

// gc_pace_sweeper updates the sweeper's pacing parameters.
// Must be called whenever the GC's pacing is updated.
// The world must be stopped, or mheap_.lock must be held.
function gc_pace_sweeper(trigger: uint64) {
    assert_world_stopped_or_lock_held(&mheap_.lock)
    if is_sweep_done() {
        mheap_.sweep_pages_per_byte = 0
    } else {
        let heap_live_basis = gc_controller.heap_live.load()
        let mutable heap_distance = (trigger as int64) - (heap_live_basis as int64)
        heap_distance -= 1024 * 1024
        if heap_distance < PAGE_SIZE_inner {
            heap_distance = PAGE_SIZE_inner
        }
        let pages_swept = mheap_.pages_swept.load()
        let pages_in_use = mheap_.pages_in_use.load()
        let sweep_distance_pages = (pages_in_use as int64) - (pages_swept as int64)
        if sweep_distance_pages <= 0 {
            mheap_.sweep_pages_per_byte = 0
        } else {
            mheap_.sweep_pages_per_byte = (sweep_distance_pages as float) / (heap_distance as float)
            mheap_.sweep_heap_live_basis = heap_live_basis
            mheap_.pages_swept_basis.store(pages_swept)
        }
    }
}
