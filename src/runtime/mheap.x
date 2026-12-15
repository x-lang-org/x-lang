// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Page heap.
//
// See malloc.go for overview.

// X 0.0.1 — src/runtime/mheap.x
module runtime

import internal.abi
import internal.cpu
import internal.goarch
import internal.goexperiment
import internal.runtime.atomic
import internal.runtime.gc as gc_pkg
import internal.runtime.sys
import unsafe

// MIN_PHYS_PAGE_SIZE is a lower-bound on the physical page size. The
// true physical page size may be larger than this. In contrast,
// sys.PhysPageSize is an upper-bound on the physical page size.
const MIN_PHYS_PAGE_SIZE = 4096

// MAX_PHYS_PAGE_SIZE is the maximum page size the runtime supports.
const MAX_PHYS_PAGE_SIZE = 512 << 10

// MAX_PHYS_HUGE_PAGE_SIZE sets an upper-bound on the maximum huge page size
// that the runtime supports.
const MAX_PHYS_HUGE_PAGE_SIZE = PALLOC_CHUNK_BYTES

// PAGES_PER_RECLAIMER_CHUNK indicates how many pages to scan from the
// pageInUse bitmap at a time. Used by the page reclaimer.
// Higher values reduce contention on scanning indexes (such as
// h.reclaimIndex), but increase the minimum latency of the
// operation.
// The time required to scan this many pages can vary a lot depending
// on how many spans are actually freed. Experimentally, it can
// scan for pages at ~300 GB/ms on a 2.6GHz Core i7, but can only
// free spans at ~32 MB/ms. Using 512 pages bounds this at
// roughly 100µs.
// Must be a multiple of the pageInUse bitmap element size and
// must also evenly divide pagesPerArena.
const PAGES_PER_RECLAIMER_CHUNK = min(512, PAGES_PER_ARENA)

// PHYS_PAGE_ALIGNED_STACKS indicates whether stack allocations must be
// physical page aligned. This is a requirement for MAP_STACK on
// OpenBSD.
const PHYS_PAGE_ALIGNED_STACKS = GOOS == "openbsd"

// Main malloc heap.
// The heap use pageAlloc to manage free and scavenged pages,
// but all the other global data is here too.
// mheap must not be heap-allocated because it contains mSpanLists,
// which must not be heap-allocated.
struct Mheap {
    _: sys::NotInHeap,
    lock: Mutex_inner,
    pages: PageAlloc_inner,
    sweepgen: uint32,
    allspans: [&Mspan],
    pages_in_use: atomic::Uintptr,
    pages_swept: atomic::Uint64,
    pages_swept_basis: atomic::Uint64,
    sweep_heap_live_basis: uint64,
    sweep_pages_per_byte: float,
    reclaim_index: atomic::Uint64,
    reclaim_credit: atomic::Uintptr,
    _: cpu::CacheLinePad,
    arenas: [&[&HeapArena; 1 << ARENA_L2_BITS]; 1 << ARENA_L1_BITS],
    arenas_huge_pages: boolean,
    heap_arena_alloc: LinearAlloc,
    arena_hints: &ArenaHint,
    arena: LinearAlloc,
    heap_arenas: [ArenaIdx],
    user_arena_arenas: [ArenaIdx],
    sweep_arenas: [ArenaIdx],
    mark_arenas: [ArenaIdx],
    cur_arena: struct { base: uintptr, end: uintptr },
    central: [struct { mcentral: Mcentral, pad: [byte; (cpu::CACHE_LINE_PAD_SIZE - unsafe::sizeof(Mcentral {}) % cpu::CACHE_LINE_PAD_SIZE) % cpu::CACHE_LINE_PAD_SIZE] }; NUM_SPAN_CLASSES],
    spanalloc: Fixalloc,
    span_spmc_alloc: Fixalloc,
    cachealloc: Fixalloc,
    specialfinalizeralloc: Fixalloc,
    special_cleanup_alloc: Fixalloc,
    special_check_finalizer_alloc: Fixalloc,
    special_tiny_block_alloc: Fixalloc,
    specialprofilealloc: Fixalloc,
    special_reachable_alloc: Fixalloc,
    special_pin_counter_alloc: Fixalloc,
    special_weak_handle_alloc: Fixalloc,
    special_bubble_alloc: Fixalloc,
    special_secret_alloc: Fixalloc,
    speciallock: Mutex_inner,
    arena_hint_alloc: Fixalloc,
    user_arena: struct { arena_hints: &ArenaHint, quarantine_list: MSpanList, ready_list: MSpanList },
    cleanup_id: uint64,
    _: cpu::CacheLinePad,
    immortal_weak_handles: ImmortalWeakHandleMap,
    unused: &Specialfinalizer,
}

let mutable mheap_: Mheap

// A heapArena stores metadata for a heap arena. heapArenas are stored
// outside of the Go heap and accessed via the mheap_.arenas index.
struct HeapArena {
    _: sys::NotInHeap,
    spans: [&Mspan; PAGES_PER_ARENA],
    page_in_use: [uint8; PAGES_PER_ARENA / 8],
    page_marks: [uint8; PAGES_PER_ARENA / 8],
    page_specials: [uint8; PAGES_PER_ARENA / 8],
    page_use_span_inline_mark_bits: [uint8; PAGES_PER_ARENA / 8],
    checkmarks: &CheckmarksMap,
    zeroed_base: uintptr,
}

// ArenaHint is a hint for where to grow the heap arenas. See
// mheap_.arenaHints.
struct ArenaHint {
    _: sys::NotInHeap,
    addr: uintptr,
    down: boolean,
    next: &ArenaHint,
}

// An mspan representing actual memory has state mSpanInUse,
// mSpanManual, or mSpanFree. Transitions between these states are
// constrained as follows:
// - A span may transition from free to in-use or manual during any GC
// phase.
// - During sweeping (gcphase == _GCoff), a span may transition from
// in-use to free (as a result of sweeping) or manual to free (as a
// result of stacks being freed).
// - During GC (gcphase != _GCoff), a span *must not* transition from
// manual or in-use to free. Because concurrent GC may read a pointer
// and then look up its span, the span state must be monotonic.
// Setting mspan.state to mSpanInUse or mSpanManual must be done
// atomically and only after all other span fields are valid.
// Likewise, if inspecting a span is contingent on it being
// mSpanInUse, the state should be loaded atomically and checked
// before depending on other fields. This allows the garbage collector
// to safely deal with potentially invalid pointers, since resolving
// such pointers may race with a span being allocated.
type MSpanState = uint8

const M_SPAN_DEAD: MSpanState = 0

const M_SPAN_IN_USE: MSpanState = 1

const M_SPAN_MANUAL: MSpanState = 2

//x:linkname m_span_state_names runtime.mSpanStateNames
// m_span_state_names are the names of the span states, indexed by
// mSpanState.
let m_span_state_names = ["mSpanDead", "mSpanInUse", "mSpanManual"]

// MSpanStateBox holds an atomic.Uint8 to provide atomic operations on
// an mSpanState. This is a separate type to disallow accidental comparison
// or assignment with mSpanState.
struct MSpanStateBox {
    s: atomic::Uint8,
}

//x:nosplit
function (mutable b: &MSpanStateBox).set(s: MSpanState) {
    b.s.store(s as uint8)
}

//x:nosplit
function (mutable b: &MSpanStateBox).get() -> MSpanState {
    return b.s.load() as MSpanState
}

struct Mspan {
    _: sys::NotInHeap,
    next: &Mspan,
    prev: &Mspan,
    list: &MSpanList,
    start_addr: uintptr,
    npages: uintptr,
    manual_free_list: Gclinkptr,
    freeindex: uint16,
    nelems: uint16,
    free_index_for_scan: uint16,
    alloc_cache: uint64,
    alloc_bits: &GcBits,
    gcmark_bits: &GcBits,
    pinner_bits: &GcBits,
    sweepgen: uint32,
    div_mul: uint32,
    alloc_count: uint16,
    spanclass: SpanClass,
    state: MSpanStateBox,
    needzero: uint8,
    is_user_arena_chunk: boolean,
    alloc_count_before_cache: uint16,
    elemsize: uintptr,
    limit: uintptr,
    speciallock: Mutex_inner,
    specials: &Special,
    user_arena_chunk_free: AddrRange_inner,
    large_type: &Type,
}

function (s: &Mspan).base() -> uintptr {
    return s.start_addr
}

// recordspan adds a newly allocated span to h.allspans.
// This only happens the first time a span is allocated from
// mheap.spanalloc (it is not called when a span is reused).
// Write barriers are disallowed here because it can be called from
// gcWork when allocating new workbufs. However, because it's an
// indirect call from the fixalloc initializer, the compiler can't see
// this.
// The heap lock must be held.
//x:nowritebarrierrec
function recordspan(vh: unsafe::Pointer, p: unsafe::Pointer) {
    let mutable h = vh as &Mheap
    let s = p as &Mspan
    assert_lock_held(&h.lock)
    if h.allspans.length() >= h.allspans.capacity() {
        let mutable n = 64 * 1024 / goarch::PTR_SIZE
        if n < h.allspans.capacity() * 3 / 2 {
            n = h.allspans.capacity() * 3 / 2
        }
        let mutable new: [&Mspan] = nil
        let mutable sp = (&new) as unsafe::Pointer as &Slice
        sp.array = sys_alloc((n as uintptr) * goarch::PTR_SIZE, &memstats.other_sys, "allspans array")
        if sp.array == nil {
            throw("runtime: cannot allocate memory")
        }
        sp.len = h.allspans.length()
        sp.cap = n
        if h.allspans.length() > 0 {
            new.copy_from(h.allspans)
        }
        let mutable old_allspans = h.allspans
        *((&h.allspans) as unsafe::Pointer as &NotInHeapSlice) = *((&new) as unsafe::Pointer as &NotInHeapSlice)
        if old_allspans.length() != 0 {
            sys_free((&old_allspans[0]) as unsafe::Pointer, (old_allspans.capacity() as uintptr) * unsafe::sizeof(old_allspans[0]), &memstats.other_sys)
        }
    }
    h.allspans = h.allspans[..<h.allspans.length() + 1]
    h.allspans[h.allspans.length() - 1] = s
}

// A spanClass represents the size class and noscan-ness of a span.
// Each size class has a noscan spanClass and a scan spanClass. The
// noscan spanClass contains only noscan objects, which do not contain
// pointers and thus do not need to be scanned by the garbage
// collector.
type SpanClass = uint8

const NUM_SPAN_CLASSES = gc_pkg::NUM_SIZE_CLASSES << 1

const TINY_SPAN_CLASS = ((TINY_SIZE_CLASS_inner << 1) | 1) as SpanClass

