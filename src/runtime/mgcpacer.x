// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/runtime/mgcpacer.x
module runtime

import internal.cpu
import internal.goexperiment
import internal.runtime.atomic
import internal.runtime.math
import internal.strconv
import unsafe as _

// GC_GOAL_UTILIZATION_inner is the goal CPU utilization for
// marking as a fraction of GOMAXPROCS.
// Increasing the goal utilization will shorten GC cycles as the GC
// has more resources behind it, lessening costs from the write barrier,
// but comes at the cost of increasing mutator latency.
const GC_GOAL_UTILIZATION_inner = GC_BACKGROUND_UTILIZATION_inner

// GC_BACKGROUND_UTILIZATION_inner is the fixed CPU utilization for background
// marking. It must be <= gcGoalUtilization. The difference between
// gcGoalUtilization and gcBackgroundUtilization will be made up by
// mark assists. The scheduler will aim to use within 50% of this
// goal.
// As a general rule, there's little reason to set gcBackgroundUtilization
// < gcGoalUtilization. One reason might be in mostly idle applications,
// where tasks are unlikely to assist at all, so the actual
// utilization will be lower than the goal. But this is moot point
// because the idle mark workers already soak up idle CPU resources.
// These two values are still kept separate however because they are
// distinct conceptually, and in previous iterations of the pacer the
// distinction was more important.
const GC_BACKGROUND_UTILIZATION_inner = 0.25

// GC_CREDIT_SLACK is the amount of scan work credit that can
// accumulate locally before updating gcController.heapScanWork and,
// optionally, gcController.bgScanCredit. Lower values give a more
// accurate assist ratio and make it more likely that assists will
// successfully steal background credit. Higher values reduce memory
// contention.
const GC_CREDIT_SLACK = 2000

// GC_ASSIST_TIME_SLACK is the nanoseconds of mutator assist time that
// can accumulate on a P before updating gcController.assistTime.
const GC_ASSIST_TIME_SLACK = 5000

// GC_OVER_ASSIST_WORK determines how many extra units of scan work a GC
// assist does when an assist happens. This amortizes the cost of an
// assist by pre-paying for this many bytes of future allocations.
const GC_OVER_ASSIST_WORK = 64 << 10

// DEFAULT_HEAP_MINIMUM_inner is the value of heapMinimum for GOGC==100.
const DEFAULT_HEAP_MINIMUM_inner = goexperiment::HEAP_MINIMUM512_KI_B_INT * (512 << 10) + (1 - goexperiment::HEAP_MINIMUM512_KI_B_INT) * (4 << 20)

// MAX_STACK_SCAN_SLACK is the bytes of stack space allocated or freed
// that can accumulate on a P before updating gcController.stackSize.
const MAX_STACK_SCAN_SLACK = 8 << 10

// MEMORY_LIMIT_MIN_HEAP_GOAL_HEADROOM_inner is the minimum amount of headroom the
// pacer gives to the heap goal when operating in the memory-limited regime.
// That is, it'll reduce the heap goal by this many extra bytes off of the
// base calculation, at minimum.
const MEMORY_LIMIT_MIN_HEAP_GOAL_HEADROOM_inner = 1 << 20

// MEMORY_LIMIT_HEAP_GOAL_HEADROOM_PERCENT_inner is how headroom the memory-limit-based
// heap goal should have as a percent of the maximum possible heap goal allowed
// to maintain the memory limit.
const MEMORY_LIMIT_HEAP_GOAL_HEADROOM_PERCENT_inner = 3

//x:linkname gc_controller runtime.gcController
// gc_controller implements the GC pacing controller that determines
// when to trigger concurrent garbage collection and how much marking
// work to do in mutator assists and background marking.
// It calculates the ratio between the allocation rate (in terms of CPU
// time) and the GC scan throughput to determine the heap size at which to
// trigger a GC cycle such that no GC assists are required to finish on time.
// This algorithm thus optimizes GC CPU utilization to the dedicated background
// mark utilization of 25% of GOMAXPROCS by minimizing GC assists.
// GOMAXPROCS. The high-level design of this algorithm is documented
// at https://github.com/golang/proposal/blob/master/design/44167-gc-pacer-redesign.md.
// See https://golang.org/s/go15gcpacing for additional historical context.
let mutable gc_controller: GcControllerState

