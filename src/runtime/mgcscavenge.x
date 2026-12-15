// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Scavenging free pages.
//
// This file implements scavenging (the release of physical pages backing mapped
// memory) of free and unused pages in the heap as a way to deal with page-level
// fragmentation and reduce the RSS of Go applications.
//
// Scavenging in Go happens on two fronts: there's the background
// (asynchronous) scavenger and the allocation-time (synchronous) scavenger.
//
// The former happens on a goroutine much like the background sweeper which is
// soft-capped at using scavengePercent of the mutator's time, based on
// order-of-magnitude estimates of the costs of scavenging. The latter happens
// when allocating pages from the heap.
//
// The scavenger's primary goal is to bring the estimated heap RSS of the
// application down to a goal.
//
// Before we consider what this looks like, we need to split the world into two
// halves. One in which a memory limit is not set, and one in which it is.
//
// For the former, the goal is defined as:
//   (retainExtraPercent+100) / 100 * (heapGoal / lastHeapGoal) * lastHeapInUse
//
// Essentially, we wish to have the application's RSS track the heap goal, but
// the heap goal is defined in terms of bytes of objects, rather than pages like
// RSS. As a result, we need to take into account for fragmentation internal to
// spans. heapGoal / lastHeapGoal defines the ratio between the current heap goal
// and the last heap goal, which tells us by how much the heap is growing and
// shrinking. We estimate what the heap will grow to in terms of pages by taking
// this ratio and multiplying it by heapInUse at the end of the last GC, which
// allows us to account for this additional fragmentation. Note that this
// procedure makes the assumption that the degree of fragmentation won't change
// dramatically over the next GC cycle. Overestimating the amount of
// fragmentation simply results in higher memory use, which will be accounted
// for by the next pacing up date. Underestimating the fragmentation however
// could lead to performance degradation. Handling this case is not within the
// scope of the scavenger. Situations where the amount of fragmentation balloons
// over the course of a single GC cycle should be considered pathologies,
// flagged as bugs, and fixed appropriately.
//
// An additional factor of retainExtraPercent is added as a buffer to help ensure
// that there's more unscavenged memory to allocate out of, since each allocation
// out of scavenged memory incurs a potentially expensive page fault.
//
// If a memory limit is set, then we wish to pick a scavenge goal that maintains
// that memory limit. For that, we look at total memory that has been committed
// (memstats.mappedReady) and try to bring that down below the limit. In this case,
// we want to give buffer space in the *opposite* direction. When the application
// is close to the limit, we want to make sure we push harder to keep it under, so
// if we target below the memory limit, we ensure that the background scavenger is
// giving the situation the urgency it deserves.
//
// In this case, the goal is defined as:
//    (100-reduceExtraPercent) / 100 * memoryLimit
//
// We compute both of these goals, and check whether either of them have been met.
// The background scavenger continues operating as long as either one of the goals
// has not been met.
//
// The goals are updated after each GC.
//
// Synchronous scavenging happens for one of two reasons: if an allocation would
// exceed the memory limit or whenever the heap grows in size, for some
// definition of heap-growth. The intuition behind this second reason is that the
// application had to grow the heap because existing fragments were not sufficiently
// large to satisfy a page-level memory allocation, so we scavenge those fragments
// eagerly to offset the growth in RSS that results.
//
// Lastly, not all pages are available for scavenging at all times and in all cases.
// The background scavenger and heap-growth scavenger only release memory in chunks
// that have not been densely-allocated for at least 1 full GC cycle. The reason
// behind this is likelihood of reuse: the Go heap is allocated in a first-fit order
// and by the end of the GC mark phase, the heap tends to be densely packed. Releasing
// memory in these densely packed chunks while they're being packed is counter-productive,
// and worse, it breaks up huge pages on systems that support them. The scavenger (invoked
// during memory allocation) further ensures that chunks it identifies as "dense" are
// immediately eligible for being backed by huge pages. Note that for the most part these
// density heuristics are best-effort heuristics. It's totally possible (but unlikely)
// that a chunk that just became dense is scavenged in the case of a race between memory
// allocation and scavenging.
//
// When synchronously scavenging for the memory limit or for debug.FreeOSMemory, these
// "dense" packing heuristics are ignored (in other words, scavenging is "forced") because
// in these scenarios returning memory to the OS is more important than keeping CPU
// overheads low.

// X 0.0.3 — src/runtime/mgcscavenge.x
module runtime

import internal.goos
import internal.runtime.atomic
import internal.runtime.sys
import unsafe

// The background scavenger is paced according to these parameters.
// scavengePercent represents the portion of mutator time we're willing
// to spend on scavenging in percent.
const SCAVENGE_PERCENT_inner = 1

// RETAIN_EXTRA_PERCENT represents the amount of memory over the heap goal
// that the scavenger should keep as a buffer space for the allocator.
// This constant is used when we do not have a memory limit set.
// The purpose of maintaining this overhead is to have a greater pool of
// unscavenged memory available for allocation (since using scavenged memory
// incurs an additional cost), to account for heap fragmentation and
// the ever-changing layout of the heap.
const RETAIN_EXTRA_PERCENT = 10