//x:linkname make_span_class runtime.makeSpanClass
function make_span_class(sizeclass: uint8, noscan: boolean) -> SpanClass {
    return ((sizeclass << 1) as SpanClass) | (bool2int(noscan) as SpanClass)
}

//x:nosplit
function (sc: SpanClass).sizeclass() -> int8 {
    return (sc >> 1) as int8
}

//x:nosplit
function (sc: SpanClass).noscan() -> boolean {
    return sc & 1 != 0
}

//x:linkname arena_index runtime.arenaIndex
// arena_index returns the index into mheap_.arenas of the arena
// containing metadata for p. This index combines of an index into the
// L1 map and an index into the L2 map and should be used as
// mheap_.arenas[ai.l1()][ai.l2()].
// If p is outside the range of valid heap addresses, either l1() or
// l2() will be out of bounds.
// It is nosplit because it's called by spanOf and several other
// nosplit functions.
//x:nosplit
function arena_index(p: uintptr) -> ArenaIdx {
    return ((p - ARENA_BASE_OFFSET) / HEAP_ARENA_BYTES) as ArenaIdx
}

//x:linkname arena_base runtime.arenaBase
// arena_base returns the low address of the region covered by heap
// arena i.
function arena_base(i: ArenaIdx) -> uintptr {
    return (i as uintptr) * HEAP_ARENA_BYTES + ARENA_BASE_OFFSET
}

type ArenaIdx = uint

// ArenaIdx.l1 returns the "l1" portion of an arenaIdx.
// Marked nosplit because it's called by spanOf and other nosplit
// functions.
//x:nosplit
function (i: ArenaIdx).l1() -> uint {
    if ARENA_L1_BITS == 0 {
        return 0
    } else {
        return (i as uint) >> ARENA_L1_SHIFT
    }
}

// ArenaIdx.l2 returns the "l2" portion of an arenaIdx.
// Marked nosplit because it's called by spanOf and other nosplit funcs.
// functions.
//x:nosplit
function (i: ArenaIdx).l2() -> uint {
    if ARENA_L1_BITS == 0 {
        return i as uint
    } else {
        return (i as uint) & ((1 << ARENA_L2_BITS) - 1)
    }
}

// inheap reports whether b is a pointer into a (potentially dead) heap object.
// It returns false for pointers into mSpanManual spans.
// Non-preemptible because it is used by write barriers.
//x:nowritebarrier
//x:nosplit
function inheap(b: uintptr) -> boolean {
    return span_of_heap(b) != nil
}

//x:linkname in_heap_or_stack runtime.inHeapOrStack
// in_heap_or_stack is a variant of inheap that returns true for pointers
// into any allocated heap span.
//x:nowritebarrier
//x:nosplit
function in_heap_or_stack(b: uintptr) -> boolean {
    let mutable s = span_of(b)
    if s == nil or b < s.base() {
        return false
    }
    when s.state.get() is {
        M_SPAN_IN_USE | M_SPAN_MANUAL => {
            return b < s.limit
        }
        _ => {
            return false
        }
    }
}

//x:linkname span_of runtime.spanOf
// span_of returns the span of p. If p does not point into the heap
// arena or no span has ever contained p, spanOf returns nil.
// If p does not point to allocated memory, this may return a non-nil
// span that does *not* contain p. If this is a possibility, the
// caller should either call spanOfHeap or check the span bounds
// explicitly.
// Must be nosplit because it has callers that are nosplit.
//x:nosplit
function span_of(p: uintptr) -> &Mspan {
    let ri = arena_index(p)
    if ARENA_L1_BITS == 0 {
        if ri.l2() >= mheap_.arenas[0].length() as uint {
            return nil
        }
    } else {
        if ri.l1() >= mheap_.arenas.length() as uint {
            return nil
        }
    }
    let l2 = mheap_.arenas[ri.l1()]
    if ARENA_L1_BITS != 0 and l2 == nil {
        return nil
    }
    let ha = l2[ri.l2()]
    if ha == nil {
        return nil
    }
    return ha.spans[p / PAGE_SIZE_inner_2 % PAGES_PER_ARENA]
}

//x:linkname span_of_unchecked runtime.spanOfUnchecked
// span_of_unchecked is equivalent to spanOf, but the caller must ensure
// that p points into an allocated heap arena.
// Must be nosplit because it has callers that are nosplit.
//x:nosplit
function span_of_unchecked(p: uintptr) -> &Mspan {
    let ai = arena_index(p)
    return mheap_.arenas[ai.l1()][ai.l2()].spans[p / PAGE_SIZE_inner_2 % PAGES_PER_ARENA]
}

//x:linkname span_of_heap runtime.spanOfHeap
// span_of_heap is like spanOf, but returns nil if p does not point to a
// heap object.
// Must be nosplit because it has callers that are nosplit.
//x:nosplit
function span_of_heap(p: uintptr) -> &Mspan {
    let mutable s = span_of(p)
    if s == nil or s.state.get() != M_SPAN_IN_USE or p < s.base() or p >= s.limit {
        return nil
    }
    return s
}

//x:linkname page_index_of runtime.pageIndexOf
// page_index_of returns the arena, page index, and page mask for pointer p.
// The caller must ensure p is in the heap.
function page_index_of(p: uintptr) -> (&HeapArena, uintptr, uint8) {
    let mutable arena: &HeapArena = nil
    let mutable page_idx: uintptr = 0
    let mutable page_mask: uint8 = 0
    let ai = arena_index(p)
    arena = mheap_.arenas[ai.l1()][ai.l2()]
    page_idx = p / PAGE_SIZE_inner_2 / 8 % (arena.page_in_use.length() as uintptr)
    page_mask = (1 << (p / PAGE_SIZE_inner_2 % 8)) as byte
    return (arena, page_idx, page_mask)
}

//x:linkname heap_arena_of runtime.heapArenaOf
// heap_arena_of returns the heap arena for p, if one exists.
function heap_arena_of(p: uintptr) -> &HeapArena {
    let ri = arena_index(p)
    if ARENA_L1_BITS == 0 {
        if ri.l2() >= mheap_.arenas[0].length() as uint {
            return nil
        }
    } else {
        if ri.l1() >= mheap_.arenas.length() as uint {
            return nil
        }
    }
    let l2 = mheap_.arenas[ri.l1()]
    if ARENA_L1_BITS != 0 and l2 == nil {
        return nil
    }
    return l2[ri.l2()]
}

// Initialize the heap.
function (mutable h: &Mheap).init() {
    lock_init(&h.lock, LOCK_RANK_MHEAP)
    lock_init(&h.speciallock, LOCK_RANK_MHEAP_SPECIAL)
    h.spanalloc.init(unsafe::sizeof(Mspan {}), recordspan, h as unsafe::Pointer, &memstats.mspan_sys)
    h.span_spmc_alloc.init(unsafe::sizeof(SpanSPMC {}), nil, nil, &memstats.gc_misc_sys)
    h.cachealloc.init(unsafe::sizeof(Mcache {}), nil, nil, &memstats.mcache_sys)
    h.specialfinalizeralloc.init(unsafe::sizeof(Specialfinalizer {}), nil, nil, &memstats.other_sys)
    h.special_cleanup_alloc.init(unsafe::sizeof(SpecialCleanup {}), nil, nil, &memstats.other_sys)
    h.special_check_finalizer_alloc.init(unsafe::sizeof(SpecialCheckFinalizer {}), nil, nil, &memstats.other_sys)
    h.special_tiny_block_alloc.init(unsafe::sizeof(SpecialTinyBlock {}), nil, nil, &memstats.other_sys)
    h.specialprofilealloc.init(unsafe::sizeof(Specialprofile {}), nil, nil, &memstats.other_sys)
    h.special_reachable_alloc.init(unsafe::sizeof(SpecialReachable {}), nil, nil, &memstats.other_sys)
    h.special_pin_counter_alloc.init(unsafe::sizeof(SpecialPinCounter {}), nil, nil, &memstats.other_sys)
    h.special_secret_alloc.init(unsafe::sizeof(SpecialSecret {}), nil, nil, &memstats.other_sys)
    h.special_weak_handle_alloc.init(unsafe::sizeof(SpecialWeakHandle {}), nil, nil, &memstats.gc_misc_sys)
    h.special_bubble_alloc.init(unsafe::sizeof(SpecialBubble {}), nil, nil, &memstats.other_sys)
    h.arena_hint_alloc.init(unsafe::sizeof(ArenaHint {}), nil, nil, &memstats.other_sys)
    h.spanalloc.zero = false
    for i in 0..<h.central.length() {
        h.central[i].mcentral.init(i as SpanClass)
    }
    h.pages.init(&h.lock, &memstats.gc_misc_sys, false)
    x_reg_init_alloc()
}

// Mheap.reclaim sweeps and reclaims at least npage pages into the heap.
// It is called before allocating npage pages to keep growth in check.
// reclaim implements the page-reclaimer half of the sweeper.
// h.lock must NOT be held.
function (mutable h: &Mheap).reclaim(mutable npage: uintptr) {
    if h.reclaim_index.load() >= 1 << 63 {
        return
    }
    let mp = acquirem_inner()
    let mutable trace = trace_acquire()
    if trace.ok() {
        trace.gc_sweep_start()
        trace_release(trace)
    }
    let arenas = h.sweep_arenas
    let mutable locked = false
    while npage > 0 {
        {
            let credit = h.reclaim_credit.load()
            if credit > 0 {
                let mutable take = credit
                if take > npage {
                    take = npage
                }
                if h.reclaim_credit.compare_and_swap(credit, credit - take) {
                    npage -= take
                }
                continue
            }
        }
        let idx = (h.reclaim_index.add(PAGES_PER_RECLAIMER_CHUNK) - PAGES_PER_RECLAIMER_CHUNK) as uintptr
        if idx / PAGES_PER_ARENA >= arenas.length() as uintptr {
            h.reclaim_index.store(1 << 63)
            break
        }
        if not locked {
            lock_inner(&h.lock)
            locked = true
        }
        let nfound = h.reclaim_chunk(arenas, idx, PAGES_PER_RECLAIMER_CHUNK)
        if nfound <= npage {
            npage -= nfound
        } else {
            h.reclaim_credit.add(nfound - npage)
            npage = 0
        }
    }
    if locked {
        unlock_inner(&h.lock)
    }
    trace = trace_acquire()
    if trace.ok() {
        trace.gc_sweep_done()
        trace_release(trace)
    }
    releasem_inner(mp)
}

