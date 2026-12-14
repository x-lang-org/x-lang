// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/trace/testtrace/validation.go
module testtrace

import errors
import fmt
import internal.trace
import internal.trace.version
import slices
import strings

// Validator is a type used for validating a stream of trace.Events.
export struct Validator {
    last_ts: trace::Time,
    gs: {trace::GoID: &GoState},
    ps: {trace::ProcID: &ProcState},
    ms: {trace::ThreadID: &SchedContext},
    ranges: {trace::ResourceID: [string]},
    tasks: {trace::TaskID: string},
    last_sync: trace::Sync,
    export go_version: version::Version,
    skip_clock_snapshot_checks_field: boolean,
}

struct SchedContext {
    export m: trace::ThreadID,
    export p: trace::ProcID,
    export g: trace::GoID,
}

struct GoState {
    state: trace::GoState,
    binding: &SchedContext,
}

struct ProcState {
    state: trace::ProcState,
    binding: &SchedContext,
}

// new_validator creates a new Validator.
export function new_validator() -> &Validator {
    return &Validator {
        gs: ({trace::GoID: &GoState})::new(),
        ps: ({trace::ProcID: &ProcState})::new(),
        ms: ({trace::ThreadID: &SchedContext})::new(),
        ranges: ({trace::ResourceID: [string]})::new(),
        tasks: ({trace::TaskID: string})::new(),
        go_version: version::CURRENT,
    }
}

// Validator.skip_clock_snapshot_checks causes the validator to skip checks on the clock snapshots.
// Some platforms like Windows, with a small enough trace period, are unable to produce
// monotonically increasing timestamps due to very coarse clock granularity.
export function (mutable v: &Validator).skip_clock_snapshot_checks() {
    v.skip_clock_snapshot_checks_field = true
}