struct GcControllerState {
    gc_percent: atomic::Int32,
    memory_limit: atomic::Int64,
    heap_minimum: uint64,
    runway: atomic::Uint64,
    cons_mark: float,
    last_cons_mark: [float; 4],
    gc_percent_heap_goal: atomic::Uint64,
    sweep_dist_min_trigger: atomic::Uint64,
    triggered: uint64,
    last_heap_goal: uint64,
    heap_live: atomic::Uint64,
    heap_scan: atomic::Uint64,
    last_heap_scan: uint64,
    last_stack_scan: atomic::Uint64,
    max_stack_scan: atomic::Uint64,
    globals_scan: atomic::Uint64,
    heap_marked: uint64,
    heap_scan_work: atomic::Int64,
    stack_scan_work: atomic::Int64,
    globals_scan_work: atomic::Int64,
    bg_scan_credit: atomic::Int64,
    assist_time: atomic::Int64,
    dedicated_mark_time: atomic::Int64,
    fractional_mark_time: atomic::Int64,
    idle_mark_time: atomic::Int64,
    mark_start_time: int64,
    dedicated_mark_workers_needed: atomic::Int64,
    idle_mark_workers: atomic::Uint64,
    assist_work_per_byte: atomic::Float64,
    assist_bytes_per_work: atomic::Float64,
    fractional_utilization_goal: float,
    heap_in_use: SysMemStat,
    heap_released: SysMemStat,
    heap_free: SysMemStat,
    total_alloc: atomic::Uint64,
    total_free: atomic::Uint64,
    mapped_ready: atomic::Uint64,
    test: boolean,
    _: cpu::CacheLinePad,
}

function (mutable c: &GcControllerState).init(gc_percent: int32, memory_limit: int64) {
    c.heap_minimum = DEFAULT_HEAP_MINIMUM_inner
    c.triggered = ~(0 as uint64)
    c.set_gc_percent(gc_percent)
    c.set_memory_limit(memory_limit)
    c.commit(true)
}

// GcControllerState.start_cycle resets the GC controller's state and computes estimates
// for a new GC cycle. The caller must hold worldsema and the world
// must be stopped.
function (mutable c: &GcControllerState).start_cycle(mark_start_time: int64, procs: integer, trigger: GcTrigger) {
    c.heap_scan_work.store(0)
    c.stack_scan_work.store(0)
    c.globals_scan_work.store(0)
    c.bg_scan_credit.store(0)
    c.assist_time.store(0)
    c.dedicated_mark_time.store(0)
    c.fractional_mark_time.store(0)
    c.idle_mark_time.store(0)
    c.mark_start_time = mark_start_time
    c.triggered = c.heap_live.load()
    let total_utilization_goal = (procs as float) * GC_BACKGROUND_UTILIZATION_inner
    let mutable dedicated_mark_workers_needed = (total_utilization_goal + 0.5) as int64
    let util_error = (dedicated_mark_workers_needed as float) / total_utilization_goal - 1
    const MAX_UTIL_ERROR = 0.3
    if util_error < -MAX_UTIL_ERROR or util_error > MAX_UTIL_ERROR {
        if dedicated_mark_workers_needed as float > total_utilization_goal {
            dedicated_mark_workers_needed -= 1
        }
        c.fractional_utilization_goal = (total_utilization_goal - (dedicated_mark_workers_needed as float)) / (procs as float)
    } else {
        c.fractional_utilization_goal = 0
    }
    if debug.gcstoptheworld > 0 {
        dedicated_mark_workers_needed = procs as int64
        c.fractional_utilization_goal = 0
    }
    for p in allp {
        p.gc_assist_time = 0
        p.gc_fractional_mark_time.store(0)
    }
    if trigger.kind == GC_TRIGGER_TIME {
        if dedicated_mark_workers_needed > 0 {
            c.set_max_idle_mark_workers(0)
        } else {
            c.set_max_idle_mark_workers(1)
        }
    } else {
        c.set_max_idle_mark_workers((procs as int32) - (dedicated_mark_workers_needed as int32))
    }
    c.dedicated_mark_workers_needed.store(dedicated_mark_workers_needed)
    c.revise()
    if debug.gcpacertrace > 0 {
        let heap_goal = c.heap_goal()
        let assist_ratio = c.assist_work_per_byte.load()
        print("pacer: assist ratio=", assist_ratio, " (scan ", gc_controller.heap_scan.load() >> 20, " MB in ", work.initial_heap_live >> 20, "->", heap_goal >> 20, " MB)", " workers=", dedicated_mark_workers_needed, "+", c.fractional_utilization_goal, "\n")
    }
}

