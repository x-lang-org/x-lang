// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/trace/goroutinegen.go
module main

import internal.trace

struct GoroutineGenerator {
    global_range_generator: GlobalRangeGenerator,
    global_metric_generator: GlobalMetricGenerator,
    stack_sample_generator: StackSampleGenerator<trace::GoID>,
    log_event_generator: LogEventGenerator<trace::GoID>,
    g_states: {trace::GoID: &GState<trace::GoID>},
    focus: trace::GoID,
    filter: {trace::GoID: struct {}},
}

export function (self_recv: &GoroutineGenerator).global_metric(ctx: &TraceContext, ev: &trace::Event) {
    self_recv.global_metric_generator.global_metric(ctx, ev)
}

export function (self_recv: &GoroutineGenerator).global_range(ctx: &TraceContext, ev: &trace::Event) {
    self_recv.global_range_generator.global_range(ctx, ev)
}

export function (self_recv: &GoroutineGenerator).log(ctx: &TraceContext, ev: &trace::Event) {
    self_recv.log_event_generator.log(ctx, ev)
}

export function (self_recv: &GoroutineGenerator).stack_sample(ctx: &TraceContext, ev: &trace::Event) {
    self_recv.stack_sample_generator.stack_sample(ctx, ev)
}

function new_goroutine_generator(mutable ctx: &TraceContext, focus: trace::GoID, filter: {trace::GoID: struct {}}) -> &GoroutineGenerator {
    let mutable gg = &GoroutineGenerator {}
    let rg = function(ev: &trace::Event) -> trace::GoID {
        return ev.goroutine()
    }
    gg.stack_sample_generator.get_resource = rg
    gg.log_event_generator.get_resource = rg
    gg.g_states = ({trace::GoID: &GState<trace::GoID>})::new()
    gg.focus = focus
    gg.filter = filter
    if filter != nil {
        ctx.emitter.set_resource_filter(function(resource: uint64) -> boolean {
            let (_, ok) = filter[resource as trace::GoID]
            return ok
        })
    }
    return gg
}

export function (mutable g: &GoroutineGenerator).sync() {
    g.global_range_generator.sync()
}

export function (mutable g: &GoroutineGenerator).goroutine_label(ctx: &TraceContext, ev: &trace::Event) {
    let l = ev.label()
    g.g_states[l.resource.goroutine()].set_label(l.label)
}

export function (mutable g: &GoroutineGenerator).goroutine_range(ctx: &TraceContext, ev: &trace::Event) {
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

export function (mutable g: &GoroutineGenerator).goroutine_transition(mutable ctx: &TraceContext, ev: &trace::Event) {
    let st = ev.state_transition()
    let go_id = st.resource.goroutine()
    let (mutable gs, ok) = g.g_states[go_id]
    if not ok {
        gs = new_g_state<trace::GoID>(go_id)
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
        gs.start(start, go_id, ctx)
    }
    if from == trace::GO_WAITING {
        gs.unblock(ev.time(), ev.stack(), ev.goroutine(), ctx)
    }
    if from == trace::GO_NOT_EXIST and to == trace::GO_RUNNABLE {
        gs.created(ev.time(), ev.goroutine(), ev.stack())
    }
    if from == trace::GO_SYSCALL and to != trace::GO_RUNNING {
        gs.syscall_end(ev.time(), true, ctx)
        gs.blocked_syscall_end(ev.time(), ev.stack(), ctx)
    } else if from == trace::GO_SYSCALL {
        gs.syscall_end(ev.time(), false, ctx)
    }
    if to == trace::GO_SYSCALL {
        let mutable start = ev.time()
        if from == trace::GO_UNDETERMINED {
            start = ctx.start_time
        }
        gs.syscall_begin(start, go_id, ev.stack())
    }
    let (_, in_mark_assist) = gs.active_ranges["GC mark assist"]
    ctx.emitter.goroutine_transition(ctx.elapsed(ev.time()), viewer_g_state(from, in_mark_assist), viewer_g_state(to, in_mark_assist))
}

export function (g: &GoroutineGenerator).proc_range(ctx: &TraceContext, ev: &trace::Event) {
}

export function (g: &GoroutineGenerator).proc_transition(ctx: &TraceContext, ev: &trace::Event) {
}

export function (mutable g: &GoroutineGenerator).finish(mutable ctx: &TraceContext) {
    ctx.emitter.set_resource_type("G")
    g.global_range_generator.finish(ctx)
    for (id, gs) in g.g_states {
        gs.finish(ctx)
        ctx.emitter.resource(id as uint64, gs.name())
    }
    if g.focus != trace::NO_GOROUTINE {
        ctx.emitter.focus(g.focus as uint64)
    }
}