// REDUCE_EXTRA_PERCENT represents the amount of memory under the limit
// that the scavenger should target. For example, 5 means we target 95%
// of the limit.
// The purpose of shooting lower than the limit is to ensure that, once
// close to the limit, the scavenger is working hard to maintain it. If
// we have a memory limit set but are far away from it, there's no harm
// in leaving up to 100-retainExtraPercent live, and it's more efficient
// anyway, for the same reasons that retainExtraPercent exists.
const REDUCE_EXTRA_PERCENT = 5

// MAX_PAGES_PER_PHYS_PAGE is the maximum number of supported runtime pages per
// physical page, based on maxPhysPageSize.
const MAX_PAGES_PER_PHYS_PAGE = MAX_PHYS_PAGE_SIZE / PAGE_SIZE_inner_2

// SCAVENGE_COST_RATIO is the approximate ratio between the costs of using previously
// scavenged memory and scavenging memory.
// For most systems the cost of scavenging greatly outweighs the costs
// associated with using scavenged memory, making this constant 0. On other systems
// (especially ones where "sysUsed" is not just a no-op) this cost is non-trivial.
// This ratio is used as part of multiplicative factor to help the scavenger account
// for the additional costs of using scavenged memory in its pacing.
const SCAVENGE_COST_RATIO = 0.7 * (goos::IS_DARWIN + goos::IS_IOS)

// scavChunkHiOcFrac indicates the fraction of pages that need to be allocated
// in the chunk in a single GC cycle for it to be considered high density.
const SCAV_CHUNK_HI_OCC_FRAC = 0.96875

const SCAV_CHUNK_HI_OCC_PAGES = (SCAV_CHUNK_HI_OCC_FRAC * PALLOC_CHUNK_PAGES_inner) as uint16

//x:linkname heap_retained runtime.heapRetained
// heap_retained returns an estimate of the current heap RSS.
function heap_retained() -> uint64 {
    return gc_controller.heap_in_use.load() + gc_controller.heap_free.load()
}

//x:linkname gc_pace_scavenger runtime.gcPaceScavenger
// gc_pace_scavenger updates the scavenger's pacing, particularly
// its rate and RSS goal. For this, it requires the current heapGoal,
// and the heapGoal for the previous GC cycle.
// The RSS goal is based on the current heap goal with a small overhead
// to accommodate non-determinism in the allocator.
// The pacing is based on scavengePageRate, which applies to both regular and
// huge pages. See that constant for more information.
// Must be called whenever GC pacing is updated.
// mheap_.lock must be held or the world must be stopped.
function gc_pace_scavenger(memory_limit: int64, heap_goal: uint64, last_heap_goal: uint64) {
    assert_world_stopped_or_lock_held(&mheap_.lock)
    let memory_limit_goal = ((memory_limit as float) * (1 - REDUCE_EXTRA_PERCENT / 100.0)) as uint64
    let mapped_ready = gc_controller.mapped_ready.load()
    if mapped_ready <= memory_limit_goal {
        scavenge.memory_limit_goal.store(~(0 as uint64))
    } else {
        scavenge.memory_limit_goal.store(memory_limit_goal)
    }
    if last_heap_goal == 0 {
        scavenge.gc_percent_goal.store(~(0 as uint64))
        return
    }
    let goal_ratio = (heap_goal as float) / (last_heap_goal as float)
    let mutable gc_percent_goal = ((memstats.last_heap_in_use as float) * goal_ratio) as uint64
    gc_percent_goal += gc_percent_goal / (1.0 / (RETAIN_EXTRA_PERCENT / 100.0))
    gc_percent_goal = (gc_percent_goal + (phys_page_size_inner as uint64) - 1) & ~((phys_page_size_inner as uint64) - 1)
    let heap_retained_now = heap_retained()
    if heap_retained_now <= gc_percent_goal or heap_retained_now - gc_percent_goal < phys_page_size_inner as uint64 {
        scavenge.gc_percent_goal.store(~(0 as uint64))
    } else {
        scavenge.gc_percent_goal.store(gc_percent_goal)
    }
}

let mutable scavenge: struct { gc_percent_goal: atomic::Uint64, memory_limit_goal: atomic::Uint64, assist_time: atomic::Int64, background_time: atomic::Int64 }

// It doesn't really matter what value we start at, but we can't be zero, because
// that'll cause divide-by-zero issues. Pick something conservative which we'll
// also use as a fallback.
const STARTING_SCAV_SLEEP_RATIO = 0.001

// Spend at least 1 ms scavenging, otherwise the corresponding
// sleep time to maintain our desired utilization is too low to
// be reliable.
const MIN_SCAV_WORK_TIME = 1e6

// Sleep/wait state of the background scavenger.
let mutable scavenger: ScavengerState

