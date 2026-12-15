// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Runtime -> tracer API.

// X 0.0.2 — src/runtime/traceruntime.x
module runtime

import internal.runtime.atomic
import internal.trace.tracev2
import unsafe as _

// GTraceState is per-G state for the tracer.
struct GTraceState {
    trace_sched_resource_state: TraceSchedResourceState,
}

function (self_recv: &GTraceState).acquire_status(gen: uintptr) -> boolean {
    return self_recv.trace_sched_resource_state.acquire_status(gen)
}

function (self_recv: &GTraceState).next_seq(gen: uintptr) -> TraceArg {
    return self_recv.trace_sched_resource_state.next_seq(gen)
}

function (self_recv: &GTraceState).ready_next_gen(gen: uintptr) {
    self_recv.trace_sched_resource_state.ready_next_gen(gen)
}

function (self_recv: &GTraceState).set_status_traced(gen: uintptr) {
    self_recv.trace_sched_resource_state.set_status_traced(gen)
}

function (self_recv: &GTraceState).status_was_traced(gen: uintptr) -> boolean {
    return self_recv.trace_sched_resource_state.status_was_traced(gen)
}

// GTraceState.reset resets the gTraceState for a new task.
function (mutable s: &GTraceState).reset() {
    s.trace_sched_resource_state.seq = ([uint64; 2])::zero()
}

// MTraceState is per-M state for the tracer.
struct MTraceState {
    writing: atomic::Bool,
    buf: [[&TraceBuf; tracev2::NUM_EXPERIMENTS]; 2],
    link: &M_inner,
    reentered: uint32,
    entry_gen: uintptr,
    oldthrowsplit: boolean,
}

// PTraceState is per-P state for the tracer.
struct PTraceState {
    trace_sched_resource_state: TraceSchedResourceState,
    m_syscall_id: int64,
    may_sweep: boolean,
    in_sweep: boolean,
    swept: uintptr,
    reclaimed: uintptr,
}

function (self_recv: &PTraceState).acquire_status(gen: uintptr) -> boolean {
    return self_recv.trace_sched_resource_state.acquire_status(gen)
}

function (self_recv: &PTraceState).next_seq(gen: uintptr) -> TraceArg {
    return self_recv.trace_sched_resource_state.next_seq(gen)
}

function (self_recv: &PTraceState).ready_next_gen(gen: uintptr) {
    self_recv.trace_sched_resource_state.ready_next_gen(gen)
}

function (self_recv: &PTraceState).set_status_traced(gen: uintptr) {
    self_recv.trace_sched_resource_state.set_status_traced(gen)
}

function (self_recv: &PTraceState).status_was_traced(gen: uintptr) -> boolean {
    return self_recv.trace_sched_resource_state.status_was_traced(gen)
}

//x:linkname trace_lock_init runtime.traceLockInit
// trace_lock_init initializes global trace locks.
function trace_lock_init() {
    lock_init(&trace.string_tab[0].lock, LOCK_RANK_TRACE_STRINGS)
    lock_init(&trace.string_tab[0].tab.mem.lock, LOCK_RANK_TRACE_STRINGS)
    lock_init(&trace.string_tab[1].lock, LOCK_RANK_TRACE_STRINGS)
    lock_init(&trace.string_tab[1].tab.mem.lock, LOCK_RANK_TRACE_STRINGS)
    lock_init(&trace.stack_tab[0].tab.mem.lock, LOCK_RANK_TRACE_STACK_TAB)
    lock_init(&trace.stack_tab[1].tab.mem.lock, LOCK_RANK_TRACE_STACK_TAB)
    lock_init(&trace.type_tab[0].tab.mem.lock, LOCK_RANK_TRACE_TYPE_TAB)
    lock_init(&trace.type_tab[1].tab.mem.lock, LOCK_RANK_TRACE_TYPE_TAB)
    lock_init(&trace.lock, LOCK_RANK_TRACE)
}

//x:linkname lock_rank_may_trace_flush runtime.lockRankMayTraceFlush
// lock_rank_may_trace_flush records the lock ranking effects of a
// potential call to traceFlush.
// nosplit because traceAcquire is nosplit.
//x:nosplit
function lock_rank_may_trace_flush() {
    lock_with_rank_may_acquire(&trace.lock, get_lock_rank(&trace.lock))
}

