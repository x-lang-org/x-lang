// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/internal/trace/summary.x
module trace

import cmp
import slices
import strings
import time

// Summary is the analysis result produced by the summarizer.
export struct Summary {
    export goroutines: {GoID: &GoroutineSummary},
    export tasks: {TaskID: &UserTaskSummary},
}

// GoroutineSummary contains statistics and execution details of a single task.
// (For v2 traces.)
export struct GoroutineSummary {
    export id: GoID,
    export name: string,
    export pc: uint64,
    export creation_time: Time,
    export start_time: Time,
    export end_time: Time,
    export regions: [&UserRegionSummary],
    export goroutine_exec_stats: GoroutineExecStats,
    goroutine_summary: &GoroutineSummary_inner,
}

export function (self_recv: GoroutineSummary).non_overlapping_stats() -> {string: time::Duration} {
    return self_recv.goroutine_exec_stats.non_overlapping_stats()
}

export function (self_recv: GoroutineSummary).unknown_time() -> time::Duration {
    return self_recv.goroutine_exec_stats.unknown_time()
}

function (self_recv: GoroutineSummary).clone() -> GoroutineExecStats {
    return self_recv.goroutine_exec_stats.clone()
}

function (self_recv: GoroutineSummary).sub(v: GoroutineExecStats) -> GoroutineExecStats {
    return self_recv.goroutine_exec_stats.sub(v)
}

// UserTaskSummary represents a task in the trace.
export struct UserTaskSummary {
    export id: TaskID,
    export name: string,
    export parent: &UserTaskSummary,
    export children: [&UserTaskSummary],
    export start: &Event,
    export end: &Event,
    export logs: [&Event],
    export regions: [&UserRegionSummary],
    export goroutines: {GoID: &GoroutineSummary},
}

// UserTaskSummary.complete returns true if we have complete information about the task
// from the trace: both a start and an end.
export function (s: &UserTaskSummary).complete() -> boolean {
    return s.start != nil and s.end != nil
}

// UserTaskSummary.descendents returns a slice consisting of itself (always the first task returned),
// and the transitive closure of all of its children.
export function (s: &UserTaskSummary).descendents() -> [&UserTaskSummary] {
    let mutable descendents: [&UserTaskSummary] = [s]
    for child in s.children {
        descendents = descendents.extend(child.descendents())
    }
    return descendents
}

// UserRegionSummary represents a region and task execution stats
// while the region was active. (For v2 traces.)
export struct UserRegionSummary {
    export task_id: TaskID,
    export name: string,
    export start: &Event,
    export end: &Event,
    export goroutine_exec_stats: GoroutineExecStats,
}

export function (self_recv: UserRegionSummary).non_overlapping_stats() -> {string: time::Duration} {
    return self_recv.goroutine_exec_stats.non_overlapping_stats()
}

export function (self_recv: UserRegionSummary).unknown_time() -> time::Duration {
    return self_recv.goroutine_exec_stats.unknown_time()
}

function (self_recv: UserRegionSummary).clone() -> GoroutineExecStats {
    return self_recv.goroutine_exec_stats.clone()
}

function (self_recv: UserRegionSummary).sub(v: GoroutineExecStats) -> GoroutineExecStats {
    return self_recv.goroutine_exec_stats.sub(v)
}

// GoroutineExecStats contains statistics about a task's execution
// during a period of time.
export struct GoroutineExecStats {
    export exec_time: time::Duration,
    export sched_wait_time: time::Duration,
    export block_time_by_reason: {string: time::Duration},
    export syscall_time: time::Duration,
    export syscall_block_time: time::Duration,
    export total_time: time::Duration,
    export range_time: {string: time::Duration},
}

export function (s: GoroutineExecStats).non_overlapping_stats() -> {string: time::Duration} {
    let mutable stats: {string: time::Duration} = {
        "Execution time": s.exec_time,
        "Sched wait time": s.sched_wait_time,
        "Syscall execution time": s.syscall_time,
        "Block time (syscall)": s.syscall_block_time,
        "Unknown time": s.unknown_time(),
    }
    for (reason, dt) in s.block_time_by_reason {
        stats["Block time (" + reason + ")"] += dt
    }
    return stats
}

// GoroutineExecStats.unknown_time returns whatever isn't accounted for in TotalTime.
export function (s: GoroutineExecStats).unknown_time() -> time::Duration {
    let mutable sum = s.exec_time + s.sched_wait_time + s.syscall_time + s.syscall_block_time
    for dt in s.block_time_by_reason.values() {
        sum += dt
    }
    if sum < s.total_time {
        return s.total_time - sum
    }
    return 0
}

