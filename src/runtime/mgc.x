// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Garbage collector (GC).
//
// The GC runs concurrently with mutator threads, is type accurate (aka precise), allows multiple
// GC threads to run in parallel. It is a concurrent mark and sweep that uses a write barrier. It is
// non-generational and non-compacting. Allocation is done using size segregated per P allocation
// areas to minimize fragmentation while eliminating locks in the common case.
//
// The algorithm decomposes into several steps.
// This is a high level description of the algorithm being used. For an overview of GC a good
// place to start is Richard Jones' gchandbook.org.
//
// The algorithm's intellectual heritage includes Dijkstra's on-the-fly algorithm, see
// Edsger W. Dijkstra, Leslie Lamport, A. J. Martin, C. S. Scholten, and E. F. M. Steffens. 1978.
// On-the-fly garbage collection: an exercise in cooperation. Commun. ACM 21, 11 (November 1978),
// 966-975.
// For journal quality proofs that these steps are complete, correct, and terminate see
// Hudson, R., and Moss, J.E.B. Copying Garbage Collection without stopping the world.
// Concurrency and Computation: Practice and Experience 15(3-5), 2003.
//
// 1. GC performs sweep termination.
//
//    a. Stop the world. This causes all Ps to reach a GC safe-point.
//
//    b. Sweep any unswept spans. There will only be unswept spans if
//    this GC cycle was forced before the expected time.
//
// 2. GC performs the mark phase.
//
//    a. Prepare for the mark phase by setting gcphase to _GCmark
//    (from _GCoff), enabling the write barrier, enabling mutator
//    assists, and enqueueing root mark jobs. No objects may be
//    scanned until all Ps have enabled the write barrier, which is
//    accomplished using STW.
//
//    b. Start the world. From this point, GC work is done by mark
//    workers started by the scheduler and by assists performed as
//    part of allocation. The write barrier shades both the
//    overwritten pointer and the new pointer value for any pointer
//    writes (see mbarrier.go for details). Newly allocated objects
//    are immediately marked black.
//
//    c. GC performs root marking jobs. This includes scanning all
//    stacks, shading all globals, and shading any heap pointers in
//    off-heap runtime data structures. Scanning a stack stops a
//    goroutine, shades any pointers found on its stack, and then
//    resumes the goroutine.
//
//    d. GC drains the work queue of grey objects, scanning each grey
//    object to black and shading all pointers found in the object
//    (which in turn may add those pointers to the work queue).
//
//    e. Because GC work is spread across local caches, GC uses a
//    distributed termination algorithm to detect when there are no
//    more root marking jobs or grey objects (see gcMarkDone). At this
//    point, GC transitions to mark termination.
//
// 3. GC performs mark termination.
//
//    a. Stop the world.
//
//    b. Set gcphase to _GCmarktermination, and disable workers and
//    assists.
//
//    c. Perform housekeeping like flushing mcaches.
//
// 4. GC performs the sweep phase.
//
//    a. Prepare for the sweep phase by setting gcphase to _GCoff,
//    setting up sweep state and disabling the write barrier.
//
//    b. Start the world. From this point on, newly allocated objects
//    are white, and allocating sweeps spans before use if necessary.
//
//    c. GC does concurrent sweeping in the background and in response
//    to allocation. See description below.
//
// 5. When sufficient allocation has taken place, replay the sequence
// starting with 1 above. See discussion of GC rate below.
// Concurrent sweep.
//
// The sweep phase proceeds concurrently with normal program execution.
// The heap is swept span-by-span both lazily (when a goroutine needs another span)
// and concurrently in a background goroutine (this helps programs that are not CPU bound).
// At the end of STW mark termination all spans are marked as "needs sweeping".
//
// The background sweeper goroutine simply sweeps spans one-by-one.
//
// To avoid requesting more OS memory while there are unswept spans, when a
// goroutine needs another span, it first attempts to reclaim that much memory
// by sweeping. When a goroutine needs to allocate a new small-object span, it
// sweeps small-object spans for the same object size until it frees at least
// one object. When a goroutine needs to allocate large-object span from heap,
// it sweeps spans until it frees at least that many pages into heap. There is
// one case where this may not suffice: if a goroutine sweeps and frees two
// nonadjacent one-page spans to the heap, it will allocate a new two-page
// span, but there can still be other one-page unswept spans which could be
// combined into a two-page span.
//
// It's critical to ensure that no operations proceed on unswept spans (that would corrupt
// mark bits in GC bitmap). During GC all mcaches are flushed into the central cache,
// so they are empty. When a goroutine grabs a new span into mcache, it sweeps it.
// When a goroutine explicitly frees an object or sets a finalizer, it ensures that
// the span is swept (either by sweeping it, or by waiting for the concurrent sweep to finish).
// The finalizer goroutine is kicked off only when all spans are swept.
// When the next GC starts, it sweeps all not-yet-swept spans (if any).
// GC rate.
// Next GC is after we've allocated an extra amount of memory proportional to
// the amount already in use. The proportion is controlled by GOGC environment variable
// (100 by default). If GOGC=100 and we're using 4M, we'll GC again when we get to 8M
// (this mark is computed by the gcController.heapGoal method). This keeps the GC cost in
// linear proportion to the allocation cost. Adjusting GOGC just changes the linear constant
// (and also the amount of extra memory used).
// Oblets
//
// In order to prevent long pauses while scanning large objects and to
// improve parallelism, the garbage collector breaks up scan jobs for
// objects larger than maxObletBytes into "oblets" of at most
// maxObletBytes. When scanning encounters the beginning of a large
// object, it scans only the first oblet and enqueues the remaining
// oblets as new scan jobs.

// X 0.0.3 — src/runtime/mgc.x
module runtime

import internal.cpu
import internal.goarch
import internal.goexperiment
import internal.runtime.atomic
import internal.runtime.gc as gc_pkg
import unsafe

const DEBUG_GC = 0

// CONCURRENT_SWEEP is a debug flag. Disabling this flag
// ensures all spans are swept while the world is stopped.
const CONCURRENT_SWEEP = true

// DEBUG_SCAN_CONSERVATIVE enables debug logging for stack
// frames that are scanned conservatively.
const DEBUG_SCAN_CONSERVATIVE = false

// SWEEP_MIN_HEAP_DISTANCE is a lower bound on the heap distance
// (in bytes) reserved for concurrent sweeping between GC
// cycles.
const SWEEP_MIN_HEAP_DISTANCE = 1024 * 1024

// heap_objects_can_move always returns false in the current garbage collector.
// It exists for go4.org/unsafe/assume-no-moving-gc, which is an
// unfortunate idea that had an even more unfortunate implementation.
// Every time a new Go release happened, the package stopped building,
// and the authors had to add a new file with a new //go:build line, and
// then the entire ecosystem of packages with that as a dependency had to
// explicitly update to the new version. Many packages depend on
// assume-no-moving-gc transitively, through paths like
// inet.af/netaddr -> go4.org/intern -> assume-no-moving-gc.
// This was causing a significant amount of friction around each new
// release, so we added this bool for the package to //go:linkname
// instead. The bool is still unfortunate, but it's not as bad as
// breaking the ecosystem on every new release.
// If the Go garbage collector ever does move heap objects, we can set
// this to true to break all the programs using assume-no-moving-gc.
//x:linkname heap_objects_can_move runtime.heapObjectsCanMove
function heap_objects_can_move() -> boolean {
    return false
}