// TraceBlockReason is an enumeration of reasons a task might block.
// This is the interface the rest of the runtime uses to tell the
// tracer why a task blocked. The tracer then propagates this information
// into the trace however it sees fit.
// Note that traceBlockReasons should not be compared, since reasons that are
// distinct by name may *not* be distinct by value.
type TraceBlockReason = uint8

const TRACE_BLOCK_GENERIC: TraceBlockReason = 0

const TRACE_BLOCK_FOREVER: TraceBlockReason = 1

const TRACE_BLOCK_NET: TraceBlockReason = 2

const TRACE_BLOCK_SELECT: TraceBlockReason = 3

const TRACE_BLOCK_COND_WAIT: TraceBlockReason = 4

const TRACE_BLOCK_SYNC: TraceBlockReason = 5

const TRACE_BLOCK_CHAN_SEND: TraceBlockReason = 6

const TRACE_BLOCK_CHAN_RECV: TraceBlockReason = 7

const TRACE_BLOCK_GC_MARK_ASSIST: TraceBlockReason = 8

const TRACE_BLOCK_GC_SWEEP: TraceBlockReason = 9

const TRACE_BLOCK_SYSTEM_GOROUTINE: TraceBlockReason = 10

const TRACE_BLOCK_PREEMPTED: TraceBlockReason = 11

const TRACE_BLOCK_DEBUG_CALL: TraceBlockReason = 12

const TRACE_BLOCK_UNTIL_GC_ENDS: TraceBlockReason = 13

const TRACE_BLOCK_SLEEP: TraceBlockReason = 14

const TRACE_BLOCK_GC_WEAK_TO_STRONG_WAIT: TraceBlockReason = 15

const TRACE_BLOCK_SYNCTEST: TraceBlockReason = 16

//x:linkname trace_block_reason_strings runtime.traceBlockReasonStrings
let trace_block_reason_strings = ([string; 17]) { "unspecified", "forever", "network", "select", "sync.(*Cond).Wait", "sync", "chan send", "chan receive", "GC mark assist wait for work", "GC background sweeper wait", "system goroutine wait", "preempted", "wait for debug call", "wait until GC ends", "sleep", "GC weak to strong wait", "synctest" }

// TraceGoStopReason is an enumeration of reasons a task might yield.
// Note that traceGoStopReasons should not be compared, since reasons that are
// distinct by name may *not* be distinct by value.
type TraceGoStopReason = uint8

const TRACE_GO_STOP_GENERIC: TraceGoStopReason = 0

const TRACE_GO_STOP_GO_SCHED: TraceGoStopReason = 1

const TRACE_GO_STOP_PREEMPTED: TraceGoStopReason = 2

//x:linkname trace_go_stop_reason_strings runtime.traceGoStopReasonStrings
let trace_go_stop_reason_strings = ([string; 3]) { "unspecified", "runtime.Gosched", "preempted" }

//x:linkname trace_enabled runtime.traceEnabled
// trace_enabled returns true if the trace is currently enabled.
//x:nosplit
function trace_enabled() -> boolean {
    return trace.enabled
}

//x:linkname trace_alloc_free_enabled runtime.traceAllocFreeEnabled
// trace_alloc_free_enabled returns true if the trace is currently enabled
// and alloc/free events are also enabled.
//x:nosplit
function trace_alloc_free_enabled() -> boolean {
    return trace.enabled_with_alloc_free
}

//x:linkname trace_shutting_down runtime.traceShuttingDown
// trace_shutting_down returns true if the trace is currently shutting down.
function trace_shutting_down() -> boolean {
    return trace.shutdown.load()
}

// TraceLocker represents an M writing trace events. While a traceLocker value
// is valid, the tracer observes all operations on the G/M/P or trace events being
// written as happening atomically.
struct TraceLocker {
    mp: &M_inner,
    gen: uintptr,
}

// DEBUG_TRACE_REENTRANCY checks if the trace is reentrant.
// This is optional because throwing in a function makes it instantly
// not inlineable, and we want traceAcquire to be inlineable for
// low overhead when the trace is disabled.
const DEBUG_TRACE_REENTRANCY = false