// GcControllerState.revise updates the assist ratio during the GC cycle to account for
// improved estimates. This should be called whenever gcController.heapScan,
// gcController.heapLive, or if any inputs to gcController.heapGoal are
// updated. It is safe to call concurrently, but it may race with other
// calls to revise.
// The result of this race is that the two assist ratio values may not line
// up or may be stale. In practice this is OK because the assist ratio
// moves slowly throughout a GC cycle, and the assist ratio is a best-effort
// heuristic anyway. Furthermore, no part of the heuristic depends on
// the two assist ratio values being exact reciprocals of one another, since
// the two values are used to convert values from different sources.
// The worst case result of this raciness is that we may miss a larger shift
// in the ratio (say, if we decide to pace more aggressively against the
// hard heap goal) but even this "hard goal" is best-effort (see #40460).
// The dedicated GC should ensure we don't exceed the hard goal by too much
// in the rare case we do exceed it.
// It should only be called when gcBlackenEnabled != 0 (because this
// is when assists are enabled and the necessary statistics are
// available).
function (mutable c: &GcControllerState).revise() {
    let mutable gc_percent = c.gc_percent.load()
    if gc_percent < 0 {
        gc_percent = 100000
    }
    let live = c.heap_live.load()
    let scan = c.heap_scan.load()
    let work = c.heap_scan_work.load() + c.stack_scan_work.load() + c.globals_scan_work.load()
    let mutable heap_goal = c.heap_goal() as int64
    let mutable scan_work_expected = (c.last_heap_scan + c.last_stack_scan.load() + c.globals_scan.load()) as int64
    let max_stack_scan = c.max_stack_scan.load()
    let max_scan_work = (scan + max_stack_scan + c.globals_scan.load()) as int64
    if work > scan_work_expected {
        let mutable ext_heap_goal = ((((heap_goal - (c.triggered as int64)) as float) / (scan_work_expected as float) * (max_scan_work as float)) as int64) + (c.triggered as int64)
        scan_work_expected = max_scan_work
        let hard_goal = ((1.0 + (gc_percent as float) / 100.0) * (heap_goal as float)) as int64
        if ext_heap_goal > hard_goal {
            ext_heap_goal = hard_goal
        }
        heap_goal = ext_heap_goal
    }
    if live as int64 > heap_goal {
        // We're already past our heap goal, even the extrapolated one.
        // Leave ourselves some extra runway, so in the worst case we
        // finish by that point.
        const MAX_OVERSHOOT = 1.1
        heap_goal = ((heap_goal as float) * MAX_OVERSHOOT) as int64
        scan_work_expected = max_scan_work
    }
    let mutable scan_work_remaining = scan_work_expected - work
    if scan_work_remaining < 1000 {
        scan_work_remaining = 1000
    }
    let mutable heap_remaining = heap_goal - (live as int64)
    if heap_remaining <= 0 {
        heap_remaining = 1
    }
    let assist_work_per_byte = (scan_work_remaining as float) / (heap_remaining as float)
    let assist_bytes_per_work = (heap_remaining as float) / (scan_work_remaining as float)
    c.assist_work_per_byte.store(assist_work_per_byte)
    c.assist_bytes_per_work.store(assist_bytes_per_work)
}

// GcControllerState.end_cycle computes the consMark estimate for the next cycle.
function (mutable c: &GcControllerState).end_cycle(now: int64, procs: integer) {
    gc_controller.last_heap_goal = c.heap_goal()
    let assist_duration = now - c.mark_start_time
    let mutable utilization = GC_BACKGROUND_UTILIZATION_inner
    if assist_duration > 0 {
        utilization += (c.assist_time.load() as float) / ((assist_duration * (procs as int64)) as float)
    }
    if c.heap_live.load() <= c.triggered {
        return
    }
    let mutable idle_utilization = 0.0
    if assist_duration > 0 {
        idle_utilization = (c.idle_mark_time.load() as float) / ((assist_duration * (procs as int64)) as float)
    }
    let scan_work = c.heap_scan_work.load() + c.stack_scan_work.load() + c.globals_scan_work.load()
    let current_cons_mark = ((c.heap_live.load() - c.triggered) as float) * (utilization + idle_utilization) / ((scan_work as float) * (1 - utilization))
    let old_cons_mark = c.cons_mark
    c.cons_mark = current_cons_mark
    for i in 0..<c.last_cons_mark.length() {
        if c.last_cons_mark[i] > c.cons_mark {
            c.cons_mark = c.last_cons_mark[i]
        }
    }
    c.last_cons_mark[..].copy_from(c.last_cons_mark[1..])
    c.last_cons_mark[c.last_cons_mark.length() - 1] = current_cons_mark
    if debug.gcpacertrace > 0 {
        printlock()
        let goal = GC_GOAL_UTILIZATION_inner * 100
        print("pacer: ", (utilization * 100) as integer, "% CPU (", goal as integer, " exp.) for ")
        print(c.heap_scan_work.load(), "+", c.stack_scan_work.load(), "+", c.globals_scan_work.load(), " B work (", c.last_heap_scan + c.last_stack_scan.load() + c.globals_scan.load(), " B exp.) ")
        let live = c.heap_live.load()
        print("in ", c.triggered, " B -> ", live, " B (∆goal ", (live as int64) - (c.last_heap_goal as int64), ", cons/mark ", old_cons_mark, ")")
        println()
        printunlock()
    }
}

