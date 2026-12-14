// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements conversion from v1 (Go 1.11–Go 1.21) traces to the v2
// format (Go 1.22+).
//
// Most events have direct equivalents in v2, at worst requiring arguments to
// be reordered. Some events, such as GoWaiting need to look ahead for follow-up
// events to determine the correct translation. GoSyscall, which is an
// instantaneous event, gets turned into a 1 ns long pair of
// GoSyscallStart+GoSyscallEnd, unless we observe a GoSysBlock, in which case we
// emit a GoSyscallStart+GoSyscallEndBlocked pair with the correct duration
// (i.e. starting at the original GoSyscall).
//
// The resulting trace treats the trace v1 as a single, large generation,
// sharing a single evTable for all events.
//
// We use a new (compared to what was used for 'go tool trace' in earlier
// versions of Go) parser for v1 traces that is optimized for speed, low memory
// usage, and minimal GC pressure. It allocates events in batches so that even
// though we have to load the entire trace into memory, the conversion process
// shouldn't result in a doubling of memory usage, even if all converted events
// are kept alive, as we free batches once we're done with them.
//
// The conversion process is lossless.

// Translated from go1.27.5 src/internal/trace/tracev1.go
module trace

import errors
import fmt
import internal.trace.internal.tracev1
import internal.trace.tracev2
import io

struct TraceV1Converter {
    trace: tracev1::Trace,
    evt: &EvTable,
    pre_init: boolean,
    created_pre_init: {GoID: struct {}},
    events: tracev1::Events,
    extra: [Event],
    extra_arr: [Event; 3],
    tasks: {TaskID: TaskState},
    seen_procs: {ProcID: struct {}},
    last_ts: Time,
    proc_ms: {ProcID: ThreadID},
    last_stw_reason: uint64,
    inline_to_string_id: [uint64],
    builtin_to_string_id: [uint64],
}

// Block reasons
const S_FOREVER = 0

const S_PREEMPTED = 1

const S_GOSCHED = 2

const S_SLEEP = 3

const S_CHAN_SEND = 4

const S_CHAN_RECV = 5

const S_NETWORK = 6

const S_SYNC = 7

const S_SYNC_COND = 8

const S_SELECT = 9

const S_EMPTY = 10

const S_MARK_ASSIST_WAIT = 11

// STW kinds
const S_STW_UNKNOWN = 12

const S_STWGC_MARK_TERMINATION = 13

const S_STWGC_SWEEP_TERMINATION = 14

const S_STW_WRITE_HEAP_DUMP = 15

const S_STW_GOROUTINE_PROFILE = 16

const S_STW_GOROUTINE_PROFILE_CLEANUP = 17

const S_STW_ALL_GOROUTINES_STACK_TRACE = 18

const S_STW_READ_MEM_STATS = 19

const S_STW_ALL_THREADS_SYSCALL = 20

const S_STWGOMAXPROCS = 21

const S_STW_START_TRACE = 22

const S_STW_STOP_TRACE = 23

const S_STW_COUNT_PAGES_IN_USE = 24

const S_STW_READ_METRICS_SLOW = 25

const S_STW_READ_MEM_STATS_SLOW = 26

const S_STW_PAGE_CACHE_PAGES_LEAKED = 27

const S_STW_RESET_DEBUG_LOG = 28

const S_LAST = 29

