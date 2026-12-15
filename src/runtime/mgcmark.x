// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Garbage collector: marking and scanning

// X 0.0.1 — src/runtime/mgcmark.x
module runtime

import internal.abi
import internal.goarch
import internal.goexperiment
import internal.runtime.atomic
import internal.runtime.sys
import unsafe

const FIXED_ROOT_FINALIZERS = 0

const FIXED_ROOT_FREE_G_STACKS = 1

const FIXED_ROOT_CLEANUPS = 2

const FIXED_ROOT_COUNT = 3

// ROOT_BLOCK_BYTES is the number of bytes to scan per data or
// BSS root.
const ROOT_BLOCK_BYTES = 256 << 10

// MAX_OBLET_BYTES is the maximum bytes of an object to scan at
// once. Larger objects will be split up into "oblets" of at
// most this size. Since we can scan 1–2 MB/ms, 128 KB bounds
// scan preemption at ~100 µs.
// This must be > _MaxSmallSize so that the object base is the
// span base.
const MAX_OBLET_BYTES = 128 << 10

// DRAIN_CHECK_THRESHOLD specifies how many units of work to do
// between self-preemption checks in gcDrain. Assuming a scan
// rate of 1 MB/ms, this is ~100 µs. Lower values have higher
// overhead in the scan loop (the scheduler check may perform
// a syscall, so its overhead is nontrivial). Higher values
// make the system less responsive to incoming work.
const DRAIN_CHECK_THRESHOLD = 100000

// PAGES_PER_SPAN_ROOT indicates how many pages to scan from a span root
// at a time. Used by special root marking.
// Higher values improve throughput by increasing locality, but
// increase the minimum latency of a marking operation.
// Must be a multiple of the pageInUse bitmap element size and
// must also evenly divide pagesPerArena.
const PAGES_PER_SPAN_ROOT = min(512, PAGES_PER_ARENA)

// G.internal_blocked returns true if the task is blocked due to an
// internal (non-leaking) waitReason, e.g. waiting for the netpoller or garbage collector.
// Such tasks are never leak detection candidates according to the GC.
//x:nosplit
function (gp: &G_inner).internal_blocked() -> boolean {
    let reason = gp.waitreason
    return reason < WAIT_REASON_CHAN_RECEIVE_NIL_CHAN or WAIT_REASON_SYNC_WAIT_GROUP_WAIT < reason
}

//x:linkname all_gs_snapshot_sorted_for_gc runtime.allGsSnapshotSortedForGC
// all_gs_snapshot_sorted_for_gc takes a snapshot of allgs and returns a sorted
// array of Gs. The array is sorted by the G's status, with running Gs
// first, followed by blocked Gs. The returned index indicates the cutoff
// between runnable and blocked Gs.
// The world must be stopped or allglock must be held.
function all_gs_snapshot_sorted_for_gc() -> ([&G_inner], integer) {
    assert_world_stopped_or_lock_held(&allglock)
    for gp in allgs {
        gp.atomicstatus.compare_and_swap(GLEAKED, GWAITING)
    }
    let mutable allgs_sorted = ([&G_inner])::with_length(allgs.length())
    let mutable curr_index = 0
    let mutable blocked_index = allgs_sorted.length() - 1
    for gp in allgs {
        {
            let status = readgstatus(gp)
            if status != GWAITING or gp.internal_blocked() {
                allgs_sorted[curr_index] = gp
                curr_index += 1
            } else {
                allgs_sorted[blocked_index] = gp
                blocked_index -= 1
            }
        }
    }
    return (allgs_sorted, blocked_index + 1)
}

//x:linkname gc_prepare_mark_roots runtime.gcPrepareMarkRoots
// gc_prepare_mark_roots queues root scanning jobs (stacks, globals, and
// some miscellany) and initializes scanning-related state.
// The world must be stopped.
function gc_prepare_mark_roots() {
    assert_world_stopped()
    let n_blocks = function(bytes: uintptr) -> integer {
        return div_round_up(bytes, ROOT_BLOCK_BYTES) as integer
    }
    work.n_data_roots = 0
    work.n_bss_roots = 0
    for datap in active_modules() {
        let n_data_roots = n_blocks(datap.edata - datap.data)
        if n_data_roots > work.n_data_roots {
            work.n_data_roots = n_data_roots
        }
        let n_bss_roots = n_blocks(datap.ebss - datap.bss)
        if n_bss_roots > work.n_bss_roots {
            work.n_bss_roots = n_bss_roots
        }
    }
    mheap_.mark_arenas = mheap_.heap_arenas[..<mheap_.heap_arenas.length()].clip()
    work.n_span_roots = mheap_.mark_arenas.length() * (PAGES_PER_ARENA / PAGES_PER_SPAN_ROOT)
    if work.goroutine_leak.enabled {
        (work.stack_roots, work.n_maybe_runnable_stack_roots) = all_gs_snapshot_sorted_for_gc()
    } else {
        work.stack_roots = all_gs_snapshot()
        work.n_maybe_runnable_stack_roots = work.stack_roots.length()
    }
    work.n_stack_roots = work.stack_roots.length()
    work.markroot_next.store(0)
    work.markroot_jobs.store((FIXED_ROOT_COUNT + work.n_data_roots + work.n_bss_roots + work.n_span_roots + work.n_maybe_runnable_stack_roots) as uint32)
    work.base_data = FIXED_ROOT_COUNT as uint32
    work.base_bss = work.base_data + (work.n_data_roots as uint32)
    work.base_spans = work.base_bss + (work.n_bss_roots as uint32)
    work.base_stacks = work.base_spans + (work.n_span_roots as uint32)
    work.base_end = work.base_stacks + (work.n_stack_roots as uint32)
}

//x:linkname gc_mark_root_check runtime.gcMarkRootCheck
// gc_mark_root_check checks that all roots have been scanned. It is
// purely for debugging.
function gc_mark_root_check() {
    {
        let next = work.markroot_next.load()
        let jobs = work.markroot_jobs.load()
        if next < jobs {
            print(next, " of ", jobs, " markroot jobs done\n")
            throw("left over markroot jobs")
        }
    }
    let mutable i = 0
    for_each_g_race(function(gp: &G_inner) {
        if i >= work.n_stack_roots {
            return
        }
        if not gp.gcscandone {
            println("gp", gp, "goid", gp.goid, "status", readgstatus(gp), "gcscandone", gp.gcscandone)
            throw("scan missed a g")
        }
        i += 1
    })
}

// oneptrmask for an allocation containing a single pointer.
let mutable oneptrmask = ([byte; 1]) { 1 }

