// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/trace/gen.x
module main

import fmt
import internal.trace
import internal.trace.traceviewer
import strings

// Generator is an interface for generating a JSON trace for the trace viewer
// from a trace. Each method in this interface is a handler for a kind of event
// that is interesting to render in the UI via the JSON trace.
interface Generator {
    function sync()
    function stack_sample(ctx: &TraceContext, ev: &trace::Event)
    function global_range(ctx: &TraceContext, ev: &trace::Event)
    function global_metric(ctx: &TraceContext, ev: &trace::Event)
    function goroutine_label(ctx: &TraceContext, ev: &trace::Event)
    function goroutine_range(ctx: &TraceContext, ev: &trace::Event)
    function goroutine_transition(ctx: &TraceContext, ev: &trace::Event)
    function proc_range(ctx: &TraceContext, ev: &trace::Event)
    function proc_transition(ctx: &TraceContext, ev: &trace::Event)
    function log(ctx: &TraceContext, ev: &trace::Event)
    function finish(ctx: &TraceContext)
}

// run_generator produces a trace into ctx by running the generator over the parsed trace.
function run_generator(ctx: &TraceContext, g: Generator, mutable parsed: &ParsedTrace, opts: &GenOpts) {
    for i in 0..<parsed.events.length() {
        let ev = &parsed.events[i]
        when ev.kind() is {
            trace::EVENT_SYNC => {
                g.sync()
            }
            trace::EVENT_STACK_SAMPLE => {
                g.stack_sample(ctx, ev)
            }
            trace::EVENT_RANGE_BEGIN | trace::EVENT_RANGE_ACTIVE | trace::EVENT_RANGE_END => {
                let r = ev.range()
                when r.scope.kind is {
                    trace::RESOURCE_GOROUTINE => {
                        g.goroutine_range(ctx, ev)
                    }
                    trace::RESOURCE_PROC => {
                        g.proc_range(ctx, ev)
                    }
                    trace::RESOURCE_NONE => {
                        g.global_range(ctx, ev)
                    }
                }
            }
            trace::EVENT_METRIC => {
                g.global_metric(ctx, ev)
            }
            trace::EVENT_LABEL => {
                let l = ev.label()
                if l.resource.kind == trace::RESOURCE_GOROUTINE {
                    g.goroutine_label(ctx, ev)
                }
            }
            trace::EVENT_STATE_TRANSITION => {
                when ev.state_transition().resource.kind is {
                    trace::RESOURCE_PROC => {
                        g.proc_transition(ctx, ev)
                    }
                    trace::RESOURCE_GOROUTINE => {
                        g.goroutine_transition(ctx, ev)
                    }
                }
            }
            trace::EVENT_LOG => {
                g.log(ctx, ev)
            }
        }
    }
    for (i, task) in opts.tasks {
        emit_task(ctx, task, i)
        if opts.mode & traceviewer::MODE_GOROUTINE_ORIENTED != 0 {
            for region in task.regions {
                emit_region(ctx, region)
            }
        }
    }
    g.finish(ctx)
}

// emit_task emits information about a task into the trace viewer's event stream.
// sortIndex sets the order in which this task will appear related to other tasks,
// lowest first.
function emit_task(mutable ctx: &TraceContext, task: &trace::UserTaskSummary, sort_index: integer) {
    let mutable start_stack = trace::Stack {}
    let mutable end_stack = trace::Stack {}
    let mutable start_g: trace::GoID = 0
    let mutable end_g: trace::GoID = 0
    let mutable start_time = ctx.start_time
    let mutable end_time = ctx.end_time
    if task.start != nil {
        start_stack = task.start.stack()
        start_g = task.start.goroutine()
        start_time = task.start.time()
    }
    if task.end != nil {
        end_stack = task.end.stack()
        end_g = task.end.goroutine()
        end_time = task.end.time()
    }
    let arg = struct { export id: uint64 `json:"id"`, export start_g: uint64 `json:"start_g,omitempty"`, export end_g: uint64 `json:"end_g,omitempty"` } { id: task.id as uint64, start_g: start_g as uint64, end_g: end_g as uint64 }
    ctx.emitter.task(task.id as uint64, fmt::sprintf("T%d %s", task.id, task.name), sort_index)
    ctx.emitter.task_slice(traceviewer::SliceEvent {
        name: task.name,
        ts: ctx.elapsed(start_time),
        dur: end_time.sub(start_time),
        resource: task.id as uint64,
        stack: ctx.emitter.stack(viewer_frames(start_stack)),
        end_stack: ctx.emitter.stack(viewer_frames(end_stack)),
        arg: arg,
    })
    if task.parent != nil and task.start != nil and task.start.kind() == trace::EVENT_TASK_BEGIN {
        ctx.emitter.task_arrow(traceviewer::ArrowEvent {
            name: "newTask",
            start: ctx.elapsed(task.start.time()),
            end: ctx.elapsed(task.start.time()),
            from_resource: task.parent.id as uint64,
            to_resource: task.id as uint64,
            from_stack: ctx.emitter.stack(viewer_frames(task.start.stack())),
        })
    }
}

