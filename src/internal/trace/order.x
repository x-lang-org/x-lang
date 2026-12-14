// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/trace/order.go
module trace

import fmt
import slices
import strings
import internal.trace.tracev2
import internal.trace.version

// Ordering emulates Go scheduler state for both validation and
// for putting events in the right order.
// The interface to ordering consists of two methods: Advance
// and Next. Advance is called to try and advance an event and
// add completed events to the ordering. Next is used to pick
// off events in the ordering.
struct Ordering {
    trace_ver: version::Version,
    g_states: {GoID: &GState},
    p_states: {ProcID: &PState},
    m_states: {ThreadID: &MState},
    active_tasks: {TaskID: TaskState},
    gc_seq: uint64,
    gc_state: GcState,
    initial_gen: uint64,
    queue: Queue<Event>,
}

// Ordering.advance checks if it's valid to proceed with ev which came from thread m.
// It assumes the gen value passed to it is monotonically increasing across calls.
// If any error is returned, then the trace is broken and trace parsing must cease.
// If it's not valid to advance with ev, but no error was encountered, the caller
// should attempt to advance with other candidate events from other threads. If the
// caller runs out of candidates, the trace is invalid.
// If this returns true, Next is guaranteed to return a complete event. However,
// multiple events may be added to the ordering, so the caller should (but is not
// required to) continue to call Next until it is exhausted.
export function (mutable o: &Ordering).advance(ev: &BaseEvent, evt: &EvTable, m: ThreadID, gen: uint64) -> (boolean, Error) {
    if o.initial_gen == 0 {
        o.initial_gen = gen
    }
    let mutable cur_ctx = SchedCtx {}
    let mutable new_ctx = SchedCtx {}
    cur_ctx.m = m
    new_ctx.m = m
    let mutable ms: &MState = nil
    if m == NO_THREAD {
        cur_ctx.p = NO_PROC
        cur_ctx.g = NO_GOROUTINE
        new_ctx = cur_ctx
    } else {
        let mutable ok: boolean = false
        (ms, ok) = o.m_states[m]
        if not ok {
            ms = &MState { g: NO_GOROUTINE, p: NO_PROC }
            o.m_states[m] = ms
        }
        cur_ctx.p = ms.p
        cur_ctx.g = ms.g
        new_ctx = cur_ctx
    }
    let f = ordering_dispatch[ev.typ]
    if f == nil {
        return (false, fmt::errorf("bad event type found while ordering: %v", ev.typ))
    }
    let mutable ok: boolean = false
    let mutable err: Error = nil
    (new_ctx, ok, err) = f(o, ev, evt, m, gen, cur_ctx)
    if err == nil and ok and ms != nil {
        ms.p = new_ctx.p
        ms.g = new_ctx.g
    }
    return (ok, err)
}

function (o: &Ordering).ev_name(typ: tracev2::EventType) -> string {
    return o.trace_ver.event_name(typ)
}

type OrderingHandleFunc = (&Ordering, &BaseEvent, &EvTable, ThreadID, uint64, SchedCtx) -> (SchedCtx, boolean, Error)

let ordering_dispatch: [OrderingHandleFunc; 256] = [
    nil, nil, nil, nil, nil, nil, nil, nil, nil, &Ordering::advance_annotation,
    &Ordering::advance_proc_start, &Ordering::advance_proc_stop, &Ordering::advance_proc_steal,
    &Ordering::advance_proc_status, &Ordering::advance_go_create,
    &Ordering::advance_go_create_syscall, &Ordering::advance_go_start,
    &Ordering::advance_go_stop_exec, &Ordering::advance_go_destroy_syscall,
    &Ordering::advance_go_stop_exec, &Ordering::advance_go_stop_exec,
    &Ordering::advance_go_unblock, &Ordering::advance_go_syscall_begin,
    &Ordering::advance_go_syscall_end, &Ordering::advance_go_syscall_end_blocked,
    &Ordering::advance_go_status, &Ordering::advance_go_range_begin,
    &Ordering::advance_go_range_end, &Ordering::advance_gc_active, &Ordering::advance_gc_begin,
    &Ordering::advance_gc_end, &Ordering::advance_gc_sweep_active,
    &Ordering::advance_gc_sweep_begin, &Ordering::advance_gc_sweep_end,
    &Ordering::advance_go_range_active, &Ordering::advance_go_range_begin,
    &Ordering::advance_go_range_end, &Ordering::advance_heap_metric,
    &Ordering::advance_heap_metric, &Ordering::advance_annotation,
    &Ordering::advance_user_task_begin, &Ordering::advance_user_task_end,
    &Ordering::advance_user_region_begin, &Ordering::advance_user_region_end,
    &Ordering::advance_annotation, &Ordering::advance_go_switch, &Ordering::advance_go_switch,
    &Ordering::advance_go_create, &Ordering::advance_go_status, nil, nil, nil, nil, nil, nil,
    nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil,
    nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil,
    nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil,
    nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil,
    nil, &Ordering::advance_alloc_free, &Ordering::advance_alloc_free,
    &Ordering::advance_alloc_free, &Ordering::advance_alloc_free,
    &Ordering::advance_alloc_free, &Ordering::advance_alloc_free,
    &Ordering::advance_alloc_free, &Ordering::advance_alloc_free,
    &Ordering::advance_alloc_free, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil,
    nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil,
    nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil,
    nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil,
    nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil,
    nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil,
    nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
]

function (mutable o: &Ordering).advance_proc_status(mutable ev: &BaseEvent, evt: &EvTable, m: ThreadID, gen: uint64, mutable cur_ctx: SchedCtx) -> (SchedCtx, boolean, Error) {
    let pid = ev.args[0] as ProcID
    let status = ev.args[1] as tracev2::ProcStatus
    if status as integer >= tracev2_proc_status2_proc_state.length() {
        return (cur_ctx, false, fmt::errorf("invalid status for proc %d: %d", pid, status))
    }
    let mutable old_state = tracev2_proc_status2_proc_state[status]
    {
        let (mutable s, ok) = o.p_states[pid]
        if ok {
            if status == tracev2::PROC_SYSCALL_ABANDONED and s.status == tracev2::PROC_SYSCALL {
                old_state = PROC_RUNNING
                ev.args[1] = tracev2::PROC_SYSCALL as uint64
            } else if status == tracev2::PROC_SYSCALL_ABANDONED and s.status == tracev2::PROC_SYSCALL_ABANDONED {
                old_state = PROC_IDLE
                ev.args[1] = tracev2::PROC_SYSCALL_ABANDONED as uint64
            } else if s.status != status {
                return (cur_ctx, false, fmt::errorf("inconsistent status for proc %d: old %v vs. new %v", pid, s.status, status))
            }
            s.seq = make_seq(gen, 0)
        } else {
            o.p_states[pid] = &PState { id: pid, status: status, seq: make_seq(gen, 0) }
            if gen == o.initial_gen {
                old_state = PROC_UNDETERMINED
            } else {
                old_state = PROC_NOT_EXIST
            }
        }
    }
    ev.extra(version::GO122)[0] = old_state as uint64
    let mutable new_ctx = cur_ctx
    if status == tracev2::PROC_RUNNING or status == tracev2::PROC_SYSCALL {
        new_ctx.p = pid
    }
    if status == tracev2::PROC_SYSCALL_ABANDONED and old_state == PROC_RUNNING {
        let mutable found = false
        for (mid, ms) in o.m_states {
            if ms.p == pid {
                cur_ctx.m = mid
                cur_ctx.p = pid
                cur_ctx.g = ms.g
                found = true
            }
        }
        if not found {
            return (cur_ctx, false, fmt::errorf("failed to find sched context for proc %d that's about to be stolen", pid))
        }
    }
    o.queue.push(Event { table: evt, ctx: cur_ctx, base: *ev })
    return (new_ctx, true, nil)
}

