// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/trace/gstate.go
module main

import fmt
import internal.trace
import internal.trace.traceviewer
import internal.trace.traceviewer.format
import strings

// Resource is a generic constraint interface for resource IDs.
interface Resource = trace::GoID | trace::ProcID | trace::ThreadID

// NO_RESOURCE indicates the lack of a resource.
const NO_RESOURCE = -1

// GState represents the trace viewer state of a task in a trace.
// The type parameter on this type is the resource which is used to construct
// a timeline of events. e.g. R=ProcID for a proc-oriented view, R=GoID for
// a task-oriented view, etc.
struct GState<R: Resource> {
    base_name: string,
    named: boolean,
    label: string,
    is_system_g: boolean,
    executing: R,
    last_stop_stack: trace::Stack,
    active_ranges: {string: ActiveRange},
    completed_ranges: [CompletedRange],
    start_running_time: trace::Time,
    syscall: struct { time: trace::Time, stack: trace::Stack, active: boolean },
    start_block_reason: string,
    start_cause: struct { time: trace::Time, name: string, resource: uint64, stack: trace::Stack },
}

// new_g_state constructs a new task state for the task
// identified by the provided ID.
function new_g_state<R: Resource>(go_id: trace::GoID) -> &GState<R> {
    return &GState<R> { base_name: fmt::sprintf("G%d", go_id), executing: NO_RESOURCE as R, active_ranges: ({string: ActiveRange})::new() }
}

// GState.augment_name attempts to use stk to augment the name of the task
// with stack information. This stack must be related to the task
// in some way, but it doesn't really matter which stack.
function (mutable gs: &GState<R>).augment_name(stk: trace::Stack) {
    if gs.named {
        return
    }
    if stk == trace::no_stack {
        return
    }
    let name = last_func(stk)
    gs.base_name += fmt::sprintf(" %s", name)
    gs.named = true
    gs.is_system_g = trace::is_system_goroutine(name)
}

// GState.set_label adds an additional label to the task's name.
function (mutable gs: &GState<R>).set_label(label: string) {
    gs.label = label
}

// GState.name returns a name for the task.
function (gs: &GState<R>).name() -> string {
    let mutable name = gs.base_name
    if gs.label != "" {
        name += " (" + gs.label + ")"
    }
    return name
}

// GState.set_start_cause sets the reason a task will be allowed to start soon.
// For example, via unblocking or exiting a blocked syscall.
function (mutable gs: &GState<R>).set_start_cause(ts: trace::Time, name: string, resource: uint64, stack: trace::Stack) {
    gs.start_cause.time = ts
    gs.start_cause.name = name
    gs.start_cause.resource = resource
    gs.start_cause.stack = stack
}

// GState.created indicates that this task was just created by the provided creator.
function (mutable gs: &GState<R>).created(ts: trace::Time, creator: R, stack: trace::Stack) {
    if creator == NO_RESOURCE as R {
        return
    }
    gs.set_start_cause(ts, "go", creator as uint64, stack)
}

// GState.start indicates that a task has started running on a proc.
function (mutable gs: &GState<R>).start(ts: trace::Time, resource: R, mutable ctx: &TraceContext) {
    for name in gs.active_ranges.keys() {
        gs.active_ranges[name] = ActiveRange { time: ts, stack: trace::no_stack }
    }
    if gs.start_cause.name != "" {
        ctx.emitter.arrow(traceviewer::ArrowEvent {
            name: gs.start_cause.name,
            start: ctx.elapsed(gs.start_cause.time),
            end: ctx.elapsed(ts),
            from_resource: gs.start_cause.resource,
            to_resource: resource as uint64,
            from_stack: ctx.emitter.stack(viewer_frames(gs.start_cause.stack)),
        })
        gs.start_cause.time = 0
        gs.start_cause.name = ""
        gs.start_cause.resource = 0
        gs.start_cause.stack = trace::no_stack
    }
    gs.executing = resource
    gs.start_running_time = ts
}