// emit_region emits task-based slice events to the UI. The caller
// must be emitting for a task-oriented trace.
// TODO(mknyszek): Make regions part of the regular generator loop and
// treat them like ranges so that we can emit regions in traces oriented
// by proc or thread.
function emit_region(mutable ctx: &TraceContext, region: &trace::UserRegionSummary) {
    if region.name == "" {
        return
    }
    let mutable start_stack = trace::Stack {}
    let mutable end_stack = trace::Stack {}
    let mutable goroutine = trace::NO_GOROUTINE
    let mutable start_time = ctx.start_time
    let mutable end_time = ctx.end_time
    if region.start != nil {
        start_stack = region.start.stack()
        start_time = region.start.time()
        goroutine = region.start.goroutine()
    }
    if region.end != nil {
        end_stack = region.end.stack()
        end_time = region.end.time()
        goroutine = region.end.goroutine()
    }
    if goroutine == trace::NO_GOROUTINE {
        return
    }
    let arg = struct { export task_id: uint64 `json:"taskid"` } { task_id: region.task_id as uint64 }
    ctx.emitter.async_slice(traceviewer::AsyncSliceEvent {
        slice_event: traceviewer::SliceEvent {
            name: region.name,
            ts: ctx.elapsed(start_time),
            dur: end_time.sub(start_time),
            resource: goroutine as uint64,
            stack: ctx.emitter.stack(viewer_frames(start_stack)),
            end_stack: ctx.emitter.stack(viewer_frames(end_stack)),
            arg: arg,
        },
        category: "Region",
        scope: fmt::sprintf("%x", region.task_id),
        task_color_index: region.task_id as uint64,
    })
}

// StackSampleGenerator implements a generic handler for stack sample events.
// The provided resource is the resource the stack sample should count against.
struct StackSampleGenerator<R: Resource> {
    get_resource: (&trace::Event) -> R,
}

// StackSampleGenerator.stack_sample implements a stack sample event handler. It expects ev to be one such event.
export function (g: &StackSampleGenerator<R>).stack_sample(mutable ctx: &TraceContext, ev: &trace::Event) {
    let id = g.get_resource(ev)
    if id == NO_RESOURCE as R {
        return
    }
    ctx.emitter.instant(traceviewer::InstantEvent {
        name: "CPU profile sample",
        ts: ctx.elapsed(ev.time()),
        resource: id as uint64,
        stack: ctx.emitter.stack(viewer_frames(ev.stack())),
    })
}

// GlobalRangeGenerator implements a generic handler for EventRange* events that pertain
// to trace.ResourceNone (the global scope).
struct GlobalRangeGenerator {
    ranges: {string: ActiveRange},
    seen_sync: integer,
}

// GlobalRangeGenerator.sync notifies the generator of an EventSync event.
export function (mutable g: &GlobalRangeGenerator).sync() {
    g.seen_sync += 1
}

// GlobalRangeGenerator.global_range implements a handler for EventRange* events whose Scope.Kind is ResourceNone.
// It expects ev to be one such event.
export function (mutable g: &GlobalRangeGenerator).global_range(mutable ctx: &TraceContext, ev: &trace::Event) {
    if g.ranges == nil {
        g.ranges = ({string: ActiveRange})::new()
    }
    let r = ev.range()
    when ev.kind() is {
        trace::EVENT_RANGE_BEGIN => {
            g.ranges[r.name] = ActiveRange { time: ev.time(), stack: ev.stack() }
        }
        trace::EVENT_RANGE_ACTIVE => {
            if g.seen_sync < 2 {
                g.ranges[r.name] = ActiveRange { time: ctx.start_time, stack: ev.stack() }
            }
        }
        trace::EVENT_RANGE_END => {
            let ar = g.ranges[r.name]
            if strings::contains(r.name, "GC") {
                ctx.emitter.slice(traceviewer::SliceEvent {
                    name: r.name,
                    ts: ctx.elapsed(ar.time),
                    dur: ev.time().sub(ar.time),
                    resource: traceviewer::GCP,
                    stack: ctx.emitter.stack(viewer_frames(ar.stack)),
                    end_stack: ctx.emitter.stack(viewer_frames(ev.stack())),
                })
            }
            g.ranges.remove(r.name)
        }
    }
}