// markroot scans the i'th root.
// Preemption must be disabled (because this uses a gcWork).
// Returns the amount of GC work credit produced by the operation.
// If flushBgCredit is true, then that credit is also flushed
// to the background credit pool.
// nowritebarrier is only advisory here.
//x:nowritebarrier
function markroot(gcw: &GcWork, i: uint32, flush_bg_credit: boolean) -> int64 {
    let mutable work_done: int64 = 0
    let mutable work_counter: &atomic::Int64 = nil
    when {
        work.base_data <= i and i < work.base_bss => {
            work_counter = &gc_controller.globals_scan_work
            for datap in active_modules() {
                work_done += markroot_block(datap.data, datap.edata - datap.data, datap.gcdatamask.bytedata, gcw, (i - work.base_data) as integer)
            }
        }
        work.base_bss <= i and i < work.base_spans => {
            work_counter = &gc_controller.globals_scan_work
            for datap in active_modules() {
                work_done += markroot_block(datap.bss, datap.ebss - datap.bss, datap.gcbssmask.bytedata, gcw, (i - work.base_bss) as integer)
            }
        }
        i == FIXED_ROOT_FINALIZERS => {
            {
                let mutable fb = allfin
                while fb != nil {
                    let cnt = atomic::load(&fb.cnt) as uintptr
                    scanblock((&fb.fin[0]) as unsafe::Pointer as uintptr, cnt * unsafe::sizeof(fb.fin[0]), &finptrmask[0], gcw, nil)
                    fb = fb.alllink
                }
            }
        }
        i == FIXED_ROOT_FREE_G_STACKS => {
            systemstack(markroot_free_g_stacks)
        }
        i == FIXED_ROOT_CLEANUPS => {
            {
                let mutable cb = gc_cleanups.all.load() as &CleanupBlock
                while cb != nil {
                    let n = atomic::load(&cb.cleanup_block_header.n) as uintptr
                    scanblock((&cb.cleanups[0]) as unsafe::Pointer as uintptr, n * unsafe::sizeof(CleanupFn {}), &cleanup_block_ptr_mask[0], gcw, nil)
                    cb = cb.cleanup_block_header.alllink
                }
            }
        }
        work.base_spans <= i and i < work.base_stacks => {
            markroot_spans(gcw, (i - work.base_spans) as integer)
        }
        _ => {
            work_counter = &gc_controller.stack_scan_work
            if i < work.base_stacks or work.base_end <= i {
                printlock()
                print("runtime: markroot index ", i, " not in stack roots range [", work.base_stacks, ", ", work.base_end, ")\n")
                throw("markroot: bad index")
            }
            let mutable gp = work.stack_roots[i - work.base_stacks]
            let status = readgstatus(gp)
            if (status == GWAITING or status == GSYSCALL) and gp.waitsince == 0 {
                gp.waitsince = work.tstart
            }
            systemstack(function() {
                let user_g = getg_inner().m.curg
                let self_scan = gp == user_g and readgstatus(user_g) == GRUNNING
                if self_scan {
                    cas_g_to_waiting_for_suspend_g(user_g, GRUNNING, WAIT_REASON_GARBAGE_COLLECTION_SCAN)
                }
                let stopped = suspend_g(gp)
                if stopped.dead {
                    gp.gcscandone = true
                    return
                }
                if gp.gcscandone {
                    throw("g already scanned")
                }
                work_done += scanstack(gp, gcw)
                gp.gcscandone = true
                resume_g(stopped)
                if self_scan {
                    casgstatus(user_g, GWAITING, GRUNNING)
                }
            })
        }
    }
    if work_counter != nil and work_done != 0 {
        work_counter.add(work_done)
        if flush_bg_credit {
            gc_flush_bg_credit(work_done)
        }
    }
    return work_done
}

//x:linkname markroot_block runtime.markrootBlock
// markroot_block scans the shard'th shard of the block of memory [b0,
// b0+n0), with the given pointer mask.
// Returns the amount of work done.
//x:nowritebarrier
function markroot_block(b0: uintptr, n0: uintptr, ptrmask0: &uint8, gcw: &GcWork, shard: integer) -> int64 {
    if ROOT_BLOCK_BYTES % (8 * goarch::PTR_SIZE) != 0 {
        throw("rootBlockBytes must be a multiple of 8*ptrSize")
    }
    let off = (shard as uintptr) * ROOT_BLOCK_BYTES
    if off >= n0 {
        return 0
    }
    let b = b0 + off
    let ptrmask = add(ptrmask0 as unsafe::Pointer, (shard as uintptr) * (ROOT_BLOCK_BYTES / (8 * goarch::PTR_SIZE))) as &uint8
    let mutable n = ROOT_BLOCK_BYTES as uintptr
    if off + n > n0 {
        n = n0 - off
    }
    scanblock(b, n, ptrmask, gcw, nil)
    return n as int64
}

//x:linkname markroot_free_g_stacks runtime.markrootFreeGStacks
// markroot_free_g_stacks frees stacks of dead Gs.
// This does not free stacks of dead Gs cached on Ps, but having a few
// cached stacks around isn't a problem.
function markroot_free_g_stacks() {
    lock_inner(&sched.g_free.lock)
    let mutable list = sched.g_free.stack
    sched.g_free.stack = GList {}
    unlock_inner(&sched.g_free.lock)
    if list.empty() {
        return
    }
    let mutable tail: &G_inner = nil
    {
        let mutable gp = list.head.ptr()
        while gp != nil {
            tail = gp
            stackfree(gp.stack)
            gp.stack.lo = 0
            gp.stack.hi = 0
            if VALGRINDENABLED {
                valgrind_deregister_stack(gp.valgrind_stack_id)
                gp.valgrind_stack_id = 0
            }
            gp = gp.schedlink.ptr()
        }
    }
    let q = GQueue { head: list.head, tail: tail.guintptr(), size: list.size }
    lock_inner(&sched.g_free.lock)
    sched.g_free.no_stack.push_all(q)
    unlock_inner(&sched.g_free.lock)
}