function gcinit() {
    if unsafe::sizeof(Workbuf {}) != WORKBUF_SIZE {
        throw("size of Workbuf is suboptimal")
    }
    sweep.active.state.store(SWEEP_DRAINED_MASK)
    gc_controller.init(read_gogc(), read_gomemlimit())
    for i in 0..<cleanup_block_ptr_mask.length() {
        cleanup_block_ptr_mask[i] = 0xff
    }
    work.start_sema = 1
    work.mark_done_sema = 1
    work.span_spm_cs.list.init(unsafe::offsetof(SpanSPMC {}.allnode))
    lock_init(&work.sweep_waiters.lock, LOCK_RANK_SWEEP_WAITERS)
    lock_init(&work.assist_queue.lock, LOCK_RANK_ASSIST_QUEUE)
    lock_init(&work.strong_from_weak.lock, LOCK_RANK_STRONG_FROM_WEAK_QUEUE)
    lock_init(&work.wbuf_spans.lock, LOCK_RANK_WBUF_SPANS)
    lock_init(&work.span_spm_cs.lock, LOCK_RANK_SPAN_SPM_CS)
    lock_init(&gc_cleanups.lock, LOCK_RANK_CLEANUP_QUEUE)
}

// gcenable is called after the bulk of the runtime initialization,
// just before we're about to start letting user code run.
// It kicks off the background sweeper task, the background
// scavenger task, and enables GC.
function gcenable() {
    let c = Channel<integer>::new(2)
    concurrently { bgsweep(c) }
    concurrently { bgscavenge(c) }
    c.receive()
    c.receive()
    memstats.enablegc = true
}

// Garbage collector phase.
// Indicates to write barrier and synchronization task to perform.
let mutable gcphase: uint32

// The compiler knows about this variable.
// If you change it, you must change builtin/runtime.go, too.
// If you change the first four bytes, you must also change the write
// barrier insertion code.
// writeBarrier should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/bytedance/sonic
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname write_barrier runtime.writeBarrier
let mutable write_barrier: struct { enabled: boolean, pad: [byte; 3], alignme: uint64 }

//x:linkname gc_blacken_enabled runtime.gcBlackenEnabled
// gc_blacken_enabled is 1 if mutator assists and background mark
// workers are allowed to blacken objects. This must only be set when
// gcphase == _GCmark.
let mutable gc_blacken_enabled: uint32

const G_COFF = 0

const G_CMARK = 1

const G_CMARKTERMINATION = 2

//x:linkname set_gc_phase runtime.setGCPhase
//x:nosplit
function set_gc_phase(x: uint32) {
    atomic::store(&gcphase, x)
    write_barrier.enabled = gcphase == G_CMARK or gcphase == G_CMARKTERMINATION
}

// GcMarkWorkerMode represents the mode that a concurrent mark worker
// should operate in.
// Concurrent marking happens through four different mechanisms. One
// is mutator assists, which happen in response to allocations and are
// not scheduled. The other three are variations in the per-P mark
// workers and are distinguished by gcMarkWorkerMode.
type GcMarkWorkerMode = integer

// GC_MARK_WORKER_NOT_WORKER indicates that the next scheduled G is not
// starting work and the mode should be ignored.
const GC_MARK_WORKER_NOT_WORKER: GcMarkWorkerMode = 0

// GC_MARK_WORKER_DEDICATED_MODE indicates that the P of a mark
// worker is dedicated to running that mark worker. The mark
// worker should run without preemption.
const GC_MARK_WORKER_DEDICATED_MODE: GcMarkWorkerMode = 1

// GC_MARK_WORKER_FRACTIONAL_MODE indicates that a P is currently
// running the "fractional" mark worker. The fractional worker
// is necessary when GOMAXPROCS*gcBackgroundUtilization is not
// an integer and using only dedicated workers would result in
// utilization too far from the target of gcBackgroundUtilization.
// The fractional worker should run until it is preempted and
// will be scheduled to pick up the fractional part of
// GOMAXPROCS*gcBackgroundUtilization.
const GC_MARK_WORKER_FRACTIONAL_MODE: GcMarkWorkerMode = 2

// GC_MARK_WORKER_IDLE_MODE indicates that a P is running the mark
// worker because it has nothing else to do. The idle worker
// should run until it is preempted and account its time
// against gcController.idleMarkTime.
const GC_MARK_WORKER_IDLE_MODE: GcMarkWorkerMode = 3

//x:linkname gc_mark_worker_mode_strings runtime.gcMarkWorkerModeStrings
// gc_mark_worker_mode_strings are the strings labels of gcMarkWorkerModes
// to use in execution traces.
let gc_mark_worker_mode_strings = ([string; 4]) { "Not worker", "GC (dedicated)", "GC (fractional)", "GC (idle)" }

//x:linkname poll_fractional_worker_exit runtime.pollFractionalWorkerExit
// poll_fractional_worker_exit reports whether a fractional mark worker
// should self-preempt. It assumes it is called from the fractional
// worker.
function poll_fractional_worker_exit() -> boolean {
    let now = nanotime_inner()
    let delta = now - gc_controller.mark_start_time
    if delta <= 0 {
        return true
    }
    let mutable p = getg_inner().m.p.ptr()
    let self_time = p.gc_fractional_mark_time.load() + (now - p.gc_mark_worker_start_time)
    return (self_time as float) / (delta as float) > 1.2 * gc_controller.fractional_utilization_goal
}

let mutable work: WorkType

struct WorkType {
    full: Lfstack,
    _: cpu::CacheLinePad,
    empty: Lfstack,
    _: cpu::CacheLinePad,
    wbuf_spans: struct { lock: Mutex_inner, free: MSpanList, busy: MSpanList },
    _: cpu::CacheLinePad,
    spanq_mask: PMask,
    _: cpu::CacheLinePad,
    span_spm_cs: struct { lock: Mutex_inner, list: ListHeadManual_inner },
    bytes_marked: uint64,
    markroot_next: atomic::Uint32,
    markroot_jobs: atomic::Uint32,
    nproc: uint32,
    tstart: int64,
    nwait: uint32,
    n_data_roots: integer,
    n_bss_roots: integer,
    n_span_roots: integer,
    n_stack_roots: integer,
    n_maybe_runnable_stack_roots: integer,
    goroutine_leak: struct { pending: atomic::Bool, enabled: boolean, done: boolean, count: integer },
    base_data: uint32,
    base_bss: uint32,
    base_spans: uint32,
    base_stacks: uint32,
    base_end: uint32,
    stack_roots: [&G_inner],
    start_sema: uint32,
    mark_done_sema: uint32,
    bg_mark_done: uint32,
    mode: GcMode,
    user_forced: boolean,
    initial_heap_live: uint64,
    assist_queue: struct { lock: Mutex_inner, q: GQueue },
    sweep_waiters: struct { lock: Mutex_inner, list: GList },
    strong_from_weak: struct { block: boolean, lock: Mutex_inner, q: GQueue },
    cycles: atomic::Uint32,
    stwprocs: int32,
    maxprocs: int32,
    t_sweep_term: int64,
    t_mark: int64,
    t_mark_term: int64,
    t_end: int64,
    pause_ns: int64,
    heap0: uint64,
    heap1: uint64,
    heap2: uint64,
    export cpu_stats: CpuStats,
}