function (mutable o: &Ordering).advance_proc_start(ev: &BaseEvent, evt: &EvTable, m: ThreadID, gen: uint64, cur_ctx: SchedCtx) -> (SchedCtx, boolean, Error) {
    let pid = ev.args[0] as ProcID
    let seq = make_seq(gen, ev.args[1])
    let (mutable state, ok) = o.p_states[pid]
    if not ok or state.status != tracev2::PROC_IDLE or not seq.succeeds(state.seq) or cur_ctx.p != NO_PROC {
        return (cur_ctx, false, nil)
    }
    let reqs = SchedReqs { m: MUST_HAVE, p: MUST_NOT_HAVE, g: MAY_HAVE }
    {
        let err = validate_ctx(cur_ctx, reqs)
        if err != nil {
            return (cur_ctx, false, err)
        }
    }
    state.status = tracev2::PROC_RUNNING
    state.seq = seq
    let mutable new_ctx = cur_ctx
    new_ctx.p = pid
    o.queue.push(Event { table: evt, ctx: cur_ctx, base: *ev })
    return (new_ctx, true, nil)
}

function (mutable o: &Ordering).advance_proc_stop(ev: &BaseEvent, evt: &EvTable, m: ThreadID, gen: uint64, cur_ctx: SchedCtx) -> (SchedCtx, boolean, Error) {
    let (mutable state, ok) = o.p_states[cur_ctx.p]
    if not ok {
        return (cur_ctx, false, fmt::errorf("event %s for proc (%v) that doesn't exist", o.ev_name(ev.typ), cur_ctx.p))
    }
    if state.status != tracev2::PROC_RUNNING and state.status != tracev2::PROC_SYSCALL {
        return (cur_ctx, false, fmt::errorf("%s event for proc that's not %s or %s", o.ev_name(ev.typ), tracev2::PROC_RUNNING, tracev2::PROC_SYSCALL))
    }
    let reqs = SchedReqs { m: MUST_HAVE, p: MUST_HAVE, g: MAY_HAVE }
    {
        let err = validate_ctx(cur_ctx, reqs)
        if err != nil {
            return (cur_ctx, false, err)
        }
    }
    state.status = tracev2::PROC_IDLE
    let mutable new_ctx = cur_ctx
    new_ctx.p = NO_PROC
    o.queue.push(Event { table: evt, ctx: cur_ctx, base: *ev })
    return (new_ctx, true, nil)
}

function (mutable o: &Ordering).advance_proc_steal(mutable ev: &BaseEvent, evt: &EvTable, m: ThreadID, gen: uint64, cur_ctx: SchedCtx) -> (SchedCtx, boolean, Error) {
    let pid = ev.args[0] as ProcID
    let seq = make_seq(gen, ev.args[1])
    let (mutable state, mutable ok) = o.p_states[pid]
    if not ok or (state.status != tracev2::PROC_SYSCALL and state.status != tracev2::PROC_SYSCALL_ABANDONED) or not seq.succeeds(state.seq) {
        return (cur_ctx, false, nil)
    }
    let reqs = SchedReqs { m: MUST_HAVE, p: MAY_HAVE, g: MAY_HAVE }
    {
        let err = validate_ctx(cur_ctx, reqs)
        if err != nil {
            return (cur_ctx, false, err)
        }
    }
    let old_status = state.status
    ev.extra(version::GO122)[0] = old_status as uint64
    state.status = tracev2::PROC_IDLE
    state.seq = seq
    if old_status == tracev2::PROC_SYSCALL_ABANDONED {
        o.queue.push(Event { table: evt, ctx: cur_ctx, base: *ev })
        return (cur_ctx, true, nil)
    }
    let mid = ev.args[2] as ThreadID
    let mutable new_ctx = cur_ctx
    if mid == cur_ctx.m {
        if cur_ctx.p != pid {
            return (cur_ctx, false, fmt::errorf("tried to self-steal proc %d (thread %d), but got proc %d instead", pid, mid, cur_ctx.p))
        }
        new_ctx.p = NO_PROC
        o.queue.push(Event { table: evt, ctx: cur_ctx, base: *ev })
        return (new_ctx, true, nil)
    }
    let mutable m_state: &MState = nil
    (m_state, ok) = o.m_states[mid]
    if not ok {
        return (cur_ctx, false, fmt::errorf("stole proc from non-existent thread %d", mid))
    }
    if m_state.p != pid {
        return (cur_ctx, false, fmt::errorf("tried to steal proc %d from thread %d, but got proc %d instead", pid, mid, m_state.p))
    }
    m_state.p = NO_PROC
    o.queue.push(Event { table: evt, ctx: cur_ctx, base: *ev })
    return (new_ctx, true, nil)
}

function (mutable o: &Ordering).advance_go_status(mutable ev: &BaseEvent, evt: &EvTable, m: ThreadID, gen: uint64, mutable cur_ctx: SchedCtx) -> (SchedCtx, boolean, Error) {
    let gid = ev.args[0] as GoID
    let mid = ev.args[1] as ThreadID
    let status = ev.args[2] as tracev2::GoStatus
    if status as integer >= tracev2_go_status2_go_state.length() {
        return (cur_ctx, false, fmt::errorf("invalid status for goroutine %d: %d", gid, status))
    }
    let mutable old_state = tracev2_go_status2_go_state[status]
    {
        let (mutable s, ok) = o.g_states[gid]
        if ok {
            if s.status != status {
                return (cur_ctx, false, fmt::errorf("inconsistent status for goroutine %d: old %v vs. new %v", gid, s.status, status))
            }
            s.seq = make_seq(gen, 0)
        } else if gen == o.initial_gen {
            o.g_states[gid] = &GState { id: gid, status: status, seq: make_seq(gen, 0) }
            old_state = GO_UNDETERMINED
        } else {
            return (cur_ctx, false, fmt::errorf("found goroutine status for new goroutine after the first generation: id=%v status=%v", gid, status))
        }
    }
    ev.args[2] = ((old_state as uint64) << 32) | (status as uint64)
    let mutable new_ctx = cur_ctx
    when status is {
        tracev2::GO_RUNNING => {
            new_ctx.g = gid
        }
        tracev2::GO_SYSCALL => {
            if mid == NO_THREAD {
                return (cur_ctx, false, fmt::errorf("found goroutine %d in syscall without a thread", gid))
            }
            if mid == cur_ctx.m {
                if gen != o.initial_gen and cur_ctx.g != gid {
                    return (cur_ctx, false, fmt::errorf("inconsistent thread for syscalling goroutine %d: thread has goroutine %d", gid, cur_ctx.g))
                }
                new_ctx.g = gid
                break
            }
            let (ms, ok) = o.m_states[mid]
            if ok {
                if ms.g != gid {
                    return (cur_ctx, false, fmt::errorf("inconsistent thread for syscalling goroutine %d: thread has goroutine %d", gid, ms.g))
                }
                cur_ctx.g = ms.g
            } else if not ok {
                o.m_states[mid] = &MState { g: gid, p: NO_PROC }
            }
            cur_ctx.m = mid
        }
    }
    o.queue.push(Event { table: evt, ctx: cur_ctx, base: *ev })
    return (new_ctx, true, nil)
}