struct ScavengerState {
    lock: Mutex_inner,
    g: &G_inner,
    timer: &Timer,
    sysmon_wake: atomic::Uint32,
    parked: boolean,
    print_controller_reset: boolean,
    target_cpu_fraction: float,
    sleep_ratio: float,
    sleep_controller: PiController,
    controller_cooldown: int64,
    sleep_stub: (int64) -> int64,
    scavenge: (uintptr) -> (uintptr, int64),
    should_stop: () -> boolean,
    gomaxprocs: () -> int32,
}

// ScavengerState.init initializes a scavenger state and wires to the current G.
// Must be called from a regular task that can allocate.
function (mutable s: &ScavengerState).init() {
    if s.g != nil {
        throw("scavenger state is already wired")
    }
    lock_init(&s.lock, LOCK_RANK_SCAVENGE)
    s.g = getg_inner()
    s.timer = &Timer {}
    let f = function(s: any, _: uintptr, _: int64) {
        (assert_as<&ScavengerState>(s)).wake()
    }
    s.timer.init(f, s)
    s.sleep_controller = PiController { kp: 0.3375, ti: 3.2e6, tt: 1e9, min: 0.001, max: 1000.0 }
    s.sleep_ratio = STARTING_SCAV_SLEEP_RATIO
    if s.scavenge == nil {
        s.scavenge = function(n: uintptr) -> (uintptr, int64) {
            let start = nanotime_inner()
            let r = mheap_.pages.scavenge_inner(n, nil, false)
            let end = nanotime_inner()
            if start >= end {
                return (r, 0)
            }
            scavenge.background_time.add(end - start)
            return (r, end - start)
        }
    }
    if s.should_stop == nil {
        s.should_stop = function() -> boolean {
            return heap_retained() <= scavenge.gc_percent_goal.load() and gc_controller.mapped_ready.load() <= scavenge.memory_limit_goal.load()
        }
    }
    if s.gomaxprocs == nil {
        s.gomaxprocs = function() -> int32 {
            return gomaxprocs_inner
        }
    }
}

// ScavengerState.park parks the scavenger task.
function (mutable s: &ScavengerState).park() {
    lock_inner(&s.lock)
    if getg_inner() != s.g {
        throw("tried to park scavenger from another goroutine")
    }
    s.parked = true
    goparkunlock(&s.lock, WAIT_REASON_GC_SCAVENGE_WAIT, TRACE_BLOCK_SYSTEM_GOROUTINE, 2)
}

// ScavengerState.ready signals to sysmon that the scavenger should be awoken.
function (mutable s: &ScavengerState).ready() {
    s.sysmon_wake.store(1)
}

// ScavengerState.wake immediately unparks the scavenger if necessary.
// Safe to run without a P.
function (mutable s: &ScavengerState).wake() {
    lock_inner(&s.lock)
    if s.parked {
        s.sysmon_wake.store(0)
        s.parked = false
        let mutable list = GList {}
        list.push(s.g)
        injectglist(&list)
    }
    unlock_inner(&s.lock)
}

// ScavengerState.sleep puts the scavenger to sleep based on the amount of time that it worked
// in nanoseconds.
// Note that this function should only be called by the scavenger.
// The scavenger may be woken up earlier by a pacing change, and it may not go
// to sleep at all if there's a pending pacing change.
function (mutable s: &ScavengerState).sleep(mutable worked: float) {
    lock_inner(&s.lock)
    if getg_inner() != s.g {
        throw("tried to sleep scavenger from another goroutine")
    }
    if worked < MIN_SCAV_WORK_TIME {
        worked = MIN_SCAV_WORK_TIME
    }
    worked *= 1 + SCAVENGE_COST_RATIO
    let sleep_time = (worked / s.sleep_ratio) as int64
    let mutable slept: int64 = 0
    if s.sleep_stub == nil {
        let start = nanotime_inner()
        s.timer.reset(start + sleep_time, 0)
        s.parked = true
        goparkunlock(&s.lock, WAIT_REASON_SLEEP, TRACE_BLOCK_SLEEP, 2)
        slept = nanotime_inner() - start
        lock_inner(&s.lock)
        s.timer.stop()
        unlock_inner(&s.lock)
    } else {
        unlock_inner(&s.lock)
        slept = s.sleep_stub(sleep_time)
    }
    if s.controller_cooldown > 0 {
        let t = slept + (worked as int64)
        if t > s.controller_cooldown {
            s.controller_cooldown = 0
        } else {
            s.controller_cooldown -= t
        }
        return
    }
    let ideal_fraction = (SCAVENGE_PERCENT_inner as float) / 100.0
    let cpu_fraction = worked / (((slept as float) + worked) * (s.gomaxprocs() as float))
    let mutable ok: boolean = false
    (s.sleep_ratio, ok) = s.sleep_controller.next(cpu_fraction, ideal_fraction, (slept as float) + worked)
    if not ok {
        s.sleep_ratio = STARTING_SCAV_SLEEP_RATIO
        s.controller_cooldown = 5e9
        s.controller_failed()
    }
}