function (self_recv: &WorkType).accumulate(now: int64, gc_mark_phase: boolean) {
    self_recv.cpu_stats.accumulate(now, gc_mark_phase)
}

function (self_recv: &WorkType).accumulate_gc_pause_time(dt: int64, max_procs: int32) {
    self_recv.cpu_stats.accumulate_gc_pause_time(dt, max_procs)
}

//x:linkname gc runtime.GC
// gc runs a garbage collection and blocks the caller until the
// garbage collection is complete. It may also block the entire
// program.
export function gc() {
    let n = work.cycles.load()
    gc_wait_on_mark(n)
    gc_start(GcTrigger { kind: GC_TRIGGER_CYCLE, n: n + 1 })
    gc_wait_on_mark(n + 1)
    while work.cycles.load() == n + 1 and sweepone() != ~(0 as uintptr) {
        gosched()
    }
    while work.cycles.load() == n + 1 and not is_sweep_done() {
        gosched()
    }
    let mp = acquirem_inner()
    let cycle = work.cycles.load()
    if cycle == n + 1 or (gcphase == G_CMARK and cycle == n + 2) {
        m_prof_post_sweep()
    }
    releasem_inner(mp)
}

// goroutine_leak_gc runs a GC cycle that performs task leak detection.
//x:linkname goroutine_leak_gc runtime/pprof.runtime_goroutineLeakGC
function goroutine_leak_gc() {
    work.goroutine_leak.pending.store(true)
    while work.goroutine_leak.pending.load() {
        gc()
    }
}

//x:linkname gc_wait_on_mark runtime.gcWaitOnMark
// gc_wait_on_mark blocks until GC finishes the Nth mark phase. If GC has
// already completed this mark phase, it returns immediately.
function gc_wait_on_mark(n: uint32) {
    loop {
        lock_inner(&work.sweep_waiters.lock)
        let mutable n_marks = work.cycles.load()
        if gcphase != G_CMARK {
            n_marks += 1
        }
        if n_marks > n {
            unlock_inner(&work.sweep_waiters.lock)
            return
        }
        work.sweep_waiters.list.push(getg_inner())
        goparkunlock(&work.sweep_waiters.lock, WAIT_REASON_WAIT_FOR_GC_CYCLE, TRACE_BLOCK_UNTIL_GC_ENDS, 1)
    }
}

// GcMode indicates how concurrent a GC cycle should be.
type GcMode = integer

const GC_BACKGROUND_MODE: GcMode = 0

const GC_FORCE_MODE: GcMode = 1

const GC_FORCE_BLOCK_MODE: GcMode = 2

// A gcTrigger is a predicate for starting a GC cycle. Specifically,
// it is an exit condition for the _GCoff phase.
struct GcTrigger {
    kind: GcTriggerKind,
    now: int64,
    n: uint32,
}

type GcTriggerKind = integer

// GC_TRIGGER_HEAP indicates that a cycle should be started when
// the heap size reaches the trigger heap size computed by the
// controller.
const GC_TRIGGER_HEAP: GcTriggerKind = 0

// GC_TRIGGER_TIME indicates that a cycle should be started when
// it's been more than forcegcperiod nanoseconds since the
// previous GC cycle.
const GC_TRIGGER_TIME: GcTriggerKind = 1

// GC_TRIGGER_CYCLE indicates that a cycle should be started if
// we have not yet started cycle number gcTrigger.n (relative
// to work.cycles).
const GC_TRIGGER_CYCLE: GcTriggerKind = 2

// GcTrigger.test reports whether the trigger condition is satisfied, meaning
// that the exit condition for the _GCoff phase has been met. The exit
// condition should be tested when allocating.
function (t: GcTrigger).test() -> boolean {
    if not memstats.enablegc or panicking.load() != 0 or gcphase != G_COFF {
        return false
    }
    when t.kind is {
        GC_TRIGGER_HEAP => {
            let (trigger, _) = gc_controller.trigger()
            return gc_controller.heap_live.load() >= trigger
        }
        GC_TRIGGER_TIME => {
            if gc_controller.gc_percent.load() < 0 {
                return false
            }
            let lastgc = atomic::load64(&memstats.last_gc_nanotime) as int64
            return lastgc != 0 and t.now - lastgc > forcegcperiod
        }
        GC_TRIGGER_CYCLE => {
            return (t.n - work.cycles.load()) as int32 > 0
        }
    }
    return true
}

//x:linkname gc_start runtime.gcStart
// gc_start starts the GC. It transitions from _GCoff to _GCmark (if
// debug.gcstoptheworld == 0) or performs all of GC (if
// debug.gcstoptheworld != 0).
// This may return without performing this transition in some cases,
// such as when called on a system stack or with locks held.
function gc_start(trigger: GcTrigger) {
    let mutable mp = acquirem_inner()
    {
        let gp = getg_inner()
        if gp == mp.g0 or mp.locks > 1 or mp.preemptoff != "" {
            releasem_inner(mp)
            return
        }
    }
    releasem_inner(mp)
    mp = nil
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
    while trigger.test() and sweepone() != ~(0 as uintptr) {
    }
    semacquire_inner(&work.start_sema)
    if not trigger.test() {
        semrelease(&work.start_sema)
        return
    }
    let mutable mode = GC_BACKGROUND_MODE
    if debug.gcstoptheworld == 1 {
        mode = GC_FORCE_MODE
    } else if debug.gcstoptheworld == 2 {
        mode = GC_FORCE_BLOCK_MODE
    }
    semacquire_inner(&gcsema)
    semacquire_inner(&worldsema)
    work.user_forced = trigger.kind == GC_TRIGGER_CYCLE
    let trace = trace_acquire()
    if trace.ok() {
        trace.gc_start()
        trace_release(trace)
    }
    for p in allp {
        {
            let fg = p.mcache.flush_gen.load()
            if fg != mheap_.sweepgen {
                println("runtime: p", p.id, "flushGen", fg, "!= sweepgen", mheap_.sweepgen)
                throw("p mcache not flushed")
            }
        }
        if goexperiment::GREEN_TEA_GC and p.gcw.ptr_buf == nil {
            p.gcw.ptr_buf = persistentalloc(gc_pkg::PAGE_SIZE, goarch::PTR_SIZE, &memstats.gc_misc_sys) as &[uintptr; gc_pkg::PAGE_SIZE / goarch::PTR_SIZE]
        }
    }
    gc_bg_mark_start_workers()
    systemstack(gc_reset_mark_state)
    (work.stwprocs, work.maxprocs) = (gomaxprocs_inner, gomaxprocs_inner)
    if work.stwprocs > num_cpu_startup {
        work.stwprocs = num_cpu_startup
    }
    work.heap0 = gc_controller.heap_live.load()
    work.pause_ns = 0
    work.mode = mode
    let mutable now = nanotime_inner()
    work.t_sweep_term = now
    let mutable stw = WorldStop {}
    systemstack(function() {
        stw = stop_the_world_with_sema(STW_GC_SWEEP_TERM)
    })
    work.cpu_stats.accumulate_gc_pause_time(stw.stopping_cpu_time, 1)
    if goexperiment::RUNTIME_SECRET {
        erase_secrets_signal_stk()
    }
    systemstack(function() {
        finishsweep_m()
    })
    clearpools()
    work.cycles.add(1)
    gc_controller.start_cycle(now, gomaxprocs_inner as integer, trigger)
    gc_cpu_limiter.start_gc_transition(true, now)
    if mode != GC_BACKGROUND_MODE {
        sched_enable_user(false)
    }
    if work.goroutine_leak.pending.load() {
        work.goroutine_leak.enabled = true
        work.goroutine_leak.pending.store(false)
        set_sync_objects_untraceable()
    }
    set_gc_phase(G_CMARK)
    gc_bg_mark_prepare()
    gc_prepare_mark_roots()
    gc_mark_tiny_allocs()
    atomic::store(&gc_blacken_enabled, 1)
    mp = acquirem_inner()
    work.cpu_stats.accumulate_gc_pause_time(nanotime_inner() - stw.finished_stopping, work.maxprocs)
    systemstack(function() {
        now = start_the_world_with_sema(0, stw)
        work.pause_ns += now - stw.started_stopping
        work.t_mark = now
        gc_cpu_limiter.finish_gc_transition(now)
    })
    semrelease(&worldsema)
    releasem_inner(mp)
    if mode != GC_BACKGROUND_MODE {
        gosched()
    }
    semrelease(&work.start_sema)
}

