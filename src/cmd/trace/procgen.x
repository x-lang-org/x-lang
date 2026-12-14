// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/trace/procgen.go
module main

import fmt
import internal.trace
import internal.trace.traceviewer
import internal.trace.traceviewer.format

struct ProcGenerator {
    global_range_generator: GlobalRangeGenerator,
    global_metric_generator: GlobalMetricGenerator,
    proc_range_generator: ProcRangeGenerator,
    stack_sample_generator: StackSampleGenerator<trace::ProcID>,
    log_event_generator: LogEventGenerator<trace::ProcID>,
    g_states: {trace::GoID: &GState<trace::ProcID>},
    in_syscall: {trace::ProcID: &GState<trace::ProcID>},
    max_proc: trace::ProcID,
}

export function (self_recv: &ProcGenerator).global_metric(ctx: &TraceContext, ev: &trace::Event) {
    self_recv.global_metric_generator.global_metric(ctx, ev)
}

export function (self_recv: &ProcGenerator).global_range(ctx: &TraceContext, ev: &trace::Event) {
    self_recv.global_range_generator.global_range(ctx, ev)
}

export function (self_recv: &ProcGenerator).log(ctx: &TraceContext, ev: &trace::Event) {
    self_recv.log_event_generator.log(ctx, ev)
}

export function (self_recv: &ProcGenerator).proc_range(ctx: &TraceContext, ev: &trace::Event) {
    self_recv.proc_range_generator.proc_range(ctx, ev)
}

export function (self_recv: &ProcGenerator).stack_sample(ctx: &TraceContext, ev: &trace::Event) {
    self_recv.stack_sample_generator.stack_sample(ctx, ev)
}

function new_proc_generator() -> &ProcGenerator {
    let mutable pg = &ProcGenerator {}
    let rg = function(ev: &trace::Event) -> trace::ProcID {
        return ev.proc()
    }
    pg.stack_sample_generator.get_resource = rg
    pg.log_event_generator.get_resource = rg
    pg.g_states = ({trace::GoID: &GState<trace::ProcID>})::new()
    pg.in_syscall = ({trace::ProcID: &GState<trace::ProcID>})::new()
    return pg
}

export function (mutable g: &ProcGenerator).sync() {
    g.global_range_generator.sync()
    g.proc_range_generator.sync()
}

export function (mutable g: &ProcGenerator).goroutine_label(ctx: &TraceContext, ev: &trace::Event) {
    let l = ev.label()
    g.g_states[l.resource.goroutine()].set_label(l.label)
}

export function (mutable g: &ProcGenerator).goroutine_range(ctx: &TraceContext, ev: &trace::Event) {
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

export function (mutable g: &ProcGenerator).goroutine_transition(mutable ctx: &TraceContext, ev: &trace::Event) {
    let st = ev.state_transition()
    let go_id = st.resource.goroutine()
    let (mutable gs, ok) = g.g_states[go_id]
    if not ok {
        gs = new_g_state<trace::ProcID>(go_id)
        g.g_states[go_id] = gs
    }
    gs.augment_name(st.stack)
    let (from, to) = st.goroutine()
    if from == to {
        return
    }
    if from == trace::GO_RUNNING and not to.executing() {
        if to == trace::GO_WAITING {
            gs.block(ev.time(), ev.stack(), st.reason, ctx)
        } else {
            gs.stop(ev.time(), ev.stack(), ctx)
        }
    }
    if not from.executing() and to == trace::GO_RUNNING {
        let mutable start = ev.time()
        if from == trace::GO_UNDETERMINED {
            start = ctx.start_time
        }
        gs.start(start, ev.proc(), ctx)
    }
    if from == trace::GO_WAITING {
        gs.unblock(ev.time(), ev.stack(), ev.proc(), ctx)
    }
    if from == trace::GO_NOT_EXIST and to == trace::GO_RUNNABLE {
        gs.created(ev.time(), ev.proc(), ev.stack())
    }
    if from == trace::GO_SYSCALL and to != trace::GO_RUNNING {
        gs.blocked_syscall_end(ev.time(), ev.stack(), ctx)
    }
    if to == trace::GO_SYSCALL and ev.proc() != trace::NO_PROC {
        let mutable start = ev.time()
        if from == trace::GO_UNDETERMINED {
            start = ctx.start_time
        }
        gs.syscall_begin(start, ev.proc(), ev.stack())
        g.in_syscall[ev.proc()] = gs
    }
    let (_, did_not_block) = g.in_syscall[ev.proc()]
    if from == trace::GO_SYSCALL and did_not_block {
        gs.syscall_end(ev.time(), false, ctx)
        g.in_syscall.remove(ev.proc())
    }
    let (_, in_mark_assist) = gs.active_ranges["GC mark assist"]
    ctx.emitter.goroutine_transition(ctx.elapsed(ev.time()), viewer_g_state(from, in_mark_assist), viewer_g_state(to, in_mark_assist))
}

export function (mutable g: &ProcGenerator).proc_transition(mutable ctx: &TraceContext, ev: &trace::Event) {
    let st = ev.state_transition()
    let proc = st.resource.proc()
    g.max_proc = max(g.max_proc, proc)
    let mutable viewer_ev = traceviewer::InstantEvent { resource: proc as uint64, stack: ctx.emitter.stack(viewer_frames(ev.stack())), arg: format::SchedCtxArg { proc_id: st.resource.proc() as uint64, thread_id: ev.thread() as uint64 } }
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
        let (mutable gs, ok) = g.in_syscall[proc]
        if ok {
            gs.syscall_end(start, true, ctx)
            gs.stop(start, ev.stack(), ctx)
            g.in_syscall.remove(proc)
        }
    }
    if viewer_ev.name != "" {
        ctx.emitter.instant(viewer_ev)
    }
}

export function (mutable g: &ProcGenerator).finish(mutable ctx: &TraceContext) {
    ctx.emitter.set_resource_type("PROCS")
    g.proc_range_generator.finish(ctx)
    g.global_range_generator.finish(ctx)
    for gs in g.g_states.values() {
        gs.finish(ctx)
    }
    {
        let mutable i = 0 as uint64
        while i <= g.max_proc as uint64 {
            ctx.emitter.resource(i, fmt::sprintf("Proc %v", i))
            i += 1
        }
    }
}