// ScavengerState.controller_failed indicates that the scavenger's scheduling
// controller failed.
function (mutable s: &ScavengerState).controller_failed() {
    lock_inner(&s.lock)
    s.print_controller_reset = true
    unlock_inner(&s.lock)
}

// ScavengerState.run is the body of the main scavenging loop.
// Returns the number of bytes released and the estimated time spent
// releasing those bytes.
// Must be run on the scavenger task.
function (mutable s: &ScavengerState).run() -> (uintptr, float) {
    let mutable released: uintptr = 0
    let mutable worked: float = 0.0
    lock_inner(&s.lock)
    if getg_inner() != s.g {
        throw("tried to run scavenger from another goroutine")
    }
    unlock_inner(&s.lock)
    while worked < MIN_SCAV_WORK_TIME {
        if s.should_stop() {
            break
        }
        // SCAVENGE_QUANTUM is the amount of memory we try to scavenge
        // in one go. A smaller value means the scavenger is more responsive
        // to the scheduler in case of e.g. preemption. A larger value means
        // that the overheads of scavenging are better amortized, so better
        // scavenging throughput.
        // The current value is chosen assuming a cost of ~10µs/physical page
        // (this is somewhat pessimistic), which implies a worst-case latency of
        // about 160µs for 4 KiB physical pages. The current value is biased
        // toward latency over throughput.
        const SCAVENGE_QUANTUM = 64 << 10
        let (r, duration) = s.scavenge(SCAVENGE_QUANTUM)
        // On some platforms we may see end >= start if the time it takes to scavenge
        // memory is less than the minimum granularity of its clock (e.g. Windows) or
        // due to clock bugs.
        // In this case, just assume scavenging takes 10 µs per regular physical page
        // (determined empirically), and conservatively ignore the impact of huge pages
        // on timing.
        const APPROX_WORKED_NS_PER_PHYSICAL_PAGE = 10e3
        if duration == 0 {
            worked += APPROX_WORKED_NS_PER_PHYSICAL_PAGE * ((r / phys_page_size_inner) as float)
        } else {
            worked += duration as float
        }
        released += r
        if r < SCAVENGE_QUANTUM {
            break
        }
        if faketime != 0 {
            break
        }
    }
    if released > 0 and released < phys_page_size_inner {
        throw("released less than one physical page of memory")
    }
    return (released, worked)
}

// Background scavenger.
// The background scavenger maintains the RSS of the application below
// the line described by the proportional scavenging statistics in
// the mheap struct.
function bgscavenge(c: Channel<integer>) {
    scavenger.init()
    c.send(1)
    scavenger.park()
    loop {
        let (released, work_time) = scavenger.run()
        if released == 0 {
            scavenger.park()
            continue
        }
        mheap_.pages.scav.released_bg.add(released)
        scavenger.sleep(work_time)
    }
}

// PageAlloc.scavenge_inner scavenges nbytes worth of free pages, starting with the
// highest address first. Successive calls continue from where it left
// off until the heap is exhausted. force makes all memory available to
// scavenge, ignoring huge page heuristics.
// Returns the amount of memory scavenged in bytes.
// scavenge always tries to scavenge nbytes worth of memory, and will
// only fail to do so if the heap is exhausted for now.
function (mutable p: &PageAlloc_inner).scavenge_inner(nbytes: uintptr, should_stop: () -> boolean, force: boolean) -> uintptr {
    let mutable released = 0 as uintptr
    while released < nbytes {
        let (ci, page_idx) = p.scav.index.find(force)
        if ci == 0 {
            break
        }
        systemstack(function() {
            released += p.scavenge_one(ci, page_idx, nbytes - released)
        })
        if should_stop != nil and should_stop() {
            break
        }
    }
    return released
}

//x:linkname print_scav_trace runtime.printScavTrace
// print_scav_trace prints a scavenge trace line to standard error.
// released should be the amount of memory released since the last time this
// was called, and forced indicates whether the scavenge was forced by the
// application.
// scavenger.lock must be held.
function print_scav_trace(released_bg: uintptr, released_eager: uintptr, forced: boolean) {
    assert_lock_held(&scavenger.lock)
    printlock()
    print("scav ", released_bg >> 10, " KiB work (bg), ", released_eager >> 10, " KiB work (eager), ", gc_controller.heap_released.load() >> 10, " KiB now, ", gc_controller.heap_in_use.load() * 100 / heap_retained(), "% util")
    if forced {
        print(" (forced)")
    } else if scavenger.print_controller_reset {
        print(" [controller reset]")
        scavenger.print_controller_reset = false
    }
    println()
    printunlock()
}