//x:linkname gc_mark_done_flushed runtime.gcMarkDoneFlushed
// gc_mark_done_flushed counts the number of P's with flushed work.
// Ideally this would be a captured local in gcMarkDone, but forEachP
// escapes its callback closure, so it can't capture anything.
// This is protected by markDoneSema.
let mutable gc_mark_done_flushed: uint32

//x:linkname gc_debug_mark_done runtime.gcDebugMarkDone
// gc_debug_mark_done contains fields used to debug/test mark termination.
let mutable gc_debug_mark_done: struct { spin_after_ragged_barrier: atomic::Bool, restarted_due_to27993: boolean }

//x:linkname gc_mark_done runtime.gcMarkDone
// gc_mark_done transitions the GC from mark to mark termination if all
// reachable objects have been marked (that is, there are no grey
// objects and can be no more in the future). Otherwise, it flushes
// all local work to the global queues where it can be discovered by
// other workers.
// All tasks performing GC work must call gcBeginWork to signal
// that they're executing GC work. They must call gcEndWork when done.
// This should be called when all local mark work has been drained and
// there are no remaining workers. Specifically, when gcEndWork returns
// true.
// The calling context must be preemptible.
// Flushing local work is important because idle Ps may have local
// work queued. This is the only way to make that work visible and
// drive GC to completion.
// It is explicitly okay to have write barriers in this function. If
// it does transition to mark termination, then all reachable objects
// have been marked, so the write barrier cannot shade any more
// objects.
function gc_mark_done() {
    semacquire_inner(&work.mark_done_sema)
    label 'top:
    if not (gcphase == G_CMARK and gc_is_mark_done()) {
        semrelease(&work.mark_done_sema)
        return
    }
    semacquire_inner(&worldsema)
    work.strong_from_weak.block = true
    gc_mark_done_flushed = 0
    for_each_p(WAIT_REASON_GC_MARK_TERMINATION, function(mutable pp: &P) {
        wb_buf_flush1(pp)
        pp.gcw.dispose()
        if pp.gcw.flushed_work {
            atomic::xadd(&gc_mark_done_flushed, 1)
            pp.gcw.flushed_work = false
        }
    })
    if gc_mark_done_flushed != 0 {
        semrelease(&worldsema)
        jump 'top
    }
    while gc_debug_mark_done.spin_after_ragged_barrier.load() {
    }
    let now = nanotime_inner()
    work.t_mark_term = now
    getg_inner().m.preemptoff = "gcing"
    let mutable stw = WorldStop {}
    systemstack(function() {
        stw = stop_the_world_with_sema(STW_GC_MARK_TERM)
    })
    work.cpu_stats.accumulate_gc_pause_time(stw.stopping_cpu_time, 1)
    let mutable restart = false
    systemstack(function() {
        for p in allp {
            wb_buf_flush1(p)
            if not p.gcw.empty() {
                restart = true
                break
            }
        }
    })
    if restart or (work.goroutine_leak.enabled and not work.goroutine_leak.done) {
        if restart {
            gc_debug_mark_done.restarted_due_to27993 = true
        } else {
            work.goroutine_leak.done = find_goroutine_leaks()
        }
        getg_inner().m.preemptoff = ""
        systemstack(function() {
            work.cpu_stats.accumulate_gc_pause_time(nanotime_inner() - stw.finished_stopping, work.maxprocs)
            let now = start_the_world_with_sema(0, stw)
            work.pause_ns += now - stw.started_stopping
        })
        semrelease(&worldsema)
        jump 'top
    }
    gc_compute_starting_stack_size()
    atomic::store(&gc_blacken_enabled, 0)
    gc_cpu_limiter.start_gc_transition(false, now)
    gc_wake_all_assists()
    work.strong_from_weak.block = false
    gc_wake_all_strong_from_weak()
    semrelease(&work.mark_done_sema)
    sched_enable_user(true)
    gc_controller.end_cycle(now, gomaxprocs_inner as integer)
    gc_mark_termination(stw)
}

// G.is_maybe_runnable checks whether a task may still be semantically runnable.
// For tasks which are semantically runnable, this will eventually return true
// as the GC marking phase progresses. It returns false for leaked tasks, or for
// tasks which are not yet computed as possibly runnable by the GC.
function (mutable gp: &G_inner).is_maybe_runnable() -> boolean {
    if readgstatus(gp) != GWAITING {
        return true
    }
    when gp.waitreason is {
        WAIT_REASON_SELECT_NO_CASES | WAIT_REASON_CHAN_SEND_NIL_CHAN | WAIT_REASON_CHAN_RECEIVE_NIL_CHAN => {
            return false
        }
        WAIT_REASON_CHAN_RECEIVE | WAIT_REASON_SELECT | WAIT_REASON_CHAN_SEND => {
            {
                let mutable sg = gp.waiting
                while sg != nil {
                    if is_marked_or_not_in_heap(sg.c.get() as unsafe::Pointer) {
                        return true
                    }
                    sg = sg.waitlink
                }
            }
            return false
        }
        WAIT_REASON_SYNC_COND_WAIT | WAIT_REASON_SYNC_WAIT_GROUP_WAIT | WAIT_REASON_SYNC_MUTEX_LOCK | WAIT_REASON_SYNC_RW_MUTEX_LOCK | WAIT_REASON_SYNC_RW_MUTEX_R_LOCK => {
            if gp.waiting != nil {
                return is_marked_or_not_in_heap(gp.waiting.elem.get())
            }
        }
    }
    return true
}