// GoroutineExecStats.sub returns the stats v-s.
function (s: GoroutineExecStats).sub(v: GoroutineExecStats) -> GoroutineExecStats {
    let mutable r = GoroutineExecStats {}
    r = s.clone()
    r.exec_time -= v.exec_time
    r.sched_wait_time -= v.sched_wait_time
    for reason in s.block_time_by_reason.keys() {
        r.block_time_by_reason[reason] -= v.block_time_by_reason[reason]
    }
    r.syscall_time -= v.syscall_time
    r.syscall_block_time -= v.syscall_block_time
    r.total_time -= v.total_time
    for name in s.range_time.keys() {
        r.range_time[name] -= v.range_time[name]
    }
    return r
}

function (s: GoroutineExecStats).clone() -> GoroutineExecStats {
    let mutable r = GoroutineExecStats {}
    r = s
    r.block_time_by_reason = ({string: time::Duration})::new()
    for (reason, dt) in s.block_time_by_reason {
        r.block_time_by_reason[reason] = dt
    }
    r.range_time = ({string: time::Duration})::new()
    for (name, dt) in s.range_time {
        r.range_time[name] = dt
    }
    return r
}

// GoroutineSummary.snapshot_stat returns the snapshot of the task execution statistics.
// This is called as we process the ordered trace event stream. lastTs is used
// to process pending statistics if this is called before any task end event.
function (g: &GoroutineSummary).snapshot_stat(last_ts: Time) -> GoroutineExecStats {
    let mutable ret = GoroutineExecStats {}
    ret = g.goroutine_exec_stats.clone()
    if g.goroutine_summary == nil {
        return ret
    }
    if g.goroutine_exec_stats.total_time == 0 {
        ret.total_time = last_ts.sub(g.creation_time)
    }
    if g.goroutine_summary.last_start_time != 0 {
        ret.exec_time += last_ts.sub(g.goroutine_summary.last_start_time)
    }
    if g.goroutine_summary.last_runnable_time != 0 {
        ret.sched_wait_time += last_ts.sub(g.goroutine_summary.last_runnable_time)
    }
    if g.goroutine_summary.last_block_time != 0 {
        ret.block_time_by_reason[g.goroutine_summary.last_block_reason] += last_ts.sub(g.goroutine_summary.last_block_time)
    }
    if g.goroutine_summary.last_syscall_time != 0 {
        ret.syscall_time += last_ts.sub(g.goroutine_summary.last_syscall_time)
    }
    if g.goroutine_summary.last_syscall_block_time != 0 {
        ret.sched_wait_time += last_ts.sub(g.goroutine_summary.last_syscall_block_time)
    }
    for (name, ts) in g.goroutine_summary.last_range_time {
        ret.range_time[name] += last_ts.sub(ts)
    }
    return ret
}

// GoroutineSummary.finalize is called when processing a task end event or at
// the end of trace processing. This finalizes the execution stat
// and any active regions in the task, in which case trigger is nil.
function (mutable g: &GoroutineSummary).finalize(last_ts: Time, trigger: &Event) {
    if trigger != nil {
        g.end_time = trigger.time()
    }
    let final_stat = g.snapshot_stat(last_ts)
    g.goroutine_exec_stats = final_stat
    if not is_system_goroutine(g.name) {
        for s in g.goroutine_summary.active_regions {
            s.end = trigger
            s.goroutine_exec_stats = final_stat.sub(s.goroutine_exec_stats)
            g.regions = g.regions.appending(s)
        }
    }
    *g.goroutine_summary = GoroutineSummary_inner {}
}

// GoroutineSummary_inner is a private part of GoroutineSummary that is required only during analysis.
struct GoroutineSummary_inner {
    last_start_time: Time,
    last_runnable_time: Time,
    last_block_time: Time,
    last_block_reason: string,
    last_syscall_time: Time,
    last_syscall_block_time: Time,
    last_range_time: {string: Time},
    active_regions: [&UserRegionSummary],
}

// Summarizer constructs per-task time statistics for v2 traces.
export struct Summarizer {
    gs: {GoID: &GoroutineSummary},
    tasks: {TaskID: &UserTaskSummary},
    syscalling_p: {ProcID: GoID},
    syscalling_g: {GoID: ProcID},
    ranges_p: {RangeP: GoID},
    last_ts: Time,
    sync_ts: Time,
}