// PageAlloc.scavenge_one walks over the chunk at chunk index ci and searches for
// a contiguous run of pages to scavenge. It will try to scavenge
// at most max bytes at once, but may scavenge more to avoid
// breaking huge pages. Once it scavenges some memory it returns
// how much it scavenged in bytes.
// searchIdx is the page index to start searching from in ci.
// Returns the number of bytes scavenged.
// Must run on the systemstack because it acquires p.mheapLock.
//x:systemstack
function (mutable p: &PageAlloc_inner).scavenge_one(ci: ChunkIdx_inner, search_idx: uint, max: uintptr) -> uintptr {
    let mutable max_pages = max / PAGE_SIZE_inner_2
    if max % PAGE_SIZE_inner_2 != 0 {
        max_pages += 1
    }
    let mutable min_pages = phys_page_size_inner / PAGE_SIZE_inner_2
    if min_pages < 1 {
        min_pages = 1
    }
    lock_inner(p.mheap_lock)
    if p.summary[p.summary.length() - 1][ci].max() >= min_pages as uint {
        let (base, npages) = p.chunk_of(ci).find_scavenge_candidate_inner(search_idx, min_pages, max_pages)
        if npages != 0 {
            let addr = chunk_base(ci) + (base as uintptr) * PAGE_SIZE_inner_2
            p.chunk_of(ci).alloc_range_inner(base, npages)
            p.update(addr, npages as uintptr, true, true)
            unlock_inner(p.mheap_lock)
            if not p.test {
                sys_unused(addr as unsafe::Pointer, (npages as uintptr) * PAGE_SIZE_inner_2)
                let nbytes = (npages * PAGE_SIZE_inner_2) as int64
                gc_controller.heap_released.add(nbytes)
                gc_controller.heap_free.add(-nbytes)
                let mutable stats = memstats.heap_stats.acquire()
                atomic::xaddint64(&stats.committed, -nbytes)
                atomic::xaddint64(&stats.released, nbytes)
                memstats.heap_stats.release()
            }
            lock_inner(p.mheap_lock)
            {
                let b = OffAddr { a: addr }
                if b.less_than(p.search_addr) {
                    p.search_addr = b
                }
            }
            p.chunk_of(ci).palloc_bits_field.free(base, npages)
            p.update(addr, npages as uintptr, true, false)
            p.chunk_of(ci).scavenged_field.set_range(base, npages)
            unlock_inner(p.mheap_lock)
            return (npages as uintptr) * PAGE_SIZE_inner_2
        }
    }
    p.scav.index.set_empty(ci)
    unlock_inner(p.mheap_lock)
    return 0
}

//x:linkname fill_aligned_inner runtime.fillAligned
// fill_aligned_inner returns x but with all zeroes in m-aligned
// groups of m bits set to 1 if any bit in the group is non-zero.
// For example, fillAligned(0x0100a3, 8) == 0xff00ff.
// Note that if m == 1, this is a no-op.
// m must be a power of 2 <= maxPagesPerPhysPage.
function fill_aligned_inner(mutable x: uint64, m: uint) -> uint64 {
    let apply = function(x: uint64, c: uint64) -> uint64 {
        return ~(((x & c) + c) | x | c)
    }
    when m is {
        1 => {
            return x
        }
        2 => {
            x = apply(x, 0x5555555555555555)
        }
        4 => {
            x = apply(x, 0x7777777777777777)
        }
        8 => {
            x = apply(x, 0x7f7f7f7f7f7f7f7f)
        }
        16 => {
            x = apply(x, 0x7fff7fff7fff7fff)
        }
        32 => {
            x = apply(x, 0x7fffffff7fffffff)
        }
        64 => {
            x = apply(x, 0x7fffffffffffffff)
        }
        _ => {
            throw("bad m value")
        }
    }
    return ~((x - (x >> (m - 1))) | x)
}