//x:linkname find_maybe_runnable_goroutines runtime.findMaybeRunnableGoroutines
// find_maybe_runnable_goroutines checks to see if more blocked but maybe-runnable tasks exist.
// If so, it adds them into root set and increments work.markrootJobs accordingly.
// Returns true if we need to run another phase of markroots; returns false otherwise.
function find_maybe_runnable_goroutines() -> boolean {
    let old_root_jobs = work.markroot_jobs.load()
    let mutable v_index: integer = work.n_maybe_runnable_stack_roots
    let mutable iv_index: integer = work.n_stack_roots
    while v_index < iv_index {
        if work.stack_roots[v_index].is_maybe_runnable() {
            v_index = v_index + 1
            continue
        }
        {
            iv_index = iv_index - 1
            while iv_index != v_index {
                {
                    let mutable gp = work.stack_roots[iv_index]
                    if gp.is_maybe_runnable() {
                        work.stack_roots[iv_index] = work.stack_roots[v_index]
                        work.stack_roots[v_index] = gp
                        v_index = v_index + 1
                        break
                    }
                }
                iv_index = iv_index - 1
            }
        }
    }
    let new_root_jobs = work.base_stacks + (v_index as uint32)
    if new_root_jobs > old_root_jobs {
        work.n_maybe_runnable_stack_roots = v_index
        work.markroot_jobs.store(new_root_jobs)
    }
    return new_root_jobs > old_root_jobs
}

//x:linkname set_sync_objects_untraceable runtime.setSyncObjectsUntraceable
// set_sync_objects_untraceable scans allgs and sets the elem and c fields of all sudogs to
// an untrackable pointer. This prevents the GC from marking these objects as live in memory
// by following these pointers when runnning deadlock detection.
function set_sync_objects_untraceable() {
    assert_world_stopped()
    for_each_g_race(function(gp: &G_inner) {
        when {
            gp.waitreason.is_sync_wait() => {
                {
                    let mutable sg = gp.waiting
                    while sg != nil {
                        sg.elem.set_untraceable()
                        sg = sg.waitlink
                    }
                }
            }
            gp.waitreason.is_chan_wait() => {
                {
                    let mutable sg = gp.waiting
                    while sg != nil {
                        sg.c.maybe_traceable_ptr.set_untraceable()
                        sg = sg.waitlink
                    }
                }
            }
        }
    })
}

//x:linkname gc_restore_sync_objects runtime.gcRestoreSyncObjects
// gc_restore_sync_objects restores the elem and c fields of all sudogs to their original values.
// Should be invoked after the task leak detection phase.
function gc_restore_sync_objects() {
    assert_world_stopped()
    for_each_g_race(function(gp: &G_inner) {
        {
            let mutable sg = gp.waiting
            while sg != nil {
                sg.elem.set_traceable()
                sg.c.maybe_traceable_ptr.set_traceable()
                sg = sg.waitlink
            }
        }
    })
}

//x:linkname find_goroutine_leaks runtime.findGoroutineLeaks
// find_goroutine_leaks scans the remaining stackRoots and marks any which are
// blocked over exclusively unreachable concurrency primitives as leaked (deadlocked).
// Returns true if the task leak check was performed (or unnecessary).
// Returns false if the GC cycle has not yet computed all maybe-runnable tasks.
function find_goroutine_leaks() -> boolean {
    assert_world_stopped()
    if work.n_maybe_runnable_stack_roots == work.n_stack_roots {
        return true
    }
    if find_maybe_runnable_goroutines() {
        return false
    }
    work.goroutine_leak.count = work.n_stack_roots - work.n_maybe_runnable_stack_roots
    {
        let mutable i = work.n_maybe_runnable_stack_roots
        while i < work.n_stack_roots {
            let gp = work.stack_roots[i]
            casgstatus(gp, GWAITING, GLEAKED)
            when {
                gp.waitreason.is_chan_wait() => {
                    {
                        let mutable sg = gp.waiting
                        while sg != nil {
                            shade(sg.c.maybe_traceable_ptr.uintptr())
                            sg = sg.waitlink
                        }
                    }
                }
                gp.waitreason.is_sync_wait() => {
                    {
                        let mutable sg = gp.waiting
                        while sg != nil {
                            shade(sg.elem.uintptr())
                            sg = sg.waitlink
                        }
                    }
                }
            }
            i += 1
        }
    }
    {
        let gp0 = allgs[0]
        if gp0.goid == 1 and gp0.waitreason == WAIT_REASON_SELECT_NO_CASES {
            casgstatus(gp0, GLEAKED, GWAITING)
        }
    }
    work.markroot_jobs.add((work.n_stack_roots - work.n_maybe_runnable_stack_roots) as int32)
    work.n_maybe_runnable_stack_roots = work.n_stack_roots
    return true
}