function (mutable o: &Ordering).advance_go_create(ev: &BaseEvent, evt: &EvTable, m: ThreadID, gen: uint64, cur_ctx: SchedCtx) -> (SchedCtx, boolean, Error) {
    let reqs = SchedReqs { m: MUST_HAVE, p: MUST_HAVE, g: MAY_HAVE }
    {
        let err = validate_ctx(cur_ctx, reqs)
        if err != nil {
            return (cur_ctx, false, err)
        }
    }
    {
        let (state, ok) = o.g_states[cur_ctx.g]
        if ok and state.status != tracev2::GO_RUNNING {
            return (cur_ctx, false, fmt::errorf("%s event for goroutine that's not %s", o.ev_name(ev.typ), GO_RUNNING))
        }
    }
    let newgid = ev.args[0] as GoID
    {
        let (_, ok) = o.g_states[newgid]
        if ok {
            return (cur_ctx, false, fmt::errorf("tried to create goroutine (%v) that already exists", newgid))
        }
    }
    let mutable status = tracev2::GO_RUNNABLE
    if ev.typ == tracev2::EV_GO_CREATE_BLOCKED {
        status = tracev2::GO_WAITING
    }
    o.g_states[newgid] = &GState { id: newgid, status: status, seq: make_seq(gen, 0) }
    o.queue.push(Event { table: evt, ctx: cur_ctx, base: *ev })
    return (cur_ctx, true, nil)
}

function (mutable o: &Ordering).advance_go_stop_exec(ev: &BaseEvent, evt: &EvTable, m: ThreadID, gen: uint64, cur_ctx: SchedCtx) -> (SchedCtx, boolean, Error) {
    {
        let err = validate_ctx(cur_ctx, user_go_reqs)
        if err != nil {
            return (cur_ctx, false, err)
        }
    }
    let (mutable state, ok) = o.g_states[cur_ctx.g]
    if not ok {
        return (cur_ctx, false, fmt::errorf("event %s for goroutine (%v) that doesn't exist", o.ev_name(ev.typ), cur_ctx.g))
    }
    if state.status != tracev2::GO_RUNNING {
        return (cur_ctx, false, fmt::errorf("%s event for goroutine that's not %s", o.ev_name(ev.typ), GO_RUNNING))
    }
    let mutable new_ctx = cur_ctx
    when ev.typ is {
        tracev2::EV_GO_DESTROY => {
            o.g_states.remove(cur_ctx.g)
            new_ctx.g = NO_GOROUTINE
        }
        tracev2::EV_GO_STOP => {
            state.status = tracev2::GO_RUNNABLE
            new_ctx.g = NO_GOROUTINE
        }
        tracev2::EV_GO_BLOCK => {
            state.status = tracev2::GO_WAITING
            new_ctx.g = NO_GOROUTINE
        }
    }
    o.queue.push(Event { table: evt, ctx: cur_ctx, base: *ev })
    return (new_ctx, true, nil)
}

function (mutable o: &Ordering).advance_go_start(ev: &BaseEvent, evt: &EvTable, m: ThreadID, gen: uint64, cur_ctx: SchedCtx) -> (SchedCtx, boolean, Error) {
    let gid = ev.args[0] as GoID
    let seq = make_seq(gen, ev.args[1])
    let (mutable state, ok) = o.g_states[gid]
    if not ok or state.status != tracev2::GO_RUNNABLE or not seq.succeeds(state.seq) {
        return (cur_ctx, false, nil)
    }
    let reqs = SchedReqs { m: MUST_HAVE, p: MUST_HAVE, g: MUST_NOT_HAVE }
    {
        let err = validate_ctx(cur_ctx, reqs)
        if err != nil {
            return (cur_ctx, false, err)
        }
    }
    state.status = tracev2::GO_RUNNING
    state.seq = seq
    let mutable new_ctx = cur_ctx
    new_ctx.g = gid
    o.queue.push(Event { table: evt, ctx: cur_ctx, base: *ev })
    return (new_ctx, true, nil)
}

function (mutable o: &Ordering).advance_go_unblock(ev: &BaseEvent, evt: &EvTable, m: ThreadID, gen: uint64, cur_ctx: SchedCtx) -> (SchedCtx, boolean, Error) {
    let gid = ev.args[0] as GoID
    let seq = make_seq(gen, ev.args[1])
    let (mutable state, ok) = o.g_states[gid]
    if not ok or state.status != tracev2::GO_WAITING or not seq.succeeds(state.seq) {
        return (cur_ctx, false, nil)
    }
    state.status = tracev2::GO_RUNNABLE
    state.seq = seq
    o.queue.push(Event { table: evt, ctx: cur_ctx, base: *ev })
    return (cur_ctx, true, nil)
}

function (mutable o: &Ordering).advance_go_switch(ev: &BaseEvent, evt: &EvTable, m: ThreadID, gen: uint64, cur_ctx: SchedCtx) -> (SchedCtx, boolean, Error) {
    {
        let err = validate_ctx(cur_ctx, user_go_reqs)
        if err != nil {
            return (cur_ctx, false, err)
        }
    }
    let (mutable cur_g_state, mutable ok) = o.g_states[cur_ctx.g]
    if not ok {
        return (cur_ctx, false, fmt::errorf("event %s for goroutine (%v) that doesn't exist", o.ev_name(ev.typ), cur_ctx.g))
    }
    if cur_g_state.status != tracev2::GO_RUNNING {
        return (cur_ctx, false, fmt::errorf("%s event for goroutine that's not %s", o.ev_name(ev.typ), GO_RUNNING))
    }
    let nextg = ev.args[0] as GoID
    let seq = make_seq(gen, ev.args[1])
    let mutable next_g_state: &GState = nil
    (next_g_state, ok) = o.g_states[nextg]
    if not ok or next_g_state.status != tracev2::GO_WAITING or not seq.succeeds(next_g_state.seq) {
        return (cur_ctx, false, nil)
    }
    o.queue.push(Event { table: evt, ctx: cur_ctx, base: *ev })
    when ev.typ is {
        tracev2::EV_GO_SWITCH => {
            cur_g_state.status = tracev2::GO_WAITING
            o.queue.push(make_event_inner(evt, cur_ctx, tracev2::EV_GO_BLOCK, ev.time, 0, 0))
        }
        tracev2::EV_GO_SWITCH_DESTROY => {
            o.g_states.remove(cur_ctx.g)
            o.queue.push(make_event_inner(evt, cur_ctx, tracev2::EV_GO_DESTROY, ev.time))
        }
    }
    next_g_state.status = tracev2::GO_RUNNING
    next_g_state.seq = seq
    let mutable new_ctx = cur_ctx
    new_ctx.g = nextg
    let mutable start_ctx = cur_ctx
    start_ctx.g = NO_GOROUTINE
    o.queue.push(make_event_inner(evt, start_ctx, tracev2::EV_GO_START, ev.time, nextg as uint64, ev.args[1]))
    return (new_ctx, true, nil)
}