// GcControllerState.enlist_worker encourages another dedicated mark worker to start on
// another P if there are spare worker slots. It is used by putfull
// when more work is made available.
// If goexperiment.GreenTeaGC, the caller must not hold a G's scan bit,
// otherwise this could cause a deadlock. This is already enforced by
// the static lock ranking.
//x:nowritebarrier
function (mutable c: &GcControllerState).enlist_worker() {
    let need_dedicated = c.dedicated_mark_workers_needed.load() > 0
    if goexperiment::GREEN_TEA_GC {
        let need_idle = c.need_idle_mark_worker()
        if not need_dedicated and not need_idle {
            return
        }
        if sched.npidle.load() != 0 and sched.nmspinning.load() == 0 {
            wakep()
            return
        }
    }
    if not need_dedicated {
        return
    }
    if gomaxprocs_inner <= 1 {
        return
    }
    let gp = getg_inner()
    if gp == nil or gp.m == nil or gp.m.p == 0 {
        return
    }
    let my_id = gp.m.p.ptr().id
    {
        let mutable tries = 0
        while tries < 5 {
            let mutable id = cheaprandn((gomaxprocs_inner - 1) as uint32) as int32
            if id >= my_id {
                id += 1
            }
            let p = allp[id]
            if p.status != PRUNNING {
                tries += 1
                continue
            }
            if preemptone(p) {
                return
            }
            tries += 1
        }
    }
}

// GcControllerState.assign_waiting_gc_worker assigns a background mark worker to pp if one should
// be run.
// If a worker is selected, it is assigned to pp.nextMarkGCWorker and the P is
// wired as a GC mark worker. The G is still in _Gwaiting. If no worker is
// selected, ok returns false.
// If assignedWaitingGCWorker returns true, this P must either:
// - Mark the G as runnable and run it, clearing pp.nextMarkGCWorker.
// - Or, call c.releaseNextGCMarkWorker.
// This must only be called when gcBlackenEnabled != 0.
function (mutable c: &GcControllerState).assign_waiting_gc_worker(mutable pp: &P, mutable now: int64) -> (boolean, int64) {
    if gc_blacken_enabled == 0 {
        throw("gcControllerState.findRunnable: blackening not enabled")
    }
    if now == 0 {
        now = nanotime_inner()
    }
    if not gc_should_schedule_worker(pp) {
        return (false, now)
    }
    if c.dedicated_mark_workers_needed.load() <= 0 and c.fractional_utilization_goal == 0 {
        return (false, now)
    }
    let mutable node = gc_bg_mark_worker_pool.pop() as &GcBgMarkWorkerNode
    if node == nil {
        return (false, now)
    }
    let dec_if_positive = function(mutable val: &atomic::Int64) -> boolean {
        loop {
            let v = val.load()
            if v <= 0 {
                return false
            }
            if val.compare_and_swap(v, v - 1) {
                return true
            }
        }
    }
    if dec_if_positive(&c.dedicated_mark_workers_needed) {
        pp.gc_mark_worker_mode = GC_MARK_WORKER_DEDICATED_MODE
    } else if c.fractional_utilization_goal == 0 {
        gc_bg_mark_worker_pool.push(&node.node)
        return (false, now)
    } else {
        let delta = now - c.mark_start_time
        if delta > 0 and (pp.gc_fractional_mark_time.load() as float) / (delta as float) > c.fractional_utilization_goal {
            gc_bg_mark_worker_pool.push(&node.node)
            return (false, now)
        }
        pp.gc_mark_worker_mode = GC_MARK_WORKER_FRACTIONAL_MODE
    }
    pp.next_gc_mark_worker = node
    return (true, now)
}