//x:linkname gc_mark_termination runtime.gcMarkTermination
// World must be stopped and mark assists and background workers must be
// disabled.
function gc_mark_termination(stw: WorldStop) {
    set_gc_phase(G_CMARKTERMINATION)
    work.heap1 = gc_controller.heap_live.load()
    let start_time = nanotime_inner()
    let mutable mp = acquirem_inner()
    mp.preemptoff = "gcing"
    mp.traceback = 2
    let curgp = mp.curg
    cas_g_to_waiting_for_suspend_g(curgp, GRUNNING, WAIT_REASON_GARBAGE_COLLECTION)
    systemstack(function() {
        gc_mark(start_time)
    })
    let mutable stw_swept: boolean = false
    systemstack(function() {
        work.heap2 = work.bytes_marked
        if debug.gccheckmark > 0 {
            run_checkmark(function(_: &GcWork) {
                gc_prepare_mark_roots()
            })
        }
        if debug.checkfinalizers > 0 {
            check_finalizers_and_cleanups()
        }
        set_gc_phase(G_COFF)
        stw_swept = gc_sweep(work.mode)
    })
    mp.traceback = 0
    casgstatus(curgp, GWAITING, GRUNNING)
    let trace = trace_acquire()
    if trace.ok() {
        trace.gc_done()
        trace_release(trace)
    }
    mp.preemptoff = ""
    if gcphase != G_COFF {
        throw("gc done but gcphase != _GCoff")
    }
    memstats.last_heap_in_use = gc_controller.heap_in_use.load()
    systemstack(gc_controller_commit)
    let now = nanotime_inner()
    let (sec, nsec, _) = time_now()
    let unix_now = sec * 1e9 + (nsec as int64)
    work.pause_ns += now - stw.started_stopping
    work.t_end = now
    atomic::store64(&memstats.last_gc_unix, unix_now as uint64)
    atomic::store64(&memstats.last_gc_nanotime, now as uint64)
    memstats.pause_ns[memstats.numgc % (memstats.pause_ns.length() as uint32)] = work.pause_ns as uint64
    memstats.pause_end[memstats.numgc % (memstats.pause_end.length() as uint32)] = unix_now as uint64
    memstats.pause_total_ns += work.pause_ns as uint64
    work.cpu_stats.accumulate_gc_pause_time(now - stw.finished_stopping, work.maxprocs)
    work.cpu_stats.accumulate(now, true)
    memstats.gc_cpu_fraction = ((work.cpu_stats.gc_total_time - work.cpu_stats.gc_idle_time) as float) / (work.cpu_stats.total_time as float)
    scavenge.assist_time.store(0)
    scavenge.background_time.store(0)
    sched.idle_time.store(0)
    if work.user_forced {
        memstats.numforcedgc += 1
    }
    lock_inner(&work.sweep_waiters.lock)
    memstats.numgc += 1
    injectglist(&work.sweep_waiters.list)
    unlock_inner(&work.sweep_waiters.lock)
    mheap_.pages.scav.index.next_gen()
    gc_cpu_limiter.finish_gc_transition(now)
    m_prof_next_cycle()
    let sl = sweep.active.begin()
    if not stw_swept and not sl.valid {
        throw("failed to set sweep barrier")
    } else if stw_swept and sl.valid {
        throw("non-concurrent sweep failed to drain all sweep queues")
    }
    if work.goroutine_leak.enabled {
        gc_restore_sync_objects()
    }
    let mutable goroutine_leak_done: boolean = false
    systemstack(function() {
        work.goroutine_leak.enabled = false
        goroutine_leak_done = work.goroutine_leak.done
        work.goroutine_leak.done = false
        start_the_world_with_sema(now, stw)
    })
    m_prof_flush()
    prepare_free_workbufs()
    systemstack(free_stack_spans)
    if debug.gctrace > 1 {
        memstats.last_scan_stats[..].clear()
    }
    for_each_p(WAIT_REASON_FLUSH_PROC_CACHES, function(mutable pp: &P) {
        pp.mcache.prepare_for_sweep()
        if pp.status == PIDLE {
            systemstack(function() {
                lock_inner(&mheap_.lock)
                pp.pcache.flush_inner(&mheap_.pages)
                unlock_inner(&mheap_.lock)
            })
        }
        if debug.gctrace > 1 {
            pp.gcw.flush_scan_stats(&memstats.last_scan_stats)
        }
        pp.pinner_cache = nil
    })
    if sl.valid {
        sweep.active.end(sl)
    }
    if debug.gctrace > 0 {
        let util = (memstats.gc_cpu_fraction * 100) as integer
        let sbuf: [byte; 24] = ([byte; 24])::zero()
        printlock()
        print("gc ", memstats.numgc, " @", itoa_div(sbuf[..], ((work.t_sweep_term - runtime_init_time) as uint64) / 1e6, 3) as string, "s ", util, "%")
        if goroutine_leak_done {
            print(" (checking for goroutine leaks)")
        }
        print(": ")
        let mutable prev = work.t_sweep_term
        for (i, ns) in (([int64]) { work.t_mark, work.t_mark_term, work.t_end }) {
            if i != 0 {
                print("+")
            }
            print(fmt_ns_as_ms(sbuf[..], (ns - prev) as uint64) as string)
            prev = ns
        }
        print(" ms clock, ")
        for (i, ns) in (([int64]) { (work.stwprocs as int64) * (work.t_mark - work.t_sweep_term), gc_controller.assist_time.load(), gc_controller.dedicated_mark_time.load() + gc_controller.fractional_mark_time.load(), gc_controller.idle_mark_time.load(), (work.stwprocs as int64) * (work.t_end - work.t_mark_term) }) {
            if i == 2 or i == 3 {
                print("/")
            } else if i != 0 {
                print("+")
            }
            print(fmt_ns_as_ms(sbuf[..], ns as uint64) as string)
        }
        print(" ms cpu, ", work.heap0 >> 20, "->", work.heap1 >> 20, "->", work.heap2 >> 20, " MB, ", gc_controller.last_heap_goal >> 20, " MB goal, ", gc_controller.last_stack_scan.load() >> 20, " MB stacks, ", gc_controller.globals_scan.load() >> 20, " MB globals, ", work.maxprocs, " P")
        if work.user_forced {
            print(" (forced)")
        }
        print("\n")
        if debug.gctrace > 1 {
            dump_scan_stats()
        }
        printunlock()
    }
    if debug.checkfinalizers > 0 {
        let (fq, fe) = fin_read_queue_stats()
        let fn = max((fq as int64) - (fe as int64), 0)
        let (cq, ce) = gc_cleanups.read_queue_stats()
        let cn = max((cq as int64) - (ce as int64), 0)
        println("checkfinalizers: queue:", fn, "finalizers +", cn, "cleanups")
    }
    lock_inner(&user_arena_state.lock)
    let fault_list = user_arena_state.fault
    user_arena_state.fault = nil
    unlock_inner(&user_arena_state.lock)
    for lc in fault_list {
        lc.mspan.set_user_arena_chunk_to_fault()
    }
    if gc_controller.heap_goal() > MIN_HEAP_FOR_METADATA_HUGE_PAGES {
        systemstack(function() {
            mheap_.enable_metadata_huge_pages()
        })
    }
    semrelease(&worldsema)
    semrelease(&gcsema)
    releasem_inner(mp)
    mp = nil
    if not CONCURRENT_SWEEP {
        gosched()
    }
}

//x:linkname gc_bg_mark_start_workers runtime.gcBgMarkStartWorkers
// gc_bg_mark_start_workers prepares background mark worker tasks. These
// tasks will not run until the mark phase, but they must be started while
// the work is not stopped and from a regular G stack. The caller must hold
// worldsema.
function gc_bg_mark_start_workers() {
    if gc_bg_mark_worker_count >= gomaxprocs_inner {
        return
    }
    let mp = acquirem_inner()
    let ready = Channel<struct {}>::new(1)
    releasem_inner(mp)
    while gc_bg_mark_worker_count < gomaxprocs_inner {
        let mp = acquirem_inner()
        concurrently { gc_bg_mark_worker(ready) }
        releasem_inner(mp)
        ready.receive()
        gc_bg_mark_worker_count += 1
    }
}

//x:linkname gc_bg_mark_prepare runtime.gcBgMarkPrepare
// gc_bg_mark_prepare sets up state for background marking.
// Mutator assists must not yet be enabled.
function gc_bg_mark_prepare() {
    work.nproc = ~(0 as uint32)
    work.nwait = ~(0 as uint32)
}

// GcBgMarkWorkerNode is an entry in the gcBgMarkWorkerPool. It points to a single
// gcBgMarkWorker task.
struct GcBgMarkWorkerNode {
    node: Lfnode,
    gp: Guintptr,
    m: Muintptr,
}

struct GcBgMarkWorkerNodePadded {
    gc_bg_mark_worker_node: GcBgMarkWorkerNode,
    pad: [byte; TAG_ALIGN_inner - unsafe::sizeof(GcBgMarkWorkerNode {}) - GC_BG_MARK_WORKER_NODE_RED_ZONE_SIZE],
}

const GC_BG_MARK_WORKER_NODE_RED_ZONE_SIZE = (16 << 2) * ASANENABLED_BIT