// Mheap.reclaim_chunk sweeps unmarked spans that start at page indexes [pageIdx, pageIdx+n).
// It returns the number of pages returned to the heap.
// h.lock must be held and the caller must be non-preemptible. Note: h.lock may be
// temporarily unlocked and re-locked in order to do sweeping or if tracing is
// enabled.
function (mutable h: &Mheap).reclaim_chunk(arenas: [ArenaIdx], mutable page_idx: uintptr, mutable n: uintptr) -> uintptr {
    assert_lock_held(&h.lock)
    let n0 = n
    let mutable n_freed: uintptr = 0
    let mutable sl = sweep.active.begin()
    if not sl.valid {
        return 0
    }
    while n > 0 {
        let ai = arenas[page_idx / PAGES_PER_ARENA]
        let ha = h.arenas[ai.l1()][ai.l2()]
        let arena_page = (page_idx % PAGES_PER_ARENA) as uint
        let mutable in_use = ha.page_in_use[arena_page / 8..]
        let mutable marked = ha.page_marks[arena_page / 8..]
        if in_use.length() as uintptr > n / 8 {
            in_use = in_use[..<n / 8]
            marked = marked[..<n / 8]
        }
        for i in 0..<in_use.length() {
            let mutable in_use_unmarked = atomic::load8(&in_use[i]) & ~marked[i]
            if in_use_unmarked == 0 {
                continue
            }
            {
                let mutable j = 0 as uint
                while j < 8 {
                    if in_use_unmarked & (1 << j) != 0 {
                        let s = ha.spans[arena_page + (i as uint) * 8 + j]
                        {
                            let (mutable s, ok) = sl.try_acquire(s)
                            if ok {
                                let npages = s.mspan.npages
                                unlock_inner(&h.lock)
                                if s.sweep(false) {
                                    n_freed += npages
                                }
                                lock_inner(&h.lock)
                                in_use_unmarked = atomic::load8(&in_use[i]) & ~marked[i]
                            }
                        }
                    }
                    j += 1
                }
            }
        }
        page_idx += (in_use.length() * 8) as uintptr
        n -= (in_use.length() * 8) as uintptr
    }
    sweep.active.end(sl)
    let trace = trace_acquire()
    if trace.ok() {
        unlock_inner(&h.lock)
        trace.gc_sweep_span((n0 - n_freed) * PAGE_SIZE_inner_2)
        trace_release(trace)
        lock_inner(&h.lock)
    }
    assert_lock_held(&h.lock)
    return n_freed
}

// SpanAllocType represents the type of allocation to make, or
// the type of allocation to be freed.
type SpanAllocType = uint8

const SPAN_ALLOC_HEAP: SpanAllocType = 0

const SPAN_ALLOC_STACK: SpanAllocType = 1

const SPAN_ALLOC_WORK_BUF: SpanAllocType = 2

// SpanAllocType.manual returns true if the span allocation is manually managed.
function (s: SpanAllocType).manual() -> boolean {
    return s != SPAN_ALLOC_HEAP
}

// Mheap.alloc allocates a new span of npage pages from the GC'd heap.
// spanclass indicates the span's size class and scannability.
// Returns a span that has been fully initialized. span.needzero indicates
// whether the span has been zeroed. Note that it may not be.
function (mutable h: &Mheap).alloc(npages: uintptr, spanclass: SpanClass) -> &Mspan {
    let mutable s: &Mspan = nil
    systemstack(function() {
        if not is_sweep_done() {
            h.reclaim(npages)
        }
        s = h.alloc_span(npages, SPAN_ALLOC_HEAP, spanclass)
    })
    return s
}

// Mheap.alloc_manual allocates a manually-managed span of npage pages.
// allocManual returns nil if allocation fails.
// allocManual adds the bytes used to *stat, which should be a
// memstats in-use field. Unlike allocations in the GC'd heap, the
// allocation does *not* count toward heapInUse.
// The memory backing the returned span may not be zeroed if
// span.needzero is set.
// allocManual must be called on the system stack because it may
// acquire the heap lock via allocSpan. See mheap for details.
// If new code is written to call allocManual, do NOT use an
// existing spanAllocType value and instead declare a new one.
//x:systemstack
function (mutable h: &Mheap).alloc_manual(npages: uintptr, typ: SpanAllocType) -> &Mspan {
    if not typ.manual() {
        throw("manual span allocation called with non-manually-managed type")
    }
    return h.alloc_span(npages, typ, 0)
}

// Mheap.set_spans modifies the span map so [spanOf(base), spanOf(base+npage*pageSize))
// is s.
function (h: &Mheap).set_spans(base: uintptr, npage: uintptr, s: &Mspan) {
    let p = base / PAGE_SIZE_inner_2
    let mutable ai = arena_index(base)
    let mutable ha = h.arenas[ai.l1()][ai.l2()]
    {
        let mutable n = 0 as uintptr
        while n < npage {
            let i = (p + n) % PAGES_PER_ARENA
            if i == 0 {
                ai = arena_index(base + n * PAGE_SIZE_inner_2)
                ha = h.arenas[ai.l1()][ai.l2()]
            }
            ha.spans[i] = s
            n += 1
        }
    }
}

// Mheap.alloc_needs_zero checks if the region of address space [base, base+npage*pageSize),
// assumed to be allocated, needs to be zeroed, updating heap arena metadata for
// future allocations.
// This must be called each time pages are allocated from the heap, even if the page
// allocator can otherwise prove the memory it's allocating is already zero because
// they're fresh from the operating system. It updates heapArena metadata that is
// critical for future page allocations.
// There are no locking constraints on this method.
function (h: &Mheap).alloc_needs_zero(mutable base: uintptr, mutable npage: uintptr) -> boolean {
    let mutable need_zero: boolean = false
    while npage > 0 {
        let ai = arena_index(base)
        let mutable ha = h.arenas[ai.l1()][ai.l2()]
        let mutable zeroed_base = atomic::loaduintptr(&ha.zeroed_base)
        let arena_base = base % HEAP_ARENA_BYTES
        if arena_base < zeroed_base {
            need_zero = true
        }
        let mutable arena_limit = arena_base + npage * PAGE_SIZE_inner_2
        if arena_limit > HEAP_ARENA_BYTES {
            arena_limit = HEAP_ARENA_BYTES
        }
        while arena_limit > zeroed_base {
            if atomic::casuintptr(&ha.zeroed_base, zeroed_base, arena_limit) {
                break
            }
            zeroed_base = atomic::loaduintptr(&ha.zeroed_base)
            if zeroed_base <= arena_limit and zeroed_base > arena_base {
                throw("potentially overlapping in-use allocations detected")
            }
        }
        base += arena_limit - arena_base
        npage -= (arena_limit - arena_base) / PAGE_SIZE_inner_2
    }
    return need_zero
}

// Mheap.try_alloc_m_span attempts to allocate an mspan object from
// the P-local cache, but may fail.
// h.lock need not be held.
// This caller must ensure that its P won't change underneath
// it during this function. Currently to ensure that we enforce
// that the function is run on the system stack, because that's
// the only place it is used now. In the future, this requirement
// may be relaxed if its use is necessary elsewhere.
//x:systemstack
function (h: &Mheap).try_alloc_m_span() -> &Mspan {
    let mutable pp = getg_inner().m.p.ptr()
    if pp == nil or pp.mspancache.len == 0 {
        return nil
    }
    let s = pp.mspancache.buf[pp.mspancache.len - 1]
    pp.mspancache.len -= 1
    return s
}

// Mheap.alloc_m_span_locked allocates an mspan object.
// h.lock must be held.
// allocMSpanLocked must be called on the system stack because
// its caller holds the heap lock. See mheap for details.
// Running on the system stack also ensures that we won't
// switch Ps during this function. See tryAllocMSpan for details.
//x:systemstack
function (mutable h: &Mheap).alloc_m_span_locked() -> &Mspan {
    assert_lock_held(&h.lock)
    let mutable pp = getg_inner().m.p.ptr()
    if pp == nil {
        return h.spanalloc.alloc() as &Mspan
    }
    if pp.mspancache.len == 0 {
        const REFILL_COUNT = pp.mspancache.buf.length() / 2
        {
            let mutable i = 0
            while i < REFILL_COUNT {
                pp.mspancache.buf[i] = h.spanalloc.alloc() as &Mspan
                i += 1
            }
        }
        pp.mspancache.len = REFILL_COUNT
    }
    let s = pp.mspancache.buf[pp.mspancache.len - 1]
    pp.mspancache.len -= 1
    return s
}

// Mheap.free_m_span_locked free an mspan object.
// h.lock must be held.
// freeMSpanLocked must be called on the system stack because
// its caller holds the heap lock. See mheap for details.
// Running on the system stack also ensures that we won't
// switch Ps during this function. See tryAllocMSpan for details.
//x:systemstack
function (mutable h: &Mheap).free_m_span_locked(s: &Mspan) {
    assert_lock_held(&h.lock)
    let mutable pp = getg_inner().m.p.ptr()
    if pp != nil and pp.mspancache.len < pp.mspancache.buf.length() {
        pp.mspancache.buf[pp.mspancache.len] = s
        pp.mspancache.len += 1
        return
    }
    h.spanalloc.free(s as unsafe::Pointer)
}