// PallocData.find_scavenge_candidate_inner returns a start index and a size for this pallocData
// segment which represents a contiguous region of free and unscavenged memory.
// searchIdx indicates the page index within this chunk to start the search, but
// note that findScavengeCandidate searches backwards through the pallocData. As
// a result, it will return the highest scavenge candidate in address order.
// min indicates a hard minimum size and alignment for runs of pages. That is,
// findScavengeCandidate will not return a region smaller than min pages in size,
// or that is min pages or greater in size but not aligned to min. min must be
// a non-zero power of 2 <= maxPagesPerPhysPage.
// max is a hint for how big of a region is desired. If max >= pallocChunkPages, then
// findScavengeCandidate effectively returns entire free and unscavenged regions.
// If max < pallocChunkPages, it may truncate the returned region such that size is
// max. However, findScavengeCandidate may still return a larger region if, for
// example, it chooses to preserve huge pages, or if max is not aligned to min (it
// will round up). That is, even if max is small, the returned size is not guaranteed
// to be equal to max. max is allowed to be less than min, in which case it is as if
// max == min.
function (m: &PallocData_inner).find_scavenge_candidate_inner(search_idx: uint, minimum: uintptr, mutable max: uintptr) -> (uint, uint) {
    if minimum & (minimum - 1) != 0 or minimum == 0 {
        print("runtime: min = ", minimum, "\n")
        throw("min must be a non-zero power of 2")
    } else if minimum > MAX_PAGES_PER_PHYS_PAGE {
        print("runtime: min = ", minimum, "\n")
        throw("min too large")
    }
    if max == 0 {
        max = minimum
    } else {
        max = align_up_inner(max, minimum)
    }
    let mutable i = (search_idx / 64) as integer
    while i >= 0 {
        let x = fill_aligned_inner(m.scavenged_field[i] | m.palloc_bits_field[i], minimum as uint)
        if x != ~(0 as uint64) {
            break
        }
        i -= 1
    }
    if i < 0 {
        return (0, 0)
    }
    let x = fill_aligned_inner(m.scavenged_field[i] | m.palloc_bits_field[i], minimum as uint)
    let z1 = sys::leading_zeros64(~x) as uint
    let mutable run = 0 as uint
    let end = (i as uint) * 64 + (64 - z1)
    if x << z1 != 0 {
        run = sys::leading_zeros64(x << z1) as uint
    } else {
        run = 64 - z1
        {
            let mutable j = i - 1
            while j >= 0 {
                let x = fill_aligned_inner(m.scavenged_field[j] | m.palloc_bits_field[j], minimum as uint)
                run += sys::leading_zeros64(x) as uint
                if x != 0 {
                    break
                }
                j -= 1
            }
        }
    }
    let mutable size = min(run, max as uint)
    let mutable start = end - size
    if phys_huge_page_size_inner > PAGE_SIZE_inner_2 and phys_huge_page_size_inner > phys_page_size_inner {
        let pages_per_huge_page = phys_huge_page_size_inner / PAGE_SIZE_inner_2
        let huge_page_above = align_up_inner(start as uintptr, pages_per_huge_page) as uint
        if huge_page_above <= end {
            let huge_page_below = align_down(start as uintptr, pages_per_huge_page) as uint
            if huge_page_below >= end - run {
                size = size + (start - huge_page_below)
                start = huge_page_below
            }
        }
    }
    return (start, size)
}

// ScavengeIndex_inner is a structure for efficiently managing which pageAlloc chunks have
// memory available to scavenge.
struct ScavengeIndex_inner {
    chunks: [AtomicScavChunkData],
    min: atomic::Uintptr,
    max: atomic::Uintptr,
    min_heap_idx: atomic::Uintptr,
    search_addr_bg: AtomicOffAddr,
    search_addr_force: AtomicOffAddr,
    free_hwm: OffAddr,
    gen: uint32,
    test: boolean,
}

// ScavengeIndex.init initializes the scavengeIndex.
// Returns the amount added to sysStat.
function (mutable s: &ScavengeIndex_inner).init(test: boolean, sys_stat: &SysMemStat) -> uintptr {
    s.search_addr_bg.clear()
    s.search_addr_force.clear()
    s.free_hwm = min_off_addr
    s.test = test
    return s.sys_init(test, sys_stat)
}

// sysGrow updates the index's backing store in response to a heap growth.
// Returns the amount of memory added to sysStat.
function (mutable s: &ScavengeIndex_inner).grow(base: uintptr, limit: uintptr, sys_stat: &SysMemStat) -> uintptr {
    let min_heap_idx = s.min_heap_idx.load()
    {
        let base_idx = chunk_index(base) as uintptr
        if min_heap_idx == 0 or base_idx < min_heap_idx {
            s.min_heap_idx.store(base_idx)
        }
    }
    return s.sys_grow(base, limit, sys_stat)
}

// ScavengeIndex.find returns the highest chunk index that may contain pages available to scavenge.
// It also returns an offset to start searching in the highest chunk.
function (mutable s: &ScavengeIndex_inner).find(force: boolean) -> (ChunkIdx_inner, uint) {
    let mutable cursor = &s.search_addr_bg
    if force {
        cursor = &s.search_addr_force
    }
    let (search_addr, marked) = cursor.load()
    if search_addr == min_off_addr.addr() {
        return (0, 0)
    }
    let gen = s.gen
    let min = s.min_heap_idx.load() as ChunkIdx_inner
    let start = chunk_index(search_addr)
    {
        let mutable i = start
        while i >= min {
            if not s.chunks[i].load().should_scavenge(gen, force) {
                i -= 1
                continue
            }
            if i == start {
                return (i, chunk_page_index(search_addr))
            }
            let new_search_addr = chunk_base(i) + PALLOC_CHUNK_BYTES - PAGE_SIZE_inner_2
            if marked {
                cursor.store_unmark(search_addr, new_search_addr)
            } else {
                cursor.store_min(new_search_addr)
            }
            return (i, PALLOC_CHUNK_PAGES_inner - 1)
            i -= 1
        }
    }
    cursor.clear()
    return (0, 0)
}

// ScavengeIndex.alloc updates metadata for chunk at index ci with the fact that
// an allocation of npages occurred. It also eagerly attempts to collapse
// the chunk's memory into hugepage if the chunk has become sufficiently
// dense and we're not allocating the whole chunk at once (which suggests
// the allocation is part of a bigger one and it's probably not worth
// eagerly collapsing).
// alloc may only run concurrently with find.
function (mutable s: &ScavengeIndex_inner).alloc(ci: ChunkIdx_inner, npages: uint) {
    let mutable sc = s.chunks[ci].load()
    sc.alloc(npages, s.gen)
    s.chunks[ci].store(sc)
}