// GcControllerState.find_runnable_gc_worker returns a background mark worker for pp if it
// should be run.
// If findRunnableGCWorker returns a G, this P is wired as a GC mark worker and
// must run the G.
// This must only be called when gcBlackenEnabled != 0.
// This function is allowed to have write barriers because it is called from
// the portion of findRunnable that always has a P.
//x:yeswritebarrierrec
function (mutable c: &GcControllerState).find_runnable_gc_worker(mutable pp: &P, mutable now: int64) -> (&G_inner, int64) {
    if now == 0 {
        now = nanotime_inner()
    }
    if gc_cpu_limiter.need_update(now) {
        gc_cpu_limiter.update(now)
    }
    if pp.next_gc_mark_worker == nil {
        let (ok, now) = c.assign_waiting_gc_worker(pp, now)
        if not ok {
            return (nil, now)
        }
    }
    let node = pp.next_gc_mark_worker
    pp.next_gc_mark_worker = nil
    let gp = node.gp.ptr()
    let trace = trace_acquire()
    casgstatus(gp, GWAITING, GRUNNABLE)
    if trace.ok() {
        trace.go_unpark(gp, 0)
        trace_release(trace)
    }
    return (gp, now)
}

// Release an unused pp.nextGCMarkWorker, if any.
// This function is allowed to have write barriers because it is called from
// the portion of schedule.
//x:yeswritebarrierrec
function (mutable c: &GcControllerState).release_next_gc_mark_worker(mutable pp: &P) {
    let mutable node = pp.next_gc_mark_worker
    if node == nil {
        return
    }
    c.mark_worker_stop(pp.gc_mark_worker_mode, 0)
    gc_bg_mark_worker_pool.push(&node.node)
    pp.next_gc_mark_worker = nil
}

// GcControllerState.reset_live sets up the controller state for the next mark phase after the end
// of the previous one. Must be called after endCycle and before commit, before
// the world is started.
// The world must be stopped.
function (mutable c: &GcControllerState).reset_live(bytes_marked: uint64) {
    c.heap_marked = bytes_marked
    c.heap_live.store(bytes_marked)
    c.heap_scan.store(c.heap_scan_work.load() as uint64)
    c.last_heap_scan = c.heap_scan_work.load() as uint64
    c.last_stack_scan.store(c.stack_scan_work.load() as uint64)
    c.triggered = ~(0 as uint64)
    let trace = trace_acquire()
    if trace.ok() {
        trace.heap_alloc(bytes_marked)
        trace_release(trace)
    }
}

// GcControllerState.mark_worker_stop must be called whenever a mark worker stops executing.
// It updates mark work accounting in the controller by a duration of
// work in nanoseconds and other bookkeeping.
// Safe to execute at any time.
function (mutable c: &GcControllerState).mark_worker_stop(mode: GcMarkWorkerMode, duration: int64) {
    when mode is {
        GC_MARK_WORKER_DEDICATED_MODE => {
            c.dedicated_mark_time.add(duration)
            c.dedicated_mark_workers_needed.add(1)
        }
        GC_MARK_WORKER_FRACTIONAL_MODE => {
            c.fractional_mark_time.add(duration)
        }
        GC_MARK_WORKER_IDLE_MODE => {
            c.idle_mark_time.add(duration)
            c.remove_idle_mark_worker()
        }
        _ => {
            throw("markWorkerStop: unknown mark worker mode")
        }
    }
}

function (mutable c: &GcControllerState).update(d_heap_live: int64, d_heap_scan: int64) {
    if d_heap_live != 0 {
        let trace = trace_acquire()
        let live = gc_controller.heap_live.add(d_heap_live)
        if trace.ok() {
            trace.heap_alloc(live)
            trace_release(trace)
        }
    }
    if gc_blacken_enabled == 0 {
        if d_heap_scan != 0 {
            gc_controller.heap_scan.add(d_heap_scan)
        }
    } else {
        c.revise()
    }
}

function (mutable c: &GcControllerState).add_scannable_stack(mutable pp: &P, amount: int64) {
    if pp == nil {
        c.max_stack_scan.add(amount)
        return
    }
    pp.max_stack_scan_delta += amount
    if pp.max_stack_scan_delta >= MAX_STACK_SCAN_SLACK or pp.max_stack_scan_delta <= -MAX_STACK_SCAN_SLACK {
        c.max_stack_scan.add(pp.max_stack_scan_delta)
        pp.max_stack_scan_delta = 0
    }
}

function (mutable c: &GcControllerState).add_globals(amount: int64) {
    c.globals_scan.add(amount)
}

// GcControllerState.heap_goal returns the current heap goal.
function (mutable c: &GcControllerState).heap_goal() -> uint64 {
    let (goal, _) = c.heap_goal_internal()
    return goal
}