//x:linkname markroot_spans runtime.markrootSpans
// markroot_spans marks roots for one shard of markArenas.
//x:nowritebarrier
function markroot_spans(gcw: &GcWork, shard: integer) {
    let sg = mheap_.sweepgen
    let ai = mheap_.mark_arenas[shard / (PAGES_PER_ARENA / PAGES_PER_SPAN_ROOT)]
    let ha = mheap_.arenas[ai.l1()][ai.l2()]
    let arena_page = ((shard as uintptr) * PAGES_PER_SPAN_ROOT % PAGES_PER_ARENA) as uint
    let mutable specialsbits = ha.page_specials[arena_page / 8..]
    specialsbits = specialsbits[..<PAGES_PER_SPAN_ROOT / 8]
    for i in 0..<specialsbits.length() {
        let specials = atomic::load8(&specialsbits[i])
        if specials == 0 {
            continue
        }
        {
            let mutable j = 0 as uint
            while j < 8 {
                if specials & (1 << j) == 0 {
                    j += 1
                    continue
                }
                let mutable s = ha.spans[arena_page + (i as uint) * 8 + j]
                {
                    let state = s.state.get()
                    if state != M_SPAN_IN_USE {
                        print("s.state = ", state, "\n")
                        throw("non in-use span found with specials bit set")
                    }
                }
                if not use_checkmark and not (s.sweepgen == sg or s.sweepgen == sg + 3) {
                    print("sweep ", s.sweepgen, " ", sg, "\n")
                    throw("gc: unswept span")
                }
                lock_inner(&s.speciallock)
                {
                    let mutable sp = s.specials
                    while sp != nil {
                        when sp.kind is {
                            KIND_SPECIAL_FINALIZER => {
                                gc_scan_finalizer(sp as unsafe::Pointer as &Specialfinalizer, s, gcw)
                            }
                            KIND_SPECIAL_WEAK_HANDLE => {
                                let mutable spw = sp as unsafe::Pointer as &SpecialWeakHandle
                                scanblock((&spw.handle) as unsafe::Pointer as uintptr, goarch::PTR_SIZE, &oneptrmask[0], gcw, nil)
                            }
                            KIND_SPECIAL_CLEANUP => {
                                gc_scan_cleanup(sp as unsafe::Pointer as &SpecialCleanup, gcw)
                            }
                        }
                        sp = sp.next
                    }
                }
                unlock_inner(&s.speciallock)
                j += 1
            }
        }
    }
}

//x:linkname gc_scan_finalizer runtime.gcScanFinalizer
// gc_scan_finalizer scans the relevant parts of a finalizer special as a root.
function gc_scan_finalizer(mutable spf: &Specialfinalizer, mutable s: &Mspan, gcw: &GcWork) {
    let p = s.base() + spf.special.offset / s.elemsize * s.elemsize
    if not s.spanclass.noscan() {
        scan_object(p, gcw)
    }
    scanblock((&spf.fn) as unsafe::Pointer as uintptr, goarch::PTR_SIZE, &oneptrmask[0], gcw, nil)
}

//x:linkname gc_scan_cleanup runtime.gcScanCleanup
// gc_scan_cleanup scans the relevant parts of a cleanup special as a root.
function gc_scan_cleanup(mutable spc: &SpecialCleanup, gcw: &GcWork) {
    scanblock((&spc.cleanup) as unsafe::Pointer as uintptr, unsafe::sizeof(CleanupFn {}), &cleanup_fn_ptr_mask[0], gcw, nil)
}

//x:linkname gc_assist_alloc runtime.gcAssistAlloc
// gc_assist_alloc performs GC work to make gp's assist debt positive.
// gp must be the calling user task.
// This must be called with preemption enabled.
function gc_assist_alloc(mutable gp: &G_inner) {
    if getg_inner() == gp.m.g0 {
        return
    }
    {
        let mp = getg_inner().m
        if mp.locks > 0 or mp.preemptoff != "" {
            return
        }
    }
    {
        let mutable gp = getg_inner()
        if gp.bubble != nil {
            let bubble = gp.bubble
            gp.bubble = nil
            defer function() {
                gp.bubble = bubble
            }()
        }
    }
    let mutable entered_mark_assist_for_tracing = false
    label 'retry:
    if gc_cpu_limiter.limiting() {
        if entered_mark_assist_for_tracing {
            let trace = trace_acquire()
            if trace.ok() {
                trace.gc_mark_assist_done()
                gp.in_mark_assist = false
                trace_release(trace)
            } else {
                gp.in_mark_assist = false
            }
        }
        return
    }
    let assist_work_per_byte = gc_controller.assist_work_per_byte.load()
    let assist_bytes_per_work = gc_controller.assist_bytes_per_work.load()
    let mutable debt_bytes = -gp.gc_assist_bytes
    let mutable scan_work = (assist_work_per_byte * (debt_bytes as float)) as int64
    if scan_work < GC_OVER_ASSIST_WORK {
        scan_work = GC_OVER_ASSIST_WORK
        debt_bytes = (assist_bytes_per_work * (scan_work as float)) as int64
    }
    let bg_scan_credit = gc_controller.bg_scan_credit.load()
    let mutable stolen = 0 as int64
    if bg_scan_credit > 0 {
        if bg_scan_credit < scan_work {
            stolen = bg_scan_credit
            gp.gc_assist_bytes += 1 + ((assist_bytes_per_work * (stolen as float)) as int64)
        } else {
            stolen = scan_work
            gp.gc_assist_bytes += debt_bytes
        }
        gc_controller.bg_scan_credit.add(-stolen)
        scan_work -= stolen
        if scan_work == 0 {
            if entered_mark_assist_for_tracing {
                let trace = trace_acquire()
                if trace.ok() {
                    trace.gc_mark_assist_done()
                    gp.in_mark_assist = false
                    trace_release(trace)
                } else {
                    gp.in_mark_assist = false
                }
            }
            return
        }
    }
    if not entered_mark_assist_for_tracing {
        let trace = trace_acquire()
        if trace.ok() {
            trace.gc_mark_assist_start()
            gp.in_mark_assist = true
            trace_release(trace)
        } else {
            gp.in_mark_assist = true
        }
        entered_mark_assist_for_tracing = true
    }
    systemstack(function() {
        gc_assist_alloc1(gp, scan_work)
    })
    let completed = gp.param != nil
    gp.param = nil
    if completed {
        gc_mark_done()
    }
    if gp.gc_assist_bytes < 0 {
        if gp.preempt {
            gosched()
            jump 'retry
        }
        if not gc_park_assist() {
            jump 'retry
        }
    }
    if entered_mark_assist_for_tracing {
        let trace = trace_acquire()
        if trace.ok() {
            trace.gc_mark_assist_done()
            gp.in_mark_assist = false
            trace_release(trace)
        } else {
            gp.in_mark_assist = false
        }
    }
}