function (mutable o: &Ordering).advance_go_syscall_begin(ev: &BaseEvent, evt: &EvTable, m: ThreadID, gen: uint64, cur_ctx: SchedCtx) -> (SchedCtx, boolean, Error) {
    {
        let err = validate_ctx(cur_ctx, user_go_reqs)
        if err != nil {
            return (cur_ctx, false, err)
        }
    }
    let (mutable state, mutable ok) = o.g_states[cur_ctx.g]
    if not ok {
        return (cur_ctx, false, fmt::errorf("event %s for goroutine (%v) that doesn't exist", o.ev_name(ev.typ), cur_ctx.g))
    }
    if state.status != tracev2::GO_RUNNING {
        return (cur_ctx, false, fmt::errorf("%s event for goroutine that's not %s", o.ev_name(ev.typ), GO_RUNNING))
    }
    state.status = tracev2::GO_SYSCALL
    let mutable p_state: &PState = nil
    (p_state, ok) = o.p_states[cur_ctx.p]
    if not ok {
        return (cur_ctx, false, fmt::errorf("uninitialized proc %d found during %s", cur_ctx.p, o.ev_name(ev.typ)))
    }
    p_state.status = tracev2::PROC_SYSCALL
    let p_seq = make_seq(gen, ev.args[0])
    if not p_seq.succeeds(p_state.seq) {
        return (cur_ctx, false, fmt::errorf("failed to advance %s: can't make sequence: %s -> %s", o.ev_name(ev.typ), p_state.seq, p_seq))
    }
    p_state.seq = p_seq
    o.queue.push(Event { table: evt, ctx: cur_ctx, base: *ev })
    return (cur_ctx, true, nil)
}

function (mutable o: &Ordering).advance_go_syscall_end(ev: &BaseEvent, evt: &EvTable, m: ThreadID, gen: uint64, cur_ctx: SchedCtx) -> (SchedCtx, boolean, Error) {
    {
        let err = validate_ctx(cur_ctx, user_go_reqs)
        if err != nil {
            return (cur_ctx, false, err)
        }
    }
    let (mutable state, mutable ok) = o.g_states[cur_ctx.g]
    if not ok {
        return (cur_ctx, false, fmt::errorf("event %s for goroutine (%v) that doesn't exist", o.ev_name(ev.typ), cur_ctx.g))
    }
    if state.status != tracev2::GO_SYSCALL {
        return (cur_ctx, false, fmt::errorf("%s event for goroutine that's not %s", o.ev_name(ev.typ), GO_RUNNING))
    }
    state.status = tracev2::GO_RUNNING
    let mutable p_state: &PState = nil
    (p_state, ok) = o.p_states[cur_ctx.p]
    if not ok {
        return (cur_ctx, false, fmt::errorf("uninitialized proc %d found during %s", cur_ctx.p, o.ev_name(ev.typ)))
    }
    if p_state.status != tracev2::PROC_SYSCALL {
        return (cur_ctx, false, fmt::errorf("expected proc %d in state %v, but got %v instead", cur_ctx.p, tracev2::PROC_SYSCALL, p_state.status))
    }
    p_state.status = tracev2::PROC_RUNNING
    o.queue.push(Event { table: evt, ctx: cur_ctx, base: *ev })
    return (cur_ctx, true, nil)
}

function (mutable o: &Ordering).advance_go_syscall_end_blocked(ev: &BaseEvent, evt: &EvTable, m: ThreadID, gen: uint64, cur_ctx: SchedCtx) -> (SchedCtx, boolean, Error) {
    if cur_ctx.p != NO_PROC {
        let (p_state, ok) = o.p_states[cur_ctx.p]
        if not ok {
            return (cur_ctx, false, fmt::errorf("uninitialized proc %d found during %s", cur_ctx.p, o.ev_name(ev.typ)))
        }
        if p_state.status == tracev2::PROC_SYSCALL {
            return (cur_ctx, false, nil)
        }
    }
    {
        let err = validate_ctx(cur_ctx, SchedReqs { m: MUST_HAVE, p: MAY_HAVE, g: MUST_HAVE })
        if err != nil {
            return (cur_ctx, false, err)
        }
    }
    let (mutable state, ok) = o.g_states[cur_ctx.g]
    if not ok {
        return (cur_ctx, false, fmt::errorf("event %s for goroutine (%v) that doesn't exist", o.ev_name(ev.typ), cur_ctx.g))
    }
    if state.status != tracev2::GO_SYSCALL {
        return (cur_ctx, false, fmt::errorf("%s event for goroutine that's not %s", o.ev_name(ev.typ), GO_RUNNING))
    }
    let mutable new_ctx = cur_ctx
    new_ctx.g = NO_GOROUTINE
    state.status = tracev2::GO_RUNNABLE
    o.queue.push(Event { table: evt, ctx: cur_ctx, base: *ev })
    return (new_ctx, true, nil)
}

function (mutable o: &Ordering).advance_go_create_syscall(ev: &BaseEvent, evt: &EvTable, m: ThreadID, gen: uint64, cur_ctx: SchedCtx) -> (SchedCtx, boolean, Error) {
    {
        let err = validate_ctx(cur_ctx, SchedReqs { m: MUST_HAVE, p: MAY_HAVE, g: MUST_NOT_HAVE })
        if err != nil {
            return (cur_ctx, false, err)
        }
    }
    let newgid = ev.args[0] as GoID
    {
        let (_, ok) = o.g_states[newgid]
        if ok {
            return (cur_ctx, false, fmt::errorf("tried to create goroutine (%v) in syscall that already exists", newgid))
        }
    }
    o.g_states[newgid] = &GState { id: newgid, status: tracev2::GO_SYSCALL, seq: make_seq(gen, 0) }
    let mutable new_ctx = cur_ctx
    new_ctx.g = newgid
    o.queue.push(Event { table: evt, ctx: cur_ctx, base: *ev })
    return (new_ctx, true, nil)
}