// Validator.event validates ev as the next event in a stream of trace.Events.
// Returns an error if validation fails.
export function (mutable v: &Validator).event(ev: trace::Event) -> Error {
    let mutable e = &ErrAccumulator {}
    if v.last_ts != 0 {
        if ev.time() <= v.last_ts {
            e.errorf("timestamp out-of-order (want > %v) for %+v", v.last_ts, ev)
        } else {
            v.last_ts = ev.time()
        }
    } else {
        v.last_ts = ev.time()
    }
    check_stack(e, ev.stack())
    when ev.kind() is {
        trace::EVENT_SYNC => {
            let s = ev.sync()
            if s.n != v.last_sync.n + 1 {
                e.errorf("sync count is not sequential: expected %d, got %d", v.last_sync.n + 1, s.n)
            }
            if v.go_version >= version::GO125 and not (s.n > 1 and s.clock_snapshot == nil) {
                if s.clock_snapshot == nil {
                    e.errorf("sync %d has no clock snapshot", s.n)
                } else {
                    if s.clock_snapshot.wall.is_zero() {
                        e.errorf("sync %d has zero wall time", s.n)
                    }
                    if s.clock_snapshot.mono == 0 {
                        e.errorf("sync %d has zero mono time", s.n)
                    }
                    if s.clock_snapshot.trace == 0 {
                        e.errorf("sync %d has zero trace time", s.n)
                    }
                    if not v.skip_clock_snapshot_checks_field {
                        if s.n >= 2 and not s.clock_snapshot.wall.after(v.last_sync.clock_snapshot.wall) {
                            e.errorf("sync %d has non-increasing wall time: %v vs %v", s.n, s.clock_snapshot.wall, v.last_sync.clock_snapshot.wall)
                        }
                        if s.n >= 2 and not (s.clock_snapshot.mono > v.last_sync.clock_snapshot.mono) {
                            e.errorf("sync %d has non-increasing mono time: %v vs %v", s.n, s.clock_snapshot.mono, v.last_sync.clock_snapshot.mono)
                        }
                        if s.n >= 2 and not (s.clock_snapshot.trace > v.last_sync.clock_snapshot.trace) {
                            e.errorf("sync %d has non-increasing trace time: %v vs %v", s.n, s.clock_snapshot.trace, v.last_sync.clock_snapshot.trace)
                        }
                    }
                }
            }
            v.last_sync = s
        }
        trace::EVENT_METRIC => {
            let m = ev.metric()
            if not strings::contains(m.name, ":") {
                e.errorf("invalid metric name %q", m.name)
            }
            if m.value.kind() == trace::VALUE_BAD {
                e.errorf("invalid value")
            }
            when m.value.kind() is {
                trace::VALUE_UINT64 => {
                    _ = m.value.uint64()
                }
            }
        }
        trace::EVENT_LABEL => {
            let l = ev.label()
            if l.label == "" {
                e.errorf("invalid label %q", l.label)
            }
            if l.resource.kind == trace::RESOURCE_NONE {
                e.errorf("label resource none")
            }
            when l.resource.kind is {
                trace::RESOURCE_GOROUTINE => {
                    let id = l.resource.goroutine()
                    {
                        let (_, ok) = v.gs[id]
                        if not ok {
                            e.errorf("label for invalid goroutine %d", id)
                        }
                    }
                }
                trace::RESOURCE_PROC => {
                    let id = l.resource.proc()
                    {
                        let (_, ok) = v.ps[id]
                        if not ok {
                            e.errorf("label for invalid proc %d", id)
                        }
                    }
                }
                trace::RESOURCE_THREAD => {
                    let id = l.resource.thread()
                    {
                        let (_, ok) = v.ms[id]
                        if not ok {
                            e.errorf("label for invalid thread %d", id)
                        }
                    }
                }
            }
        }
        trace::EVENT_STACK_SAMPLE => {
        }
        trace::EVENT_STATE_TRANSITION => {
            let tr = ev.state_transition()
            check_stack(e, tr.stack)
            when tr.resource.kind is {
                trace::RESOURCE_GOROUTINE => {
                    let id = tr.resource.goroutine()
                    let (old, new) = tr.goroutine()
                    if new == trace::GO_UNDETERMINED {
                        e.errorf("transition to undetermined state for goroutine %d", id)
                    }
                    if v.last_sync.n > 1 and old == trace::GO_UNDETERMINED {
                        e.errorf("undetermined goroutine %d after first global sync", id)
                    }
                    if new == trace::GO_NOT_EXIST and v.has_any_range(trace::make_resource_id(id)) {
                        e.errorf("goroutine %d died with active ranges", id)
                    }
                    let (mutable state, ok) = v.gs[id]
                    if ok {
                        if old != state.state {
                            e.errorf("bad old state for goroutine %d: got %s, want %s", id, old, state.state)
                        }
                        state.state = new
                    } else {
                        if old != trace::GO_UNDETERMINED and old != trace::GO_NOT_EXIST {
                            e.errorf("bad old state for unregistered goroutine %d: %s", id, old)
                        }
                        state = &GoState { state: new }
                        v.gs[id] = state
                    }
                    if new.executing() {
                        let mutable ctx = v.get_or_create_thread(e, ev, ev.thread())
                        if ctx != nil {
                            if ctx.g != trace::NO_GOROUTINE and ctx.g != id {
                                e.errorf("tried to run goroutine %d when one was already executing (%d) on thread %d", id, ctx.g, ev.thread())
                            }
                            ctx.g = id
                            state.binding = ctx
                        }
                    } else if old.executing() and not new.executing() {
                        if tr.stack != ev.stack() {
                            e.errorf("StateTransition.Stack doesn't match Event.Stack")
                        }
                        let mutable ctx = state.binding
                        if ctx != nil {
                            if ctx.g != id {
                                e.errorf("tried to stop goroutine %d when it wasn't currently executing (currently executing %d) on thread %d", id, ctx.g, ev.thread())
                            }
                            ctx.g = trace::NO_GOROUTINE
                            state.binding = nil
                        } else {
                            e.errorf("stopping goroutine %d not bound to any active context", id)
                        }
                    }
                }
                trace::RESOURCE_PROC => {
                    let id = tr.resource.proc()
                    let (old, new) = tr.proc()
                    if new == trace::PROC_UNDETERMINED {
                        e.errorf("transition to undetermined state for proc %d", id)
                    }
                    if v.last_sync.n > 1 and old == trace::PROC_UNDETERMINED {
                        e.errorf("undetermined proc %d after first global sync", id)
                    }
                    if new == trace::PROC_NOT_EXIST and v.has_any_range(trace::make_resource_id(id)) {
                        e.errorf("proc %d died with active ranges", id)
                    }
                    let (mutable state, ok) = v.ps[id]
                    if ok {
                        if old != state.state {
                            e.errorf("bad old state for proc %d: got %s, want %s", id, old, state.state)
                        }
                        state.state = new
                    } else {
                        if old != trace::PROC_UNDETERMINED and old != trace::PROC_NOT_EXIST {
                            e.errorf("bad old state for unregistered proc %d: %s", id, old)
                        }
                        state = &ProcState { state: new }
                        v.ps[id] = state
                    }
                    if new.executing() {
                        let mutable ctx = v.get_or_create_thread(e, ev, ev.thread())
                        if ctx != nil {
                            if ctx.p != trace::NO_PROC and ctx.p != id {
                                e.errorf("tried to run proc %d when one was already executing (%d) on thread %d", id, ctx.p, ev.thread())
                            }
                            ctx.p = id
                            state.binding = ctx
                        }
                    } else if old.executing() and not new.executing() {
                        let mutable ctx = state.binding
                        if ctx != nil {
                            if ctx.p != id {
                                e.errorf("tried to stop proc %d when it wasn't currently executing (currently executing %d) on thread %d", id, ctx.p, ctx.m)
                            }
                            ctx.p = trace::NO_PROC
                            state.binding = nil
                        } else {
                            e.errorf("stopping proc %d not bound to any active context", id)
                        }
                    }
                }
            }
        }
        trace::EVENT_RANGE_BEGIN | trace::EVENT_RANGE_ACTIVE | trace::EVENT_RANGE_END => {
            let r = ev.range()
            when ev.kind() is {
                trace::EVENT_RANGE_BEGIN => {
                    if v.has_range(r.scope, r.name) {
                        e.errorf("already active range %q on %v begun again", r.name, r.scope)
                    }
                    v.add_range(r.scope, r.name)
                }
                trace::EVENT_RANGE_ACTIVE => {
                    if not v.has_range(r.scope, r.name) {
                        v.add_range(r.scope, r.name)
                    }
                }
                trace::EVENT_RANGE_END => {
                    if not v.has_range(r.scope, r.name) {
                        e.errorf("inactive range %q on %v ended", r.name, r.scope)
                    }
                    v.delete_range(r.scope, r.name)
                }
            }
        }
        trace::EVENT_TASK_BEGIN => {
            let t = ev.task()
            if t.id == trace::NO_TASK or t.id == trace::BACKGROUND_TASK {
                e.errorf("found invalid task ID for task of type %s", t.type)
            }
            if t.parent == trace::BACKGROUND_TASK {
                e.errorf("found background task as the parent for task of type %s", t.type)
            }
            v.tasks[t.id] = t.type
        }
        trace::EVENT_TASK_END => {
            let t = ev.task()
            {
                let (typ, ok) = v.tasks[t.id]
                if ok {
                    if t.type != typ {
                        e.errorf("task end type %q doesn't match task start type %q for task %d", t.type, typ, t.id)
                    }
                    v.tasks.remove(t.id)
                }
            }
        }
        trace::EVENT_LOG => {
            _ = ev.log()
        }
    }
    return e.errors()
}

