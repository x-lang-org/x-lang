// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/trace/jsontrace.go
module main

import cmp
import log
import math
import net.http
import slices
import strconv
import time
import internal.trace
import internal.trace.traceviewer
import internal.trace.traceviewer.format

export function json_trace_handler(mutable parsed: &ParsedTrace) -> http::Handler {
    return function(w: http::ResponseWriter, mutable r: &http::Request) {
        let mutable opts = default_gen_opts()
        when r.form_value("view") is {
            "thread" => {
                opts.mode = traceviewer::MODE_THREAD_ORIENTED
            }
        }
        {
            let goids = r.form_value("goid")
            if goids != "" {
                let (id, err) = strconv::parse_uint(goids, 10, 64)
                if err != nil {
                    log::printf("failed to parse goid parameter %q: %v", goids, err)
                    return
                }
                let goid = id as trace::GoID
                let (g, ok) = parsed.summary.goroutines[goid]
                if not ok {
                    log::printf("failed to find goroutine %d", goid)
                    return
                }
                opts.mode = traceviewer::MODE_GOROUTINE_ORIENTED
                if g.start_time != 0 {
                    opts.start_time = g.start_time.sub(parsed.start_time())
                } else {
                    opts.start_time = 0
                }
                if g.end_time != 0 {
                    opts.end_time = g.end_time.sub(parsed.start_time())
                } else {
                    opts.end_time = parsed.end_time().sub(parsed.start_time())
                }
                opts.focus_goroutine = goid
                opts.goroutines = trace::related_goroutines_v2(parsed.events, goid)
            } else {
                {
                    let taskids = r.form_value("focustask")
                    if taskids != "" {
                        let (taskid, err) = strconv::parse_uint(taskids, 10, 64)
                        if err != nil {
                            log::printf("failed to parse focustask parameter %q: %v", taskids, err)
                            return
                        }
                        let (task, ok) = parsed.summary.tasks[taskid as trace::TaskID]
                        if not ok or (task.start == nil and task.end == nil) {
                            log::printf("failed to find task with id %d", taskid)
                            return
                        }
                        opts.set_task(parsed, task)
                    } else {
                        {
                            let taskids = r.form_value("taskid")
                            if taskids != "" {
                                let (taskid, err) = strconv::parse_uint(taskids, 10, 64)
                                if err != nil {
                                    log::printf("failed to parse taskid parameter %q: %v", taskids, err)
                                    return
                                }
                                let (task, ok) = parsed.summary.tasks[taskid as trace::TaskID]
                                if not ok {
                                    log::printf("failed to find task with id %d", taskid)
                                    return
                                }
                                opts.mode = traceviewer::MODE_GOROUTINE_ORIENTED
                                opts.set_task(parsed, task)
                                let mutable first_ev: &trace::Event = nil
                                if task.start != nil {
                                    first_ev = task.start
                                } else {
                                    for log_ev in task.logs {
                                        if first_ev == nil or log_ev.time() < first_ev.time() {
                                            first_ev = log_ev
                                        }
                                    }
                                    if task.end != nil and (first_ev == nil or task.end.time() < first_ev.time()) {
                                        first_ev = task.end
                                    }
                                }
                                if first_ev == nil or first_ev.goroutine() == trace::NO_GOROUTINE {
                                    log::printf("failed to find task with id %d", taskid)
                                    return
                                }
                                let goid = first_ev.goroutine()
                                opts.focus_goroutine = goid
                                let mutable goroutines = ({trace::GoID: struct {}})::new()
                                for task in opts.tasks {
                                    for id in task.goroutines.keys() {
                                        goroutines[id] = struct {}
                                    }
                                }
                                opts.goroutines = goroutines
                            }
                        }
                    }
                }
            }
        }
        let mutable start = 0 as int64
        let mutable end = math::MAX_INT64 as int64
        {
            let start_str = r.form_value("start")
            let end_str = r.form_value("end")
            if start_str != "" and end_str != "" {
                let mutable err: Error = nil
                (start, err) = strconv::parse_int(start_str, 10, 64)
                if err != nil {
                    log::printf("failed to parse start parameter %q: %v", start_str, err)
                    return
                }
                (end, err) = strconv::parse_int(end_str, 10, 64)
                if err != nil {
                    log::printf("failed to parse end parameter %q: %v", end_str, err)
                    return
                }
            }
        }
        let c = traceviewer::viewer_data_trace_consumer(w, start, end)
        {
            let err = generate_trace(parsed, opts, c)
            if err != nil {
                log::printf("failed to generate trace: %v", err)
            }
        }
    } as http::HandlerFunc
}

// TraceContext is a wrapper around a traceviewer.Emitter with some additional
// information that's useful to most parts of trace viewer JSON emission.
struct TraceContext {
    export emitter: &traceviewer::Emitter,
    start_time: trace::Time,
    end_time: trace::Time,
}

export function (self_recv: TraceContext).arrow(a: traceviewer::ArrowEvent) {
    self_recv.emitter.arrow(a)
}

export function (self_recv: TraceContext).async_slice(s: traceviewer::AsyncSliceEvent) {
    self_recv.emitter.async_slice(s)
}

export function (self_recv: TraceContext).err() -> Error {
    return self_recv.emitter.err()
}

export function (self_recv: TraceContext).event(ev: &format::Event) {
    self_recv.emitter.event(ev)
}