// GcControllerState.heap_goal_internal is the implementation of heapGoal which returns additional
// information that is necessary for computing the trigger.
// The returned minTrigger is always <= goal.
function (mutable c: &GcControllerState).heap_goal_internal() -> (uint64, uint64) {
    let mutable goal: uint64 = 0
    let mutable min_trigger: uint64 = 0
    goal = c.gc_percent_heap_goal.load()
    {
        let new_goal = c.memory_limit_heap_goal()
        if new_goal < goal {
            goal = new_goal
        } else {
            let sweep_dist_trigger = c.sweep_dist_min_trigger.load()
            if sweep_dist_trigger > goal {
                goal = sweep_dist_trigger
            }
            min_trigger = sweep_dist_trigger
            // Ensure that the heap goal is at least a little larger than
            // the point at which we triggered. This may not be the case if GC
            // start is delayed or if the allocation that pushed gcController.heapLive
            // over trigger is large or if the trigger is really close to
            // GOGC. Assist is proportional to this distance, so enforce a
            // minimum distance, even if it means going over the GOGC goal
            // by a tiny bit.
            // Ignore this if we're in the memory limit regime: we'd prefer to
            // have the GC respond hard about how close we are to the goal than to
            // push the goal back in such a manner that it could cause us to exceed
            // the memory limit.
            const MIN_RUNWAY = 64 << 10
            if c.triggered != ~(0 as uint64) and goal < c.triggered + MIN_RUNWAY {
                goal = c.triggered + MIN_RUNWAY
            }
        }
    }
    return (goal, min_trigger)
}

// GcControllerState.memory_limit_heap_goal returns a heap goal derived from memoryLimit.
function (mutable c: &GcControllerState).memory_limit_heap_goal() -> uint64 {
    let mutable heap_free: uint64 = 0
    let mutable heap_alloc: uint64 = 0
    let mutable mapped_ready: uint64 = 0
    loop {
        heap_free = c.heap_free.load()
        heap_alloc = c.total_alloc.load() - c.total_free.load()
        mapped_ready = c.mapped_ready.load()
        if heap_free + heap_alloc <= mapped_ready {
            break
        }
    }
    let memory_limit = c.memory_limit.load() as uint64
    let non_heap_memory = mapped_ready - heap_free - heap_alloc
    let mutable overage: uint64 = 0
    if mapped_ready > memory_limit {
        overage = mapped_ready - memory_limit
    }
    if non_heap_memory + overage >= memory_limit {
        return c.heap_marked
    }
    let mutable goal = memory_limit - (non_heap_memory + overage)
    let mutable headroom = goal / 100 * MEMORY_LIMIT_HEAP_GOAL_HEADROOM_PERCENT_inner
    if headroom < MEMORY_LIMIT_MIN_HEAP_GOAL_HEADROOM_inner {
        headroom = MEMORY_LIMIT_MIN_HEAP_GOAL_HEADROOM_inner
    }
    if goal < headroom or goal - headroom < headroom {
        goal = headroom
    } else {
        goal = goal - headroom
    }
    if goal < c.heap_marked {
        goal = c.heap_marked
    }
    return goal
}

// These constants determine the bounds on the GC trigger as a fraction
// of heap bytes allocated between the start of a GC (heapLive == heapMarked)
// and the end of a GC (heapLive == heapGoal).
// The constants are obscured in this way for efficiency. The denominator
// of the fraction is always a power-of-two for a quick division, so that
// the numerator is a single constant integer multiplication.
const TRIGGER_RATIO_DEN = 64

// The minimum trigger constant was chosen empirically: given a sufficiently
// fast/scalable allocator with 48 Ps that could drive the trigger ratio
// to <0.05, this constant causes applications to retain the same peak
// RSS compared to not having this allocator.
const MIN_TRIGGER_RATIO_NUM = 45

// The maximum trigger constant is chosen somewhat arbitrarily, but the
// current constant has served us well over the years.
const MAX_TRIGGER_RATIO_NUM = 61

// GcControllerState.trigger returns the current point at which a GC should trigger along with
// the heap goal.
// The returned value may be compared against heapLive to determine whether
// the GC should trigger. Thus, the GC trigger condition should be (but may
// not be, in the case of small movements for efficiency) checked whenever
// the heap goal may change.
function (mutable c: &GcControllerState).trigger() -> (uint64, uint64) {
    let (goal, mutable min_trigger) = c.heap_goal_internal()
    if c.heap_marked >= goal {
        return (goal, goal)
    }
    if min_trigger < c.heap_marked {
        min_trigger = c.heap_marked
    }
    let trigger_lower_bound = (goal - c.heap_marked) / TRIGGER_RATIO_DEN * MIN_TRIGGER_RATIO_NUM + c.heap_marked
    if min_trigger < trigger_lower_bound {
        min_trigger = trigger_lower_bound
    }
    let mutable max_trigger = (goal - c.heap_marked) / TRIGGER_RATIO_DEN * MAX_TRIGGER_RATIO_NUM + c.heap_marked
    if goal > DEFAULT_HEAP_MINIMUM_inner and goal - DEFAULT_HEAP_MINIMUM_inner > max_trigger {
        max_trigger = goal - DEFAULT_HEAP_MINIMUM_inner
    }
    max_trigger = max(max_trigger, min_trigger)
    let mutable trigger: uint64 = 0
    let runway = c.runway.load()
    if runway > goal {
        trigger = min_trigger
    } else {
        trigger = goal - runway
    }
    trigger = max(trigger, min_trigger)
    trigger = min(trigger, max_trigger)
    if trigger > goal {
        print("trigger=", trigger, " heapGoal=", goal, "\n")
        print("minTrigger=", min_trigger, " maxTrigger=", max_trigger, "\n")
        throw("produced a trigger greater than the heap goal")
    }
    return (trigger, goal)
}

