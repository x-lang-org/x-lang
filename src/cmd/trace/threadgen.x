// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/trace/threadgen.go
module main

import fmt
import internal.trace
import internal.trace.traceviewer
import internal.trace.traceviewer.format

struct ThreadGenerator {
    global_range_generator: GlobalRangeGenerator,
    global_metric_generator: GlobalMetricGenerator,
    stack_sample_generator: StackSampleGenerator<trace::ThreadID>,
    log_event_generator: LogEventGenerator<trace::ThreadID>,
    g_states: {trace::GoID: &GState<trace::ThreadID>},
    threads: {trace::ThreadID: struct {}},
}

export function (self_recv: &ThreadGenerator).global_metric(ctx: &TraceContext, ev: &trace::Event) {
    self_recv.global_metric_generator.global_metric(ctx, ev)
}

export function (self_recv: &ThreadGenerator).global_range(ctx: &TraceContext, ev: &trace::Event) {
    self_recv.global_range_generator.global_range(ctx, ev)
}

export function (self_recv: &ThreadGenerator).log(ctx: &TraceContext, ev: &trace::Event) {
    self_recv.log_event_generator.log(ctx, ev)
}

export function (self_recv: &ThreadGenerator).stack_sample(ctx: &TraceContext, ev: &trace::Event) {
    self_recv.stack_sample_generator.stack_sample(ctx, ev)
}

function new_thread_generator() -> &ThreadGenerator {
    let mutable tg = &ThreadGenerator {}
    let rg = function(ev: &trace::Event) -> trace::ThreadID {
        return ev.thread()
    }
    tg.stack_sample_generator.get_resource = rg
    tg.log_event_generator.get_resource = rg
    tg.g_states = ({trace::GoID: &GState<trace::ThreadID>})::new()
    tg.threads = ({trace::ThreadID: struct {}})::new()
    return tg
}

export function (mutable g: &ThreadGenerator).sync() {
    g.global_range_generator.sync()
}

export function (mutable g: &ThreadGenerator).goroutine_label(ctx: &TraceContext, ev: &trace::Event) {
    let l = ev.label()
    g.g_states[l.resource.goroutine()].set_label(l.label)
}

export function (mutable g: &ThreadGenerator).goroutine_range(ctx: &TraceContext, ev: &trace::Event) {
    let r = ev.range()
    when ev.kind() is {
        trace::EVENT_RANGE_BEGIN => {
            g.g_states[r.scope.goroutine()].range_begin(ev.time(), r.name, ev.stack())
        }
        trace::EVENT_RANGE_ACTIVE => {
            g.g_states[r.scope.goroutine()].range_active(r.name)
        }
        trace::EVENT_RANGE_END => {
            let mutable gs = g.g_states[r.scope.goroutine()]
            gs.range_end(ev.time(), r.name, ev.stack(), ctx)
        }
    }
}

export function (mutable g: &ThreadGenerator).goroutine_transition(mutable ctx: &TraceContext, ev: &trace::Event) {
    if ev.thread() != trace::NO_THREAD {
        {
            let (_, ok) = g.threads[ev.thread()]
            if not ok {
                g.threads[ev.thread()] = struct {}
            }
        }
    }
    let st = ev.state_transition()
    let go_id = st.resource.goroutine()
    let (mutable gs, ok) = g.g_states[go_id]
    if not ok {
        gs = new_g_state<trace::ThreadID>(go_id)
        g.g_states[go_id] = gs
    }
    gs.augment_name(st.stack)
    let (from, to) = st.goroutine()
    if from == to {
        return
    }
    if from.executing() and not to.executing() {
        if to == trace::GO_WAITING {
            gs.block(ev.time(), ev.stack(), st.reason, ctx)
        } else {
            gs.stop(ev.time(), ev.stack(), ctx)
        }
    }
    if not from.executing() and to.executing() {
        let mutable start = ev.time()
        if from == trace::GO_UNDETERMINED {
            start = ctx.start_time
        }
        gs.start(start, ev.thread(), ctx)
    }
    if from == trace::GO_WAITING {
        gs.unblock(ev.time(), ev.stack(), ev.thread(), ctx)
    }
    if from == trace::GO_NOT_EXIST and to == trace::GO_RUNNABLE {
        gs.created(ev.time(), ev.thread(), ev.stack())
    }
    if from == trace::GO_SYSCALL {
        gs.syscall_end(ev.time(), to != trace::GO_RUNNING, ctx)
    }
    if to == trace::GO_SYSCALL {
        let mutable start = ev.time()
        if from == trace::GO_UNDETERMINED {
            start = ctx.start_time
        }
        gs.syscall_begin(start, ev.thread(), ev.stack())
    }
    let (_, in_mark_assist) = gs.active_ranges["GC mark assist"]
    ctx.emitter.goroutine_transition(ctx.elapsed(ev.time()), viewer_g_state(from, in_mark_assist), viewer_g_state(to, in_mark_assist))
}

export function (mutable g: &ThreadGenerator).proc_transition(mutable ctx: &TraceContext, ev: &trace::Event) {
    if ev.thread() != trace::NO_THREAD {
        {
            let (_, ok) = g.threads[ev.thread()]
            if not ok {
                g.threads[ev.thread()] = struct {}
            }
        }
    }
    let st = ev.state_transition()
    let mutable viewer_ev = traceviewer::InstantEvent { resource: ev.thread() as uint64, stack: ctx.emitter.stack(viewer_frames(ev.stack())), arg: format::SchedCtxArg { proc_id: st.resource.proc() as uint64, thread_id: ev.thread() as uint64 } }
    let (from, to) = st.proc()
    if from == to {
        return
    }
    if to.executing() {
        let mutable start = ev.time()
        if from == trace::PROC_UNDETERMINED {
            start = ctx.start_time
        }
        viewer_ev.name = "proc start"
        viewer_ev.ts = ctx.elapsed(start)
        ctx.emitter.inc_thread_state_count(ctx.elapsed(start), traceviewer::THREAD_STATE_RUNNING, 1)
    }
    if from.executing() {
        let start = ev.time()
        viewer_ev.name = "proc stop"
        viewer_ev.ts = ctx.elapsed(start)
        ctx.emitter.inc_thread_state_count(ctx.elapsed(start), traceviewer::THREAD_STATE_RUNNING, -1)
    }
    if viewer_ev.name != "" {
        ctx.emitter.instant(viewer_ev)
    }
}

export function (g: &ThreadGenerator).proc_range(ctx: &TraceContext, ev: &trace::Event) {
}

export function (mutable g: &ThreadGenerator).finish(mutable ctx: &TraceContext) {
    ctx.emitter.set_resource_type("OS THREADS")
    g.global_range_generator.finish(ctx)
    for gs in g.g_states.values() {
        gs.finish(ctx)
    }
    for id in g.threads.keys() {
        ctx.emitter.resource(id as uint64, fmt::sprintf("Thread %d", id))
    }
}