function (mutable o: &Ordering).advance_go_destroy_syscall(ev: &BaseEvent, evt: &EvTable, m: ThreadID, gen: uint64, cur_ctx: SchedCtx) -> (SchedCtx, boolean, Error) {
    {
        let err = validate_ctx(cur_ctx, SchedReqs { m: MUST_HAVE, p: MAY_HAVE, g: MUST_HAVE })
        if err != nil {
            return (cur_ctx, false, err)
        }
    }
    let (state, ok) = o.g_states[cur_ctx.g]
    if not ok {
        return (cur_ctx, false, fmt::errorf("event %s for goroutine (%v) that doesn't exist", o.ev_name(ev.typ), cur_ctx.g))
    }
    if state.status != tracev2::GO_SYSCALL {
        return (cur_ctx, false, fmt::errorf("%s event for goroutine that's not %v", o.ev_name(ev.typ), GO_SYSCALL))
    }
    o.g_states.remove(cur_ctx.g)
    let mutable new_ctx = cur_ctx
    new_ctx.g = NO_GOROUTINE
    if cur_ctx.p != NO_PROC {
        let (mutable p_state, ok) = o.p_states[cur_ctx.p]
        if not ok {
            return (cur_ctx, false, fmt::errorf("found invalid proc %d during %s", cur_ctx.p, o.ev_name(ev.typ)))
        }
        if p_state.status != tracev2::PROC_SYSCALL {
            return (cur_ctx, false, fmt::errorf("proc %d in unexpected state %s during %s", cur_ctx.p, p_state.status, o.ev_name(ev.typ)))
        }
        p_state.status = tracev2::PROC_SYSCALL_ABANDONED
        new_ctx.p = NO_PROC
        let mutable extra = make_event_inner(evt, cur_ctx, tracev2::EV_PROC_STEAL, ev.time, cur_ctx.p as uint64)
        extra.base.extra(version::GO122)[0] = tracev2::PROC_SYSCALL as uint64
        o.queue.push(extra)
    }
    o.queue.push(Event { table: evt, ctx: cur_ctx, base: *ev })
    return (new_ctx, true, nil)
}

function (mutable o: &Ordering).advance_user_task_begin(mutable ev: &BaseEvent, mutable evt: &EvTable, m: ThreadID, gen: uint64, cur_ctx: SchedCtx) -> (SchedCtx, boolean, Error) {
    let id = ev.args[0] as TaskID
    {
        let (_, ok) = o.active_tasks[id]
        if ok {
            return (cur_ctx, false, fmt::errorf("task ID conflict: %d", id))
        }
    }
    let mutable parent_id = ev.args[1] as TaskID
    if parent_id == BACKGROUND_TASK {
        parent_id = NO_TASK
        ev.args[1] = NO_TASK as uint64
    }
    let name_id = ev.args[2] as StringID
    let (name, ok) = evt.strings.get(name_id)
    if not ok {
        return (cur_ctx, false, fmt::errorf("invalid string ID %v for %v event", name_id, ev.typ))
    }
    o.active_tasks[id] = TaskState { name: name, parent_id: parent_id }
    {
        let err = validate_ctx(cur_ctx, user_go_reqs)
        if err != nil {
            return (cur_ctx, false, err)
        }
    }
    o.queue.push(Event { table: evt, ctx: cur_ctx, base: *ev })
    return (cur_ctx, true, nil)
}

function (mutable o: &Ordering).advance_user_task_end(mutable ev: &BaseEvent, mutable evt: &EvTable, m: ThreadID, gen: uint64, cur_ctx: SchedCtx) -> (SchedCtx, boolean, Error) {
    let id = ev.args[0] as TaskID
    {
        let (ts, ok) = o.active_tasks[id]
        if ok {
            ev.extra(version::GO122)[0] = ts.parent_id as uint64
            ev.extra(version::GO122)[1] = evt.add_extra_string(ts.name) as uint64
            o.active_tasks.remove(id)
        } else {
            ev.extra(version::GO122)[0] = NO_TASK as uint64
            ev.extra(version::GO122)[1] = evt.add_extra_string("") as uint64
        }
    }
    {
        let err = validate_ctx(cur_ctx, user_go_reqs)
        if err != nil {
            return (cur_ctx, false, err)
        }
    }
    o.queue.push(Event { table: evt, ctx: cur_ctx, base: *ev })
    return (cur_ctx, true, nil)
}

function (mutable o: &Ordering).advance_user_region_begin(ev: &BaseEvent, mutable evt: &EvTable, m: ThreadID, gen: uint64, cur_ctx: SchedCtx) -> (SchedCtx, boolean, Error) {
    {
        let err = validate_ctx(cur_ctx, user_go_reqs)
        if err != nil {
            return (cur_ctx, false, err)
        }
    }
    let tid = ev.args[0] as TaskID
    let name_id = ev.args[1] as StringID
    let (name, mutable ok) = evt.strings.get(name_id)
    if not ok {
        return (cur_ctx, false, fmt::errorf("invalid string ID %v for %v event", name_id, ev.typ))
    }
    let mutable g_state: &GState = nil
    (g_state, ok) = o.g_states[cur_ctx.g]
    if not ok {
        return (cur_ctx, false, fmt::errorf("encountered EvUserRegionBegin without known state for current goroutine %d", cur_ctx.g))
    }
    {
        let err = g_state.begin_region(UserRegion { task_id: tid, name: name })
        if err != nil {
            return (cur_ctx, false, err)
        }
    }
    o.queue.push(Event { table: evt, ctx: cur_ctx, base: *ev })
    return (cur_ctx, true, nil)
}

function (mutable o: &Ordering).advance_user_region_end(ev: &BaseEvent, mutable evt: &EvTable, m: ThreadID, gen: uint64, cur_ctx: SchedCtx) -> (SchedCtx, boolean, Error) {
    {
        let err = validate_ctx(cur_ctx, user_go_reqs)
        if err != nil {
            return (cur_ctx, false, err)
        }
    }
    let tid = ev.args[0] as TaskID
    let name_id = ev.args[1] as StringID
    let (name, mutable ok) = evt.strings.get(name_id)
    if not ok {
        return (cur_ctx, false, fmt::errorf("invalid string ID %v for %v event", name_id, ev.typ))
    }
    let mutable g_state: &GState = nil
    (g_state, ok) = o.g_states[cur_ctx.g]
    if not ok {
        return (cur_ctx, false, fmt::errorf("encountered EvUserRegionEnd without known state for current goroutine %d", cur_ctx.g))
    }
    {
        let err = g_state.end_region(UserRegion { task_id: tid, name: name })
        if err != nil {
            return (cur_ctx, false, err)
        }
    }
    o.queue.push(Event { table: evt, ctx: cur_ctx, base: *ev })
    return (cur_ctx, true, nil)
}