// GlobalRangeGenerator.finish flushes any outstanding ranges at the end of the trace.
export function (g: &GlobalRangeGenerator).finish(mutable ctx: &TraceContext) {
    for (name, ar) in g.ranges {
        if not strings::contains(name, "GC") {
            continue
        }
        ctx.emitter.slice(traceviewer::SliceEvent {
            name: name,
            ts: ctx.elapsed(ar.time),
            dur: ctx.end_time.sub(ar.time),
            resource: traceviewer::GCP,
            stack: ctx.emitter.stack(viewer_frames(ar.stack)),
        })
    }
}

// GlobalMetricGenerator implements a generic handler for Metric events.
struct GlobalMetricGenerator {}

// GlobalMetricGenerator.global_metric implements an event handler for EventMetric events. ev must be one such event.
export function (g: &GlobalMetricGenerator).global_metric(mutable ctx: &TraceContext, ev: &trace::Event) {
    let m = ev.metric()
    when m.name is {
        "/memory/classes/heap/objects:bytes" => {
            ctx.emitter.heap_alloc(ctx.elapsed(ev.time()), m.value.uint64())
        }
        "/gc/heap/goal:bytes" => {
            ctx.emitter.heap_goal(ctx.elapsed(ev.time()), m.value.uint64())
        }
        "/sched/gomaxprocs:threads" => {
            ctx.emitter.gomaxprocs(m.value.uint64())
        }
    }
}

// ProcRangeGenerator implements a generic handler for EventRange* events whose Scope.Kind is
// ResourceProc.
struct ProcRangeGenerator {
    ranges: {trace::Range: ActiveRange},
    seen_sync: integer,
}

// ProcRangeGenerator.sync notifies the generator of an EventSync event.
export function (mutable g: &ProcRangeGenerator).sync() {
    g.seen_sync += 1
}

// ProcRangeGenerator.proc_range implements a handler for EventRange* events whose Scope.Kind is ResourceProc.
// It expects ev to be one such event.
export function (mutable g: &ProcRangeGenerator).proc_range(mutable ctx: &TraceContext, ev: &trace::Event) {
    if g.ranges == nil {
        g.ranges = ({trace::Range: ActiveRange})::new()
    }
    let r = ev.range()
    when ev.kind() is {
        trace::EVENT_RANGE_BEGIN => {
            g.ranges[r] = ActiveRange { time: ev.time(), stack: ev.stack() }
        }
        trace::EVENT_RANGE_ACTIVE => {
            if g.seen_sync < 2 {
                g.ranges[r] = ActiveRange { time: ctx.start_time, stack: ev.stack() }
            }
        }
        trace::EVENT_RANGE_END => {
            let ar = g.ranges[r]
            ctx.emitter.slice(traceviewer::SliceEvent {
                name: r.name,
                ts: ctx.elapsed(ar.time),
                dur: ev.time().sub(ar.time),
                resource: r.scope.proc() as uint64,
                stack: ctx.emitter.stack(viewer_frames(ar.stack)),
                end_stack: ctx.emitter.stack(viewer_frames(ev.stack())),
            })
            g.ranges.remove(r)
        }
    }
}

// ProcRangeGenerator.finish flushes any outstanding ranges at the end of the trace.
export function (g: &ProcRangeGenerator).finish(mutable ctx: &TraceContext) {
    for (r, ar) in g.ranges {
        ctx.emitter.slice(traceviewer::SliceEvent {
            name: r.name,
            ts: ctx.elapsed(ar.time),
            dur: ctx.end_time.sub(ar.time),
            resource: r.scope.proc() as uint64,
            stack: ctx.emitter.stack(viewer_frames(ar.stack)),
        })
    }
}

// ActiveRange represents an active EventRange* range.
struct ActiveRange {
    time: trace::Time,
    stack: trace::Stack,
}

// CompletedRange represents a completed EventRange* range.
struct CompletedRange {
    name: string,
    start_time: trace::Time,
    end_time: trace::Time,
    start_stack: trace::Stack,
    end_stack: trace::Stack,
    arg: any,
}

struct LogEventGenerator<R: Resource> {
    get_resource: (&trace::Event) -> R,
}

// LogEventGenerator.log implements a log event handler. It expects ev to be one such event.
export function (g: &LogEventGenerator<R>).log(mutable ctx: &TraceContext, ev: &trace::Event) {
    let id = g.get_resource(ev)
    if id == NO_RESOURCE as R {
        return
    }
    let log = ev.log()
    let mutable name = log.message
    if log.category != "" {
        name = "[" + log.category + "] " + name
    }
    ctx.emitter.instant(traceviewer::InstantEvent {
        name: name,
        ts: ctx.elapsed(ev.time()),
        category: "user event",
        resource: id as uint64,
        stack: ctx.emitter.stack(viewer_frames(ev.stack())),
    })
}