//x:linkname gc_assist_alloc1 runtime.gcAssistAlloc1
// gc_assist_alloc1 is the part of gcAssistAlloc that runs on the system
// stack. This is a separate function to make it easier to see that
// we're not capturing anything from the user stack, since the user
// stack may move while we're in this function.
// gcAssistAlloc1 indicates whether this assist completed the mark
// phase by setting gp.param to non-nil. This can't be communicated on
// the stack since it may move.
//x:systemstack
function gc_assist_alloc1(mutable gp: &G_inner, scan_work: int64) {
    gp.param = nil
    if atomic::load(&gc_blacken_enabled) == 0 {
        gp.gc_assist_bytes = 0
        return
    }
    let start_time = nanotime_inner()
    let track_limiter_event = gp.m.p.ptr().limiter_event.start(LIMITER_EVENT_MARK_ASSIST, start_time)
    gc_begin_work()
    cas_g_to_waiting_for_suspend_g(gp, GRUNNING, WAIT_REASON_GC_ASSIST_MARKING)
    let gcw = &getg_inner().m.p.ptr().gcw
    let work_done = gc_drain_n(gcw, scan_work)
    casgstatus(gp, GWAITING, GRUNNING)
    let assist_bytes_per_work = gc_controller.assist_bytes_per_work.load()
    gp.gc_assist_bytes += 1 + ((assist_bytes_per_work * (work_done as float)) as int64)
    if gc_end_work() {
        gp.param = gp as unsafe::Pointer
    }
    let now = nanotime_inner()
    let duration = now - start_time
    let mutable pp = gp.m.p.ptr()
    pp.gc_assist_time += duration
    if track_limiter_event {
        pp.limiter_event.stop(LIMITER_EVENT_MARK_ASSIST, now)
    }
    if pp.gc_assist_time > GC_ASSIST_TIME_SLACK {
        gc_controller.assist_time.add(pp.gc_assist_time)
        gc_cpu_limiter.update(now)
        pp.gc_assist_time = 0
    }
}

//x:linkname gc_wake_all_assists runtime.gcWakeAllAssists
// gc_wake_all_assists wakes all currently blocked assists. This is used
// at the end of a GC cycle. gcBlackenEnabled must be false to prevent
// new assists from going to sleep after this point.
function gc_wake_all_assists() {
    lock_inner(&work.assist_queue.lock)
    let mutable list = work.assist_queue.q.pop_list()
    injectglist(&list)
    unlock_inner(&work.assist_queue.lock)
}

//x:linkname gc_park_assist runtime.gcParkAssist
// gc_park_assist puts the current task on the assist queue and parks.
// gcParkAssist reports whether the assist is now satisfied. If it
// returns false, the caller must retry the assist.
function gc_park_assist() -> boolean {
    lock_inner(&work.assist_queue.lock)
    if atomic::load(&gc_blacken_enabled) == 0 {
        unlock_inner(&work.assist_queue.lock)
        return true
    }
    let gp = getg_inner()
    let old_list = work.assist_queue.q
    work.assist_queue.q.push_back(gp)
    if gc_controller.bg_scan_credit.load() > 0 {
        work.assist_queue.q = old_list
        if old_list.tail != 0 {
            old_list.tail.ptr().schedlink.set(nil)
        }
        unlock_inner(&work.assist_queue.lock)
        return false
    }
    goparkunlock(&work.assist_queue.lock, WAIT_REASON_GC_ASSIST_WAIT, TRACE_BLOCK_GC_MARK_ASSIST, 2)
    return true
}

//x:linkname gc_flush_bg_credit runtime.gcFlushBgCredit
// gc_flush_bg_credit flushes scanWork units of background scan work
// credit. This first satisfies blocked assists on the
// work.assistQueue and then flushes any remaining credit to
// gcController.bgScanCredit.
// Write barriers are disallowed because this is used by gcDrain after
// it has ensured that all work is drained and this must preserve that
// condition.
//x:nowritebarrierrec
function gc_flush_bg_credit(mutable scan_work: int64) {
    if work.assist_queue.q.empty() {
        gc_controller.bg_scan_credit.add(scan_work)
        return
    }
    let assist_bytes_per_work = gc_controller.assist_bytes_per_work.load()
    let mutable scan_bytes = ((scan_work as float) * assist_bytes_per_work) as int64
    lock_inner(&work.assist_queue.lock)
    while not work.assist_queue.q.empty() and scan_bytes > 0 {
        let mutable gp = work.assist_queue.q.pop()
        if scan_bytes + gp.gc_assist_bytes >= 0 {
            scan_bytes += gp.gc_assist_bytes
            gp.gc_assist_bytes = 0
            ready(gp, 0, false)
        } else {
            gp.gc_assist_bytes += scan_bytes
            scan_bytes = 0
            work.assist_queue.q.push_back(gp)
            break
        }
    }
    if scan_bytes > 0 {
        let assist_work_per_byte = gc_controller.assist_work_per_byte.load()
        scan_work = ((scan_bytes as float) * assist_work_per_byte) as int64
        gc_controller.bg_scan_credit.add(scan_work)
    }
    unlock_inner(&work.assist_queue.lock)
}