function (mutable it: &TraceV1Converter).init(mutable pr: tracev1::Trace) -> Error {
    it.trace = pr
    it.pre_init = true
    it.created_pre_init = ({GoID: struct {}})::new()
    it.evt = &EvTable { pcs: ({uint64: Frame})::new() }
    it.events = pr.events
    it.extra = it.extra_arr[..<0]
    it.tasks = ({TaskID: TaskState})::new()
    it.seen_procs = ({ProcID: struct {}})::new()
    it.proc_ms = ({ProcID: ThreadID})::new()
    it.last_ts = -1
    let mutable evt = it.evt
    let mutable max: uint64 = 0
    for (id, s) in pr.strings {
        evt.strings.insert(id as StringID, s)
        if id > max {
            max = id
        }
    }
    pr.strings = nil
    if max + (pr.inline_strings.length() as uint64) < max {
        return errors::new("trace contains too many strings")
    }
    let mutable add_err: Error = nil
    let add = function(id: StringID, s: string) {
        {
            let err = evt.strings.insert(id, s)
            if err != nil and add_err == nil {
                add_err = err
            }
        }
    }
    for (id, s) in pr.inline_strings {
        let nid = max + 1 + (id as uint64)
        it.inline_to_string_id = it.inline_to_string_id.appending(nid)
        add(nid as StringID, s)
    }
    max += pr.inline_strings.length() as uint64
    pr.inline_strings = nil
    if max + (S_LAST as uint64) < max {
        return errors::new("trace contains too many strings")
    }
    it.builtin_to_string_id = ([uint64])::with_length(S_LAST)
    let add_builtin = function(c: integer, s: string) {
        let nid = max + 1 + (c as uint64)
        it.builtin_to_string_id[c] = nid
        add(nid as StringID, s)
    }
    add_builtin(S_FOREVER, "forever")
    add_builtin(S_PREEMPTED, "preempted")
    add_builtin(S_GOSCHED, "runtime.Gosched")
    add_builtin(S_SLEEP, "sleep")
    add_builtin(S_CHAN_SEND, "chan send")
    add_builtin(S_CHAN_RECV, "chan receive")
    add_builtin(S_NETWORK, "network")
    add_builtin(S_SYNC, "sync")
    add_builtin(S_SYNC_COND, "sync.(*Cond).Wait")
    add_builtin(S_SELECT, "select")
    add_builtin(S_EMPTY, "")
    add_builtin(S_MARK_ASSIST_WAIT, "GC mark assist wait for work")
    add_builtin(S_STW_UNKNOWN, "")
    add_builtin(S_STWGC_MARK_TERMINATION, "GC mark termination")
    add_builtin(S_STWGC_SWEEP_TERMINATION, "GC sweep termination")
    add_builtin(S_STW_WRITE_HEAP_DUMP, "write heap dump")
    add_builtin(S_STW_GOROUTINE_PROFILE, "goroutine profile")
    add_builtin(S_STW_GOROUTINE_PROFILE_CLEANUP, "goroutine profile cleanup")
    add_builtin(S_STW_ALL_GOROUTINES_STACK_TRACE, "all goroutine stack trace")
    add_builtin(S_STW_READ_MEM_STATS, "read mem stats")
    add_builtin(S_STW_ALL_THREADS_SYSCALL, "AllThreadsSyscall")
    add_builtin(S_STWGOMAXPROCS, "GOMAXPROCS")
    add_builtin(S_STW_START_TRACE, "start trace")
    add_builtin(S_STW_STOP_TRACE, "stop trace")
    add_builtin(S_STW_COUNT_PAGES_IN_USE, "CountPagesInUse (test)")
    add_builtin(S_STW_READ_METRICS_SLOW, "ReadMetricsSlow (test)")
    add_builtin(S_STW_READ_MEM_STATS_SLOW, "ReadMemStatsSlow (test)")
    add_builtin(S_STW_PAGE_CACHE_PAGES_LEAKED, "PageCachePagesLeaked (test)")
    add_builtin(S_STW_RESET_DEBUG_LOG, "ResetDebugLog (test)")
    if add_err != nil {
        return fmt::errorf("couldn't add strings: %w", add_err)
    }
    it.evt.strings.compactify()
    for (id, stk) in pr.stacks {
        evt.stacks.insert(id as StackID, Stack_inner { pcs: stk })
    }
    for (pc, f) in pr.p_cs {
        evt.pcs[pc] = Frame { pc: pc, func_id: f.fn as StringID, file_id: f.file as StringID, line: f.line as uint64 }
    }
    pr.stacks = nil
    pr.p_cs = nil
    evt.stacks.compactify()
    return nil
}