// Mheap.alloc_span allocates an mspan which owns npages worth of memory.
// If typ.manual() == false, allocSpan allocates a heap span of class spanclass
// and updates heap accounting. If manual == true, allocSpan allocates a
// manually-managed span (spanclass is ignored), and the caller is
// responsible for any accounting related to its use of the span. Either
// way, allocSpan will atomically add the bytes in the newly allocated
// span to *sysStat.
// The returned span is fully initialized.
// h.lock must not be held.
// allocSpan must be called on the system stack both because it acquires
// the heap lock and because it must block GC transitions.
//x:systemstack
function (mutable h: &Mheap).alloc_span(npages: uintptr, typ: SpanAllocType, spanclass: SpanClass) -> &Mspan {
    let mutable s: &Mspan = nil
    let gp = getg_inner()
    let mutable base = 0 as uintptr
    let mutable scav = 0 as uintptr
    let mutable growth = 0 as uintptr
    let need_phys_page_align = PHYS_PAGE_ALIGNED_STACKS and typ == SPAN_ALLOC_STACK and PAGE_SIZE_inner_2 < phys_page_size_inner
    let mutable pp = gp.m.p.ptr()
    if not need_phys_page_align and pp != nil and npages < PAGE_CACHE_PAGES_inner / 4 {
        let mutable c = &pp.pcache
        if c.empty_inner() {
            lock_inner(&h.lock)
            *c = h.pages.alloc_to_cache_inner()
            unlock_inner(&h.lock)
        }
        (base, scav) = c.alloc_inner(npages)
        if base != 0 {
            s = h.try_alloc_m_span()
            if s != nil {
                jump 'have_span
            }
        }
    }
    lock_inner(&h.lock)
    if need_phys_page_align {
        let extra_pages = phys_page_size_inner / PAGE_SIZE_inner_2
        (base, _) = h.pages.find(npages + extra_pages)
        if base == 0 {
            let mutable ok: boolean = false
            (growth, ok) = h.grow(npages + extra_pages)
            if not ok {
                unlock_inner(&h.lock)
                return nil
            }
            (base, _) = h.pages.find(npages + extra_pages)
            if base == 0 {
                throw("grew heap, but no adequate free space found")
            }
        }
        base = align_up_inner(base, phys_page_size_inner)
        scav = h.pages.alloc_range(base, npages)
    }
    if base == 0 {
        (base, scav) = h.pages.alloc_inner(npages)
        if base == 0 {
            let mutable ok: boolean = false
            (growth, ok) = h.grow(npages)
            if not ok {
                unlock_inner(&h.lock)
                return nil
            }
            (base, scav) = h.pages.alloc_inner(npages)
            if base == 0 {
                throw("grew heap, but no adequate free space found")
            }
        }
    }
    if s == nil {
        s = h.alloc_m_span_locked()
    }
    unlock_inner(&h.lock)
    label 'have_span:
    let mutable bytes_to_scavenge = 0 as uintptr
    let mutable force_scavenge = false
    {
        let limit = gc_controller.memory_limit.load()
        if not gc_cpu_limiter.limiting() {
            let inuse = gc_controller.mapped_ready.load()
            if (scav as uint64) + inuse > limit as uint64 {
                bytes_to_scavenge = ((scav as uint64) + inuse - (limit as uint64)) as uintptr
                force_scavenge = true
            }
        }
    }
    {
        let goal = scavenge.gc_percent_goal.load()
        if goal != ~(0 as uint64) and growth > 0 {
            {
                let retained = heap_retained()
                if retained + (growth as uint64) > goal {
                    let mutable todo = growth
                    {
                        let overage = (retained + (growth as uint64) - goal) as uintptr
                        if todo > overage {
                            todo = overage
                        }
                    }
                    if todo > bytes_to_scavenge {
                        bytes_to_scavenge = todo
                    }
                }
            }
        }
    }
    let mutable now: int64 = 0
    if pp != nil and bytes_to_scavenge > 0 {
        let start = nanotime_inner()
        let track = pp.limiter_event.start(LIMITER_EVENT_SCAVENGE_ASSIST, start)
        let released = h.pages.scavenge_inner(bytes_to_scavenge, function() -> boolean {
            return gc_cpu_limiter.limiting()
        }, force_scavenge)
        mheap_.pages.scav.released_eager.add(released)
        now = nanotime_inner()
        if track {
            pp.limiter_event.stop(LIMITER_EVENT_SCAVENGE_ASSIST, now)
        }
        scavenge.assist_time.add(now - start)
    }
    h.init_span(s, typ, spanclass, base, npages, scav)
    if VALGRINDENABLED {
        valgrind_mempool_malloc(arena_base(arena_index(base)) as unsafe::Pointer, base as unsafe::Pointer, npages * PAGE_SIZE_inner_2)
    }
    let nbytes = npages * PAGE_SIZE_inner_2
    if scav != 0 {
        sys_used(base as unsafe::Pointer, nbytes, scav)
        gc_controller.heap_released.add(-(scav as int64))
    }
    gc_controller.heap_free.add(-((nbytes - scav) as int64))
    if typ == SPAN_ALLOC_HEAP {
        gc_controller.heap_in_use.add(nbytes as int64)
    }
    let mutable stats = memstats.heap_stats.acquire()
    atomic::xaddint64(&stats.committed, scav as int64)
    atomic::xaddint64(&stats.released, -(scav as int64))
    when typ is {
        SPAN_ALLOC_HEAP => {
            atomic::xaddint64(&stats.in_heap, nbytes as int64)
        }
        SPAN_ALLOC_STACK => {
            atomic::xaddint64(&stats.in_stacks, nbytes as int64)
        }
        SPAN_ALLOC_WORK_BUF => {
            atomic::xaddint64(&stats.in_work_bufs, nbytes as int64)
        }
    }
    memstats.heap_stats.release()
    if trace_alloc_free_enabled() {
        let trace = trace_acquire()
        if trace.ok() {
            trace.span_alloc(s)
            trace_release(trace)
        }
    }
    return s
}

// Mheap.init_span initializes a blank span s which will represent the range
// [base, base+npages*pageSize). typ is the type of span being allocated.
function (mutable h: &Mheap).init_span(mutable s: &Mspan, typ: SpanAllocType, spanclass: SpanClass, base: uintptr, npages: uintptr, scav: uintptr) {
    s.init(base, npages)
    let need_zero = h.alloc_needs_zero(base, npages)
    if (need_zero_after_sys_unused() or scav != npages * PAGE_SIZE_inner_2) and need_zero {
        s.needzero = 1
    }
    let nbytes = npages * PAGE_SIZE_inner_2
    if typ.manual() {
        s.manual_free_list = 0
        s.nelems = 0
        s.state.set(M_SPAN_MANUAL)
    } else {
        s.spanclass = spanclass
        {
            let sizeclass = spanclass.sizeclass()
            if sizeclass == 0 {
                s.elemsize = nbytes
                s.nelems = 1
                s.div_mul = 0
            } else {
                s.elemsize = gc_pkg::size_class_to_size[sizeclass] as uintptr
                if goexperiment::GREEN_TEA_GC {
                    let mutable reserve: uintptr = 0
                    if gc_uses_span_inline_mark_bits(s.elemsize) {
                        reserve += unsafe::sizeof(SpanInlineMarkBits {})
                    }
                    if heap_bits_in_span(s.elemsize) and not s.spanclass.noscan() {
                        reserve += nbytes / goarch::PTR_SIZE / 8
                    }
                    s.nelems = ((nbytes - reserve) / s.elemsize) as uint16
                } else {
                    if not s.spanclass.noscan() and heap_bits_in_span(s.elemsize) {
                        s.nelems = ((nbytes - nbytes / goarch::PTR_SIZE / 8) / s.elemsize) as uint16
                    } else {
                        s.nelems = (nbytes / s.elemsize) as uint16
                    }
                }
                s.div_mul = gc_pkg::size_class_to_div_magic[sizeclass]
            }
        }
        s.freeindex = 0
        s.free_index_for_scan = 0
        s.alloc_cache = ~(0 as uint64)
        s.gcmark_bits = new_mark_bits(s.nelems as uintptr)
        s.alloc_bits = new_alloc_bits(s.nelems as uintptr)
        s.limit = s.base() + s.elemsize * (s.nelems as uintptr)
        atomic::store(&s.sweepgen, h.sweepgen)
        s.state.set(M_SPAN_IN_USE)
    }
    h.set_spans(s.base(), npages, s)
    if not typ.manual() {
        let (mutable arena, page_idx, page_mask) = page_index_of(s.base())
        atomic::or8(&arena.page_in_use[page_idx], page_mask)
        if gc_uses_span_inline_mark_bits(s.elemsize) {
            atomic::or8(&arena.page_use_span_inline_mark_bits[page_idx], page_mask)
        }
        h.pages_in_use.add(npages)
    }
    publication_barrier()
}

// Try to add at least npage pages of memory to the heap,
// returning how much the heap grew by and whether it worked.
// h.lock must be held.
function (mutable h: &Mheap).grow(npage: uintptr) -> (uintptr, boolean) {
    assert_lock_held(&h.lock)
    let first_grow = h.cur_arena.base == 0
    let ask = align_up_inner(npage, PALLOC_CHUNK_PAGES_inner) * PAGE_SIZE_inner_2
    let mutable total_growth = 0 as uintptr
    let end = h.cur_arena.base + ask
    let mutable n_base = align_up_inner(end, phys_page_size_inner)
    if n_base > h.cur_arena.end or end < h.cur_arena.base {
        let (av, asize) = h.sys_alloc(ask, &h.arena_hints, &h.heap_arenas)
        if av == nil {
            let in_use = gc_controller.heap_free.load() + gc_controller.heap_released.load() + gc_controller.heap_in_use.load()
            print("runtime: out of memory: cannot allocate ", ask, "-byte block (", in_use, " in use)\n")
            return (0, false)
        }
        if av as uintptr == h.cur_arena.end {
            h.cur_arena.end = (av as uintptr) + asize
        } else {
            {
                let size = h.cur_arena.end - h.cur_arena.base
                if size != 0 {
                    sys_map(h.cur_arena.base as unsafe::Pointer, size, &gc_controller.heap_released, "heap")
                    let mutable stats = memstats.heap_stats.acquire()
                    atomic::xaddint64(&stats.released, size as int64)
                    memstats.heap_stats.release()
                    h.pages.grow(h.cur_arena.base, size)
                    total_growth += size
                }
            }
            h.cur_arena.base = av as uintptr
            h.cur_arena.end = (av as uintptr) + asize
            if first_grow and RANDOMIZE_HEAP_BASE {
                let bits = LOG_HEAP_ARENA_BYTES - LOG_PALLOC_CHUNK_BYTES
                let offset = next_heap_rand_bits(bits)
                h.cur_arena.base = align_down(h.cur_arena.base | (offset << LOG_PALLOC_CHUNK_BYTES), PALLOC_CHUNK_BYTES)
            }
        }
        n_base = align_up_inner(h.cur_arena.base + ask, phys_page_size_inner)
    }
    let v = h.cur_arena.base
    h.cur_arena.base = n_base
    sys_map(v as unsafe::Pointer, n_base - v, &gc_controller.heap_released, "heap")
    let mutable stats = memstats.heap_stats.acquire()
    atomic::xaddint64(&stats.released, (n_base - v) as int64)
    memstats.heap_stats.release()
    h.pages.grow(v, n_base - v)
    total_growth += n_base - v
    if first_grow and RANDOMIZE_HEAP_BASE {
        let rand_offset = next_heap_rand_bits(LOG_PALLOC_CHUNK_BYTES)
        let rand_num_pages = align_down(rand_offset, PAGE_SIZE_inner_2) / PAGE_SIZE_inner_2
        if rand_num_pages != 0 {
            h.pages.mark_random_padding_pages(v, rand_num_pages)
        }
    }
    return (total_growth, true)
}

// Free the span back into the heap.
function (mutable h: &Mheap).free_span(mutable s: &Mspan) {
    systemstack(function() {
        if trace_alloc_free_enabled() {
            let trace = trace_acquire()
            if trace.ok() {
                trace.span_free(s)
                trace_release(trace)
            }
        }
        lock_inner(&h.lock)
        if MSANENABLED {
            let base = s.base() as unsafe::Pointer
            let bytes = s.npages << gc_pkg::PAGE_SHIFT
            msanfree(base, bytes)
        }
        if ASANENABLED {
            let base = s.base() as unsafe::Pointer
            let bytes = s.npages << gc_pkg::PAGE_SHIFT
            asanpoison(base, bytes)
        }
        if VALGRINDENABLED {
            let base = s.base()
            valgrind_mempool_free(arena_base(arena_index(base)) as unsafe::Pointer, base as unsafe::Pointer)
        }
        h.free_span_locked(s, SPAN_ALLOC_HEAP)
        unlock_inner(&h.lock)
    })
}