// new_summarizer creates a new struct to build task stats from a trace.
export function new_summarizer() -> &Summarizer {
    return &Summarizer {
        gs: ({GoID: &GoroutineSummary})::new(),
        tasks: ({TaskID: &UserTaskSummary})::new(),
        syscalling_p: ({ProcID: GoID})::new(),
        syscalling_g: ({GoID: ProcID})::new(),
        ranges_p: ({RangeP: GoID})::new(),
    }
}

struct RangeP {
    id: ProcID,
    name: string,
}

// Summarizer.event feeds a single event into the stats summarizer.
export function (mutable s: &Summarizer).event(ev: &Event) {
    if s.sync_ts == 0 {
        s.sync_ts = ev.time()
    }
    s.last_ts = ev.time()
    when ev.kind() is {
        EVENT_SYNC => {
            s.sync_ts = ev.time()
        }
        EVENT_STATE_TRANSITION => {
            let st = ev.state_transition()
            when st.resource.kind is {
                RESOURCE_GOROUTINE => {
                    let id = st.resource.goroutine()
                    let (old, new) = st.goroutine()
                    if old == new {
                        break
                    }
                    let mutable g = s.gs[id]
                    when old is {
                        GO_UNDETERMINED => {
                            g = &GoroutineSummary { id: id, goroutine_summary: &GoroutineSummary_inner {} }
                            g.creation_time = s.sync_ts
                            g.goroutine_summary.last_range_time = ({string: Time})::new()
                            g.goroutine_exec_stats.block_time_by_reason = ({string: time::Duration})::new()
                            g.goroutine_exec_stats.range_time = ({string: time::Duration})::new()
                            let state_time = ev.time().sub(s.sync_ts)
                            when new is {
                                GO_RUNNING => {
                                    g.goroutine_exec_stats.exec_time += state_time
                                }
                                GO_WAITING => {
                                    g.goroutine_exec_stats.block_time_by_reason[st.reason] += state_time
                                }
                                GO_RUNNABLE => {
                                    g.goroutine_exec_stats.sched_wait_time += state_time
                                }
                                GO_SYSCALL => {
                                    if ev.proc() == NO_PROC {
                                        g.goroutine_exec_stats.syscall_block_time += state_time
                                    } else {
                                        g.goroutine_exec_stats.syscall_time += state_time
                                    }
                                }
                            }
                            s.gs[g.id] = g
                        }
                        GO_NOT_EXIST => {
                            g = &GoroutineSummary { id: id, goroutine_summary: &GoroutineSummary_inner {} }
                            g.creation_time = ev.time()
                            g.goroutine_summary.last_range_time = ({string: Time})::new()
                            g.goroutine_exec_stats.block_time_by_reason = ({string: time::Duration})::new()
                            g.goroutine_exec_stats.range_time = ({string: time::Duration})::new()
                            {
                                let creator_g = s.gs[ev.goroutine()]
                                if creator_g != nil and creator_g.goroutine_summary.active_regions.length() > 0 {
                                    let regions = creator_g.goroutine_summary.active_regions
                                    let s = regions[regions.length() - 1]
                                    g.goroutine_summary.active_regions = [&UserRegionSummary { task_id: s.task_id, start: ev }]
                                }
                            }
                            s.gs[g.id] = g
                        }
                        GO_RUNNING => {
                            g.goroutine_exec_stats.exec_time += ev.time().sub(g.goroutine_summary.last_start_time)
                            g.goroutine_summary.last_start_time = 0
                        }
                        GO_WAITING => {
                            if g.goroutine_summary.last_block_time != 0 {
                                g.goroutine_exec_stats.block_time_by_reason[g.goroutine_summary.last_block_reason] += ev.time().sub(g.goroutine_summary.last_block_time)
                                g.goroutine_summary.last_block_time = 0
                            }
                        }
                        GO_RUNNABLE => {
                            if g.goroutine_summary.last_runnable_time != 0 {
                                g.goroutine_exec_stats.sched_wait_time += ev.time().sub(g.goroutine_summary.last_runnable_time)
                                g.goroutine_summary.last_runnable_time = 0
                            }
                        }
                        GO_SYSCALL => {
                            if g.goroutine_summary.last_syscall_time != 0 {
                                if g.goroutine_summary.last_syscall_block_time != 0 {
                                    g.goroutine_exec_stats.syscall_block_time += ev.time().sub(g.goroutine_summary.last_syscall_block_time)
                                    g.goroutine_exec_stats.syscall_time += g.goroutine_summary.last_syscall_block_time.sub(g.goroutine_summary.last_syscall_time)
                                } else {
                                    g.goroutine_exec_stats.syscall_time += ev.time().sub(g.goroutine_summary.last_syscall_time)
                                }
                                g.goroutine_summary.last_syscall_time = 0
                                g.goroutine_summary.last_syscall_block_time = 0
                                s.syscalling_p.remove(s.syscalling_g[id])
                                s.syscalling_g.remove(id)
                            }
                        }
                    }
                    if g.name == "" {
                        for frame in st.stack.frames() {
                            g.pc = frame.pc
                            g.name = frame.func
                        }
                    }
                    when new is {
                        GO_RUNNING => {
                            g.goroutine_summary.last_start_time = ev.time()
                            if g.start_time == 0 {
                                g.start_time = ev.time()
                            }
                        }
                        GO_RUNNABLE => {
                            g.goroutine_summary.last_runnable_time = ev.time()
                        }
                        GO_WAITING => {
                            if st.reason != "forever" {
                                g.goroutine_summary.last_block_time = ev.time()
                                g.goroutine_summary.last_block_reason = st.reason
                                break
                            }
                            {
                                g.finalize(ev.time(), ev)
                            }
                        }
                        GO_NOT_EXIST => {
                            g.finalize(ev.time(), ev)
                        }
                        GO_SYSCALL => {
                            s.syscalling_p[ev.proc()] = id
                            s.syscalling_g[id] = ev.proc()
                            g.goroutine_summary.last_syscall_time = ev.time()
                        }
                    }
                }
                RESOURCE_PROC => {
                    let id = st.resource.proc()
                    let (old, new) = st.proc()
                    if old != new and new == PROC_IDLE {
                        {
                            let (goid, ok) = s.syscalling_p[id]
                            if ok {
                                let mutable g = s.gs[goid]
                                g.goroutine_summary.last_syscall_block_time = ev.time()
                                s.syscalling_p.remove(id)
                            }
                        }
                    }
                }
            }
        }
        EVENT_RANGE_BEGIN | EVENT_RANGE_ACTIVE => {
            let r = ev.range()
            let mutable g: &GoroutineSummary = nil
            when r.scope.kind is {
                RESOURCE_GOROUTINE => {
                    g = s.gs[r.scope.goroutine()]
                }
                RESOURCE_PROC => {
                    g = s.gs[ev.goroutine()]
                    if g != nil {
                        s.ranges_p[RangeP { id: r.scope.proc(), name: r.name }] = ev.goroutine()
                    }
                }
            }
            if g == nil {
                break
            }
            if ev.kind() == EVENT_RANGE_ACTIVE {
                {
                    let ts = g.goroutine_summary.last_range_time[r.name]
                    if ts != 0 {
                        g.goroutine_exec_stats.range_time[r.name] += s.sync_ts.sub(ts)
                    }
                }
                g.goroutine_summary.last_range_time[r.name] = s.sync_ts
            } else {
                g.goroutine_summary.last_range_time[r.name] = ev.time()
            }
        }
        EVENT_RANGE_END => {
            let r = ev.range()
            let mutable g: &GoroutineSummary = nil
            when r.scope.kind is {
                RESOURCE_GOROUTINE => {
                    g = s.gs[r.scope.goroutine()]
                }
                RESOURCE_PROC => {
                    let rp = RangeP { id: r.scope.proc(), name: r.name }
                    {
                        let (goid, ok) = s.ranges_p[rp]
                        if ok {
                            if goid == ev.goroutine() {
                                g = s.gs[goid]
                            }
                            s.ranges_p.remove(rp)
                        }
                    }
                }
            }
            if g == nil {
                break
            }
            let ts = g.goroutine_summary.last_range_time[r.name]
            if ts == 0 {
                break
            }
            g.goroutine_exec_stats.range_time[r.name] += ev.time().sub(ts)
            g.goroutine_summary.last_range_time.remove(r.name)
        }
        EVENT_REGION_BEGIN => {
            let mutable g = s.gs[ev.goroutine()]
            let r = ev.region()
            let region = &UserRegionSummary { name: r.type, task_id: r.task, start: ev, goroutine_exec_stats: g.snapshot_stat(ev.time()) }
            g.goroutine_summary.active_regions = g.goroutine_summary.active_regions.appending(region)
            let mutable task = s.get_or_add_task(r.task)
            task.regions = task.regions.appending(region)
            task.goroutines[g.id] = g
        }
        EVENT_REGION_END => {
            let mutable g = s.gs[ev.goroutine()]
            let r = ev.region()
            let mutable sd: &UserRegionSummary = nil
            {
                let mutable region_stk = g.goroutine_summary.active_regions
                if region_stk.length() > 0 {
                    let n = region_stk.length()
                    sd = region_stk[n - 1]
                    region_stk = region_stk[..<n - 1]
                    g.goroutine_summary.active_regions = region_stk
                } else {
                    sd = &UserRegionSummary { name: r.type, task_id: r.task }
                    let mutable task = s.get_or_add_task(r.task)
                    task.goroutines[g.id] = g
                    task.regions = task.regions.appending(sd)
                }
            }
            sd.goroutine_exec_stats = g.snapshot_stat(ev.time()).sub(sd.goroutine_exec_stats)
            sd.end = ev
            g.regions = g.regions.appending(sd)
        }
        EVENT_TASK_BEGIN | EVENT_TASK_END => {
            let t = ev.task()
            let mutable task = s.get_or_add_task(t.id)
            task.name = t.type
            task.goroutines[ev.goroutine()] = s.gs[ev.goroutine()]
            if ev.kind() == EVENT_TASK_BEGIN {
                task.start = ev
            } else {
                task.end = ev
            }
            if t.parent != NO_TASK and task.parent == nil {
                let mutable parent = s.get_or_add_task(t.parent)
                task.parent = parent
                parent.children = parent.children.appending(task)
            }
        }
        EVENT_LOG => {
            let log = ev.log()
            let mutable task = s.get_or_add_task(log.task)
            task.goroutines[ev.goroutine()] = s.gs[ev.goroutine()]
            task.logs = task.logs.appending(ev)
        }
    }
}