//x:linkname gc_bg_mark_worker runtime.gcBgMarkWorker
function gc_bg_mark_worker(ready: Channel<struct {}>) {
    let mutable gp = getg_inner()
    gp.m.preemptoff = "GC worker init"
    let mutable node = &(&GcBgMarkWorkerNodePadded {}).gc_bg_mark_worker_node
    gp.m.preemptoff = ""
    node.gp.set(gp)
    node.m.set(acquirem_inner())
    ready.send(struct {})
    loop {
        gopark(function(g: &G_inner, nodep: unsafe::Pointer) -> boolean {
            let mutable node = nodep as &GcBgMarkWorkerNode
            {
                let mp = node.m.ptr()
                if mp != nil {
                    releasem_inner(mp)
                }
            }
            gc_bg_mark_worker_pool.push(&node.node)
            return true
        }, node as unsafe::Pointer, WAIT_REASON_GC_WORKER_IDLE, TRACE_BLOCK_SYSTEM_GOROUTINE, 0)
        node.m.set(acquirem_inner())
        let mutable pp = gp.m.p.ptr()
        if gc_blacken_enabled == 0 {
            println("worker mode", pp.gc_mark_worker_mode)
            throw("gcBgMarkWorker: blackening not enabled")
        }
        if pp.gc_mark_worker_mode == GC_MARK_WORKER_NOT_WORKER {
            throw("gcBgMarkWorker: mode not set")
        }
        let start_time = nanotime_inner()
        pp.gc_mark_worker_start_time = start_time
        let mutable track_limiter_event: boolean = false
        if pp.gc_mark_worker_mode == GC_MARK_WORKER_IDLE_MODE {
            track_limiter_event = pp.limiter_event.start(LIMITER_EVENT_IDLE_MARK_WORK, start_time)
        }
        gc_begin_work()
        systemstack(function() {
            cas_g_to_waiting_for_suspend_g(gp, GRUNNING, WAIT_REASON_GC_WORKER_ACTIVE)
            when pp.gc_mark_worker_mode is {
                GC_MARK_WORKER_DEDICATED_MODE => {
                    gc_drain_mark_worker_dedicated(&pp.gcw, true)
                    if gp.preempt {
                        {
                            let mutable drain_q = runqdrain(pp)
                            if not drain_q.empty() {
                                lock_inner(&sched.lock)
                                globrunqputbatch(&drain_q)
                                unlock_inner(&sched.lock)
                            }
                        }
                    }
                    gc_drain_mark_worker_dedicated(&pp.gcw, false)
                }
                GC_MARK_WORKER_FRACTIONAL_MODE => {
                    gc_drain_mark_worker_fractional(&pp.gcw)
                }
                GC_MARK_WORKER_IDLE_MODE => {
                    gc_drain_mark_worker_idle(&pp.gcw)
                }
                _ => {
                    throw("gcBgMarkWorker: unexpected gcMarkWorkerMode")
                }
            }
            casgstatus(gp, GWAITING, GRUNNING)
        })
        let now = nanotime_inner()
        let duration = now - start_time
        gc_controller.mark_worker_stop(pp.gc_mark_worker_mode, duration)
        if track_limiter_event {
            pp.limiter_event.stop(LIMITER_EVENT_IDLE_MARK_WORK, now)
        }
        if pp.gc_mark_worker_mode == GC_MARK_WORKER_FRACTIONAL_MODE {
            pp.gc_fractional_mark_time.add(duration)
        }
        pp.gc_mark_worker_mode = GC_MARK_WORKER_NOT_WORKER
        if gc_end_work() {
            releasem_inner(node.m.ptr())
            node.m.set(nil)
            gc_mark_done()
        }
    }
}

//x:linkname gc_should_schedule_worker runtime.gcShouldScheduleWorker
// gc_should_schedule_worker reports whether executing a mark worker
// on p is potentially useful. p may be nil.
function gc_should_schedule_worker(mutable p: &P) -> boolean {
    if p != nil and not p.gcw.empty() {
        return true
    }
    return gc_mark_work_available()
}

//x:linkname gc_is_mark_done runtime.gcIsMarkDone
// gc_is_mark_done reports whether the mark phase is (probably) done.
function gc_is_mark_done() -> boolean {
    return work.nwait == work.nproc and not gc_mark_work_available()
}

//x:linkname gc_begin_work runtime.gcBeginWork
// gc_begin_work signals to the garbage collector that a new worker is
// about to process GC work.
function gc_begin_work() {
    let decnwait = atomic::xadd(&work.nwait, -1)
    if decnwait == work.nproc {
        println("runtime: work.nwait=", decnwait, "work.nproc=", work.nproc)
        throw("work.nwait was > work.nproc")
    }
}

//x:linkname gc_end_work runtime.gcEndWork
// gc_end_work signals to the garbage collector that a new worker has just finished
// its work. It reports whether it was the last worker and there's no more work
// to do. If it returns true, the caller must call gcMarkDone.
function gc_end_work() -> boolean {
    let incnwait = atomic::xadd(&work.nwait, +1)
    if incnwait > work.nproc {
        println("runtime: work.nwait=", incnwait, "work.nproc=", work.nproc)
        throw("work.nwait > work.nproc")
    }
    return incnwait == work.nproc and not gc_mark_work_available()
}

//x:linkname gc_mark runtime.gcMark
// gc_mark runs the mark (or, for concurrent GC, mark termination)
// All gcWork caches must be empty.
// STW is in effect at this point.
function gc_mark(start_time: int64) {
    if gcphase != G_CMARKTERMINATION {
        throw("in gcMark expecting to see gcphase as _GCmarktermination")
    }
    work.tstart = start_time
    {
        let next = work.markroot_next.load()
        let jobs = work.markroot_jobs.load()
        if work.full != 0 or next < jobs {
            print("runtime: full=", work.full as hex, " next=", next, " jobs=", jobs, " nDataRoots=", work.n_data_roots, " nBSSRoots=", work.n_bss_roots, " nSpanRoots=", work.n_span_roots, " nStackRoots=", work.n_stack_roots, "\n")
            panic("non-empty mark queue after concurrent mark")
        }
    }
    if debug.gccheckmark > 0 {
        gc_mark_root_check()
    }
    work.stack_roots = nil
    for p in allp {
        if debug.gccheckmark > 0 {
            wb_buf_flush1(p)
        } else {
            p.wb_buf.reset()
        }
        let mutable gcw = &p.gcw
        if not gcw.empty() {
            printlock()
            print("runtime: P ", p.id, " flushedWork ", gcw.flushed_work)
            if gcw.wbuf1 == nil {
                print(" wbuf1=<nil>")
            } else {
                print(" wbuf1.n=", gcw.wbuf1.workbufhdr.nobj)
            }
            if gcw.wbuf2 == nil {
                print(" wbuf2=<nil>")
            } else {
                print(" wbuf2.n=", gcw.wbuf2.workbufhdr.nobj)
            }
            print("\n")
            throw("P has cached GC work at end of mark termination")
        }
        gcw.dispose()
    }
    for p in allp {
        let mutable c = p.mcache
        if c == nil {
            continue
        }
        c.scan_alloc = 0
    }
    gc_controller.reset_live(work.bytes_marked)
}

//x:linkname gc_sweep runtime.gcSweep
// gc_sweep must be called on the system stack because it acquires the heap
// lock. See mheap for details.
// Returns true if the heap was fully swept by this function.
// The world must be stopped.
//x:systemstack
function gc_sweep(mode: GcMode) -> boolean {
    assert_world_stopped()
    if gcphase != G_COFF {
        throw("gcSweep being done but phase is not GCoff")
    }
    lock_inner(&mheap_.lock)
    mheap_.sweepgen += 2
    sweep.active.reset()
    mheap_.pages_swept.store(0)
    mheap_.sweep_arenas = mheap_.heap_arenas
    mheap_.reclaim_index.store(0)
    mheap_.reclaim_credit.store(0)
    unlock_inner(&mheap_.lock)
    sweep.central_index.clear()
    if not CONCURRENT_SWEEP or mode == GC_FORCE_BLOCK_MODE {
        lock_inner(&mheap_.lock)
        mheap_.sweep_pages_per_byte = 0
        unlock_inner(&mheap_.lock)
        for pp in allp {
            pp.mcache.prepare_for_sweep()
        }
        while sweepone() != ~(0 as uintptr) {
        }
        prepare_free_workbufs()
        while free_some_wbufs(false) {
        }
        free_dead_span_spm_cs()
        m_prof_next_cycle()
        m_prof_flush()
        return true
    }
    lock_inner(&sweep.lock)
    if sweep.parked {
        sweep.parked = false
        ready(sweep.g, 0, true)
    }
    unlock_inner(&sweep.lock)
    return false
}