// Mheap.free_manual frees a manually-managed span returned by allocManual.
// typ must be the same as the spanAllocType passed to the allocManual that
// allocated s.
// This must only be called when gcphase == _GCoff. See mSpanState for
// an explanation.
// freeManual must be called on the system stack because it acquires
// the heap lock. See mheap for details.
//x:systemstack
function (mutable h: &Mheap).free_manual(mutable s: &Mspan, typ: SpanAllocType) {
    if trace_alloc_free_enabled() {
        let trace = trace_acquire()
        if trace.ok() {
            trace.span_free(s)
            trace_release(trace)
        }
    }
    s.needzero = 1
    lock_inner(&h.lock)
    if VALGRINDENABLED {
        let base = s.base()
        valgrind_mempool_free(arena_base(arena_index(base)) as unsafe::Pointer, base as unsafe::Pointer)
    }
    h.free_span_locked(s, typ)
    unlock_inner(&h.lock)
}

function (mutable h: &Mheap).free_span_locked(mutable s: &Mspan, typ: SpanAllocType) {
    assert_lock_held(&h.lock)
    when s.state.get() is {
        M_SPAN_MANUAL => {
            if s.alloc_count != 0 {
                throw("mheap.freeSpanLocked - invalid stack free")
            }
        }
        M_SPAN_IN_USE => {
            if s.is_user_arena_chunk {
                throw("mheap.freeSpanLocked - invalid free of user arena chunk")
            }
            if s.alloc_count != 0 or s.sweepgen != h.sweepgen {
                print("mheap.freeSpanLocked - span ", s, " ptr ", s.base() as Hex, " allocCount ", s.alloc_count, " sweepgen ", s.sweepgen, "/", h.sweepgen, "\n")
                throw("mheap.freeSpanLocked - invalid free")
            }
            h.pages_in_use.add(-s.npages)
            let (mutable arena, page_idx, page_mask) = page_index_of(s.base())
            atomic::and8(&arena.page_in_use[page_idx], ~page_mask)
            if gc_uses_span_inline_mark_bits(s.elemsize) {
                atomic::and8(&arena.page_use_span_inline_mark_bits[page_idx], ~page_mask)
            }
        }
        _ => {
            throw("mheap.freeSpanLocked - invalid span state")
        }
    }
    let nbytes = s.npages * PAGE_SIZE_inner_2
    gc_controller.heap_free.add(nbytes as int64)
    if typ == SPAN_ALLOC_HEAP {
        gc_controller.heap_in_use.add(-(nbytes as int64))
    }
    let mutable stats = memstats.heap_stats.acquire()
    when typ is {
        SPAN_ALLOC_HEAP => {
            atomic::xaddint64(&stats.in_heap, -(nbytes as int64))
        }
        SPAN_ALLOC_STACK => {
            atomic::xaddint64(&stats.in_stacks, -(nbytes as int64))
        }
        SPAN_ALLOC_WORK_BUF => {
            atomic::xaddint64(&stats.in_work_bufs, -(nbytes as int64))
        }
    }
    memstats.heap_stats.release()
    h.pages.free_inner(s.base(), s.npages)
    s.state.set(M_SPAN_DEAD)
    h.free_m_span_locked(s)
}

// Mheap.scavenge_all acquires the heap lock (blocking any additional
// manipulation of the page allocator) and iterates over the whole
// heap, scavenging every free page available.
// Must run on the system stack because it acquires the heap lock.
//x:systemstack
function (mutable h: &Mheap).scavenge_all() {
    let mutable gp = getg_inner()
    gp.m.mallocing += 1
    let released = h.pages.scavenge_inner(~(0 as uintptr), nil, true)
    gp.m.mallocing -= 1
    if debug.scavtrace > 0 {
        print_scav_trace(0, released, true)
    }
}

//x:linkname runtime_debug_free_os_memory runtime/debug.freeOSMemory
function runtime_debug_free_os_memory() {
    gc()
    systemstack(function() {
        mheap_.scavenge_all()
    })
}

// Initialize a new span with the given start and npages.
function (mutable span: &Mspan).init(base: uintptr, npages: uintptr) {
    span.next = nil
    span.prev = nil
    span.list = nil
    span.start_addr = base
    span.npages = npages
    span.limit = base + npages * gc_pkg::PAGE_SIZE
    span.alloc_count = 0
    span.spanclass = 0
    span.elemsize = 0
    span.speciallock.key = 0
    span.specials = nil
    span.needzero = 0
    span.freeindex = 0
    span.free_index_for_scan = 0
    span.alloc_bits = nil
    span.gcmark_bits = nil
    span.pinner_bits = nil
    span.state.set(M_SPAN_DEAD)
    lock_init(&span.speciallock, LOCK_RANK_MSPAN_SPECIAL)
}

function (span: &Mspan).in_list() -> boolean {
    return span.list != nil
}

// MSpanList heads a linked list of spans.
struct MSpanList {
    _: sys::NotInHeap,
    first: &Mspan,
    last: &Mspan,
}

// Initialize an empty doubly-linked list.
function (mutable list: &MSpanList).init() {
    list.first = nil
    list.last = nil
}

function (mutable list: &MSpanList).remove(mutable span: &Mspan) {
    if span.list != list {
        print("runtime: failed mSpanList.remove span.npages=", span.npages, " span=", span, " prev=", span.prev, " span.list=", span.list, " list=", list, "\n")
        throw("mSpanList.remove")
    }
    if list.first == span {
        list.first = span.next
    } else {
        span.prev.next = span.next
    }
    if list.last == span {
        list.last = span.prev
    } else {
        span.next.prev = span.prev
    }
    span.next = nil
    span.prev = nil
    span.list = nil
}

function (list: &MSpanList).is_empty() -> boolean {
    return list.first == nil
}

function (mutable list: &MSpanList).insert(mutable span: &Mspan) {
    if span.next != nil or span.prev != nil or span.list != nil {
        println("runtime: failed mSpanList.insert", span, span.next, span.prev, span.list)
        throw("mSpanList.insert")
    }
    span.next = list.first
    if list.first != nil {
        list.first.prev = span
    } else {
        list.last = span
    }
    list.first = span
    span.list = list
}

function (mutable list: &MSpanList).insert_back(mutable span: &Mspan) {
    if span.next != nil or span.prev != nil or span.list != nil {
        println("runtime: failed mSpanList.insertBack", span, span.next, span.prev, span.list)
        throw("mSpanList.insertBack")
    }
    span.prev = list.last
    if list.last != nil {
        list.last.next = span
    } else {
        list.first = span
    }
    list.last = span
    span.list = list
}

// MSpanList.take_all removes all spans from other and inserts them at the front
// of list.
function (mutable list: &MSpanList).take_all(mutable other: &MSpanList) {
    if other.is_empty() {
        return
    }
    {
        let mutable s = other.first
        while s != nil {
            s.list = list
            s = s.next
        }
    }
    if list.is_empty() {
        *list = *other
    } else {
        other.last.next = list.first
        list.first.prev = other.last
        list.first = other.first
    }
    (other.first, other.last) = (nil, nil)
}

// KIND_SPECIAL_TINY_BLOCK indicates that a given allocation is a tiny block.
// Ordered before KindSpecialFinalizer and KindSpecialCleanup so that it
// always appears first in the specials list.
// Used only if debug.checkfinalizers != 0.
const KIND_SPECIAL_TINY_BLOCK = 1

// KIND_SPECIAL_FINALIZER is for tracking finalizers.
const KIND_SPECIAL_FINALIZER = 2

// KIND_SPECIAL_WEAK_HANDLE is used for creating weak pointers.
const KIND_SPECIAL_WEAK_HANDLE = 3

// KIND_SPECIAL_PROFILE is for memory profiling.
const KIND_SPECIAL_PROFILE = 4

// KIND_SPECIAL_REACHABLE is a special used for tracking
// reachability during testing.
const KIND_SPECIAL_REACHABLE = 5

// KIND_SPECIAL_PIN_COUNTER is a special used for objects that are pinned
// multiple times
const KIND_SPECIAL_PIN_COUNTER = 6

// KIND_SPECIAL_CLEANUP is for tracking cleanups.
const KIND_SPECIAL_CLEANUP = 7

// KIND_SPECIAL_CHECK_FINALIZER adds additional context to a finalizer or cleanup.
// Used only if debug.checkfinalizers != 0.
const KIND_SPECIAL_CHECK_FINALIZER = 8

// KIND_SPECIAL_BUBBLE is used to associate objects with synctest bubbles.
const KIND_SPECIAL_BUBBLE = 9

// KIND_SPECIAL_SECRET is a special used to mark an object
// as needing zeroing immediately upon freeing.
const KIND_SPECIAL_SECRET = 10

struct Special {
    _: sys::NotInHeap,
    next: &Special,
    offset: uintptr,
    kind: byte,
}

//x:linkname span_has_specials runtime.spanHasSpecials
// span_has_specials marks a span as having specials in the arena bitmap.
function span_has_specials(mutable s: &Mspan) {
    let arena_page = s.base() / PAGE_SIZE_inner_2 % PAGES_PER_ARENA
    let ai = arena_index(s.base())
    let mutable ha = mheap_.arenas[ai.l1()][ai.l2()]
    atomic::or8(&ha.page_specials[arena_page / 8], (1 as uint8) << (arena_page % 8))
}

//x:linkname span_has_no_specials runtime.spanHasNoSpecials
// span_has_no_specials marks a span as having no specials in the arena bitmap.
function span_has_no_specials(mutable s: &Mspan) {
    let arena_page = s.base() / PAGE_SIZE_inner_2 % PAGES_PER_ARENA
    let ai = arena_index(s.base())
    let mutable ha = mheap_.arenas[ai.l1()][ai.l2()]
    atomic::and8(&ha.page_specials[arena_page / 8], ~((1 as uint8) << (arena_page % 8)))
}

// addspecial adds the special record s to the list of special records for
// the object p. All fields of s should be filled in except for
// offset & next, which this routine will fill in.
// Returns true if the special was successfully added, false otherwise.
// (The add will fail only if a record with the same p and s->kind
// already exists unless force is set to true.)
function addspecial(p: unsafe::Pointer, mutable s: &Special, force: boolean) -> boolean {
    let mutable span = span_of_heap(p as uintptr)
    if span == nil {
        throw("addspecial on invalid pointer")
    }
    let mp = acquirem_inner()
    span.ensure_swept()
    let offset = (p as uintptr) - span.base()
    let kind = s.kind
    lock_inner(&span.speciallock)
    let (mutable iter, exists) = span.special_find_splice_point(offset, kind)
    if not exists or force {
        s.offset = offset
        s.next = *iter
        *iter = s
        span_has_specials(span)
    }
    unlock_inner(&span.speciallock)
    releasem_inner(mp)
    keep_alive(p)
    return not exists or force
}