// GState.syscall_begin indicates that the task entered a syscall on a proc.
function (mutable gs: &GState<R>).syscall_begin(ts: trace::Time, resource: R, stack: trace::Stack) {
    gs.syscall.time = ts
    gs.syscall.stack = stack
    gs.syscall.active = true
    if gs.executing == NO_RESOURCE as R {
        gs.executing = resource
        gs.start_running_time = ts
    }
}

// GState.syscall_end ends the syscall slice, wherever the syscall is at. This is orthogonal
// to blockedSyscallEnd -- both must be called when a syscall ends and that syscall
// blocked. They're kept separate because syscallEnd indicates the point at which the
// task is no longer executing on the resource (e.g. a proc) whereas blockedSyscallEnd
// is the point at which the task actually exited the syscall regardless of which
// resource that happened on.
function (mutable gs: &GState<R>).syscall_end(ts: trace::Time, blocked: boolean, ctx: &TraceContext) {
    if not gs.syscall.active {
        return
    }
    let mutable block_string = "no"
    if blocked {
        block_string = "yes"
    }
    gs.completed_ranges = gs.completed_ranges.appending(CompletedRange {
        name: "syscall",
        start_time: gs.syscall.time,
        end_time: ts,
        start_stack: gs.syscall.stack,
        arg: format::BlockedArg { blocked: block_string },
    })
    gs.syscall.active = false
    gs.syscall.time = 0
    gs.syscall.stack = trace::no_stack
}

// GState.blocked_syscall_end indicates the point at which the blocked syscall ended. This is distinct
// and orthogonal to syscallEnd; both must be called if the syscall blocked. This sets up an instant
// to emit a flow event from, indicating explicitly that this task was unblocked by the system.
function (mutable gs: &GState<R>).blocked_syscall_end(ts: trace::Time, stack: trace::Stack, mutable ctx: &TraceContext) {
    let name = "exit blocked syscall"
    gs.set_start_cause(ts, name, traceviewer::SYSCALL_P, stack)
    ctx.emitter.instant(traceviewer::InstantEvent {
        name: name,
        ts: ctx.elapsed(ts),
        resource: traceviewer::SYSCALL_P,
        stack: ctx.emitter.stack(viewer_frames(stack)),
    })
}

// GState.unblock indicates that the task gs represents has been unblocked.
function (mutable gs: &GState<R>).unblock(ts: trace::Time, stack: trace::Stack, resource: R, mutable ctx: &TraceContext) {
    let mutable name = "unblock"
    let mutable viewer_resource = resource as uint64
    if gs.start_block_reason != "" {
        name = fmt::sprintf("%s (%s)", name, gs.start_block_reason)
    }
    if strings::contains(gs.start_block_reason, "network") {
        {
            let (_, ok) = try_as<trace::ThreadID>(resource as any)
            if not ok {
                viewer_resource = traceviewer::NETPOLL_P
            }
        }
        ctx.emitter.instant(traceviewer::InstantEvent {
            name: name,
            ts: ctx.elapsed(ts),
            resource: viewer_resource,
            stack: ctx.emitter.stack(viewer_frames(stack)),
        })
    }
    gs.start_block_reason = ""
    if viewer_resource != 0 {
        gs.set_start_cause(ts, name, viewer_resource, stack)
    }
}

// GState.block indicates that the task has stopped executing on a proc -- specifically,
// it blocked for some reason.
function (mutable gs: &GState<R>).block(ts: trace::Time, stack: trace::Stack, reason: string, ctx: &TraceContext) {
    gs.start_block_reason = reason
    gs.stop(ts, stack, ctx)
}