//x:linkname trace_acquire runtime.traceAcquire
// trace_acquire prepares this M for writing one or more trace events.
// nosplit because it's called on the syscall path when stack movement is forbidden.
//x:nosplit
function trace_acquire() -> TraceLocker {
    if not trace_enabled() {
        return TraceLocker {}
    }
    return trace_acquire_enabled()
}

//x:linkname trace_acquire_enabled runtime.traceAcquireEnabled
// trace_acquire_enabled is the traceEnabled path for traceAcquire. It's explicitly
// broken out to make traceAcquire inlineable to keep the overhead of the tracer
// when it's disabled low.
// nosplit because it's called by traceAcquire, which is nosplit.
//x:nosplit
function trace_acquire_enabled() -> TraceLocker {
    lock_rank_may_trace_flush()
    let mutable mp = acquirem_inner()
    if mp.trace.writing.load() {
        mp.trace.reentered += 1
        return TraceLocker { mp: mp, gen: mp.trace.entry_gen }
    }
    mp.trace.writing.store(true)
    let gen = trace.gen.load()
    if gen == 0 {
        mp.trace.writing.store(false)
        releasem_inner(mp)
        return TraceLocker {}
    }
    mp.trace.entry_gen = gen
    return TraceLocker { mp: mp, gen: gen }
}

// TraceLocker.ok returns true if the traceLocker is valid (i.e. tracing is enabled).
// nosplit because it's called on the syscall path when stack movement is forbidden.
//x:nosplit
function (tl: TraceLocker).ok() -> boolean {
    return tl.gen != 0
}

//x:linkname trace_release runtime.traceRelease
// trace_release indicates that this M is done writing trace events.
// nosplit because it's called on the syscall path when stack movement is forbidden.
//x:nosplit
function trace_release(mutable tl: TraceLocker) {
    if tl.mp.trace.reentered > 0 {
        tl.mp.trace.reentered -= 1
    } else {
        tl.mp.trace.writing.store(false)
    }
    releasem_inner(tl.mp)
}

//x:linkname trace_exiting_syscall runtime.traceExitingSyscall
// trace_exiting_syscall marks a task as exiting the syscall slow path.
// Must be paired with a traceExitedSyscall call.
function trace_exiting_syscall() {
    trace.exiting_syscall.add(1)
}

//x:linkname trace_exited_syscall runtime.traceExitedSyscall
// trace_exited_syscall marks a task as having exited the syscall slow path.
function trace_exited_syscall() {
    trace.exiting_syscall.add(-1)
}

// TraceLocker.gomaxprocs emits a ProcsChange event.
export function (tl: TraceLocker).gomaxprocs(procs: int32) {
    tl.event_writer(tracev2::GO_RUNNING, tracev2::PROC_RUNNING).event(tracev2::EV_PROCS_CHANGE, procs as TraceArg, tl.stack(1))
}

// TraceLocker.proc_start traces a ProcStart event.
// Must be called with a valid P.
export function (tl: TraceLocker).proc_start() {
    let mutable pp = tl.mp.p.ptr()
    tl.event_writer(tracev2::GO_SYSCALL, tracev2::PROC_IDLE).event(tracev2::EV_PROC_START, pp.id as TraceArg, pp.trace.trace_sched_resource_state.next_seq(tl.gen))
}

// TraceLocker.proc_stop traces a ProcStop event.
export function (tl: TraceLocker).proc_stop(pp: &P) {
    tl.event_writer(tracev2::GO_SYSCALL, tracev2::PROC_RUNNING).event(tracev2::EV_PROC_STOP)
}

// TraceLocker.gc_active traces a GCActive event.
// Must be emitted by an actively running task on an active P. This restriction can be changed
// easily and only depends on where it's currently called.
export function (tl: TraceLocker).gc_active() {
    tl.event_writer(tracev2::GO_RUNNING, tracev2::PROC_RUNNING).event(tracev2::EV_GC_ACTIVE, trace.seq_gc as TraceArg)
    trace.seq_gc += 1
}

// TraceLocker.gc_start traces a GCBegin event.
// Must be emitted by an actively running task on an active P. This restriction can be changed
// easily and only depends on where it's currently called.
export function (tl: TraceLocker).gc_start() {
    tl.event_writer(tracev2::GO_RUNNING, tracev2::PROC_RUNNING).event(tracev2::EV_GC_BEGIN, trace.seq_gc as TraceArg, tl.stack(3))
    trace.seq_gc += 1
}