export function (self_recv: TraceContext).flush() {
    self_recv.emitter.flush()
}

export function (self_recv: TraceContext).focus(id: uint64) {
    self_recv.emitter.focus(id)
}

export function (self_recv: TraceContext).gomaxprocs(v: uint64) {
    self_recv.emitter.gomaxprocs(v)
}

export function (self_recv: TraceContext).goroutine_transition(ts: time::Duration, from: traceviewer::GState, to: traceviewer::GState) {
    self_recv.emitter.goroutine_transition(ts, from, to)
}

export function (self_recv: TraceContext).heap_alloc(ts: time::Duration, v: uint64) {
    self_recv.emitter.heap_alloc(ts, v)
}

export function (self_recv: TraceContext).heap_goal(ts: time::Duration, v: uint64) {
    self_recv.emitter.heap_goal(ts, v)
}

export function (self_recv: TraceContext).inc_thread_state_count(ts: time::Duration, state: traceviewer::ThreadState, delta: int64) {
    self_recv.emitter.inc_thread_state_count(ts, state, delta)
}

export function (self_recv: TraceContext).instant(i: traceviewer::InstantEvent) {
    self_recv.emitter.instant(i)
}

export function (self_recv: TraceContext).optional_event(ev: &format::Event) {
    self_recv.emitter.optional_event(ev)
}

export function (self_recv: TraceContext).resource(id: uint64, name: string) {
    self_recv.emitter.resource(id, name)
}

export function (self_recv: TraceContext).set_resource_filter(filter: (uint64) -> boolean) {
    self_recv.emitter.set_resource_filter(filter)
}

export function (self_recv: TraceContext).set_resource_type(name: string) {
    self_recv.emitter.set_resource_type(name)
}

export function (self_recv: TraceContext).slice(s: traceviewer::SliceEvent) {
    self_recv.emitter.slice(s)
}

export function (self_recv: TraceContext).stack(stk: [trace::StackFrame]) -> integer {
    return self_recv.emitter.stack(stk)
}

export function (self_recv: TraceContext).task(id: uint64, name: string, sort_index: integer) {
    self_recv.emitter.task(id, name, sort_index)
}

export function (self_recv: TraceContext).task_arrow(a: traceviewer::ArrowEvent) {
    self_recv.emitter.task_arrow(a)
}

export function (self_recv: TraceContext).task_slice(s: traceviewer::SliceEvent) {
    self_recv.emitter.task_slice(s)
}

// TraceContext.elapsed returns the elapsed time between the trace time and the start time
// of the trace.
function (ctx: &TraceContext).elapsed(now: trace::Time) -> time::Duration {
    return now.sub(ctx.start_time)
}

struct GenOpts {
    mode: traceviewer::Mode,
    start_time: time::Duration,
    end_time: time::Duration,
    focus_goroutine: trace::GoID,
    goroutines: {trace::GoID: struct {}},
    tasks: [&trace::UserTaskSummary],
}

// GenOpts.set_task sets a task to focus on.
function (mutable opts: &GenOpts).set_task(mutable parsed: &ParsedTrace, mutable task: &trace::UserTaskSummary) {
    opts.mode |= traceviewer::MODE_TASK_ORIENTED
    if task.start != nil {
        opts.start_time = task.start.time().sub(parsed.start_time())
    } else {
        opts.start_time = 0
    }
    if task.end != nil {
        opts.end_time = task.end.time().sub(parsed.start_time())
    } else {
        opts.end_time = parsed.end_time().sub(parsed.start_time())
    }
    opts.tasks = task.descendents()
    slices::sort_stable_func(opts.tasks, function(a: &trace::UserTaskSummary, b: &trace::UserTaskSummary) -> integer {
        let mutable a_start = parsed.start_time()
        let mutable b_start = parsed.start_time()
        if a.start != nil {
            a_start = a.start.time()
        }
        if b.start != nil {
            b_start = b.start.time()
        }
        if a.start != b.start {
            return cmp::compare(a_start, b_start)
        }
        let mutable a_end = parsed.end_time()
        let mutable b_end = parsed.end_time()
        if a.end != nil {
            a_end = a.end.time()
        }
        if b.end != nil {
            b_end = b.end.time()
        }
        return cmp::compare(a_end, b_end)
    })
}

function default_gen_opts() -> &GenOpts {
    return &GenOpts { start_time: 0 as time::Duration, end_time: math::MAX_INT64 as time::Duration }
}

function generate_trace(parsed: &ParsedTrace, opts: &GenOpts, c: traceviewer::TraceConsumer) -> Error {
    let mutable ctx = &TraceContext { emitter: traceviewer::new_emitter(c, opts.start_time, opts.end_time), start_time: parsed.events[0].time(), end_time: parsed.events[parsed.events.length() - 1].time() }
    defer ctx.emitter.flush()
    let mutable g: Generator = nil
    if opts.mode & traceviewer::MODE_GOROUTINE_ORIENTED != 0 {
        g = new_goroutine_generator(ctx, opts.focus_goroutine, opts.goroutines)
    } else if opts.mode & traceviewer::MODE_THREAD_ORIENTED != 0 {
        g = new_thread_generator()
    } else {
        g = new_proc_generator()
    }
    run_generator(ctx, g, parsed, opts)
    return nil
}