// scanstack scans gp's stack, greying all pointers found on the stack.
// Returns the amount of scan work performed, but doesn't update
// gcController.stackScanWork or flush any credit. Any background credit produced
// by this function should be flushed by its caller. scanstack itself can't
// safely flush because it may result in trying to wake up a task that
// was just scanned, resulting in a self-deadlock.
// scanstack will also shrink the stack if it is safe to do so. If it
// is not, it schedules a stack shrink for the next synchronous safe
// point.
// scanstack is marked go:systemstack because it must not be preempted
// while using a workbuf.
//x:nowritebarrier
//x:systemstack
function scanstack(mutable gp: &G_inner, gcw: &GcWork) -> int64 {
    if readgstatus(gp) & GSCAN == 0 {
        print("runtime:scanstack: gp=", gp, ", goid=", gp.goid, ", gp->atomicstatus=", readgstatus(gp) as Hex, "\n")
        throw("scanstack - bad status")
    }
    when readgstatus(gp) & ~(GSCAN as uint32) is {
        GDEAD | GDEADEXTRA => {
            return 0
        }
        GRUNNING => {
            print("runtime: gp=", gp, ", goid=", gp.goid, ", gp->atomicstatus=", readgstatus(gp), "\n")
            throw("scanstack: goroutine not stopped")
        }
        GRUNNABLE | GSYSCALL | GWAITING | GLEAKED => {
        }
        _ => {
            print("runtime: gp=", gp, ", goid=", gp.goid, ", gp->atomicstatus=", readgstatus(gp), "\n")
            throw("mark - bad status")
        }
    }
    if gp == getg_inner() {
        throw("can't scan our own stack")
    }
    let mutable sp: uintptr = 0
    if gp.syscallsp != 0 {
        sp = gp.syscallsp
    } else {
        sp = gp.sched.sp
    }
    let scanned_size = gp.stack.hi - sp
    let mutable p = getg_inner().m.p.ptr()
    p.scanned_stack_size += scanned_size as uint64
    p.scanned_stacks += 1
    if is_shrink_stack_safe(gp) {
        shrinkstack(gp)
    } else {
        gp.preempt_shrink = true
    }
    let mutable state = StackScanState {}
    state.stack = gp.stack
    if STACK_TRACE_DEBUG {
        println("stack trace goroutine", gp.goid)
    }
    if DEBUG_SCAN_CONSERVATIVE and gp.async_safe_point {
        print("scanning async preempted goroutine ", gp.goid, " stack [", gp.stack.lo as Hex, ",", gp.stack.hi as Hex, ")\n")
    }
    if gp.sched.ctxt != nil {
        scanblock((&gp.sched.ctxt) as unsafe::Pointer as uintptr, goarch::PTR_SIZE, &oneptrmask[0], gcw, &state)
    }
    if gp.async_safe_point {
        x_reg_scan(gp, gcw, &state)
    }
    let mutable u = Unwinder {}
    {
        u.init(gp, 0)
        while u.valid() {
            scanframeworker(&u.frame, &state, gcw)
            u.next()
        }
    }
    {
        let mutable d_iter_0 = gp.defer
        while d_iter_0 != nil {
            let mutable d = d_iter_0
            if d.fn != nil {
                scanblock((&d.fn) as unsafe::Pointer as uintptr, goarch::PTR_SIZE, &oneptrmask[0], gcw, &state)
            }
            if d.link != nil {
                scanblock((&d.link) as unsafe::Pointer as uintptr, goarch::PTR_SIZE, &oneptrmask[0], gcw, &state)
            }
            if d.heap {
                scanblock((&d) as unsafe::Pointer as uintptr, goarch::PTR_SIZE, &oneptrmask[0], gcw, &state)
            }
            d_iter_0 = d_iter_0.link
        }
    }
    if gp.panic != nil {
        state.put_ptr(gp.panic as unsafe::Pointer as uintptr, false)
    }
    state.build_index()
    loop {
        let (p, conservative) = state.get_ptr()
        if p == 0 {
            break
        }
        let mutable obj = state.find_object(p)
        if obj == nil {
            continue
        }
        let mutable r = obj.r
        if r == nil {
            continue
        }
        obj.set_record(nil)
        if STACK_TRACE_DEBUG {
            printlock()
            print("  live stkobj at", (state.stack.lo + (obj.off as uintptr)) as Hex, "of size", obj.size)
            if conservative {
                print(" (conservative)")
            }
            println()
            printunlock()
        }
        let (ptr_bytes, gc_data) = r.gcdata()
        let b = state.stack.lo + (obj.off as uintptr)
        if conservative {
            scan_conservative(b, ptr_bytes, gc_data, gcw, &state)
        } else {
            scanblock(b, ptr_bytes, gc_data, gcw, &state)
        }
    }
    while state.head != nil {
        let mutable x = state.head
        state.head = x.stack_object_buf_hdr.next
        if STACK_TRACE_DEBUG {
            {
                let mutable i = 0
                while i < x.stack_object_buf_hdr.workbufhdr.nobj {
                    let obj = &x.obj[i]
                    if obj.r == nil {
                        i += 1
                        continue
                    }
                    println("  dead stkobj at", (gp.stack.lo + (obj.off as uintptr)) as Hex, "of size", obj.r.size)
                    i += 1
                }
            }
        }
        x.stack_object_buf_hdr.workbufhdr.nobj = 0
        putempty(x as unsafe::Pointer as &Workbuf)
    }
    if state.buf != nil or state.cbuf != nil or state.free_buf != nil {
        throw("remaining pointer buffers")
    }
    return scanned_size as int64
}

// Scan a stack frame: local variables and function arguments/results.
//x:nowritebarrier
function scanframeworker(mutable frame: &Stkframe, mutable state: &StackScanState, gcw: &GcWork) {
    if DEBUG_GC > 1 and frame.continpc != 0 {
        print("scanframe ", funcname(frame.fn), "\n")
    }
    let is_async_preempt = frame.fn.valid() and frame.fn.func_field.func_id == abi::FUNC_ID_ASYNC_PREEMPT
    let is_debug_call = frame.fn.valid() and frame.fn.func_field.func_id == abi::FUNC_ID_DEBUG_CALL_V2
    if state.conservative or is_async_preempt or is_debug_call {
        if DEBUG_SCAN_CONSERVATIVE {
            println("conservatively scanning function", funcname(frame.fn), "at PC", frame.continpc as Hex)
        }
        if frame.varp != 0 {
            let mutable size = frame.varp - frame.sp
            if size > 0 {
                let is_sig_panic = frame.fn.valid() and frame.fn.func_field.func_id == abi::FUNC_ID_SIGPANIC
                if USES_LR and (is_sig_panic or is_async_preempt or is_debug_call) {
                    size += align_up_inner(sys::MIN_FRAME_SIZE, sys::STACK_ALIGN)
                }
                scan_conservative(frame.sp, size, nil, gcw, state)
            }
        }
        {
            let n = frame.arg_bytes()
            if n != 0 {
                scan_conservative(frame.argp, n, nil, gcw, state)
            }
        }
        if is_async_preempt or is_debug_call {
            state.conservative = true
        } else {
            state.conservative = false
        }
        return
    }
    let (locals, args, mutable objs) = frame.get_stack_map(false)
    if locals.n > 0 {
        let size = (locals.n as uintptr) * goarch::PTR_SIZE
        scanblock(frame.varp - size, size, locals.bytedata, gcw, state)
    }
    if args.n > 0 {
        scanblock(frame.argp, (args.n as uintptr) * goarch::PTR_SIZE, args.bytedata, gcw, state)
    }
    if frame.varp != 0 {
        for i in 0..<objs.length() {
            let obj = &objs[i]
            let off = obj.off
            let mutable base = frame.varp
            if off >= 0 {
                base = frame.argp
            }
            let ptr = base + (off as uintptr)
            if ptr < frame.sp {
                continue
            }
            if STACK_TRACE_DEBUG {
                println("stkobj at", ptr as Hex, "of size", obj.size)
            }
            state.add_object(ptr, obj)
        }
    }
}

type GcDrainFlags = integer

const GC_DRAIN_UNTIL_PREEMPT: GcDrainFlags = 1

const GC_DRAIN_FLUSH_BG_CREDIT: GcDrainFlags = 2