// Handle the GC mark phase.
// We have sequence numbers for both start and end because they
// can happen on completely different threads. We want an explicit
// partial order edge between start and end here, otherwise we're
// relying entirely on timestamps to make sure we don't advance a
// GCEnd for a _different_ GC cycle if timestamps are wildly broken.
function (mutable o: &Ordering).advance_gc_active(ev: &BaseEvent, evt: &EvTable, m: ThreadID, gen: uint64, cur_ctx: SchedCtx) -> (SchedCtx, boolean, Error) {
    let seq = ev.args[0]
    if gen == o.initial_gen {
        if o.gc_state != GC_UNDETERMINED {
            return (cur_ctx, false, fmt::errorf("GCActive in the first generation isn't first GC event"))
        }
        o.gc_seq = seq
        o.gc_state = GC_RUNNING
        o.queue.push(Event { table: evt, ctx: cur_ctx, base: *ev })
        return (cur_ctx, true, nil)
    }
    if seq != o.gc_seq + 1 {
        return (cur_ctx, false, nil)
    }
    if o.gc_state != GC_RUNNING {
        return (cur_ctx, false, fmt::errorf("encountered GCActive while GC was not in progress"))
    }
    o.gc_seq = seq
    {
        let err = validate_ctx(cur_ctx, user_go_reqs)
        if err != nil {
            return (cur_ctx, false, err)
        }
    }
    o.queue.push(Event { table: evt, ctx: cur_ctx, base: *ev })
    return (cur_ctx, true, nil)
}

function (mutable o: &Ordering).advance_gc_begin(ev: &BaseEvent, evt: &EvTable, m: ThreadID, gen: uint64, cur_ctx: SchedCtx) -> (SchedCtx, boolean, Error) {
    let seq = ev.args[0]
    if o.gc_state == GC_UNDETERMINED {
        o.gc_seq = seq
        o.gc_state = GC_RUNNING
        o.queue.push(Event { table: evt, ctx: cur_ctx, base: *ev })
        return (cur_ctx, true, nil)
    }
    if seq != o.gc_seq + 1 {
        return (cur_ctx, false, nil)
    }
    if o.gc_state == GC_RUNNING {
        return (cur_ctx, false, fmt::errorf("encountered GCBegin while GC was already in progress"))
    }
    o.gc_seq = seq
    o.gc_state = GC_RUNNING
    {
        let err = validate_ctx(cur_ctx, user_go_reqs)
        if err != nil {
            return (cur_ctx, false, err)
        }
    }
    o.queue.push(Event { table: evt, ctx: cur_ctx, base: *ev })
    return (cur_ctx, true, nil)
}

function (mutable o: &Ordering).advance_gc_end(ev: &BaseEvent, evt: &EvTable, m: ThreadID, gen: uint64, cur_ctx: SchedCtx) -> (SchedCtx, boolean, Error) {
    let seq = ev.args[0]
    if seq != o.gc_seq + 1 {
        return (cur_ctx, false, nil)
    }
    if o.gc_state == GC_NOT_RUNNING {
        return (cur_ctx, false, fmt::errorf("encountered GCEnd when GC was not in progress"))
    }
    if o.gc_state == GC_UNDETERMINED {
        return (cur_ctx, false, fmt::errorf("encountered GCEnd when GC was in an undetermined state"))
    }
    o.gc_seq = seq
    o.gc_state = GC_NOT_RUNNING
    {
        let err = validate_ctx(cur_ctx, user_go_reqs)
        if err != nil {
            return (cur_ctx, false, err)
        }
    }
    o.queue.push(Event { table: evt, ctx: cur_ctx, base: *ev })
    return (cur_ctx, true, nil)
}

function (mutable o: &Ordering).advance_annotation(ev: &BaseEvent, evt: &EvTable, m: ThreadID, gen: uint64, cur_ctx: SchedCtx) -> (SchedCtx, boolean, Error) {
    {
        let err = validate_ctx(cur_ctx, user_go_reqs)
        if err != nil {
            return (cur_ctx, false, err)
        }
    }
    o.queue.push(Event { table: evt, ctx: cur_ctx, base: *ev })
    return (cur_ctx, true, nil)
}

function (mutable o: &Ordering).advance_heap_metric(ev: &BaseEvent, evt: &EvTable, m: ThreadID, gen: uint64, cur_ctx: SchedCtx) -> (SchedCtx, boolean, Error) {
    {
        let err = validate_ctx(cur_ctx, SchedReqs { m: MUST_HAVE, p: MUST_HAVE, g: MAY_HAVE })
        if err != nil {
            return (cur_ctx, false, err)
        }
    }
    o.queue.push(Event { table: evt, ctx: cur_ctx, base: *ev })
    return (cur_ctx, true, nil)
}

function (mutable o: &Ordering).advance_gc_sweep_begin(ev: &BaseEvent, evt: &EvTable, m: ThreadID, gen: uint64, cur_ctx: SchedCtx) -> (SchedCtx, boolean, Error) {
    {
        let err = validate_ctx(cur_ctx, SchedReqs { m: MUST_HAVE, p: MUST_HAVE, g: MAY_HAVE })
        if err != nil {
            return (cur_ctx, false, err)
        }
    }
    {
        let err = o.p_states[cur_ctx.p].range_state.begin_range(make_range_type(ev.typ, 0))
        if err != nil {
            return (cur_ctx, false, err)
        }
    }
    o.queue.push(Event { table: evt, ctx: cur_ctx, base: *ev })
    return (cur_ctx, true, nil)
}

function (mutable o: &Ordering).advance_gc_sweep_active(ev: &BaseEvent, evt: &EvTable, m: ThreadID, gen: uint64, cur_ctx: SchedCtx) -> (SchedCtx, boolean, Error) {
    let pid = ev.args[0] as ProcID
    let (mutable p_state, ok) = o.p_states[pid]
    if not ok {
        return (cur_ctx, false, fmt::errorf("encountered GCSweepActive for unknown proc %d", pid))
    }
    {
        let err = p_state.range_state.active_range(make_range_type(ev.typ, 0), gen == o.initial_gen)
        if err != nil {
            return (cur_ctx, false, err)
        }
    }
    o.queue.push(Event { table: evt, ctx: cur_ctx, base: *ev })
    return (cur_ctx, true, nil)
}

function (mutable o: &Ordering).advance_gc_sweep_end(ev: &BaseEvent, evt: &EvTable, m: ThreadID, gen: uint64, cur_ctx: SchedCtx) -> (SchedCtx, boolean, Error) {
    {
        let err = validate_ctx(cur_ctx, SchedReqs { m: MUST_HAVE, p: MUST_HAVE, g: MAY_HAVE })
        if err != nil {
            return (cur_ctx, false, err)
        }
    }
    let (_, err) = o.p_states[cur_ctx.p].range_state.end_range(ev.typ)
    if err != nil {
        return (cur_ctx, false, err)
    }
    o.queue.push(Event { table: evt, ctx: cur_ctx, base: *ev })
    return (cur_ctx, true, nil)
}