// ScavengeIndex.free updates metadata for chunk at index ci with the fact that
// a free of npages occurred.
// free may only run concurrently with find.
function (mutable s: &ScavengeIndex_inner).free(ci: ChunkIdx_inner, page: uint, npages: uint) {
    let mutable sc = s.chunks[ci].load()
    sc.free(npages, s.gen)
    s.chunks[ci].store(sc)
    let addr = chunk_base(ci) + ((page + npages - 1) as uintptr) * PAGE_SIZE_inner_2
    if s.free_hwm.less_than(OffAddr { a: addr }) {
        s.free_hwm = OffAddr { a: addr }
    }
    let (search_addr, _) = s.search_addr_force.load()
    if OffAddr { a: search_addr }.less_than(OffAddr { a: addr }) {
        s.search_addr_force.store_marked(addr)
    }
}

// ScavengeIndex.next_gen moves the scavenger forward one generation. Must be called
// once per GC cycle, but may be called more often to force more memory
// to be released.
// nextGen may only run concurrently with find.
function (mutable s: &ScavengeIndex_inner).next_gen() {
    s.gen += 1
    let (search_addr, _) = s.search_addr_bg.load()
    if OffAddr { a: search_addr }.less_than(s.free_hwm) {
        s.search_addr_bg.store_marked(s.free_hwm.addr())
    }
    s.free_hwm = min_off_addr
}

// ScavengeIndex.set_empty marks that the scavenger has finished looking at ci
// for now to prevent the scavenger from getting stuck looking
// at the same chunk.
// setEmpty may only run concurrently with find.
function (mutable s: &ScavengeIndex_inner).set_empty(ci: ChunkIdx_inner) {
    let mutable val = s.chunks[ci].load()
    val.scav_chunk_flags.set_empty()
    s.chunks[ci].store(val)
}

// AtomicScavChunkData is an atomic wrapper around a scavChunkData
// that stores it in its packed form.
struct AtomicScavChunkData {
    value: atomic::Uint64,
}

// AtomicScavChunkData.load loads and unpacks a scavChunkData.
function (mutable sc: &AtomicScavChunkData).load() -> ScavChunkData {
    return unpack_scav_chunk_data(sc.value.load())
}

// AtomicScavChunkData.store packs and writes a new scavChunkData. store must be serialized
// with other calls to store.
function (mutable sc: &AtomicScavChunkData).store(ssc: ScavChunkData) {
    sc.value.store(ssc.pack())
}

// ScavChunkData tracks information about a palloc chunk for
// scavenging. It packs well into 64 bits.
// The zero value always represents a valid newly-grown chunk.
struct ScavChunkData {
    in_use: uint16,
    last_in_use: uint16,
    gen: uint32,
    scav_chunk_flags: ScavChunkFlags,
}

function (self_recv: &ScavChunkData).is_empty() -> boolean {
    return self_recv.scav_chunk_flags.is_empty()
}

function (self_recv: &ScavChunkData).set_empty() {
    self_recv.scav_chunk_flags.set_empty()
}

function (self_recv: &ScavChunkData).set_non_empty() {
    self_recv.scav_chunk_flags.set_non_empty()
}

//x:linkname unpack_scav_chunk_data runtime.unpackScavChunkData
// unpack_scav_chunk_data unpacks a scavChunkData from a uint64.
function unpack_scav_chunk_data(sc: uint64) -> ScavChunkData {
    return ScavChunkData {
        in_use: sc as uint16,
        last_in_use: ((sc >> 16) as uint16) & SCAV_CHUNK_IN_USE_MASK,
        gen: (sc >> 32) as uint32,
        scav_chunk_flags: (((sc >> (16 + LOG_SCAV_CHUNK_IN_USE_MAX)) as uint8) & SCAV_CHUNK_FLAGS_MASK) as ScavChunkFlags,
    }
}

// ScavChunkData.pack returns sc packed into a uint64.
function (sc: ScavChunkData).pack() -> uint64 {
    return (sc.in_use as uint64) | ((sc.last_in_use as uint64) << 16) | ((sc.scav_chunk_flags as uint64) << (16 + LOG_SCAV_CHUNK_IN_USE_MAX)) | ((sc.gen as uint64) << 32)
}

// SCAV_CHUNK_HAS_FREE indicates whether the chunk has anything left to
// scavenge. This is the opposite of "empty," used elsewhere in this
// file. The reason we say "HasFree" here is so the zero value is
// correct for a newly-grown chunk. (New memory is scavenged.)
const SCAV_CHUNK_HAS_FREE: ScavChunkFlags = 1