const GC_DRAIN_IDLE: GcDrainFlags = 4

const GC_DRAIN_FRACTIONAL: GcDrainFlags = 8

//x:linkname gc_drain_mark_worker_idle runtime.gcDrainMarkWorkerIdle
// gc_drain_mark_worker_idle is a wrapper for gcDrain that exists to better account
// mark time in profiles.
function gc_drain_mark_worker_idle(gcw: &GcWork) {
    gc_drain(gcw, GC_DRAIN_IDLE | GC_DRAIN_UNTIL_PREEMPT | GC_DRAIN_FLUSH_BG_CREDIT)
}

//x:linkname gc_drain_mark_worker_dedicated runtime.gcDrainMarkWorkerDedicated
// gc_drain_mark_worker_dedicated is a wrapper for gcDrain that exists to better account
// mark time in profiles.
function gc_drain_mark_worker_dedicated(gcw: &GcWork, until_preempt: boolean) {
    let mutable flags = GC_DRAIN_FLUSH_BG_CREDIT
    if until_preempt {
        flags |= GC_DRAIN_UNTIL_PREEMPT
    }
    gc_drain(gcw, flags)
}

//x:linkname gc_drain_mark_worker_fractional runtime.gcDrainMarkWorkerFractional
// gc_drain_mark_worker_fractional is a wrapper for gcDrain that exists to better account
// mark time in profiles.
function gc_drain_mark_worker_fractional(gcw: &GcWork) {
    gc_drain(gcw, GC_DRAIN_FRACTIONAL | GC_DRAIN_UNTIL_PREEMPT | GC_DRAIN_FLUSH_BG_CREDIT)
}

//x:linkname gc_next_mark_root runtime.gcNextMarkRoot
// gc_next_mark_root safely increments work.markrootNext and returns the
// index of the next root job. The returned boolean is true if the root job
// is valid, and false if there are no more root jobs to be claimed,
// i.e. work.markrootNext >= work.markrootJobs.
function gc_next_mark_root() -> (uint32, boolean) {
    if not work.goroutine_leak.enabled {
        let job = work.markroot_next.add(1) - 1
        return (job, job < work.markroot_jobs.load())
    }
    {
        let mutable next = work.markroot_next.load()
        let jobs = work.markroot_jobs.load()
        while next < jobs {
            if work.markroot_next.compare_and_swap(next, next + 1) {
                return (next, true)
            }
            next = work.markroot_next.load()
        }
    }
    return (0, false)
}