function (mutable o: &Ordering).advance_go_range_begin(ev: &BaseEvent, evt: &EvTable, m: ThreadID, gen: uint64, cur_ctx: SchedCtx) -> (SchedCtx, boolean, Error) {
    {
        let err = validate_ctx(cur_ctx, user_go_reqs)
        if err != nil {
            return (cur_ctx, false, err)
        }
    }
    let mutable desc = 0 as StringID
    if ev.typ == tracev2::EV_STW_BEGIN {
        desc = ev.args[0] as StringID
    }
    let (mutable g_state, ok) = o.g_states[cur_ctx.g]
    if not ok {
        return (cur_ctx, false, fmt::errorf("encountered event of type %d without known state for current goroutine %d", ev.typ, cur_ctx.g))
    }
    {
        let err = g_state.range_state.begin_range(make_range_type(ev.typ, desc))
        if err != nil {
            return (cur_ctx, false, err)
        }
    }
    o.queue.push(Event { table: evt, ctx: cur_ctx, base: *ev })
    return (cur_ctx, true, nil)
}

function (mutable o: &Ordering).advance_go_range_active(ev: &BaseEvent, evt: &EvTable, m: ThreadID, gen: uint64, cur_ctx: SchedCtx) -> (SchedCtx, boolean, Error) {
    let gid = ev.args[0] as GoID
    let (mutable g_state, ok) = o.g_states[gid]
    if not ok {
        return (cur_ctx, false, fmt::errorf("uninitialized goroutine %d found during %s", gid, o.ev_name(ev.typ)))
    }
    {
        let err = g_state.range_state.active_range(make_range_type(ev.typ, 0), gen == o.initial_gen)
        if err != nil {
            return (cur_ctx, false, err)
        }
    }
    o.queue.push(Event { table: evt, ctx: cur_ctx, base: *ev })
    return (cur_ctx, true, nil)
}

function (mutable o: &Ordering).advance_go_range_end(mutable ev: &BaseEvent, evt: &EvTable, m: ThreadID, gen: uint64, cur_ctx: SchedCtx) -> (SchedCtx, boolean, Error) {
    {
        let err = validate_ctx(cur_ctx, user_go_reqs)
        if err != nil {
            return (cur_ctx, false, err)
        }
    }
    let (mutable g_state, ok) = o.g_states[cur_ctx.g]
    if not ok {
        return (cur_ctx, false, fmt::errorf("encountered event of type %d without known state for current goroutine %d", ev.typ, cur_ctx.g))
    }
    let (desc, err) = g_state.range_state.end_range(ev.typ)
    if err != nil {
        return (cur_ctx, false, err)
    }
    if ev.typ == tracev2::EV_STW_END {
        ev.args[0] = desc as uint64
    }
    o.queue.push(Event { table: evt, ctx: cur_ctx, base: *ev })
    return (cur_ctx, true, nil)
}

function (mutable o: &Ordering).advance_alloc_free(ev: &BaseEvent, evt: &EvTable, m: ThreadID, gen: uint64, cur_ctx: SchedCtx) -> (SchedCtx, boolean, Error) {
    {
        let err = validate_ctx(cur_ctx, SchedReqs { m: MUST_HAVE, p: MAY_HAVE, g: MAY_HAVE })
        if err != nil {
            return (cur_ctx, false, err)
        }
    }
    o.queue.push(Event { table: evt, ctx: cur_ctx, base: *ev })
    return (cur_ctx, true, nil)
}

// Ordering.next returns the next event in the ordering.
export function (mutable o: &Ordering).next() -> (Event, boolean) {
    return o.queue.pop()
}

// SchedCtx represents the scheduling resources associated with an event.
struct SchedCtx {
    export g: GoID,
    export p: ProcID,
    export m: ThreadID,
}

// validate_ctx ensures that ctx conforms to some reqs, returning an error if
// it doesn't.
function validate_ctx(ctx: SchedCtx, reqs: SchedReqs) -> Error {
    if reqs.m == MUST_HAVE and ctx.m == NO_THREAD {
        return fmt::errorf("expected a thread but didn't have one")
    } else if reqs.m == MUST_NOT_HAVE and ctx.m != NO_THREAD {
        return fmt::errorf("expected no thread but had one")
    }
    if reqs.p == MUST_HAVE and ctx.p == NO_PROC {
        return fmt::errorf("expected a proc but didn't have one")
    } else if reqs.p == MUST_NOT_HAVE and ctx.p != NO_PROC {
        return fmt::errorf("expected no proc but had one")
    }
    if reqs.g == MUST_HAVE and ctx.g == NO_GOROUTINE {
        return fmt::errorf("expected a goroutine but didn't have one")
    } else if reqs.g == MUST_NOT_HAVE and ctx.g != NO_GOROUTINE {
        return fmt::errorf("expected no goroutine but had one")
    }
    return nil
}

// GcState is a trinary variable for the current state of the GC.
// The third state besides "enabled" and "disabled" is "undetermined."
type GcState = uint8

const GC_UNDETERMINED: GcState = 0

const GC_NOT_RUNNING: GcState = 1

const GC_RUNNING: GcState = 2

// GcState.string returns a human-readable string for the GC state.
export function (s: GcState).string() -> string {
    when s is {
        GC_UNDETERMINED => {
            return "Undetermined"
        }
        GC_NOT_RUNNING => {
            return "NotRunning"
        }
        GC_RUNNING => {
            return "Running"
        }
    }
    return "Bad"
}

// UserRegion represents a unique user region when attached to some gState.
struct UserRegion {
    task_id: TaskID,
    name: string,
}

// RangeType is a way to classify special ranges of time.
// These typically correspond 1:1 with "Begin" events, but
// they may have an optional subtype that describes the range
// in more detail.
struct RangeType {
    typ: tracev2::EventType,
    desc: StringID,
}

// make_range_type constructs a new rangeType.
function make_range_type(mutable typ: tracev2::EventType, desc: StringID) -> RangeType {
    {
        let styp = tracev2::specs()[typ].start_ev
        if styp != tracev2::EV_NONE {
            typ = styp
        }
    }
    return RangeType { typ: typ, desc: desc }
}

// GState is the state of a task at a point in the trace.
struct GState {
    id: GoID,
    status: tracev2::GoStatus,
    seq: SeqCounter,
    regions: [UserRegion],
    range_state: RangeState,
}

function (self_recv: &GState).active_range(typ: RangeType, is_initial_gen: boolean) -> Error {
    return self_recv.range_state.active_range(typ, is_initial_gen)
}

function (self_recv: &GState).begin_range(typ: RangeType) -> Error {
    return self_recv.range_state.begin_range(typ)
}

function (self_recv: &GState).end_range(typ: tracev2::EventType) -> (StringID, Error) {
    return self_recv.range_state.end_range(typ)
}

function (self_recv: &GState).has_range(typ: RangeType) -> boolean {
    return self_recv.range_state.has_range(typ)
}

// GState.begin_region starts a user region on the task.
function (mutable s: &GState).begin_region(r: UserRegion) -> Error {
    s.regions = s.regions.appending(r)
    return nil
}

// GState.end_region ends a user region on the task.
function (mutable s: &GState).end_region(r: UserRegion) -> Error {
    if s.regions.length() == 0 {
        return nil
    }
    {
        let next = s.regions[s.regions.length() - 1]
        if next != r {
            return fmt::errorf("misuse of region in goroutine %v: region end %v when the inner-most active region start event is %v", s.id, r, next)
        }
    }
    s.regions = s.regions[..<s.regions.length() - 1]
    return nil
}