// Removes the Special record of the given kind for the object p.
// Returns the record if the record existed, nil otherwise.
// The caller must FixAlloc_Free the result.
function removespecial(p: unsafe::Pointer, kind: uint8) -> &Special {
    let mutable span = span_of_heap(p as uintptr)
    if span == nil {
        throw("removespecial on invalid pointer")
    }
    let mp = acquirem_inner()
    span.ensure_swept()
    let offset = (p as uintptr) - span.base()
    let mutable result: &Special = nil
    lock_inner(&span.speciallock)
    let (mutable iter, exists) = span.special_find_splice_point(offset, kind)
    if exists {
        let s = *iter
        *iter = s.next
        result = s
    }
    if span.specials == nil {
        span_has_no_specials(span)
    }
    unlock_inner(&span.speciallock)
    releasem_inner(mp)
    return result
}

// Find a splice point in the sorted list and check for an already existing
// record. Returns a pointer to the next-reference in the list predecessor.
// Returns true, if the referenced item is an exact match.
function (mutable span: &Mspan).special_find_splice_point(offset: uintptr, kind: byte) -> (&&Special, boolean) {
    let mutable iter = &span.specials
    let mutable found = false
    loop {
        let mutable s = *iter
        if s == nil {
            break
        }
        if offset == s.offset and kind == s.kind {
            found = true
            break
        }
        if offset < s.offset or (offset == s.offset and kind < s.kind) {
            break
        }
        iter = &s.next
    }
    return (iter, found)
}

// The described object has a finalizer set for it.
// specialfinalizer is allocated from non-GC'd memory, so any heap
// pointers must be specially handled.
struct Specialfinalizer {
    _: sys::NotInHeap,
    special: Special,
    fn: &Funcval,
    nret: uintptr,
    fint: &Type,
    ot: &Ptrtype,
}

// Adds a finalizer to the object p. Returns true if it succeeded.
function addfinalizer(p: unsafe::Pointer, f: &Funcval, nret: uintptr, fint: &Type, ot: &Ptrtype) -> boolean {
    lock_inner(&mheap_.speciallock)
    let mutable s = mheap_.specialfinalizeralloc.alloc() as &Specialfinalizer
    unlock_inner(&mheap_.speciallock)
    s.special.kind = KIND_SPECIAL_FINALIZER
    s.fn = f
    s.nret = nret
    s.fint = fint
    s.ot = ot
    if addspecial(p, &s.special, false) {
        if gcphase != G_COFF {
            let (base, span, _) = find_object(p as uintptr, 0, 0)
            let mp = acquirem_inner()
            let gcw = &mp.p.ptr().gcw
            if not span.spanclass.noscan() {
                scan_object(base, gcw)
            }
            scanblock((&s.fn) as unsafe::Pointer as uintptr, goarch::PTR_SIZE, &oneptrmask[0], gcw, nil)
            releasem_inner(mp)
        }
        return true
    }
    lock_inner(&mheap_.speciallock)
    mheap_.specialfinalizeralloc.free(s as unsafe::Pointer)
    unlock_inner(&mheap_.speciallock)
    return false
}

// Removes the finalizer (if any) from the object p.
function removefinalizer(p: unsafe::Pointer) {
    let s = removespecial(p, KIND_SPECIAL_FINALIZER) as unsafe::Pointer as &Specialfinalizer
    if s == nil {
        return
    }
    lock_inner(&mheap_.speciallock)
    mheap_.specialfinalizeralloc.free(s as unsafe::Pointer)
    unlock_inner(&mheap_.speciallock)
}

// The described object has a cleanup set for it.
struct SpecialCleanup {
    _: sys::NotInHeap,
    special: Special,
    cleanup: CleanupFn,
    id: uint64,
}

//x:linkname add_cleanup_inner runtime.addCleanup
// add_cleanup_inner attaches a cleanup function to the object. Multiple
// cleanups are allowed on an object, and even the same pointer.
// A cleanup id is returned which can be used to uniquely identify
// the cleanup.
function add_cleanup_inner(p: unsafe::Pointer, c: CleanupFn) -> uint64 {
    lock_inner(&mheap_.speciallock)
    let mutable s = mheap_.special_cleanup_alloc.alloc() as &SpecialCleanup
    mheap_.cleanup_id += 1
    let id = mheap_.cleanup_id
    unlock_inner(&mheap_.speciallock)
    s.special.kind = KIND_SPECIAL_CLEANUP
    s.cleanup = c
    s.id = id
    let mp = acquirem_inner()
    addspecial(p, &s.special, true)
    if gcphase != G_COFF {
        gc_scan_cleanup(s, &mp.p.ptr().gcw)
    }
    releasem_inner(mp)
    keep_alive(c)
    return id
}

// Always paired with a specialCleanup or specialfinalizer, adds context.
struct SpecialCheckFinalizer {
    _: sys::NotInHeap,
    special: Special,
    cleanup_id: uint64,
    create_pc: uintptr,
    func_pc: uintptr,
    ptr_type: &Type,
}

//x:linkname set_finalizer_context runtime.setFinalizerContext
// set_finalizer_context adds a specialCheckFinalizer to ptr. ptr must already have a
// finalizer special attached.
function set_finalizer_context(ptr: unsafe::Pointer, ptr_type: &Type, create_pc: uintptr, func_pc: uintptr) {
    set_cleanup_context(ptr, ptr_type, create_pc, func_pc, 0)
}

//x:linkname set_cleanup_context runtime.setCleanupContext
// set_cleanup_context adds a specialCheckFinalizer to ptr. ptr must already have a
// finalizer or cleanup special attached. Pass 0 for the cleanupID to indicate
// a finalizer.
function set_cleanup_context(ptr: unsafe::Pointer, ptr_type: &Type, create_pc: uintptr, func_pc: uintptr, cleanup_id: uint64) {
    lock_inner(&mheap_.speciallock)
    let mutable s = mheap_.special_check_finalizer_alloc.alloc() as &SpecialCheckFinalizer
    unlock_inner(&mheap_.speciallock)
    s.special.kind = KIND_SPECIAL_CHECK_FINALIZER
    s.cleanup_id = cleanup_id
    s.create_pc = create_pc
    s.func_pc = func_pc
    s.ptr_type = ptr_type
    let mp = acquirem_inner()
    addspecial(ptr, &s.special, true)
    releasem_inner(mp)
    keep_alive(ptr)
}

//x:linkname get_cleanup_context runtime.getCleanupContext
function get_cleanup_context(ptr: uintptr, cleanup_id: uint64) -> &SpecialCheckFinalizer {
    assert_world_stopped()
    let mutable span = span_of_heap(ptr)
    if span == nil {
        return nil
    }
    let mutable found: &SpecialCheckFinalizer = nil
    let offset = ptr - span.base()
    let (mutable iter, exists) = span.special_find_splice_point(offset, KIND_SPECIAL_CHECK_FINALIZER)
    if exists {
        loop {
            let mutable s = *iter
            if s == nil {
                break
            }
            if offset == s.offset and KIND_SPECIAL_CHECK_FINALIZER == s.kind and (s as unsafe::Pointer as &SpecialCheckFinalizer).cleanup_id == cleanup_id {
                *iter = s.next
                found = s as unsafe::Pointer as &SpecialCheckFinalizer
                break
            }
            if offset < s.offset or (offset == s.offset and KIND_SPECIAL_CHECK_FINALIZER < s.kind) {
                break
            }
            iter = &s.next
        }
    }
    return found
}

//x:linkname clear_finalizer_context runtime.clearFinalizerContext
// clear_finalizer_context removes the specialCheckFinalizer for the given pointer, if any.
function clear_finalizer_context(ptr: uintptr) {
    clear_cleanup_context(ptr, 0)
}

//x:linkname clear_cleanup_context runtime.clearCleanupContext
// clearFinalizerContext removes the specialCheckFinalizer for the given pointer and cleanup ID, if any.
function clear_cleanup_context(ptr: uintptr, cleanup_id: uint64) {
    let mutable span = span_of_heap(ptr)
    if span == nil {
        return
    }
    let mp = acquirem_inner()
    span.ensure_swept()
    let offset = ptr - span.base()
    let mutable found: &Special = nil
    lock_inner(&span.speciallock)
    let (mutable iter, exists) = span.special_find_splice_point(offset, KIND_SPECIAL_CHECK_FINALIZER)
    if exists {
        loop {
            let mutable s = *iter
            if s == nil {
                break
            }
            if offset == s.offset and KIND_SPECIAL_CHECK_FINALIZER == s.kind and (s as unsafe::Pointer as &SpecialCheckFinalizer).cleanup_id == cleanup_id {
                *iter = s.next
                found = s
                break
            }
            if offset < s.offset or (offset == s.offset and KIND_SPECIAL_CHECK_FINALIZER < s.kind) {
                break
            }
            iter = &s.next
        }
    }
    if span.specials == nil {
        span_has_no_specials(span)
    }
    unlock_inner(&span.speciallock)
    releasem_inner(mp)
    if found == nil {
        return
    }
    lock_inner(&mheap_.speciallock)
    mheap_.special_check_finalizer_alloc.free(found as unsafe::Pointer)
    unlock_inner(&mheap_.speciallock)
}

// Indicates that an allocation is a tiny block.
// Used only if debug.checkfinalizers != 0.
struct SpecialTinyBlock {
    _: sys::NotInHeap,
    special: Special,
}

//x:linkname set_tiny_block_context runtime.setTinyBlockContext
// set_tiny_block_context marks an allocation as a tiny block to diagnostics like
// checkfinalizer.
// A tiny block is only marked if it actually contains more than one distinct
// value, since we're using this for debugging.
function set_tiny_block_context(ptr: unsafe::Pointer) {
    lock_inner(&mheap_.speciallock)
    let mutable s = mheap_.special_tiny_block_alloc.alloc() as &SpecialTinyBlock
    unlock_inner(&mheap_.speciallock)
    s.special.kind = KIND_SPECIAL_TINY_BLOCK
    let mp = acquirem_inner()
    addspecial(ptr, &s.special, false)
    releasem_inner(mp)
    keep_alive(ptr)
}

//x:linkname in_tiny_block runtime.inTinyBlock
// in_tiny_block returns whether ptr is in a tiny alloc block, at one point grouped
// with other distinct values.
function in_tiny_block(mutable ptr: uintptr) -> boolean {
    assert_world_stopped()
    ptr = align_down(ptr, MAX_TINY_SIZE)
    let mutable span = span_of_heap(ptr)
    if span == nil {
        return false
    }
    let offset = ptr - span.base()
    let (_, exists) = span.special_find_splice_point(offset, KIND_SPECIAL_TINY_BLOCK)
    return exists
}