// TraceV1Converter.next returns the next event, io.EOF if there are no more events, or a
// descriptive error for invalid events.
function (mutable it: &TraceV1Converter).next() -> (Event, Error) {
    if it.extra.length() > 0 {
        let mutable ev = it.extra[0]
        it.extra = it.extra[1..]
        if it.extra.length() == 0 {
            it.extra = it.extra_arr[..<0]
        }
        if ev.base.time <= it.last_ts {
            ev.base.time = it.last_ts + 1
        }
        it.last_ts = ev.base.time
        return (ev, nil)
    }
    let (oev, ok) = it.events.pop()
    if not ok {
        return (Event {}, io::eof)
    }
    let (mutable ev, err) = it.convert_event(oev)
    if err == err_skip {
        return it.next()
    } else if err != nil {
        return (Event {}, err)
    }
    if ev.base.time <= it.last_ts {
        ev.base.time = it.last_ts + 1
    }
    it.last_ts = ev.base.time
    return (ev, nil)
}

let err_skip = errors::new("skip event")

// TraceV1Converter.convert_event converts an event from the trace v1 format to zero or more
// events in the new format. Most events translate 1 to 1. Some events don't
// result in an event right away, in which case convertEvent returns errSkip.
// Some events result in more than one new event; in this case, convertEvent
// returns the first event and stores additional events in it.extra. When
// encountering events that tracev1 shouldn't be able to emit, ocnvertEvent
// returns a descriptive error.
function (mutable it: &TraceV1Converter).convert_event(ev: &tracev1::Event) -> (Event, Error) {
    let mutable mapped_type: tracev2::EventType = 0
    let mutable mapped_args: TimedEventArgs = TimedEventArgs::zero()
    mapped_args[..].copy_from(ev.args[..])
    when ev.type is {
        tracev1::EV_GOMAXPROCS => {
            mapped_type = tracev2::EV_PROCS_CHANGE
            if it.pre_init {
                it.pre_init = false
                for gid in it.created_pre_init.keys() {
                    it.extra = it.extra.appending(Event { ctx: SchedCtx { g: NO_GOROUTINE, p: NO_PROC, m: NO_THREAD }, table: it.evt, base: BaseEvent { typ: tracev2::EV_GO_STATUS, time: ev.ts as Time, args: TimedEventArgs { gid as uint64, ~(0 as uint64), tracev2::GO_RUNNABLE as uint64 } } })
                }
                it.created_pre_init = nil
                return (Event {}, err_skip)
            }
        }
        tracev1::EV_PROC_START => {
            it.proc_ms[ev.p as ProcID] = ev.args[0] as ThreadID
            {
                let (_, ok) = it.seen_procs[ev.p as ProcID]
                if ok {
                    mapped_type = tracev2::EV_PROC_START
                    mapped_args = TimedEventArgs { ev.p as uint64 }
                } else {
                    it.seen_procs[ev.p as ProcID] = struct {}
                    mapped_type = tracev2::EV_PROC_STATUS
                    mapped_args = TimedEventArgs { ev.p as uint64, tracev2::PROC_RUNNING as uint64 }
                }
            }
        }
        tracev1::EV_PROC_STOP => {
            {
                let (_, ok) = it.seen_procs[ev.p as ProcID]
                if ok {
                    mapped_type = tracev2::EV_PROC_STOP
                    mapped_args = TimedEventArgs { ev.p as uint64 }
                } else {
                    it.seen_procs[ev.p as ProcID] = struct {}
                    mapped_type = tracev2::EV_PROC_STATUS
                    mapped_args = TimedEventArgs { ev.p as uint64, tracev2::PROC_IDLE as uint64 }
                }
            }
        }
        tracev1::EV_GC_START => {
            mapped_type = tracev2::EV_GC_BEGIN
        }
        tracev1::EV_GC_DONE => {
            mapped_type = tracev2::EV_GC_END
        }
        tracev1::EV_STW_START => {
            let sid = it.builtin_to_string_id[S_STW_UNKNOWN + it.trace.stw_reason(ev.args[0])]
            it.last_stw_reason = sid
            mapped_type = tracev2::EV_STW_BEGIN
            mapped_args = TimedEventArgs { sid as uint64 }
        }
        tracev1::EV_STW_DONE => {
            mapped_type = tracev2::EV_STW_END
            mapped_args = TimedEventArgs { it.last_stw_reason }
        }
        tracev1::EV_GC_SWEEP_START => {
            mapped_type = tracev2::EV_GC_SWEEP_BEGIN
        }
        tracev1::EV_GC_SWEEP_DONE => {
            mapped_type = tracev2::EV_GC_SWEEP_END
        }
        tracev1::EV_GO_CREATE => {
            if it.pre_init {
                it.created_pre_init[ev.args[0] as GoID] = struct {}
                return (Event {}, err_skip)
            }
            mapped_type = tracev2::EV_GO_CREATE
        }
        tracev1::EV_GO_START => {
            if it.pre_init {
                mapped_type = tracev2::EV_GO_STATUS
                mapped_args = TimedEventArgs { ev.args[0], ~(0 as uint64), tracev2::GO_RUNNING as uint64 }
                it.created_pre_init.remove(ev.args[0] as GoID)
            } else {
                mapped_type = tracev2::EV_GO_START
            }
        }
        tracev1::EV_GO_START_LABEL => {
            it.extra = [Event { ctx: SchedCtx { g: ev.g as GoID, p: ev.p as ProcID, m: it.proc_ms[ev.p as ProcID] }, table: it.evt, base: BaseEvent { typ: tracev2::EV_GO_LABEL, time: ev.ts as Time, args: TimedEventArgs { ev.args[2] } } }]
            return (Event { ctx: SchedCtx { g: ev.g as GoID, p: ev.p as ProcID, m: it.proc_ms[ev.p as ProcID] }, table: it.evt, base: BaseEvent { typ: tracev2::EV_GO_START, time: ev.ts as Time, args: mapped_args } }, nil)
        }
        tracev1::EV_GO_END => {
            mapped_type = tracev2::EV_GO_DESTROY
        }
        tracev1::EV_GO_STOP => {
            mapped_type = tracev2::EV_GO_BLOCK
            mapped_args = TimedEventArgs { it.builtin_to_string_id[S_FOREVER] as uint64, ev.stk_id as uint64 }
        }
        tracev1::EV_GO_SCHED => {
            mapped_type = tracev2::EV_GO_STOP
            mapped_args = TimedEventArgs { it.builtin_to_string_id[S_GOSCHED] as uint64, ev.stk_id as uint64 }
        }
        tracev1::EV_GO_PREEMPT => {
            mapped_type = tracev2::EV_GO_STOP
            mapped_args = TimedEventArgs { it.builtin_to_string_id[S_PREEMPTED] as uint64, ev.stk_id as uint64 }
        }
        tracev1::EV_GO_SLEEP => {
            mapped_type = tracev2::EV_GO_BLOCK
            mapped_args = TimedEventArgs { it.builtin_to_string_id[S_SLEEP] as uint64, ev.stk_id as uint64 }
        }
        tracev1::EV_GO_BLOCK => {
            mapped_type = tracev2::EV_GO_BLOCK
            mapped_args = TimedEventArgs { it.builtin_to_string_id[S_EMPTY] as uint64, ev.stk_id as uint64 }
        }
        tracev1::EV_GO_UNBLOCK => {
            mapped_type = tracev2::EV_GO_UNBLOCK
        }
        tracev1::EV_GO_BLOCK_SEND => {
            mapped_type = tracev2::EV_GO_BLOCK
            mapped_args = TimedEventArgs { it.builtin_to_string_id[S_CHAN_SEND] as uint64, ev.stk_id as uint64 }
        }
        tracev1::EV_GO_BLOCK_RECV => {
            mapped_type = tracev2::EV_GO_BLOCK
            mapped_args = TimedEventArgs { it.builtin_to_string_id[S_CHAN_RECV] as uint64, ev.stk_id as uint64 }
        }
        tracev1::EV_GO_BLOCK_SELECT => {
            mapped_type = tracev2::EV_GO_BLOCK
            mapped_args = TimedEventArgs { it.builtin_to_string_id[S_SELECT] as uint64, ev.stk_id as uint64 }
        }
        tracev1::EV_GO_BLOCK_SYNC => {
            mapped_type = tracev2::EV_GO_BLOCK
            mapped_args = TimedEventArgs { it.builtin_to_string_id[S_SYNC] as uint64, ev.stk_id as uint64 }
        }
        tracev1::EV_GO_BLOCK_COND => {
            mapped_type = tracev2::EV_GO_BLOCK
            mapped_args = TimedEventArgs { it.builtin_to_string_id[S_SYNC_COND] as uint64, ev.stk_id as uint64 }
        }
        tracev1::EV_GO_BLOCK_NET => {
            mapped_type = tracev2::EV_GO_BLOCK
            mapped_args = TimedEventArgs { it.builtin_to_string_id[S_NETWORK] as uint64, ev.stk_id as uint64 }
        }
        tracev1::EV_GO_BLOCK_GC => {
            mapped_type = tracev2::EV_GO_BLOCK
            mapped_args = TimedEventArgs { it.builtin_to_string_id[S_MARK_ASSIST_WAIT] as uint64, ev.stk_id as uint64 }
        }
        tracev1::EV_GO_SYS_CALL => {
            let mutable blocked = false
            it.events.all()(function(nev: &tracev1::Event) -> boolean {
                if nev.g != ev.g {
                    return true
                }
                if nev.type == tracev1::EV_GO_SYS_BLOCK {
                    blocked = true
                }
                return false
            })
            if blocked {
                mapped_type = tracev2::EV_GO_SYSCALL_BEGIN
                mapped_args = TimedEventArgs { 0, ev.stk_id as uint64, 0, 0 }
            } else {
                let out1 = Event { ctx: SchedCtx { g: ev.g as GoID, p: ev.p as ProcID, m: it.proc_ms[ev.p as ProcID] }, table: it.evt, base: BaseEvent { typ: tracev2::EV_GO_SYSCALL_BEGIN, time: ev.ts as Time, args: TimedEventArgs { 0, ev.stk_id as uint64, 0, 0 } } }
                let out2 = Event { ctx: out1.ctx, table: it.evt, base: BaseEvent { typ: tracev2::EV_GO_SYSCALL_END, time: (ev.ts + 1) as Time, args: TimedEventArgs::zero() } }
                it.extra = it.extra.appending(out2)
                return (out1, nil)
            }
        }
        tracev1::EV_GO_SYS_EXIT => {
            mapped_type = tracev2::EV_GO_SYSCALL_END_BLOCKED
        }
        tracev1::EV_GO_SYS_BLOCK => {
            return (Event {}, err_skip)
        }
        tracev1::EV_GO_WAITING => {
            mapped_type = tracev2::EV_GO_STATUS
            mapped_args = TimedEventArgs { ev.args[0], ~(0 as uint64), tracev2::GO_WAITING as uint64 }
            it.created_pre_init.remove(ev.args[0] as GoID)
        }
        tracev1::EV_GO_IN_SYSCALL => {
            mapped_type = tracev2::EV_GO_STATUS
            mapped_args = TimedEventArgs { ev.args[0], ~(0 as uint64), tracev2::GO_SYSCALL as uint64 }
            it.created_pre_init.remove(ev.args[0] as GoID)
        }
        tracev1::EV_HEAP_ALLOC => {
            mapped_type = tracev2::EV_HEAP_ALLOC
        }
        tracev1::EV_HEAP_GOAL => {
            mapped_type = tracev2::EV_HEAP_GOAL
        }
        tracev1::EV_GC_MARK_ASSIST_START => {
            mapped_type = tracev2::EV_GC_MARK_ASSIST_BEGIN
        }
        tracev1::EV_GC_MARK_ASSIST_DONE => {
            mapped_type = tracev2::EV_GC_MARK_ASSIST_END
        }
        tracev1::EV_USER_TASK_CREATE => {
            mapped_type = tracev2::EV_USER_TASK_BEGIN
            let mutable parent = ev.args[1]
            if parent == 0 {
                parent = NO_TASK as uint64
            }
            mapped_args = TimedEventArgs { ev.args[0], parent, ev.args[2], ev.stk_id as uint64 }
            let (name, _) = it.evt.strings.get(ev.args[2] as StringID)
            it.tasks[ev.args[0] as TaskID] = TaskState { name: name, parent_id: ev.args[1] as TaskID }
        }
        tracev1::EV_USER_TASK_END => {
            mapped_type = tracev2::EV_USER_TASK_END
            let (ts, ok) = it.tasks[ev.args[0] as TaskID]
            if ok {
                it.tasks.remove(ev.args[0] as TaskID)
                mapped_args = TimedEventArgs { ev.args[0], ev.args[1], ts.parent_id as uint64, it.evt.add_extra_string(ts.name) as uint64 }
            } else {
                mapped_args = TimedEventArgs { ev.args[0], ev.args[1], NO_TASK as uint64, it.evt.add_extra_string("") as uint64 }
            }
        }
        tracev1::EV_USER_REGION => {
            when ev.args[1] is {
                0 => {
                    mapped_type = tracev2::EV_USER_REGION_BEGIN
                }
                1 => {
                    mapped_type = tracev2::EV_USER_REGION_END
                }
            }
            mapped_args = TimedEventArgs { ev.args[0], ev.args[2], ev.stk_id as uint64 }
        }
        tracev1::EV_USER_LOG => {
            mapped_type = tracev2::EV_USER_LOG
            mapped_args = TimedEventArgs { ev.args[0], ev.args[1], it.inline_to_string_id[ev.args[3]], ev.stk_id as uint64 }
        }
        tracev1::EV_CPU_SAMPLE => {
            mapped_type = tracev2::EV_CPU_SAMPLE
            mapped_args = TimedEventArgs { ev.stk_id as uint64, ~(0 as uint64), ev.p as uint64, ev.g }
        }
        _ => {
            return (Event {}, fmt::errorf("unexpected event type %v", ev.type))
        }
    }
    if tracev1::event_descriptions[ev.type].stack {
        {
            let stack_i_ds = tracev2::specs()[mapped_type].stack_i_ds
            if stack_i_ds.length() > 0 {
                mapped_args[stack_i_ds[0] - 1] = ev.stk_id as uint64
            }
        }
    }
    let mutable m = NO_THREAD
    if ev.p != -1 and ev.type != tracev1::EV_CPU_SAMPLE {
        {
            let (t, ok) = it.proc_ms[ev.p as ProcID]
            if ok {
                m = t as ThreadID
            }
        }
    }
    if ev.type == tracev1::EV_PROC_STOP {
        it.proc_ms.remove(ev.p as ProcID)
    }
    let mutable g = ev.g as GoID
    if g == 0 {
        g = NO_GOROUTINE
    }
    let out = Event { ctx: SchedCtx { g: g as GoID, p: ev.p as ProcID, m: m }, table: it.evt, base: BaseEvent { typ: mapped_type, time: ev.ts as Time, args: mapped_args } }
    return (out, nil)
}

// convert_v1_trace takes a fully loaded trace in the v1 trace format and
// returns an iterator over events in the new format.
function convert_v1_trace(pr: tracev1::Trace) -> &TraceV1Converter {
    let mutable it = &TraceV1Converter {}
    it.init(pr)
    return it
}