// TraceLocker.gc_done traces a GCEnd event.
// Must be emitted by an actively running task on an active P. This restriction can be changed
// easily and only depends on where it's currently called.
export function (tl: TraceLocker).gc_done() {
    tl.event_writer(tracev2::GO_RUNNING, tracev2::PROC_RUNNING).event(tracev2::EV_GC_END, trace.seq_gc as TraceArg)
    trace.seq_gc += 1
}

// TraceLocker.stw_start traces a STWBegin event.
export function (tl: TraceLocker).stw_start(reason: StwReason) {
    tl.event_writer(tracev2::GO_RUNNING, tracev2::PROC_RUNNING).event(tracev2::EV_STW_BEGIN, tl.string(reason.string()), tl.stack(2))
}

// TraceLocker.stw_done traces a STWEnd event.
export function (tl: TraceLocker).stw_done() {
    tl.event_writer(tracev2::GO_RUNNING, tracev2::PROC_RUNNING).event(tracev2::EV_STW_END)
}

// TraceLocker.gc_sweep_start prepares to trace a sweep loop. This does not
// emit any events until traceGCSweepSpan is called.
// GCSweepStart must be paired with traceGCSweepDone and there
// must be no preemption points between these two calls.
// Must be called with a valid P.
export function (tl: TraceLocker).gc_sweep_start() {
    let mutable pp = tl.mp.p.ptr()
    if pp.trace.may_sweep {
        throw("double traceGCSweepStart")
    }
    (pp.trace.may_sweep, pp.trace.swept, pp.trace.reclaimed) = (true, 0, 0)
}

// TraceLocker.gc_sweep_span traces the sweep of a single span. If this is
// the first span swept since traceGCSweepStart was called, this
// will emit a GCSweepBegin event.
// This may be called outside a traceGCSweepStart/traceGCSweepDone
// pair; however, it will not emit any trace events in this case.
// Must be called with a valid P.
export function (tl: TraceLocker).gc_sweep_span(bytes_swept: uintptr) {
    let mutable pp = tl.mp.p.ptr()
    if pp.trace.may_sweep {
        if pp.trace.swept == 0 {
            tl.event_writer(tracev2::GO_RUNNING, tracev2::PROC_RUNNING).event(tracev2::EV_GC_SWEEP_BEGIN, tl.stack(1))
            pp.trace.in_sweep = true
        }
        pp.trace.swept += bytes_swept
    }
}

// TraceLocker.gc_sweep_done finishes tracing a sweep loop. If any memory was
// swept (i.e. traceGCSweepSpan emitted an event) then this will emit
// a GCSweepEnd event.
// Must be called with a valid P.
export function (tl: TraceLocker).gc_sweep_done() {
    let mutable pp = tl.mp.p.ptr()
    if not pp.trace.may_sweep {
        throw("missing traceGCSweepStart")
    }
    if pp.trace.in_sweep {
        tl.event_writer(tracev2::GO_RUNNING, tracev2::PROC_RUNNING).event(tracev2::EV_GC_SWEEP_END, pp.trace.swept as TraceArg, pp.trace.reclaimed as TraceArg)
        pp.trace.in_sweep = false
    }
    pp.trace.may_sweep = false
}

// TraceLocker.gc_mark_assist_start emits a MarkAssistBegin event.
export function (tl: TraceLocker).gc_mark_assist_start() {
    tl.event_writer(tracev2::GO_RUNNING, tracev2::PROC_RUNNING).event(tracev2::EV_GC_MARK_ASSIST_BEGIN, tl.stack(1))
}

// TraceLocker.gc_mark_assist_done emits a MarkAssistEnd event.
export function (tl: TraceLocker).gc_mark_assist_done() {
    tl.event_writer(tracev2::GO_RUNNING, tracev2::PROC_RUNNING).event(tracev2::EV_GC_MARK_ASSIST_END)
}