// SCAV_CHUNK_MAX_FLAGS is the maximum number of flags we can have, given how
// a scavChunkData is packed into 8 bytes.
const SCAV_CHUNK_MAX_FLAGS = 6

const SCAV_CHUNK_FLAGS_MASK = (1 << SCAV_CHUNK_MAX_FLAGS) - 1

// LOG_SCAV_CHUNK_IN_USE_MAX is the number of bits needed to represent the number
// of pages allocated in a single chunk. This is 1 more than log2 of the
// number of pages in the chunk because we need to represent a fully-allocated
// chunk.
const LOG_SCAV_CHUNK_IN_USE_MAX = LOG_PALLOC_CHUNK_PAGES + 1

const SCAV_CHUNK_IN_USE_MASK = (1 << LOG_SCAV_CHUNK_IN_USE_MAX) - 1

// ScavChunkFlags is a set of bit-flags for the scavenger for each palloc chunk.
type ScavChunkFlags = uint8

// ScavChunkFlags.is_empty returns true if the hasFree flag is unset.
function (sc: &ScavChunkFlags).is_empty() -> boolean {
    return *sc & SCAV_CHUNK_HAS_FREE == 0
}

// ScavChunkFlags.set_empty clears the hasFree flag.
function (mutable sc: &ScavChunkFlags).set_empty() {
    *sc &= ~(SCAV_CHUNK_HAS_FREE as ScavChunkFlags)
}

// ScavChunkFlags.set_non_empty sets the hasFree flag.
function (mutable sc: &ScavChunkFlags).set_non_empty() {
    *sc |= SCAV_CHUNK_HAS_FREE
}

// ScavChunkData.should_scavenge returns true if the corresponding chunk should be interrogated
// by the scavenger.
function (mutable sc: ScavChunkData).should_scavenge(curr_gen: uint32, force: boolean) -> boolean {
    if sc.scav_chunk_flags.is_empty() {
        return false
    }
    if force {
        return true
    }
    if sc.gen == curr_gen {
        return sc.in_use < SCAV_CHUNK_HI_OCC_PAGES and sc.last_in_use < SCAV_CHUNK_HI_OCC_PAGES
    }
    return sc.in_use < SCAV_CHUNK_HI_OCC_PAGES
}

// ScavChunkData.alloc updates sc given that npages were allocated in the corresponding chunk.
function (mutable sc: &ScavChunkData).alloc(npages: uint, new_gen: uint32) {
    if (sc.in_use as uint) + npages > PALLOC_CHUNK_PAGES_inner {
        print("runtime: inUse=", sc.in_use, " npages=", npages, "\n")
        throw("too many pages allocated in chunk?")
    }
    if sc.gen != new_gen {
        sc.last_in_use = sc.in_use
        sc.gen = new_gen
    }
    sc.in_use += npages as uint16
    if sc.in_use == PALLOC_CHUNK_PAGES_inner {
        sc.scav_chunk_flags.set_empty()
    }
}

// ScavChunkData.free updates sc given that npages was freed in the corresponding chunk.
function (mutable sc: &ScavChunkData).free(npages: uint, new_gen: uint32) {
    if sc.in_use as uint < npages {
        print("runtime: inUse=", sc.in_use, " npages=", npages, "\n")
        throw("allocated pages below zero?")
    }
    if sc.gen != new_gen {
        sc.last_in_use = sc.in_use
        sc.gen = new_gen
    }
    sc.in_use -= npages as uint16
    sc.scav_chunk_flags.set_non_empty()
}

struct PiController {
    kp: float,
    ti: float,
    tt: float,
    min: float,
    max: float,
    err_integral: float,
    err_overflow: boolean,
    input_overflow: boolean,
}

// PiController.next provides a new sample to the controller.
// input is the sample, setpoint is the desired point, and period is how much
// time (in whatever unit makes the most sense) has passed since the last sample.
// Returns a new value for the variable it's controlling, and whether the operation
// completed successfully. One reason this might fail is if error has been growing
// in an unbounded manner, to the point of overflow.
// In the specific case of an error overflow occurs, the errOverflow field will be
// set and the rest of the controller's internal state will be fully reset.
function (mutable c: &PiController).next(input: float, setpoint: float, period: float) -> (float, boolean) {
    let prop = c.kp * (setpoint - input)
    let raw_output = prop + c.err_integral
    let mutable output = raw_output
    if is_inf(output) or is_nan(output) {
        c.reset()
        c.input_overflow = true
        return (c.min, false)
    }
    if output < c.min {
        output = c.min
    } else if output > c.max {
        output = c.max
    }
    if c.ti != 0 and c.tt != 0 {
        c.err_integral += c.kp * period / c.ti * (setpoint - input) + period / c.tt * (output - raw_output)
        if is_inf(c.err_integral) or is_nan(c.err_integral) {
            c.reset()
            c.err_overflow = true
            return (c.min, false)
        }
    }
    return (output, true)
}

// PiController.reset resets the controller state, except for controller error flags.
function (mutable c: &PiController).reset() {
    c.err_integral = 0
}