function (mutable s: &Summarizer).get_or_add_task(id: TaskID) -> &UserTaskSummary {
    let mutable task = s.tasks[id]
    if task == nil {
        task = &UserTaskSummary { id: id, goroutines: ({GoID: &GoroutineSummary})::new() }
        s.tasks[id] = task
    }
    return task
}

// Summarizer.finalize indicates to the summarizer that we're done processing the trace.
// It cleans up any remaining state and returns the full summary.
export function (s: &Summarizer).finalize() -> &Summary {
    for g in s.gs.values() {
        g.finalize(s.last_ts, nil)
        slices::sort_func(g.regions, function(a: &UserRegionSummary, b: &UserRegionSummary) -> integer {
            let x = a.start
            let y = b.start
            if x == nil {
                if y == nil {
                    return 0
                }
                return -1
            }
            if y == nil {
                return +1
            }
            return cmp::compare(x.time(), y.time())
        })
        g.goroutine_summary = nil
    }
    return &Summary { goroutines: s.gs, tasks: s.tasks }
}

// related_goroutines_v2 finds a set of tasks related to task goid for v2 traces.
// The association is based on whether they have synchronized with each other in the Go
// scheduler (one has unblocked another).
export function related_goroutines_v2(events: [Event], goid: GoID) -> {GoID: struct {}} {
    // Process all the events, looking for transitions of tasks
    // out of GoWaiting. If there was an active task when this
    // happened, then we know that active task unblocked another.
    // Scribble all these down so we can process them.
    struct UnblockEdge {
        operator: GoID,
        operand: GoID,
    }
    let mutable unblock_edges: [UnblockEdge] = nil
    for ev in events {
        if ev.goroutine() == NO_GOROUTINE {
            continue
        }
        if ev.kind() != EVENT_STATE_TRANSITION {
            continue
        }
        let st = ev.state_transition()
        if st.resource.kind != RESOURCE_GOROUTINE {
            continue
        }
        let id = st.resource.goroutine()
        let (old, new) = st.goroutine()
        if old == new or old != GO_WAITING {
            continue
        }
        unblock_edges = unblock_edges.appending(UnblockEdge { operator: ev.goroutine(), operand: id })
    }
    let mutable gmap = ({GoID: struct {}})::new()
    gmap[goid] = struct {}
    {
        let mutable i = 0
        while i < 2 {
            let mutable gmap1 = ({GoID: struct {}})::new()
            for g in gmap.keys() {
                gmap1[g] = struct {}
            }
            for edge in unblock_edges {
                {
                    let (_, ok) = gmap[edge.operand]
                    if ok {
                        gmap1[edge.operator] = struct {}
                    }
                }
            }
            gmap = gmap1
            i += 1
        }
    }
    return gmap
}

export function is_system_goroutine(entry_fn: string) -> boolean {
    return entry_fn == "" or (entry_fn != "runtime.main" and strings::has_prefix(entry_fn, "runtime."))
}
