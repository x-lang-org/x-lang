// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Trace event writing API for trace2runtime.go.

// Translated from go1.27.5 src/runtime/traceevent.go
module runtime

import internal.abi
import internal.runtime.sys
import internal.trace.tracev2

// TraceArg is a simple wrapper type to help ensure that arguments passed
// to traces are well-formed.
type TraceArg = uint64

// TraceEventWriter is the high-level API for writing trace events.
// See the comment on traceWriter about style for more details as to why
// this type and its methods are structured the way they are.
struct TraceEventWriter {
    tl: TraceLocker,
}

// TraceLocker.event_writer creates a new traceEventWriter. It is the main entrypoint for writing trace events.
// Before creating the event writer, this method will emit a status for the current task
// or proc if it exists, and if it hasn't had its status emitted yet. goStatus and procStatus indicate
// what the status of task or P should be immediately *before* the events that are about to
// be written using the eventWriter (if they exist). No status will be written if there's no active
// task or P.
// Callers can elect to pass a constant value here if the status is clear (e.g. a task must have
// been Runnable before a GoStart). Otherwise, callers can query the status of either the task
// or P and pass the appropriate status.
// In this case, the default status should be tracev2.GoBad or tracev2.ProcBad to help identify bugs sooner.
function (tl: TraceLocker).event_writer(go_status: tracev2::GoStatus, proc_status: tracev2::ProcStatus) -> TraceEventWriter {
    {
        let mutable pp = tl.mp.p.ptr()
        if pp != nil and not pp.trace.trace_sched_resource_state.status_was_traced(tl.gen) and pp.trace.trace_sched_resource_state.acquire_status(tl.gen) {
            tl.writer().write_proc_status(pp.id as uint64, proc_status, pp.trace.in_sweep).end()
        }
    }
    {
        let mutable gp = tl.mp.curg
        if gp != nil and not gp.trace.trace_sched_resource_state.status_was_traced(tl.gen) and gp.trace.trace_sched_resource_state.acquire_status(tl.gen) {
            tl.writer().write_go_status(gp.goid, tl.mp.procid as int64, go_status, gp.in_mark_assist, 0).end()
        }
    }
    return tl.raw_event_writer()
}

// TraceLocker.raw_event_writer creates a new traceEventWriter without emitting any status events.
// It is the caller's responsibility to emit any status events, if necessary.
function (tl: TraceLocker).raw_event_writer() -> TraceEventWriter {
    return TraceEventWriter { tl: tl }
}

// TraceEventWriter.event writes out a trace event.
function (e: TraceEventWriter).event(ev: tracev2::EventType, args: [TraceArg]...) {
    e.tl.writer().event(ev, args...).end()
}

// TraceLocker.stack takes a stack trace skipping the provided number of frames.
// It then returns a traceArg representing that stack which may be
// passed to write.
function (tl: TraceLocker).stack(skip: integer) -> TraceArg {
    return trace_stack(skip, nil, &trace.stack_tab[tl.gen % 2]) as TraceArg
}

// TraceLocker.start_pc takes a start PC for a task and produces a unique
// stack ID for it.
// It then returns a traceArg representing that stack which may be
// passed to write.
function (tl: TraceLocker).start_pc(pc: uintptr) -> TraceArg {
    return trace.stack_tab[tl.gen % 2].put([LOGICAL_STACK_SENTINEL, start_pc_for_trace(pc) + sys::PC_QUANTUM]) as TraceArg
}

// TraceLocker.string returns a traceArg representing s which may be passed to write.
// The string is assumed to be relatively short and popular, so it may be
// stored for a while in the string dictionary.
function (tl: TraceLocker).string(s: string) -> TraceArg {
    return trace.string_tab[tl.gen % 2].put(tl.gen, s) as TraceArg
}

// TraceLocker.unique_string returns a traceArg representing s which may be passed to write.
// The string is assumed to be unique or long, so it will be written out to
// the trace eagerly.
function (tl: TraceLocker).unique_string(s: string) -> TraceArg {
    return trace.string_tab[tl.gen % 2].emit(tl.gen, s) as TraceArg
}

// TraceLocker.rtype returns a traceArg representing typ which may be passed to write.
function (tl: TraceLocker).rtype(typ: &abi::Type) -> TraceArg {
    return trace.type_tab[tl.gen % 2].put(typ) as TraceArg
}