// GcControllerState.commit recomputes all pacing parameters needed to derive the
// trigger and the heap goal. Namely, the gcPercent-based heap goal,
// and the amount of runway we want to give the GC this cycle.
// This can be called any time. If GC is the in the middle of a
// concurrent phase, it will adjust the pacing of that phase.
// isSweepDone should be the result of calling isSweepDone(),
// unless we're testing or we know we're executing during a GC cycle.
// This depends on gcPercent, gcController.heapMarked, and
// gcController.heapLive. These must be up to date.
// Callers must call gcControllerState.revise after calling this
// function if the GC is enabled.
// mheap_.lock must be held or the world must be stopped.
function (mutable c: &GcControllerState).commit(is_sweep_done: boolean) {
    if not c.test {
        assert_world_stopped_or_lock_held(&mheap_.lock)
    }
    if is_sweep_done {
        c.sweep_dist_min_trigger.store(0)
    } else {
        c.sweep_dist_min_trigger.store(c.heap_live.load() + SWEEP_MIN_HEAP_DISTANCE)
    }
    let mutable gc_percent_heap_goal = ~(0 as uint64)
    {
        let gc_percent = c.gc_percent.load()
        if gc_percent >= 0 {
            gc_percent_heap_goal = c.heap_marked + (c.heap_marked + c.last_stack_scan.load() + c.globals_scan.load()) * (gc_percent as uint64) / 100
        }
    }
    if gc_percent_heap_goal < c.heap_minimum {
        gc_percent_heap_goal = c.heap_minimum
    }
    c.gc_percent_heap_goal.store(gc_percent_heap_goal)
    c.runway.store((c.cons_mark * (1 - GC_GOAL_UTILIZATION_inner) / GC_GOAL_UTILIZATION_inner * ((c.last_heap_scan + c.last_stack_scan.load() + c.globals_scan.load()) as float)) as uint64)
}

// GcControllerState.set_gc_percent updates gcPercent. commit must be called after.
// Returns the old value of gcPercent.
// The world must be stopped, or mheap_.lock must be held.
function (mutable c: &GcControllerState).set_gc_percent(mutable in: int32) -> int32 {
    if not c.test {
        assert_world_stopped_or_lock_held(&mheap_.lock)
    }
    let out = c.gc_percent.load()
    if in < 0 {
        in = -1
    }
    c.heap_minimum = DEFAULT_HEAP_MINIMUM_inner * (in as uint64) / 100
    c.gc_percent.store(in)
    return out
}

//x:linkname set_gc_percent runtime/debug.setGCPercent
function set_gc_percent(in: int32) -> int32 {
    let mutable out: int32 = 0
    systemstack(function() {
        lock_inner(&mheap_.lock)
        out = gc_controller.set_gc_percent(in)
        gc_controller_commit()
        unlock_inner(&mheap_.lock)
    })
    if in < 0 {
        gc_wait_on_mark(work.cycles.load())
    }
    return out
}

//x:linkname read_gogc runtime.readGOGC
function read_gogc() -> int32 {
    let p = gogetenv("GOGC")
    if p == "off" {
        return -1
    }
    {
        let (n, err) = strconv::parse_int(p, 10, 32)
        if err == nil {
            return n as int32
        }
    }
    return 100
}

// GcControllerState.set_memory_limit updates memoryLimit. commit must be called after
// Returns the old value of memoryLimit.
// The world must be stopped, or mheap_.lock must be held.
function (mutable c: &GcControllerState).set_memory_limit(in: int64) -> int64 {
    if not c.test {
        assert_world_stopped_or_lock_held(&mheap_.lock)
    }
    let out = c.memory_limit.load()
    if in >= 0 {
        c.memory_limit.store(in)
    }
    return out
}