// PState is the state of a proc at a point in the trace.
struct PState {
    id: ProcID,
    status: tracev2::ProcStatus,
    seq: SeqCounter,
    range_state: RangeState,
}

function (self_recv: &PState).active_range(typ: RangeType, is_initial_gen: boolean) -> Error {
    return self_recv.range_state.active_range(typ, is_initial_gen)
}

function (self_recv: &PState).begin_range(typ: RangeType) -> Error {
    return self_recv.range_state.begin_range(typ)
}

function (self_recv: &PState).end_range(typ: tracev2::EventType) -> (StringID, Error) {
    return self_recv.range_state.end_range(typ)
}

function (self_recv: &PState).has_range(typ: RangeType) -> boolean {
    return self_recv.range_state.has_range(typ)
}

// MState is the state of a thread at a point in the trace.
struct MState {
    g: GoID,
    p: ProcID,
}

// RangeState represents the state of special time ranges.
struct RangeState {
    in_flight: [RangeType],
}

// RangeState.begin_range begins a special range in time on the task.
// Returns an error if the range is already in progress.
function (mutable s: &RangeState).begin_range(typ: RangeType) -> Error {
    if s.has_range(typ) {
        return fmt::errorf("discovered event already in-flight for when starting event %v", tracev2::specs()[typ.typ].name)
    }
    s.in_flight = s.in_flight.appending(typ)
    return nil
}

// RangeState.active_range marks special range in time on the task as active in the
// initial generation, or confirms that it is indeed active in later generations.
function (mutable s: &RangeState).active_range(typ: RangeType, is_initial_gen: boolean) -> Error {
    if is_initial_gen {
        if s.has_range(typ) {
            return fmt::errorf("found named active range already in first gen: %v", typ)
        }
        s.in_flight = s.in_flight.appending(typ)
    } else if not s.has_range(typ) {
        return fmt::errorf("resource is missing active range: %v %v", tracev2::specs()[typ.typ].name, s.in_flight)
    }
    return nil
}

// RangeState.has_range returns true if a special time range on the task as in progress.
function (s: &RangeState).has_range(typ: RangeType) -> boolean {
    return slices::contains(s.in_flight, typ)
}

// RangeState.end_range ends a special range in time on the task.
// This must line up with the start event type  of the range the task is currently in.
function (mutable s: &RangeState).end_range(typ: tracev2::EventType) -> (StringID, Error) {
    let st = tracev2::specs()[typ].start_ev
    let mutable idx = -1
    for (i, r) in s.in_flight {
        if r.typ == st {
            idx = i
            break
        }
    }
    if idx < 0 {
        return (0, fmt::errorf("tried to end event %v, but not in-flight", tracev2::specs()[st].name))
    }
    let desc = s.in_flight[idx].desc
    (s.in_flight[idx], s.in_flight[s.in_flight.length() - 1]) = (s.in_flight[s.in_flight.length() - 1], s.in_flight[idx])
    s.in_flight = s.in_flight[..<s.in_flight.length() - 1]
    return (desc, nil)
}

// SeqCounter represents a global sequence counter for a resource.
struct SeqCounter {
    gen: uint64,
    seq: uint64,
}

// make_seq creates a new seqCounter.
function make_seq(gen: uint64, seq: uint64) -> SeqCounter {
    return SeqCounter { gen: gen, seq: seq }
}

// SeqCounter.succeeds returns true if a is the immediate successor of b.
function (a: SeqCounter).succeeds(b: SeqCounter) -> boolean {
    return a.gen == b.gen and a.seq == b.seq + 1
}

// SeqCounter.string returns a debug string representation of the seqCounter.
export function (c: SeqCounter).string() -> string {
    return fmt::sprintf("%d (gen=%d)", c.seq, c.gen)
}

function dump_ordering(order: &Ordering) -> string {
    let mutable sb = strings::Builder {}
    for (id, state) in order.g_states {
        fmt::fprintf(&sb, "G %d [status=%s seq=%s]\n", id, state.status, state.seq)
    }
    fmt::fprintln(&sb)
    for (id, state) in order.p_states {
        fmt::fprintf(&sb, "P %d [status=%s seq=%s]\n", id, state.status, state.seq)
    }
    fmt::fprintln(&sb)
    for (id, state) in order.m_states {
        fmt::fprintf(&sb, "M %d [g=%d p=%d]\n", id, state.g, state.p)
    }
    fmt::fprintln(&sb)
    fmt::fprintf(&sb, "GC %d %s\n", order.gc_seq, order.gc_state)
    return sb.string()
}

// TaskState represents an active task.
struct TaskState {
    name: string,
    parent_id: TaskID,
}

// Queue implements a growable ring buffer with a queue API.
struct Queue<T> {
    start: integer,
    end: integer,
    buf: [T],
}

// Queue.push adds a new event to the back of the queue.
function (mutable q: &Queue<T>).push(value: T) {
    if q.end - q.start == q.buf.length() {
        q.grow()
    }
    q.buf[q.end % q.buf.length()] = value
    q.end += 1
}

// Queue.grow increases the size of the queue.
function (mutable q: &Queue<T>).grow() {
    if q.buf.length() == 0 {
        q.buf = ([T])::with_length(2)
        return
    }
    let new_buf = ([T])::with_length(q.buf.length() * 2)
    let pivot = q.start % q.buf.length()
    let first = q.buf[pivot..]
    let last = q.buf[..<pivot]
    new_buf[..<first.length()].copy_from(first)
    new_buf[first.length()..].copy_from(last)
    q.start = 0
    q.end = q.buf.length()
    q.buf = new_buf
}

// Queue.pop removes an event from the front of the queue. If the
// queue is empty, it returns an EventBad event.
function (mutable q: &Queue<T>).pop() -> (T, boolean) {
    if q.end - q.start == 0 {
        return (*(&T::zero()), false)
    }
    let mutable elem = &q.buf[q.start % q.buf.length()]
    let value = *elem
    *elem = *(&T::zero())
    q.start += 1
    return (value, true)
}

// make_event_inner creates an Event from the provided information.
// It's just a convenience function; it's always OK to construct
// an Event manually if this isn't quite the right way to express
// the contents of the event.
function make_event_inner(table: &EvTable, ctx: SchedCtx, typ: tracev2::EventType, time: Time, args: [uint64]...) -> Event {
    let ev = Event { table: table, ctx: ctx, base: BaseEvent { typ: typ, time: time } }
    ev.base.args[..].copy_from(args)
    return ev
}

// SchedReqs is a set of constraints on what the scheduling
// context must look like.
struct SchedReqs {
    export m: Constraint,
    export p: Constraint,
    export g: Constraint,
}

// Constraint represents a various presence requirements.
type Constraint = uint8

const MUST_NOT_HAVE: Constraint = 0

const MAY_HAVE: Constraint = 1

const MUST_HAVE: Constraint = 2

// user_go_reqs is a common requirement among events that are running
// or are close to running user code.
let user_go_reqs = SchedReqs { m: MUST_HAVE, p: MUST_HAVE, g: MUST_HAVE }