// The described object has a weak pointer.
// Weak pointers in the GC have the following invariants:
// - Strong-to-weak conversions must ensure the strong pointer
// remains live until the weak handle is installed. This ensures
// that creating a weak pointer cannot fail.
// - Weak-to-strong conversions require the weakly-referenced
// object to be swept before the conversion may proceed. This
// ensures that weak-to-strong conversions cannot resurrect
// dead objects by sweeping them before that happens.
// - Weak handles are unique and canonical for each byte offset into
// an object that a strong pointer may point to, until an object
// becomes unreachable.
// - Weak handles contain nil as soon as an object becomes unreachable
// the first time, before a finalizer makes it reachable again. New
// weak handles created after resurrection are newly unique.
// specialWeakHandle is allocated from non-GC'd memory, so any heap
// pointers must be specially handled.
struct SpecialWeakHandle {
    _: sys::NotInHeap,
    special: Special,
    handle: &atomic::Uintptr,
}

//x:linkname internal_weak_runtime_register_weak_pointer weak.runtime_registerWeakPointer
function internal_weak_runtime_register_weak_pointer(p: unsafe::Pointer) -> unsafe::Pointer {
    return get_or_add_weak_handle(p) as unsafe::Pointer
}

//x:linkname internal_weak_runtime_make_strong_from_weak weak.runtime_makeStrongFromWeak
function internal_weak_runtime_make_strong_from_weak(u: unsafe::Pointer) -> unsafe::Pointer {
    let mutable handle = u as &atomic::Uintptr
    let mutable mp = acquirem_inner()
    if work.strong_from_weak.block {
        releasem_inner(mp)
        mp = gc_park_strong_from_weak()
    }
    let p = handle.load()
    if p == 0 {
        releasem_inner(mp)
        return nil
    }
    let mutable span = span_of_heap(p)
    if span == nil {
        if is_go_pointer_without_span(p as unsafe::Pointer) {
            releasem_inner(mp)
            return p as unsafe::Pointer
        }
        releasem_inner(mp)
        return nil
    }
    span.ensure_swept()
    let ptr = handle.load() as unsafe::Pointer
    if gcphase != G_COFF {
        shade(ptr as uintptr)
    }
    releasem_inner(mp)
    keep_alive(ptr)
    return ptr
}

//x:linkname gc_park_strong_from_weak runtime.gcParkStrongFromWeak
// gc_park_strong_from_weak puts the current task on the weak->strong queue and parks.
function gc_park_strong_from_weak() -> &M_inner {
    let mutable mp = acquirem_inner()
    while work.strong_from_weak.block {
        lock_inner(&work.strong_from_weak.lock)
        releasem_inner(mp)
        work.strong_from_weak.q.push_back(getg_inner())
        goparkunlock(&work.strong_from_weak.lock, WAIT_REASON_GC_WEAK_TO_STRONG_WAIT, TRACE_BLOCK_GC_WEAK_TO_STRONG_WAIT, 2)
        mp = acquirem_inner()
    }
    return mp
}

//x:linkname gc_wake_all_strong_from_weak runtime.gcWakeAllStrongFromWeak
// gc_wake_all_strong_from_weak wakes all currently blocked weak->strong
// conversions. This is used at the end of a GC cycle.
// work.strongFromWeak.block must be false to prevent woken tasks
// from immediately going back to sleep.
function gc_wake_all_strong_from_weak() {
    lock_inner(&work.strong_from_weak.lock)
    let mutable list = work.strong_from_weak.q.pop_list()
    injectglist(&list)
    unlock_inner(&work.strong_from_weak.lock)
}

//x:linkname get_or_add_weak_handle runtime.getOrAddWeakHandle
// Retrieves or creates a weak pointer handle for the object p.
function get_or_add_weak_handle(p: unsafe::Pointer) -> &atomic::Uintptr {
    if debug.sbrk != 0 {
        let handle = mheap_.immortal_weak_handles.get_or_add(p as uintptr)
        keep_alive(p)
        return handle
    }
    {
        let handle = get_weak_handle(p)
        if handle != nil {
            keep_alive(p)
            return handle
        }
    }
    lock_inner(&mheap_.speciallock)
    let mutable s = mheap_.special_weak_handle_alloc.alloc() as &SpecialWeakHandle
    unlock_inner(&mheap_.speciallock)
    // N.B. Pad the weak handle to ensure it doesn't share a tiny
    // block with any other allocations. This can lead to leaks, such
    // as in go.dev/issue/76007. As an alternative, we could consider
    // using the currently-unused 8-byte noscan size class.
    struct WeakHandleBox {
        h: atomic::Uintptr,
        _: [byte; MAX_TINY_SIZE - unsafe::sizeof(atomic::Uintptr {})],
    }
    let mutable handle = &(&WeakHandleBox {}).h
    s.special.kind = KIND_SPECIAL_WEAK_HANDLE
    s.handle = handle
    handle.store(p as uintptr)
    if addspecial(p, &s.special, false) {
        if gcphase != G_COFF {
            let mp = acquirem_inner()
            let gcw = &mp.p.ptr().gcw
            scanblock((&s.handle) as unsafe::Pointer as uintptr, goarch::PTR_SIZE, &oneptrmask[0], gcw, nil)
            releasem_inner(mp)
        }
        keep_alive(p)
        keep_alive(handle)
        return handle
    }
    lock_inner(&mheap_.speciallock)
    mheap_.special_weak_handle_alloc.free(s as unsafe::Pointer)
    unlock_inner(&mheap_.speciallock)
    handle = get_weak_handle(p)
    if handle == nil {
        throw("failed to get or create weak handle")
    }
    keep_alive(p)
    keep_alive(handle)
    return handle
}

//x:linkname get_weak_handle runtime.getWeakHandle
function get_weak_handle(p: unsafe::Pointer) -> &atomic::Uintptr {
    let mutable span = span_of_heap(p as uintptr)
    if span == nil {
        if is_go_pointer_without_span(p) {
            return mheap_.immortal_weak_handles.get_or_add(p as uintptr)
        }
        throw("getWeakHandle on invalid pointer")
    }
    let mp = acquirem_inner()
    span.ensure_swept()
    let offset = (p as uintptr) - span.base()
    lock_inner(&span.speciallock)
    let mutable handle: &atomic::Uintptr = nil
    let (iter, exists) = span.special_find_splice_point(offset, KIND_SPECIAL_WEAK_HANDLE)
    if exists {
        handle = ((*iter) as unsafe::Pointer as &SpecialWeakHandle).handle
    }
    unlock_inner(&span.speciallock)
    releasem_inner(mp)
    keep_alive(p)
    return handle
}

struct ImmortalWeakHandleMap {
    root: atomic::UnsafePointer,
}

// ImmortalWeakHandle is a lock-free append-only hash-trie.
// Key features:
// - 2-ary trie. Child nodes are indexed by the highest bit (remaining) of the hash of the address.
// - New nodes are placed at the first empty level encountered.
// - When the first child is added to a node, the existing value is not moved into a child.
// This means that we must check the value at each level, not just at the leaf.
// - No deletion or rebalancing.
// - Intentionally devolves into a linked list on hash collisions (the hash bits will all
// get shifted out during iteration, and new nodes will just be appended to the 0th child).
struct ImmortalWeakHandle {
    _: sys::NotInHeap,
    children: [atomic::UnsafePointer; 2],
    ptr: uintptr,
}

// ImmortalWeakHandle.handle returns a canonical weak handle.
function (mutable h: &ImmortalWeakHandle).handle() -> &atomic::Uintptr {
    return (&h.ptr) as unsafe::Pointer as &atomic::Uintptr
}

// ImmortalWeakHandleMap.get_or_add introduces p, which must be a pointer to immortal memory (for example, a linker-allocated
// object) and returns a weak handle. The weak handle will never become nil.
function (mutable tab: &ImmortalWeakHandleMap).get_or_add(mutable p: uintptr) -> &atomic::Uintptr {
    let mutable new_node: &ImmortalWeakHandle = nil
    let mutable m = &tab.root
    let hash = memhash(abi::no_escape((&p) as unsafe::Pointer), 0, goarch::PTR_SIZE)
    let mutable hash_iter = hash
    loop {
        let mutable n = m.load() as &ImmortalWeakHandle
        if n == nil {
            if new_node == nil {
                new_node = persistentalloc(unsafe::sizeof(ImmortalWeakHandle {}), goarch::PTR_SIZE, &memstats.gc_misc_sys) as &ImmortalWeakHandle
                new_node.ptr = p
            }
            if m.compare_and_swap_no_wb(nil, new_node as unsafe::Pointer) {
                return new_node.handle()
            }
            n = m.load() as &ImmortalWeakHandle
        }
        if n.ptr == p {
            return n.handle()
        }
        m = &n.children[hash_iter >> (8 * goarch::PTR_SIZE - 1)]
        hash_iter <<= 1
    }
}

// The described object is being heap profiled.
struct Specialprofile {
    _: sys::NotInHeap,
    special: Special,
    b: &Bucket,
}

// Set the heap profile bucket associated with addr to b.
function setprofilebucket(p: unsafe::Pointer, b: &Bucket) {
    lock_inner(&mheap_.speciallock)
    let mutable s = mheap_.specialprofilealloc.alloc() as &Specialprofile
    unlock_inner(&mheap_.speciallock)
    s.special.kind = KIND_SPECIAL_PROFILE
    s.b = b
    if not addspecial(p, &s.special, false) {
        throw("setprofilebucket: profile already set")
    }
}

// SpecialReachable tracks whether an object is reachable on the next
// GC cycle. This is used by testing.
struct SpecialReachable {
    special: Special,
    done: boolean,
    reachable: boolean,
}

// SpecialPinCounter tracks whether an object is pinned multiple times.
struct SpecialPinCounter {
    special: Special,
    counter: uintptr,
}

// SpecialSecret tracks whether we need to zero an object immediately
// upon freeing.
struct SpecialSecret {
    _: sys::NotInHeap,
    special: Special,
    size: uintptr,
}

// SpecialsIter helps iterate over specials lists.
struct SpecialsIter {
    pprev: &&Special,
    s: &Special,
}

//x:linkname new_specials_iter runtime.newSpecialsIter
function new_specials_iter(mutable span: &Mspan) -> SpecialsIter {
    return SpecialsIter { pprev: &span.specials, s: span.specials }
}

function (i: &SpecialsIter).valid() -> boolean {
    return i.s != nil
}

function (mutable i: &SpecialsIter).next() {
    i.pprev = &i.s.next
    i.s = *i.pprev
}