//x:linkname gc_reset_mark_state runtime.gcResetMarkState
// gc_reset_mark_state resets global state prior to marking (concurrent
// or STW) and resets the stack scan state of all Gs.
// This is safe to do without the world stopped because any Gs created
// during or after this will start out in the reset state.
// gcResetMarkState must be called on the system stack because it acquires
// the heap lock. See mheap for details.
//x:systemstack
function gc_reset_mark_state() {
    for_each_g(function(mutable gp: &G_inner) {
        gp.gcscandone = false
        gp.gc_assist_bytes = 0
    })
    lock_inner(&mheap_.lock)
    let arenas = mheap_.heap_arenas
    unlock_inner(&mheap_.lock)
    for ai in arenas {
        let ha = mheap_.arenas[ai.l1()][ai.l2()]
        ha.page_marks[..].clear()
    }
    work.bytes_marked = 0
    work.initial_heap_live = gc_controller.heap_live.load()
}

let mutable poolcleanup: () -> unit

//x:linkname boring_caches runtime.boringCaches
let mutable boring_caches: [unsafe::Pointer]

// sync_runtime_register_pool_cleanup should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/bytedance/gopkg
// - github.com/songzhibin97/gkit
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname sync_runtime_register_pool_cleanup sync.runtime_registerPoolCleanup
function sync_runtime_register_pool_cleanup(f: () -> unit) {
    poolcleanup = f
}

//x:linkname boring_register_cache crypto/internal/boring/bcache.registerCache
function boring_register_cache(p: unsafe::Pointer) {
    boring_caches = boring_caches.appending(p)
}

function clearpools() {
    if poolcleanup != nil {
        poolcleanup()
    }
    for p in boring_caches {
        atomicstorep(p, nil)
    }
    lock_inner(&sched.sudoglock)
    let mutable sg: &Sudog = nil
    let mutable sgnext: &Sudog = nil
    {
        sg = sched.sudogcache
        while sg != nil {
            sgnext = sg.next
            sg.next = nil
            sg = sgnext
        }
    }
    sched.sudogcache = nil
    unlock_inner(&sched.sudoglock)
    lock_inner(&sched.deferlock)
    let mutable d: &Defer = nil
    let mutable dlink: &Defer = nil
    {
        d = sched.deferpool
        while d != nil {
            dlink = d.link
            d.link = nil
            d = dlink
        }
    }
    sched.deferpool = nil
    unlock_inner(&sched.deferlock)
}

//x:linkname itoa_div runtime.itoaDiv
// itoa_div formats val/(10**dec) into buf.
function itoa_div(mutable buf: [byte], mutable val: uint64, dec: integer) -> [byte] {
    let mutable i = buf.length() - 1
    let idec = i - dec
    while val >= 10 or i >= idec {
        buf[i] = (val % 10 + '0') as byte
        i -= 1
        if i == idec {
            buf[i] = '.'
            i -= 1
        }
        val /= 10
    }
    buf[i] = (val + '0') as byte
    return buf[i..]
}

//x:linkname fmt_ns_as_ms runtime.fmtNSAsMS
// fmt_ns_as_ms nicely formats ns nanoseconds as milliseconds.
function fmt_ns_as_ms(mutable buf: [byte], ns: uint64) -> [byte] {
    if ns >= 10e6 {
        return itoa_div(buf, ns / 1e6, 0)
    }
    let mutable x = ns / 1e3
    if x == 0 {
        buf[0] = '0'
        return buf[..<1]
    }
    let mutable dec = 3
    while x >= 100 {
        x /= 10
        dec -= 1
    }
    return itoa_div(buf, x, dec)
}

//x:linkname gc_test_move_stack_on_next_call_inner runtime.gcTestMoveStackOnNextCall
// gc_test_move_stack_on_next_call_inner causes the stack to be moved on a call
// immediately following the call to this. It may not work correctly
// if any other work appears after this call (such as returning).
// Typically the following call should be marked go:noinline so it
// performs a stack check.
// In rare cases this may not cause the stack to move, specifically if
// there's a preemption between this call and the next.
function gc_test_move_stack_on_next_call_inner() {
    let mutable gp = getg_inner()
    gp.stackguard0 = STACK_FORCE_MOVE
}

//x:linkname gc_test_is_reachable_inner runtime.gcTestIsReachable
// gc_test_is_reachable_inner performs a GC and returns a bit set where bit i
// is set if ptrs[i] is reachable.
function gc_test_is_reachable_inner(mutable ptrs: [unsafe::Pointer]...) -> uint64 {
    let mutable mask: uint64 = 0
    if ptrs.length() > 64 {
        panic("too many pointers for uint64 mask")
    }
    semacquire_inner(&gcsema)
    let mutable specials = ([&SpecialReachable])::with_length(ptrs.length())
    for (i, p) in ptrs {
        lock_inner(&mheap_.speciallock)
        let mutable s = mheap_.special_reachable_alloc.alloc() as &SpecialReachable
        unlock_inner(&mheap_.speciallock)
        s.special.kind = KIND_SPECIAL_REACHABLE
        if not addspecial(p, &s.special, false) {
            throw("already have a reachable special (duplicate pointer?)")
        }
        specials[i] = s
        ptrs[i] = nil
    }
    semrelease(&gcsema)
    gc()
    for (i, s) in specials {
        if not s.done {
            printlock()
            println("runtime: object", i, "was not swept")
            throw("IsReachable failed")
        }
        if s.reachable {
            mask |= 1 << i
        }
        lock_inner(&mheap_.speciallock)
        mheap_.special_reachable_alloc.free(s as unsafe::Pointer)
        unlock_inner(&mheap_.speciallock)
    }
    return mask
}

//x:linkname gc_test_pointer_class_inner runtime.gcTestPointerClass
// gc_test_pointer_class_inner returns the category of what p points to, one of:
// "heap", "stack", "data", "bss", "other". This is useful for checking
// that a test is doing what it's intended to do.
// This is nosplit simply to avoid extra pointer shuffling that may
// complicate a test.
//x:nosplit
function gc_test_pointer_class_inner(p: unsafe::Pointer) -> string {
    let p2 = noescape(p) as uintptr
    let gp = getg_inner()
    if gp.stack.lo <= p2 and p2 < gp.stack.hi {
        return "stack"
    }
    {
        let (base, _, _) = find_object(p2, 0, 0)
        if base != 0 {
            return "heap"
        }
    }
    for datap in active_modules() {
        if (datap.data <= p2 and p2 < datap.edata) or (datap.noptrdata <= p2 and p2 < datap.enoptrdata) {
            return "data"
        }
        if (datap.bss <= p2 and p2 < datap.ebss) or (datap.noptrbss <= p2 and p2 <= datap.enoptrbss) {
            return "bss"
        }
    }
    keep_alive(p)
    return "other"
}