// TraceLocker.go_create emits a GoCreate event.
export function (tl: TraceLocker).go_create(mutable newg: &G_inner, pc: uintptr, blocked: boolean) {
    newg.trace.trace_sched_resource_state.set_status_traced(tl.gen)
    let mutable ev = tracev2::EV_GO_CREATE
    if blocked {
        ev = tracev2::EV_GO_CREATE_BLOCKED
    }
    tl.event_writer(tracev2::GO_RUNNING, tracev2::PROC_RUNNING).event(ev, newg.goid as TraceArg, tl.start_pc(pc), tl.stack(2))
}

// TraceLocker.go_start emits a GoStart event.
// Must be called with a valid P.
export function (tl: TraceLocker).go_start() {
    let mutable gp = getg_inner().m.curg
    let pp = gp.m.p
    let w = tl.event_writer(tracev2::GO_RUNNABLE, tracev2::PROC_RUNNING)
    w.event(tracev2::EV_GO_START, gp.goid as TraceArg, gp.trace.trace_sched_resource_state.next_seq(tl.gen))
    if pp.ptr().gc_mark_worker_mode != GC_MARK_WORKER_NOT_WORKER {
        w.event(tracev2::EV_GO_LABEL, trace.mark_worker_labels[tl.gen % 2][pp.ptr().gc_mark_worker_mode])
    }
}

// TraceLocker.go_end emits a GoDestroy event.
// TODO(mknyszek): Rename this to GoDestroy.
export function (tl: TraceLocker).go_end() {
    tl.event_writer(tracev2::GO_RUNNING, tracev2::PROC_RUNNING).event(tracev2::EV_GO_DESTROY)
}

// TraceLocker.go_sched emits a GoStop event with a GoSched reason.
export function (tl: TraceLocker).go_sched() {
    tl.go_stop(TRACE_GO_STOP_GO_SCHED)
}

// TraceLocker.go_preempt emits a GoStop event with a GoPreempted reason.
export function (tl: TraceLocker).go_preempt() {
    tl.go_stop(TRACE_GO_STOP_PREEMPTED)
}

// TraceLocker.go_stop emits a GoStop event with the provided reason.
export function (tl: TraceLocker).go_stop(reason: TraceGoStopReason) {
    tl.event_writer(tracev2::GO_RUNNING, tracev2::PROC_RUNNING).event(tracev2::EV_GO_STOP, trace.go_stop_reasons[tl.gen % 2][reason], tl.stack(0))
}

// TraceLocker.go_park emits a GoBlock event with the provided reason.
// TODO(mknyszek): Replace traceBlockReason with waitReason. It's silly
// that we have both, and waitReason is way more descriptive.
export function (tl: TraceLocker).go_park(reason: TraceBlockReason, skip: integer) {
    tl.event_writer(tracev2::GO_RUNNING, tracev2::PROC_RUNNING).event(tracev2::EV_GO_BLOCK, trace.go_block_reasons[tl.gen % 2][reason], tl.stack(skip))
}

// TraceLocker.go_unpark emits a GoUnblock event.
export function (tl: TraceLocker).go_unpark(mutable gp: &G_inner, skip: integer) {
    tl.emit_unblock_status(gp, tl.gen)
    tl.event_writer(tracev2::GO_RUNNING, tracev2::PROC_RUNNING).event(tracev2::EV_GO_UNBLOCK, gp.goid as TraceArg, gp.trace.trace_sched_resource_state.next_seq(tl.gen), tl.stack(skip))
}

// TraceLocker.go_switch emits a GoSwitch event. If destroy is true, the calling task
// is simultaneously being destroyed.
export function (tl: TraceLocker).go_switch(mutable nextg: &G_inner, destroy: boolean) {
    tl.emit_unblock_status(nextg, tl.gen)
    let w = tl.event_writer(tracev2::GO_RUNNING, tracev2::PROC_RUNNING)
    let mutable ev = tracev2::EV_GO_SWITCH
    if destroy {
        ev = tracev2::EV_GO_SWITCH_DESTROY
    }
    w.event(ev, nextg.goid as TraceArg, nextg.trace.trace_sched_resource_state.next_seq(tl.gen))
}

// TraceLocker.emit_unblock_status emits a GoStatus GoWaiting event for a task about to be
// unblocked to the trace writer.
function (tl: TraceLocker).emit_unblock_status(mutable gp: &G_inner, gen: uintptr) {
    if not gp.trace.trace_sched_resource_state.status_was_traced(gen) and gp.trace.trace_sched_resource_state.acquire_status(gen) {
        tl.writer().write_go_status(gp.goid, -1, tracev2::GO_WAITING, gp.in_mark_assist, 0).end()
    }
}