//x:linkname set_memory_limit runtime/debug.setMemoryLimit
function set_memory_limit(in: int64) -> int64 {
    let mutable out: int64 = 0
    systemstack(function() {
        lock_inner(&mheap_.lock)
        out = gc_controller.set_memory_limit(in)
        if in < 0 or out == in {
            unlock_inner(&mheap_.lock)
            return
        }
        gc_controller_commit()
        unlock_inner(&mheap_.lock)
    })
    return out
}

//x:linkname read_gomemlimit runtime.readGOMEMLIMIT
function read_gomemlimit() -> int64 {
    let p = gogetenv("GOMEMLIMIT")
    if p == "" or p == "off" {
        return math::MAX_INT64
    }
    let (n, ok) = parse_byte_count_inner(p)
    if not ok {
        print("GOMEMLIMIT=", p, "\n")
        throw("malformed GOMEMLIMIT; see `go doc runtime/debug.SetMemoryLimit`")
    }
    return n
}

// GcControllerState.add_idle_mark_worker attempts to add a new idle mark worker.
// If this returns true, the caller must become an idle mark worker unless
// there's no background mark worker tasks in the pool. This case is
// harmless because there are already background mark workers running.
// If this returns false, the caller must NOT become an idle mark worker.
// nosplit because it may be called without a P.
//x:nosplit
function (mutable c: &GcControllerState).add_idle_mark_worker() -> boolean {
    loop {
        let old = c.idle_mark_workers.load()
        let n = (old & ((~(0 as uint32)) as uint64)) as int32
        let max = (old >> 32) as int32
        if n >= max {
            return false
        }
        if n < 0 {
            print("n=", n, " max=", max, "\n")
            throw("negative idle mark workers")
        }
        let new = ((n + 1) as uint32 as uint64) | ((max as uint64) << 32)
        if c.idle_mark_workers.compare_and_swap(old, new) {
            return true
        }
    }
}

// GcControllerState.need_idle_mark_worker is a hint as to whether another idle mark worker is needed.
// The caller must still call addIdleMarkWorker to become one. This is mainly
// useful for a quick check before an expensive operation.
// nosplit because it may be called without a P.
//x:nosplit
function (mutable c: &GcControllerState).need_idle_mark_worker() -> boolean {
    let p = c.idle_mark_workers.load()
    let n = (p & ((~(0 as uint32)) as uint64)) as int32
    let max = (p >> 32) as int32
    return n < max
}

// GcControllerState.remove_idle_mark_worker must be called when a new idle mark worker stops executing.
function (mutable c: &GcControllerState).remove_idle_mark_worker() {
    loop {
        let old = c.idle_mark_workers.load()
        let n = (old & ((~(0 as uint32)) as uint64)) as int32
        let max = (old >> 32) as int32
        if n - 1 < 0 {
            print("n=", n, " max=", max, "\n")
            throw("negative idle mark workers")
        }
        let new = ((n - 1) as uint32 as uint64) | ((max as uint64) << 32)
        if c.idle_mark_workers.compare_and_swap(old, new) {
            return
        }
    }
}

// GcControllerState.set_max_idle_mark_workers sets the maximum number of idle mark workers allowed.
// This method is optimistic in that it does not wait for the number of
// idle mark workers to reduce to max before returning; it assumes the workers
// will deschedule themselves.
function (mutable c: &GcControllerState).set_max_idle_mark_workers(max: int32) {
    loop {
        let old = c.idle_mark_workers.load()
        let n = (old & ((~(0 as uint32)) as uint64)) as int32
        if n < 0 {
            print("n=", n, " max=", max, "\n")
            throw("negative idle mark workers")
        }
        let new = (n as uint32 as uint64) | ((max as uint64) << 32)
        if c.idle_mark_workers.compare_and_swap(old, new) {
            return
        }
    }
}

//x:linkname gc_controller_commit runtime.gcControllerCommit
// gc_controller_commit is gcController.commit, but passes arguments from live
// (non-test) data. It also updates any consumers of the GC pacing, such as
// sweep pacing and the background scavenger.
// Calls gcController.commit.
// The heap lock must be held, so this must be executed on the system stack.
//x:systemstack
function gc_controller_commit() {
    assert_world_stopped_or_lock_held(&mheap_.lock)
    gc_controller.commit(is_sweep_done())
    if gcphase != G_COFF {
        gc_controller.revise()
    }
    let trace = trace_acquire()
    if trace.ok() {
        trace.heap_goal()
        trace_release(trace)
    }
    let (trigger, heap_goal) = gc_controller.trigger()
    gc_pace_sweeper(trigger)
    gc_pace_scavenger(gc_controller.memory_limit.load(), heap_goal, gc_controller.last_heap_goal)
}