// SpecialsIter.unlink_and_next removes the current special from the list and moves
// the iterator to the next special. It returns the unlinked special.
function (mutable i: &SpecialsIter).unlink_and_next() -> &Special {
    let cur = i.s
    i.s = cur.next
    *i.pprev = i.s
    return cur
}

//x:linkname free_special runtime.freeSpecial
// free_special performs any cleanup on special s and deallocates it.
// s must already be unlinked from the specials list.
// TODO(mknyszek): p and size together DO NOT represent a valid allocation.
// size is the size of the allocation block in the span (mspan.elemsize), and p is
// whatever pointer the special was attached to, which need not point to the
// beginning of the block, though it may.
// Consider passing the arguments differently to avoid giving the impression
// that p and size together represent an address range.
function free_special(s: &Special, p: unsafe::Pointer, size: uintptr) {
    when s.kind is {
        KIND_SPECIAL_FINALIZER => {
            let sf = s as unsafe::Pointer as &Specialfinalizer
            queuefinalizer(p, sf.fn, sf.nret, sf.fint, sf.ot)
            lock_inner(&mheap_.speciallock)
            mheap_.specialfinalizeralloc.free(sf as unsafe::Pointer)
            unlock_inner(&mheap_.speciallock)
        }
        KIND_SPECIAL_WEAK_HANDLE => {
            let mutable sw = s as unsafe::Pointer as &SpecialWeakHandle
            sw.handle.store(0)
            lock_inner(&mheap_.speciallock)
            mheap_.special_weak_handle_alloc.free(s as unsafe::Pointer)
            unlock_inner(&mheap_.speciallock)
        }
        KIND_SPECIAL_PROFILE => {
            let sp = s as unsafe::Pointer as &Specialprofile
            m_prof_free(sp.b)
            lock_inner(&mheap_.speciallock)
            mheap_.specialprofilealloc.free(sp as unsafe::Pointer)
            unlock_inner(&mheap_.speciallock)
        }
        KIND_SPECIAL_REACHABLE => {
            let mutable sp = s as unsafe::Pointer as &SpecialReachable
            sp.done = true
        }
        KIND_SPECIAL_PIN_COUNTER => {
            lock_inner(&mheap_.speciallock)
            mheap_.special_pin_counter_alloc.free(s as unsafe::Pointer)
            unlock_inner(&mheap_.speciallock)
        }
        KIND_SPECIAL_CLEANUP => {
            let sc = s as unsafe::Pointer as &SpecialCleanup
            gc_cleanups.enqueue(sc.cleanup)
            lock_inner(&mheap_.speciallock)
            mheap_.special_cleanup_alloc.free(sc as unsafe::Pointer)
            unlock_inner(&mheap_.speciallock)
        }
        KIND_SPECIAL_CHECK_FINALIZER => {
            let sc = s as unsafe::Pointer as &SpecialCheckFinalizer
            lock_inner(&mheap_.speciallock)
            mheap_.special_check_finalizer_alloc.free(sc as unsafe::Pointer)
            unlock_inner(&mheap_.speciallock)
        }
        KIND_SPECIAL_TINY_BLOCK => {
            let st = s as unsafe::Pointer as &SpecialTinyBlock
            lock_inner(&mheap_.speciallock)
            mheap_.special_tiny_block_alloc.free(st as unsafe::Pointer)
            unlock_inner(&mheap_.speciallock)
        }
        KIND_SPECIAL_BUBBLE => {
            let st = s as unsafe::Pointer as &SpecialBubble
            lock_inner(&mheap_.speciallock)
            mheap_.special_bubble_alloc.free(st as unsafe::Pointer)
            unlock_inner(&mheap_.speciallock)
        }
        KIND_SPECIAL_SECRET => {
            let ss = s as unsafe::Pointer as &SpecialSecret
            memclr_no_heap_pointers_inner(p, ss.size)
            lock_inner(&mheap_.speciallock)
            mheap_.special_secret_alloc.free(s as unsafe::Pointer)
            unlock_inner(&mheap_.speciallock)
        }
        _ => {
            throw("bad special kind")
            panic("not reached")
        }
    }
}

// GcBits is an alloc/mark bitmap. This is always used as gcBits.x.
struct GcBits {
    _: sys::NotInHeap,
    x: uint8,
}

// GcBits.bytep returns a pointer to the n'th byte of b.
function (mutable b: &GcBits).bytep(n: uintptr) -> &uint8 {
    return addb(&b.x, n)
}

// GcBits.bitp returns a pointer to the byte containing bit n and a mask for
// selecting that bit from *bytep.
function (mutable b: &GcBits).bitp(n: uintptr) -> (&uint8, uint8) {
    return (b.bytep(n / 8), 1 << (n % 8))
}

const GC_BITS_CHUNK_BYTES = (64 << 10) as uintptr

const GC_BITS_HEADER_BYTES = unsafe::sizeof(GcBitsHeader {})

struct GcBitsHeader {
    free: uintptr,
    next: uintptr,
}

struct GcBitsArena {
    _: sys::NotInHeap,
    free: uintptr,
    next: &GcBitsArena,
    bits: [GcBits; GC_BITS_CHUNK_BYTES - GC_BITS_HEADER_BYTES],
}

//x:linkname gc_bits_arenas runtime.gcBitsArenas
let mutable gc_bits_arenas: struct { lock: Mutex_inner, free: &GcBitsArena, next: &GcBitsArena, current: &GcBitsArena, previous: &GcBitsArena }

// GcBitsArena.try_alloc allocates from b or returns nil if b does not have enough room.
// This is safe to call concurrently.
function (mutable b: &GcBitsArena).try_alloc(bytes: uintptr) -> &GcBits {
    if b == nil or atomic::loaduintptr(&b.free) + bytes > b.bits.length() as uintptr {
        return nil
    }
    let end = atomic::xadduintptr(&b.free, bytes)
    if end > b.bits.length() as uintptr {
        return nil
    }
    let start = end - bytes
    return &b.bits[start]
}

//x:linkname new_mark_bits runtime.newMarkBits
// new_mark_bits returns a pointer to 8 byte aligned bytes
// to be used for a span's mark bits.
function new_mark_bits(nelems: uintptr) -> &GcBits {
    let blocks_needed = (nelems + 63) / 64
    let bytes_needed = blocks_needed * 8
    let mutable head = atomic::loadp((&gc_bits_arenas.next) as unsafe::Pointer) as &GcBitsArena
    {
        let p = head.try_alloc(bytes_needed)
        if p != nil {
            return p
        }
    }
    lock_inner(&gc_bits_arenas.lock)
    {
        let p = gc_bits_arenas.next.try_alloc(bytes_needed)
        if p != nil {
            unlock_inner(&gc_bits_arenas.lock)
            return p
        }
    }
    let mutable fresh = new_arena_may_unlock()
    {
        let p = gc_bits_arenas.next.try_alloc(bytes_needed)
        if p != nil {
            fresh.next = gc_bits_arenas.free
            gc_bits_arenas.free = fresh
            unlock_inner(&gc_bits_arenas.lock)
            return p
        }
    }
    let p = fresh.try_alloc(bytes_needed)
    if p == nil {
        throw("markBits overflow")
    }
    fresh.next = gc_bits_arenas.next
    atomic::storep_no_wb((&gc_bits_arenas.next) as unsafe::Pointer, fresh as unsafe::Pointer)
    unlock_inner(&gc_bits_arenas.lock)
    return p
}

//x:linkname new_alloc_bits runtime.newAllocBits
// new_alloc_bits returns a pointer to 8 byte aligned bytes
// to be used for this span's alloc bits.
// newAllocBits is used to provide newly initialized spans
// allocation bits. For spans not being initialized the
// mark bits are repurposed as allocation bits when
// the span is swept.
function new_alloc_bits(nelems: uintptr) -> &GcBits {
    return new_mark_bits(nelems)
}

//x:linkname next_mark_bit_arena_epoch runtime.nextMarkBitArenaEpoch
// next_mark_bit_arena_epoch establishes a new epoch for the arenas
// holding the mark bits. The arenas are named relative to the
// current GC cycle which is demarcated by the call to finishweep_m.
// All current spans have been swept.
// During that sweep each span allocated room for its gcmarkBits in
// gcBitsArenas.next block. gcBitsArenas.next becomes the gcBitsArenas.current
// where the GC will mark objects and after each span is swept these bits
// will be used to allocate objects.
// gcBitsArenas.current becomes gcBitsArenas.previous where the span's
// gcAllocBits live until all the spans have been swept during this GC cycle.
// The span's sweep extinguishes all the references to gcBitsArenas.previous
// by pointing gcAllocBits into the gcBitsArenas.current.
// The gcBitsArenas.previous is released to the gcBitsArenas.free list.
function next_mark_bit_arena_epoch() {
    lock_inner(&gc_bits_arenas.lock)
    if gc_bits_arenas.previous != nil {
        if gc_bits_arenas.free == nil {
            gc_bits_arenas.free = gc_bits_arenas.previous
        } else {
            let mutable last = gc_bits_arenas.previous
            {
                last = gc_bits_arenas.previous
                while last.next != nil {
                    last = last.next
                }
            }
            last.next = gc_bits_arenas.free
            gc_bits_arenas.free = gc_bits_arenas.previous
        }
    }
    gc_bits_arenas.previous = gc_bits_arenas.current
    gc_bits_arenas.current = gc_bits_arenas.next
    atomic::storep_no_wb((&gc_bits_arenas.next) as unsafe::Pointer, nil)
    unlock_inner(&gc_bits_arenas.lock)
}

//x:linkname new_arena_may_unlock runtime.newArenaMayUnlock
// new_arena_may_unlock allocates and zeroes a gcBits arena.
// The caller must hold gcBitsArena.lock. This may temporarily release it.
function new_arena_may_unlock() -> &GcBitsArena {
    let mutable result: &GcBitsArena = nil
    if gc_bits_arenas.free == nil {
        unlock_inner(&gc_bits_arenas.lock)
        result = sys_alloc(GC_BITS_CHUNK_BYTES, &memstats.gc_misc_sys, "gc bits") as &GcBitsArena
        if result == nil {
            throw("runtime: cannot allocate memory")
        }
        lock_inner(&gc_bits_arenas.lock)
    } else {
        result = gc_bits_arenas.free
        gc_bits_arenas.free = gc_bits_arenas.free.next
        memclr_no_heap_pointers_inner(result as unsafe::Pointer, GC_BITS_CHUNK_BYTES)
    }
    result.next = nil
    if unsafe::offsetof(GcBitsArena {}.bits) & 7 == 0 {
        result.free = 0
    } else {
        result.free = 8 - (((&result.bits[0]) as unsafe::Pointer as uintptr) & 7)
    }
    return result
}