// TraceLocker.go_sys_call emits a GoSyscallBegin event.
// Must be called with a valid P.
export function (tl: TraceLocker).go_sys_call() {
    let mutable pp = tl.mp.p.ptr()
    pp.trace.m_syscall_id = tl.mp.procid as int64
    tl.event_writer(tracev2::GO_RUNNING, tracev2::PROC_RUNNING).event(tracev2::EV_GO_SYSCALL_BEGIN, pp.trace.trace_sched_resource_state.next_seq(tl.gen), tl.stack(1))
}

// TraceLocker.go_sys_exit emits a GoSyscallEnd event, possibly along with a GoSyscallBlocked event
// if lostP is true.
// lostP must be true in all cases that a task loses its P during a syscall.
// This means it's not sufficient to check if it has no P. In particular, it needs to be
// true in the following cases:
// - The task lost its P, it ran some other code, and then got it back. It's now running with that P.
// - The task lost its P and was unable to reacquire it, and is now running without a P.
// - The task lost its P and acquired a different one, and is now running with that P.
export function (tl: TraceLocker).go_sys_exit(lost_p: boolean) {
    let mutable ev = tracev2::EV_GO_SYSCALL_END
    let mutable proc_status = tracev2::PROC_SYSCALL
    if lost_p {
        ev = tracev2::EV_GO_SYSCALL_END_BLOCKED
        proc_status = tracev2::PROC_RUNNING
    } else {
        tl.mp.p.ptr().trace.m_syscall_id = -1
    }
    tl.event_writer(tracev2::GO_SYSCALL, proc_status).event(ev)
}

// TraceLocker.proc_steal indicates that our current M stole a P from another M.
// The caller must have ownership of pp.
export function (tl: TraceLocker).proc_steal(mutable pp: &P) {
    let m_stolen_from = pp.trace.m_syscall_id
    pp.trace.m_syscall_id = -1
    if not pp.trace.trace_sched_resource_state.status_was_traced(tl.gen) and pp.trace.trace_sched_resource_state.acquire_status(tl.gen) {
        tl.writer().write_proc_status(pp.id as uint64, tracev2::PROC_SYSCALL_ABANDONED, pp.trace.in_sweep).end()
    }
    let mutable go_status = tracev2::GO_RUNNING
    let mutable proc_status = tracev2::PROC_RUNNING
    if tl.mp.curg != nil and tl.mp.curg.syscallsp != 0 {
        go_status = tracev2::GO_SYSCALL
        proc_status = tracev2::PROC_SYSCALL_ABANDONED
    }
    tl.event_writer(go_status, proc_status).event(tracev2::EV_PROC_STEAL, pp.id as TraceArg, pp.trace.trace_sched_resource_state.next_seq(tl.gen), m_stolen_from as TraceArg)
}

// TraceLocker.heap_alloc emits a HeapAlloc event.
export function (tl: TraceLocker).heap_alloc(live: uint64) {
    tl.event_writer(tracev2::GO_RUNNING, tracev2::PROC_RUNNING).event(tracev2::EV_HEAP_ALLOC, live as TraceArg)
}

// TraceLocker.heap_goal reads the current heap goal and emits a HeapGoal event.
export function (tl: TraceLocker).heap_goal() {
    let mutable heap_goal = gc_controller.heap_goal()
    if heap_goal == ~(0 as uint64) or gc_controller.gc_percent.load() < 0 {
        heap_goal = 0
    }
    tl.event_writer(tracev2::GO_RUNNING, tracev2::PROC_RUNNING).event(tracev2::EV_HEAP_GOAL, heap_goal as TraceArg)
}

// TraceLocker.go_create_syscall indicates that a task has transitioned from dead to GoSyscall.
// Unlike GoCreate, the caller must be running on gp.
// This occurs when C code calls into Go. On pthread platforms it occurs only when
// a C thread calls into Go code for the first time.
export function (tl: TraceLocker).go_create_syscall(mutable gp: &G_inner) {
    gp.trace.trace_sched_resource_state.set_status_traced(tl.gen)
    tl.raw_event_writer().event(tracev2::EV_GO_CREATE_SYSCALL, gp.goid as TraceArg)
}