function (v: &Validator).has_range(r: trace::ResourceID, name: string) -> boolean {
    let (ranges, ok) = v.ranges[r]
    return ok and slices::contains(ranges, name)
}

function (mutable v: &Validator).add_range(r: trace::ResourceID, name: string) {
    let (mutable ranges, _) = v.ranges[r]
    ranges = ranges.appending(name)
    v.ranges[r] = ranges
}

function (v: &Validator).has_any_range(r: trace::ResourceID) -> boolean {
    let (ranges, ok) = v.ranges[r]
    return ok and ranges.length() != 0
}

function (mutable v: &Validator).delete_range(r: trace::ResourceID, name: string) {
    let (ranges, ok) = v.ranges[r]
    if not ok {
        return
    }
    let i = slices::index(ranges, name)
    if i < 0 {
        return
    }
    v.ranges[r] = slices::delete(ranges, i, i + 1)
}

function (mutable v: &Validator).get_or_create_thread(mutable e: &ErrAccumulator, ev: trace::Event, m: trace::ThreadID) -> &SchedContext {
    let lenient = function() -> boolean {
        if v.go_version >= version::GO122 {
            return false
        }
        if ev.kind() != trace::EVENT_STATE_TRANSITION {
            return false
        }
        let tr = ev.state_transition()
        if tr.resource.kind != trace::RESOURCE_GOROUTINE {
            return false
        }
        let (from, to) = tr.goroutine()
        return from == trace::GO_UNDETERMINED and to == trace::GO_SYSCALL
    }
    if m == trace::NO_THREAD and not lenient() {
        e.errorf("must have thread, but thread ID is none")
        return nil
    }
    let (mutable s, ok) = v.ms[m]
    if not ok {
        s = &SchedContext { m: m, p: trace::NO_PROC, g: trace::NO_GOROUTINE }
        v.ms[m] = s
        return s
    }
    return s
}

function check_stack(mutable e: &ErrAccumulator, stk: trace::Stack) {
    for (i, f) in slices::collect(stk.frames()) {
        if i == 0 {
            continue
        }
        if f.func == "" or f.file == "" or f.pc == 0 or f.line == 0 {
            e.errorf("invalid stack frame %#v: missing information", f)
        }
    }
}

struct ErrAccumulator {
    errs: [Error],
}

export function (mutable e: &ErrAccumulator).errorf(f: string, args: [any]...) {
    e.errs = e.errs.appending(fmt::errorf(f, args...))
}

export function (e: &ErrAccumulator).errors() -> Error {
    return errors::join(e.errs...)
}