// GState.stop indicates that the task has stopped executing on a proc.
function (mutable gs: &GState<R>).stop(ts: trace::Time, stack: trace::Stack, mutable ctx: &TraceContext) {
    let mutable stk: integer = 0
    if gs.last_stop_stack != trace::no_stack {
        stk = ctx.emitter.stack(viewer_frames(gs.last_stop_stack))
    }
    let mutable end_stk: integer = 0
    if stack != trace::no_stack {
        end_stk = ctx.emitter.stack(viewer_frames(stack))
    }
    if gs.start_running_time == 0 {
        panic("silently broken trace or generator invariant (startRunningTime != 0) not held")
    }
    if gs.executing == NO_RESOURCE as R {
        panic("non-executing goroutine stopped")
    }
    ctx.emitter.slice(traceviewer::SliceEvent {
        name: gs.name(),
        ts: ctx.elapsed(gs.start_running_time),
        dur: ts.sub(gs.start_running_time),
        resource: gs.executing as uint64,
        stack: stk,
        end_stack: end_stk,
    })
    for cr in gs.completed_ranges {
        ctx.emitter.slice(traceviewer::SliceEvent {
            name: cr.name,
            ts: ctx.elapsed(cr.start_time),
            dur: cr.end_time.sub(cr.start_time),
            resource: gs.executing as uint64,
            stack: ctx.emitter.stack(viewer_frames(cr.start_stack)),
            end_stack: ctx.emitter.stack(viewer_frames(cr.end_stack)),
            arg: cr.arg,
        })
    }
    gs.completed_ranges = gs.completed_ranges[..<0]
    for (name, r) in gs.active_ranges {
        if r.time == 0 {
            panic("silently broken trace or generator invariant (activeRanges time != 0) not held")
        }
        ctx.emitter.slice(traceviewer::SliceEvent {
            name: name,
            ts: ctx.elapsed(r.time),
            dur: ts.sub(r.time),
            resource: gs.executing as uint64,
            stack: ctx.emitter.stack(viewer_frames(r.stack)),
        })
    }
    for name in gs.active_ranges.keys() {
        gs.active_ranges[name] = ActiveRange { time: 0, stack: trace::no_stack }
    }
    gs.start_running_time = 0
    gs.last_stop_stack = stack
    gs.executing = NO_RESOURCE as R
}

// finalize writes out any in-progress slices as if the task stopped.
// This must only be used once the trace has been fully processed and no
// further events will be processed. This method may leave the gState in
// an inconsistent state.
function (mutable gs: &GState<R>).finish(ctx: &TraceContext) {
    if gs.executing != NO_RESOURCE as R {
        gs.syscall_end(ctx.end_time, false, ctx)
        gs.stop(ctx.end_time, trace::no_stack, ctx)
    }
}

// GState.range_begin indicates the start of a special range of time.
function (mutable gs: &GState<R>).range_begin(ts: trace::Time, name: string, stack: trace::Stack) {
    if gs.executing != NO_RESOURCE as R {
        gs.active_ranges[name] = ActiveRange { time: ts, stack: stack }
    } else {
        gs.active_ranges[name] = ActiveRange { time: 0, stack: stack }
    }
}

// GState.range_active indicates that a special range of time has been in progress.
function (mutable gs: &GState<R>).range_active(name: string) {
    if gs.executing != NO_RESOURCE as R {
        gs.active_ranges[name] = ActiveRange { time: gs.start_running_time, stack: trace::no_stack }
    } else {
        gs.active_ranges[name] = ActiveRange { time: 0, stack: trace::no_stack }
    }
}

// GState.range_end indicates the end of a special range of time.
function (mutable gs: &GState<R>).range_end(ts: trace::Time, name: string, stack: trace::Stack, ctx: &TraceContext) {
    if gs.executing != NO_RESOURCE as R {
        let r = gs.active_ranges[name]
        gs.completed_ranges = gs.completed_ranges.appending(CompletedRange { name: name, start_time: r.time, end_time: ts, start_stack: r.stack, end_stack: stack })
    }
    gs.active_ranges.remove(name)
}

function last_func(s: trace::Stack) -> string {
    let mutable fn: string = ""
    for frame in s.frames() {
        fn = frame.func
    }
    return fn
}