// TraceLocker.go_destroy_syscall indicates that a task has transitioned from GoSyscall to dead.
// This occurs when Go code returns back to C. On pthread platforms it occurs only when
// the C thread is destroyed.
export function (tl: TraceLocker).go_destroy_syscall() {
    {
        let mutable gp = tl.mp.curg
        if gp != nil and not gp.trace.trace_sched_resource_state.status_was_traced(tl.gen) and gp.trace.trace_sched_resource_state.acquire_status(tl.gen) {
            tl.writer().write_go_status(gp.goid, tl.mp.procid as int64, tracev2::GO_SYSCALL, false, 0).end()
        }
    }
    tl.raw_event_writer().event(tracev2::EV_GO_DESTROY_SYSCALL)
}

// trace_user_task_create emits a UserTaskCreate event.
//x:linkname trace_user_task_create runtime/trace.userTaskCreate
function trace_user_task_create(id: uint64, parent_id: uint64, task_type: string) {
    let tl = trace_acquire()
    if not tl.ok() {
        return
    }
    tl.event_writer(tracev2::GO_RUNNING, tracev2::PROC_RUNNING).event(tracev2::EV_USER_TASK_BEGIN, id as TraceArg, parent_id as TraceArg, tl.string(task_type), tl.stack(3))
    trace_release(tl)
}

// trace_user_task_end emits a UserTaskEnd event.
//x:linkname trace_user_task_end runtime/trace.userTaskEnd
function trace_user_task_end(id: uint64) {
    let tl = trace_acquire()
    if not tl.ok() {
        return
    }
    tl.event_writer(tracev2::GO_RUNNING, tracev2::PROC_RUNNING).event(tracev2::EV_USER_TASK_END, id as TraceArg, tl.stack(2))
    trace_release(tl)
}

// trace_user_region emits a UserRegionBegin or UserRegionEnd event,
// depending on mode (0 == Begin, 1 == End).
// TODO(mknyszek): Just make this two functions.
//x:linkname trace_user_region runtime/trace.userRegion
function trace_user_region(id: uint64, mode: uint64, name: string) {
    let tl = trace_acquire()
    if not tl.ok() {
        return
    }
    let mutable ev: tracev2::EventType = 0
    when mode is {
        0 => {
            ev = tracev2::EV_USER_REGION_BEGIN
        }
        1 => {
            ev = tracev2::EV_USER_REGION_END
        }
        _ => {
            return
        }
    }
    tl.event_writer(tracev2::GO_RUNNING, tracev2::PROC_RUNNING).event(ev, id as TraceArg, tl.string(name), tl.stack(3))
    trace_release(tl)
}

// trace_user_log emits a UserRegionBegin or UserRegionEnd event.
//x:linkname trace_user_log runtime/trace.userLog
function trace_user_log(id: uint64, category: string, message: string) {
    let tl = trace_acquire()
    if not tl.ok() {
        return
    }
    tl.event_writer(tracev2::GO_RUNNING, tracev2::PROC_RUNNING).event(tracev2::EV_USER_LOG, id as TraceArg, tl.string(category), tl.unique_string(message), tl.stack(3))
    trace_release(tl)
}

//x:linkname trace_thread_destroy runtime.traceThreadDestroy
// trace_thread_destroy is called when a thread is removed from
// sched.freem.
// mp must not be able to emit trace events anymore.
// sched.lock must be held to synchronize with traceAdvance.
function trace_thread_destroy(mutable mp: &M_inner) {
    assert_lock_held(&sched.lock)
    if DEBUG_TRACE_REENTRANCY and mp.trace.writing.load() {
        throw("bad use of trace.writing")
    }
    mp.trace.writing.store(true)
    systemstack(function() {
        lock_inner(&trace.lock)
        for i in 0..<mp.trace.buf.length() {
            for (exp, buf) in mp.trace.buf[i] {
                if buf != nil {
                    trace_buf_flush(buf, i as uintptr)
                    mp.trace.buf[i][exp] = nil
                }
            }
        }
        unlock_inner(&trace.lock)
    })
    mp.trace.writing.store(false)
}