//x:linkname gc_drain runtime.gcDrain
// gc_drain scans roots and objects in work buffers, blackening grey
// objects until it is unable to get more work. It may return before
// GC is done; it's the caller's responsibility to balance work from
// other Ps.
// If flags&gcDrainUntilPreempt != 0, gcDrain returns when g.preempt
// is set.
// If flags&gcDrainIdle != 0, gcDrain returns when there is other work
// to do.
// If flags&gcDrainFractional != 0, gcDrain self-preempts when
// pollFractionalWorkerExit() returns true. This implies
// gcDrainNoBlock.
// If flags&gcDrainFlushBgCredit != 0, gcDrain flushes scan work
// credit to gcController.bgScanCredit every gcCreditSlack units of
// scan work.
// gcDrain will always return if there is a pending STW or forEachP.
// Disabling write barriers is necessary to ensure that after we've
// confirmed that we've drained gcw, that we don't accidentally end
// up flipping that condition by immediately adding work in the form
// of a write barrier buffer flush.
// Don't set nowritebarrierrec because it's safe for some callees to
// have write barriers enabled.
//x:nowritebarrier
function gc_drain(mutable gcw: &GcWork, flags: GcDrainFlags) {
    if not write_barrier.enabled {
        throw("gcDrain phase incorrect")
    }
    let gp = getg_inner().m.curg
    let pp = gp.m.p.ptr()
    let preemptible = flags & GC_DRAIN_UNTIL_PREEMPT != 0
    let flush_bg_credit = flags & GC_DRAIN_FLUSH_BG_CREDIT != 0
    let idle = flags & GC_DRAIN_IDLE != 0
    let mutable init_scan_work = gcw.heap_scan_work
    let mutable check_work = ((1 << 63) - 1) as int64
    let mutable check: () -> boolean = nil
    if flags & (GC_DRAIN_IDLE | GC_DRAIN_FRACTIONAL) != 0 {
        check_work = init_scan_work + DRAIN_CHECK_THRESHOLD
        if idle {
            check = poll_work
        } else if flags & GC_DRAIN_FRACTIONAL != 0 {
            check = poll_fractional_worker_exit
        }
    }
    if work.markroot_next.load() < work.markroot_jobs.load() {
        while not (gp.preempt and (preemptible or sched.gcwaiting.load() or pp.run_safe_point_fn != 0)) {
            let (job, ok) = gc_next_mark_root()
            if not ok {
                break
            }
            markroot(gcw, job, flush_bg_credit)
            if check != nil and check() {
                jump 'done
            }
            if goexperiment::GREEN_TEA_GC and gcw.may_need_worker {
                gcw.may_need_worker = false
                if gcphase == G_CMARK {
                    gc_controller.enlist_worker()
                }
            }
        }
    }
    while not (gp.preempt and (preemptible or sched.gcwaiting.load() or pp.run_safe_point_fn != 0)) {
        if work.full == 0 {
            gcw.balance()
        }
        let mutable b: uintptr = 0
        let mutable s: Objptr = 0
        {
            b = gcw.try_get_obj_fast()
            if b == 0 {
                {
                    s = gcw.try_get_span_fast()
                    if s == 0 {
                        {
                            b = gcw.try_get_obj()
                            if b == 0 {
                                {
                                    s = gcw.try_get_span()
                                    if s == 0 {
                                        wb_buf_flush()
                                        {
                                            b = gcw.try_get_obj()
                                            if b == 0 {
                                                {
                                                    s = gcw.try_get_span()
                                                    if s == 0 {
                                                        s = gcw.try_steal_span()
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        if b != 0 {
            scan_object(b, gcw)
        } else if s != 0 {
            scan_span(s, gcw)
        } else {
            break
        }
        if goexperiment::GREEN_TEA_GC and gcw.may_need_worker {
            gcw.may_need_worker = false
            if gcphase == G_CMARK {
                gc_controller.enlist_worker()
            }
        }
        if gcw.heap_scan_work >= GC_CREDIT_SLACK {
            gc_controller.heap_scan_work.add(gcw.heap_scan_work)
            if flush_bg_credit {
                gc_flush_bg_credit(gcw.heap_scan_work - init_scan_work)
                init_scan_work = 0
            }
            check_work -= gcw.heap_scan_work
            gcw.heap_scan_work = 0
            if check_work <= 0 {
                check_work += DRAIN_CHECK_THRESHOLD
                if check != nil and check() {
                    break
                }
            }
        }
    }
    label 'done:
    if gcw.heap_scan_work > 0 {
        gc_controller.heap_scan_work.add(gcw.heap_scan_work)
        if flush_bg_credit {
            gc_flush_bg_credit(gcw.heap_scan_work - init_scan_work)
        }
        gcw.heap_scan_work = 0
    }
}

//x:linkname gc_drain_n runtime.gcDrainN
// gc_drain_n blackens grey objects until it has performed roughly
// scanWork units of scan work or the G is preempted. This is
// best-effort, so it may perform less work if it fails to get a work
// buffer. Otherwise, it will perform at least n units of work, but
// may perform more because scanning is always done in whole object
// increments. It returns the amount of scan work performed.
// The caller task must be in a preemptible state (e.g.,
// _Gwaiting) to prevent deadlocks during stack scanning. As a
// consequence, this must be called on the system stack.
//x:nowritebarrier
//x:systemstack
function gc_drain_n(mutable gcw: &GcWork, scan_work: int64) -> int64 {
    if not write_barrier.enabled {
        throw("gcDrainN phase incorrect")
    }
    let mutable work_flushed = -gcw.heap_scan_work
    let gp = getg_inner().m.curg
    while not gp.preempt and not gc_cpu_limiter.limiting() and work_flushed + gcw.heap_scan_work < scan_work {
        if work.full == 0 {
            gcw.balance()
        }
        let mutable b: uintptr = 0
        let mutable s: Objptr = 0
        {
            b = gcw.try_get_obj_fast()
            if b == 0 {
                {
                    s = gcw.try_get_span_fast()
                    if s == 0 {
                        {
                            b = gcw.try_get_obj()
                            if b == 0 {
                                {
                                    s = gcw.try_get_span()
                                    if s == 0 {
                                        wb_buf_flush()
                                        {
                                            b = gcw.try_get_obj()
                                            if b == 0 {
                                                {
                                                    s = gcw.try_get_span()
                                                    if s == 0 {
                                                        if work.markroot_next.load() < work.markroot_jobs.load() {
                                                            let (job, ok) = gc_next_mark_root()
                                                            if ok {
                                                                work_flushed += markroot(gcw, job, false)
                                                                continue
                                                            }
                                                        }
                                                        s = gcw.try_steal_span()
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        if b != 0 {
            scan_object(b, gcw)
        } else if s != 0 {
            scan_span(s, gcw)
        } else {
            break
        }
        if gcw.heap_scan_work >= GC_CREDIT_SLACK {
            gc_controller.heap_scan_work.add(gcw.heap_scan_work)
            work_flushed += gcw.heap_scan_work
            gcw.heap_scan_work = 0
        }
        if goexperiment::GREEN_TEA_GC and gcw.may_need_worker {
            gcw.may_need_worker = false
            if gcphase == G_CMARK {
                gc_controller.enlist_worker()
            }
        }
    }
    return work_flushed + gcw.heap_scan_work
}

// scanblock scans b as scanObject would, but using an explicit
// pointer bitmap instead of the heap bitmap.
// This is used to scan non-heap roots, so it does not update
// gcw.bytesMarked or gcw.heapScanWork.
// If stk != nil, possible stack pointers are also reported to stk.putPtr.
//x:nowritebarrier
function scanblock(b0: uintptr, n0: uintptr, ptrmask: &uint8, gcw: &GcWork, mutable stk: &StackScanState) {
    let b = b0
    let n = n0
    {
        let mutable i = 0 as uintptr
        while i < n {
            let mutable bits = (*addb(ptrmask, i / (goarch::PTR_SIZE * 8))) as uint32
            if bits == 0 {
                i += goarch::PTR_SIZE * 8
                continue
            }
            {
                let mutable j = 0
                while j < 8 and i < n {
                    if bits & 1 != 0 {
                        let p = *((b + i) as unsafe::Pointer as &uintptr)
                        if p != 0 {
                            if stk != nil and p >= stk.stack.lo and p < stk.stack.hi {
                                stk.put_ptr(p, false)
                            } else {
                                if not try_defer_to_span_scan(p, gcw) {
                                    {
                                        let (obj, span, obj_index) = find_object(p, b, i)
                                        if obj != 0 {
                                            greyobject(obj, b, i, span, gcw, obj_index)
                                        }
                                    }
                                }
                            }
                        }
                    }
                    bits >>= 1
                    i += goarch::PTR_SIZE
                    j += 1
                }
            }
        }
    }
}

//x:linkname scan_conservative runtime.scanConservative
// scan_conservative scans block [b, b+n) conservatively, treating any
// pointer-like value in the block as a pointer.
// If ptrmask != nil, only words that are marked in ptrmask are
// considered as potential pointers.
// If state != nil, it's assumed that [b, b+n) is a block in the stack
// and may contain pointers to stack objects.
function scan_conservative(b: uintptr, n: uintptr, ptrmask: &uint8, gcw: &GcWork, mutable state: &StackScanState) {
    if DEBUG_SCAN_CONSERVATIVE {
        printlock()
        print("conservatively scanning [", b as Hex, ",", (b + n) as Hex, ")\n")
        hexdump_words_inner(b, n, function(p: uintptr, m: HexdumpMarker) {
            if ptrmask != nil {
                let word = (p - b) / goarch::PTR_SIZE
                let bits = *addb(ptrmask, word / 8)
                if (bits >> (word % 8)) & 1 == 0 {
                    return
                }
            }
            let val = *(p as unsafe::Pointer as &uintptr)
            if state != nil and state.stack.lo <= val and val < state.stack.hi {
                m.start()
                println("ptr to stack")
                return
            }
            let mutable span = span_of_heap(val)
            if span == nil {
                return
            }
            let idx = span.obj_index(val)
            if span.is_free_or_newly_allocated(idx) {
                return
            }
            m.start()
            println("ptr to heap")
        })
        printunlock()
    }
    {
        let mutable i = 0 as uintptr
        while i < n {
            if ptrmask != nil {
                let word = i / goarch::PTR_SIZE
                let bits = *addb(ptrmask, word / 8)
                if bits == 0 {
                    if i % (goarch::PTR_SIZE * 8) != 0 {
                        throw("misaligned mask")
                    }
                    i += goarch::PTR_SIZE * 8 - goarch::PTR_SIZE
                    i += goarch::PTR_SIZE
                    continue
                }
                if (bits >> (word % 8)) & 1 == 0 {
                    i += goarch::PTR_SIZE
                    continue
                }
            }
            let val = *((b + i) as unsafe::Pointer as &uintptr)
            if state != nil and state.stack.lo <= val and val < state.stack.hi {
                state.put_ptr(val, true)
                i += goarch::PTR_SIZE
                continue
            }
            let mutable span = span_of_heap(val)
            if span == nil {
                i += goarch::PTR_SIZE
                continue
            }
            let idx = span.obj_index(val)
            if span.is_free_or_newly_allocated(idx) {
                i += goarch::PTR_SIZE
                continue
            }
            let obj = span.base() + idx * span.elemsize
            if not try_defer_to_span_scan(obj, gcw) {
                greyobject(obj, b, i, span, gcw, idx)
            }
            i += goarch::PTR_SIZE
        }
    }
}

// Shade the object if it isn't already.
// The object is not nil and known to be in the heap.
// Preemption must be disabled.
//x:nowritebarrier
function shade(b: uintptr) {
    let gcw = &getg_inner().m.p.ptr().gcw
    if not try_defer_to_span_scan(b, gcw) {
        {
            let (obj, span, obj_index) = find_object(b, 0, 0)
            if obj != 0 {
                greyobject(obj, 0, 0, span, gcw, obj_index)
            }
        }
    }
}

// obj is the start of an object with mark mbits.
// If it isn't already marked, mark it and enqueue into gcw.
// base and off are for debugging only and could be removed.
// See also wbBufFlush1, which partially duplicates this logic.
//x:nowritebarrierrec
function greyobject(obj: uintptr, base: uintptr, off: uintptr, mutable span: &Mspan, mutable gcw: &GcWork, obj_index: uintptr) {
    if obj & (goarch::PTR_SIZE - 1) != 0 {
        throw("greyobject: obj not pointer-aligned")
    }
    let mbits = span.mark_bits_for_index(obj_index)
    if use_checkmark {
        if set_checkmark(obj, base, off, mbits) {
            return
        }
        if debug.checkfinalizers > 1 {
            print("  mark ", obj as Hex, " found at *(", base as Hex, "+", off as Hex, ")\n")
        }
    } else {
        if debug.gccheckmark > 0 and span.is_free(obj_index) {
            print("runtime: marking free object ", obj as Hex, " found at *(", base as Hex, "+", off as Hex, ")\n")
            gc_dump_object("base", base, off)
            gc_dump_object("obj", obj, ~(0 as uintptr))
            getg_inner().m.traceback = 2
            throw("marking free object")
        }
        if mbits.is_marked() {
            return
        }
        mbits.set_marked()
        let (mutable arena, page_idx, page_mask) = page_index_of(span.base())
        if arena.page_marks[page_idx] & page_mask == 0 {
            atomic::or8(&arena.page_marks[page_idx], page_mask)
        }
    }
    if span.spanclass.noscan() {
        gcw.bytes_marked += span.elemsize as uint64
        return
    }
    sys::prefetch(obj)
    if not gcw.put_obj_fast(obj) {
        gcw.put_obj(obj)
    }
}

//x:linkname gc_dump_object runtime.gcDumpObject
// gc_dump_object dumps the contents of obj for debugging and marks the
// field at byte offset off in obj.
function gc_dump_object(label: string, obj: uintptr, off: uintptr) {
    let mutable s = span_of(obj)
    print(label, "=", obj as Hex)
    if s == nil {
        print(" s=nil\n")
        return
    }
    print(" s.base()=", s.base() as Hex, " s.limit=", s.limit as Hex, " s.spanclass=", s.spanclass, " s.elemsize=", s.elemsize, " s.state=")
    {
        let state = s.state.get()
        if 0 <= state and state as integer < m_span_state_names.length() {
            print(m_span_state_names[state], "\n")
        } else {
            print("unknown(", state, ")\n")
        }
    }
    let mutable skipped = false
    let mutable size = s.elemsize
    if s.state.get() == M_SPAN_MANUAL and size == 0 {
        size = off + goarch::PTR_SIZE
    }
    {
        let mutable i = 0 as uintptr
        while i < size {
            if not (i < 128 * goarch::PTR_SIZE or (off - 16 * goarch::PTR_SIZE < i and i < off + 16 * goarch::PTR_SIZE)) {
                skipped = true
                i += goarch::PTR_SIZE
                continue
            }
            if skipped {
                print(" ...\n")
                skipped = false
            }
            print(" *(", label, "+", i, ") = ", (*((obj + i) as unsafe::Pointer as &uintptr)) as Hex)
            if i == off {
                print(" <==")
            }
            print("\n")
            i += goarch::PTR_SIZE
        }
    }
    if skipped {
        print(" ...\n")
    }
}

// gcmarknewobject marks a newly allocated object black. obj must
// not contain any non-nil pointers.
// This is nosplit so it can manipulate a gcWork without preemption.
//x:nowritebarrier
//x:nosplit
function gcmarknewobject(mutable span: &Mspan, obj: uintptr) {
    if use_checkmark {
        throw("gcmarknewobject called while doing checkmark")
    }
    if gcphase == G_CMARKTERMINATION {
        throw("mallocgc called with gcphase == _GCmarktermination")
    }
    let obj_index = span.obj_index(obj)
    span.mark_bits_for_index(obj_index).set_marked()
    if goexperiment::GREEN_TEA_GC and gc_uses_span_inline_mark_bits(span.elemsize) {
        span.scanned_bits_for_index(obj_index).set_marked()
    }
    let (mutable arena, page_idx, page_mask) = page_index_of(span.base())
    if arena.page_marks[page_idx] & page_mask == 0 {
        atomic::or8(&arena.page_marks[page_idx], page_mask)
    }
    let mutable gcw = &getg_inner().m.p.ptr().gcw
    gcw.bytes_marked += span.elemsize as uint64
}

//x:linkname gc_mark_tiny_allocs runtime.gcMarkTinyAllocs
// gc_mark_tiny_allocs greys all active tiny alloc blocks.
// The world must be stopped.
function gc_mark_tiny_allocs() {
    assert_world_stopped()
    for p in allp {
        let c = p.mcache
        if c == nil or c.tiny == 0 {
            continue
        }
        let gcw = &p.gcw
        if not try_defer_to_span_scan(c.tiny, gcw) {
            let (_, span, obj_index) = find_object(c.tiny, 0, 0)
            greyobject(c.tiny, 0, 0, span, gcw, obj_index)
        }
    }
}
