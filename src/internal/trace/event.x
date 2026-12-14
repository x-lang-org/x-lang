// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/trace/event.go
module trace

import errors
import fmt
import io
import iter
import math
import regexp
import slices
import strconv
import strings
import time
import internal.trace.tracev2
import internal.trace.version

// EventKind indicates the kind of event this is.
// Use this information to obtain a more specific event that
// allows access to more detailed information.
export type EventKind = uint16

export const EVENT_BAD: EventKind = 0

// EventKindSync is an event that indicates a global synchronization
// point in the trace. At the point of a sync event, the
// trace reader can be certain that all resources (e.g. threads,
// tasks) that have existed until that point have been enumerated.
export const EVENT_SYNC: EventKind = 1

// EVENT_METRIC is an event that represents the value of a metric at
// a particular point in time.
export const EVENT_METRIC: EventKind = 2

// EVENT_LABEL attaches a label to a resource.
export const EVENT_LABEL: EventKind = 3

// EVENT_STACK_SAMPLE represents an execution sample, indicating what a
// thread/proc/task was doing at a particular point in time via
// its backtrace.
// Note: Samples should be considered a close approximation of
// what a thread/proc/task was executing at a given point in time.
// These events may slightly contradict the situation StateTransitions
// describe, so they should only be treated as a best-effort annotation.
export const EVENT_STACK_SAMPLE: EventKind = 4

// EVENT_RANGE_BEGIN and EventRangeEnd are a pair of generic events representing
// a special range of time. Ranges are named and scoped to some resource
// (identified via ResourceKind). A range that has begun but has not ended
// is considered active.
// EvRangeBegin and EvRangeEnd will share the same name, and an End will always
// follow a Begin on the same instance of the resource. The associated
// resource ID can be obtained from the Event. ResourceNone indicates the
// range is globally scoped. That is, any task/proc/thread can start or
// stop, but only one such range may be active at any given time.
// EventRangeActive is like EventRangeBegin, but indicates that the range was
// already active. In this case, the resource referenced may not be in the current
// context.
export const EVENT_RANGE_BEGIN: EventKind = 5

export const EVENT_RANGE_ACTIVE: EventKind = 6

export const EVENT_RANGE_END: EventKind = 7

// EvTaskBegin and EvTaskEnd are a pair of events representing a runtime/trace.Task.
export const EVENT_TASK_BEGIN: EventKind = 8

export const EVENT_TASK_END: EventKind = 9

// EVENT_REGION_BEGIN and EventRegionEnd are a pair of events represent a runtime/trace.Region.
export const EVENT_REGION_BEGIN: EventKind = 10

export const EVENT_REGION_END: EventKind = 11

// EVENT_LOG represents a runtime/trace.Log call.
export const EVENT_LOG: EventKind = 12

// EVENT_STATE_TRANSITION represents a state change for some resource.
export const EVENT_STATE_TRANSITION: EventKind = 13

// EVENT_EXPERIMENTAL is an experimental event that is unvalidated and exposed in a raw form.
// Users are expected to understand the format and perform their own validation. These events
// may always be safely ignored.
export const EVENT_EXPERIMENTAL: EventKind = 14

// EventKind.string returns a string form of the EventKind.
export function (e: EventKind).string() -> string {
    if e as integer >= event_kind_strings.length() {
        return event_kind_strings[0]
    }
    return event_kind_strings[e]
}

let event_kind_strings: [string; 15] = [
    "Bad", "Sync", "Metric", "Label", "StackSample", "RangeBegin", "RangeActive", "RangeEnd",
    "TaskBegin", "TaskEnd", "RegionBegin", "RegionEnd", "Log", "StateTransition", "Experimental"
]

const MAX_TIME = math::MAX_INT64 as Time

// Time is a timestamp in nanoseconds.
// It corresponds to the monotonic clock on the platform that the
// trace was taken, and so is possible to correlate with timestamps
// for other traces taken on the same machine using the same clock
// (i.e. no reboots in between).
// The actual absolute value of the timestamp is only meaningful in
// relation to other timestamps from the same clock.
// BUG: Timestamps coming from traces on Windows platforms are
// only comparable with timestamps from the same trace. Timestamps
// across traces cannot be compared, because the system clock is
// not used as of Go 1.22.
// BUG: Traces produced by Go versions 1.21 and earlier cannot be
// compared with timestamps from other traces taken on the same
// machine. This is because the system clock was not used at all
// to collect those timestamps.
export type Time = int64

// Time.sub subtracts t0 from t, returning the duration in nanoseconds.
export function (t: Time).sub(t0: Time) -> time::Duration {
    return ((t as int64) - (t0 as int64)) as time::Duration
}

// Metric provides details about a Metric event.
export struct Metric {
    export name: string,
    export value: Value,
}

// Label provides details about a Label event.
export struct Label {
    export label: string,
    export resource: ResourceID,
}

// Range provides details about a Range event.
export struct Range {
    export name: string,
    export scope: ResourceID,
}

// RangeAttribute provides attributes about a completed Range.
export struct RangeAttribute {
    export name: string,
    export value: Value,
}

// TaskID is the internal ID of a task used to disambiguate tasks (even if they
// are of the same type).
export type TaskID = uint64

// NO_TASK indicates the lack of a task.
export const NO_TASK = (~(0 as uint64)) as TaskID

// BACKGROUND_TASK is the global task that events are attached to if there was
// no other task in the context at the point the event was emitted.
export const BACKGROUND_TASK = 0 as TaskID

// Task provides details about a Task event.
export struct Task {
    export id: TaskID,
    export parent: TaskID,
    export type: string,
}

// Region provides details about a Region event.
export struct Region {
    export task: TaskID,
    export type: string,
}

// Log provides details about a Log event.
export struct Log {
    export task: TaskID,
    export category: string,
    export message: string,
}

// StackSample is used to construct StackSample events via MakeEvent. There are
// no details associated with it, use EventConfig.Stack instead.
export struct StackSample {}

// make_stack create a stack from a list of stack frames.
export function make_stack(frames: [StackFrame]) -> Stack {
    let mutable tbl = &EvTable { pcs: ({uint64: Frame})::new() }
    tbl.strings.compactify()
    tbl.stacks.compactify()
    return Stack { table: tbl, id: add_stack(tbl, frames) }
}

// Stack represents a stack. It's really a handle to a stack and it's trivially comparable.
// If two Stacks are equal then their Frames are guaranteed to be identical. If they are not
// equal, however, their Frames may still be equal.
export struct Stack {
    table: &EvTable,
    id: StackID,
}

// Stack.frames is an iterator over the frames in a Stack.
export function (mutable s: Stack).frames() -> iter::Seq<StackFrame> {
    return function(yield: (StackFrame) -> boolean) {
        if s.id == 0 {
            return
        }
        let stk = s.table.stacks.must_get(s.id)
        for pc in stk.pcs {
            let f = s.table.pcs[pc]
            let sf = StackFrame {
                pc: f.pc,
                func: s.table.strings.must_get(f.func_id),
                file: s.table.strings.must_get(f.file_id),
                line: f.line,
            }
            if not yield(sf) {
                return
            }
        }
    }
}

// Stack.string returns the stack as a human-readable string.
// The format of the string is intended for debugging and is subject to change.
export function (s: Stack).string() -> string {
    let mutable sb = strings::Builder {}
    print_stack(&sb, "", s.frames())
    return sb.string()
}

function print_stack(w: io::Writer, prefix: string, frames: iter::Seq<StackFrame>) {
    for f in frames {
        fmt::fprintf(w, "%s%s @ 0x%x\n", prefix, f.func, f.pc)
        fmt::fprintf(w, "%s\t%s:%d\n", prefix, f.file, f.line)
    }
}

// no_stack is a sentinel value that can be compared against any Stack value, indicating
// a lack of a stack trace.
export let no_stack = Stack {}

// StackFrame represents a single frame of a stack.
export struct StackFrame {
    export pc: uint64,
    export func: string,
    export file: string,
    export line: uint64,
}

// ExperimentalEvent presents a raw view of an experimental event's arguments and their names.
export struct ExperimentalEvent {
    export name: string,
    export experiment: string,
    export args: [string],
    table: &EvTable,
    arg_values: [uint64],
}

// ExperimentalEvent.arg_value returns a typed Value for the i'th argument in the experimental event.
export function (mutable e: ExperimentalEvent).arg_value(i: integer) -> Value {
    if i < 0 or i >= e.args.length() {
        panic(fmt::sprintf("experimental event argument index %d out of bounds [0, %d)", i, e.args.length()))
    }
    if strings::has_suffix(e.args[i], "string") {
        let s = e.table.strings.must_get(e.arg_values[i] as StringID)
        return string_value(s)
    }
    return uint64_value(e.arg_values[i])
}

// ExperimentalBatch represents a packet of unparsed data along with metadata about that packet.
export struct ExperimentalBatch {
    export thread: ThreadID,
    export data: [byte],
}

export interface EventDetails = Metric | Label | Range | StateTransition | Sync | Task | Region | Log | StackSample

// EventConfig holds the data for constructing a trace event.
export struct EventConfig<T: EventDetails> {
    export time: Time,
    export kind: EventKind,
    export goroutine: GoID,
    export proc: ProcID,
    export thread: ThreadID,
    export stack: Stack,
    export details: T,
}

// make_event creates a new trace event from the given configuration.
export function make_event<T: EventDetails>(c: EventConfig<T>) -> (Event, Error) {
    let mutable e = Event {}
    let err: Error = nil
    e = Event { table: &EvTable { pcs: ({uint64: Frame})::new(), sync: Sync_inner { freq: 1 } }, base: BaseEvent { time: c.time }, ctx: SchedCtx { g: c.goroutine, p: c.proc, m: c.thread } }
    defer function() {
        if err != nil or e.base.typ == EV_SYNC {
            return
        }
        let spec = tracev2::specs()[e.base.typ]
        if spec.stack_i_ds.length() > 0 and c.stack != no_stack {
            e.base.args[spec.stack_i_ds[0] - 1] = add_stack(e.table, slices::collect(c.stack.frames())) as uint64
        }
        e.table.strings.compactify()
        e.table.stacks.compactify()
    }()
    let default_kind: EventKind = 0
    when c.kind is {
        default_kind => {
            return (Event {}, fmt::errorf("the Kind field must be provided"))
        }
        EVENT_METRIC => {
            {
                let (m, ok) = try_as<Metric>(c.details as any)
                if ok {
                    return make_metric_event(e, m)
                }
            }
        }
        EVENT_LABEL => {
            {
                let (l, ok) = try_as<Label>(c.details as any)
                if ok {
                    return make_label_event(e, l)
                }
            }
        }
        EVENT_RANGE_BEGIN | EVENT_RANGE_ACTIVE | EVENT_RANGE_END => {
            {
                let (r, ok) = try_as<Range>(c.details as any)
                if ok {
                    return make_range_event(e, c.kind, r)
                }
            }
        }
        EVENT_STATE_TRANSITION => {
            {
                let (t, ok) = try_as<StateTransition>(c.details as any)
                if ok {
                    return make_state_transition_event(e, t)
                }
            }
        }
        EVENT_SYNC => {
            {
                let (s, ok) = try_as<Sync>(c.details as any)
                if ok {
                    return make_sync_event(e, s)
                }
            }
        }
        EVENT_TASK_BEGIN | EVENT_TASK_END => {
            {
                let (t, ok) = try_as<Task>(c.details as any)
                if ok {
                    return make_task_event(e, c.kind, t)
                }
            }
        }
        EVENT_REGION_BEGIN | EVENT_REGION_END => {
            {
                let (r, ok) = try_as<Region>(c.details as any)
                if ok {
                    return make_region_event(e, c.kind, r)
                }
            }
        }
        EVENT_LOG => {
            {
                let (l, ok) = try_as<Log>(c.details as any)
                if ok {
                    return make_log_event(e, l)
                }
            }
        }
        EVENT_STACK_SAMPLE => {
            {
                let (_, ok) = try_as<StackSample>(c.details as any)
                if ok {
                    return make_stack_sample_event(e, c.stack)
                }
            }
        }
    }
    return (Event {}, fmt::errorf("the Kind field %s is incompatible with Details type %T", c.kind, c.details))
}

function make_metric_event(mutable e: Event, m: Metric) -> (Event, Error) {
    if m.value.kind() != VALUE_UINT64 {
        return (Event {}, fmt::errorf("metric value must be a uint64, got: %s", m.value.string()))
    }
    when m.name is {
        "/sched/gomaxprocs:threads" => {
            e.base.typ = tracev2::EV_PROCS_CHANGE
        }
        "/memory/classes/heap/objects:bytes" => {
            e.base.typ = tracev2::EV_HEAP_ALLOC
        }
        "/gc/heap/goal:bytes" => {
            e.base.typ = tracev2::EV_HEAP_GOAL
        }
        _ => {
            return (Event {}, fmt::errorf("unknown metric name: %s", m.name))
        }
    }
    e.base.args[0] = m.value.uint64() as uint64
    return (e, nil)
}

function make_label_event(mutable e: Event, l: Label) -> (Event, Error) {
    if l.resource.kind != RESOURCE_GOROUTINE {
        return (Event {}, fmt::errorf("resource must be a goroutine: %s", l.resource))
    }
    e.base.typ = tracev2::EV_GO_LABEL
    e.base.args[0] = e.table.strings.append(l.label) as uint64
    e.ctx.g = l.resource.goroutine()
    return (e, nil)
}

let mutable stw_range_regexp = regexp::must_compile("^stop-the-world \\((.*)\\)$")

// TODO(felixge): should this ever manipulate the e ctx? Or just report mismatches?
function make_range_event(mutable e: Event, kind: EventKind, r: Range) -> (Event, Error) {
    when r.name is {
        "GC concurrent mark phase" => {
            if r.scope.kind != RESOURCE_NONE {
                return (Event {}, fmt::errorf("unexpected scope: %s", r.scope))
            }
            when kind is {
                EVENT_RANGE_BEGIN => {
                    e.base.typ = tracev2::EV_GC_BEGIN
                }
                EVENT_RANGE_ACTIVE => {
                    e.base.typ = tracev2::EV_GC_ACTIVE
                }
                EVENT_RANGE_END => {
                    e.base.typ = tracev2::EV_GC_END
                }
                _ => {
                    return (Event {}, fmt::errorf("unexpected range kind: %s", kind))
                }
            }
        }
        "GC incremental sweep" => {
            if r.scope.kind != RESOURCE_PROC {
                return (Event {}, fmt::errorf("unexpected scope: %s", r.scope))
            }
            when kind is {
                EVENT_RANGE_BEGIN => {
                    e.base.typ = tracev2::EV_GC_SWEEP_BEGIN
                    e.ctx.p = r.scope.proc()
                }
                EVENT_RANGE_ACTIVE => {
                    e.base.typ = tracev2::EV_GC_SWEEP_ACTIVE
                    e.base.args[0] = r.scope.proc() as uint64
                }
                EVENT_RANGE_END => {
                    e.base.typ = tracev2::EV_GC_SWEEP_END
                    e.ctx.p = r.scope.proc()
                }
                _ => {
                    return (Event {}, fmt::errorf("unexpected range kind: %s", kind))
                }
            }
        }
        "GC mark assist" => {
            if r.scope.kind != RESOURCE_GOROUTINE {
                return (Event {}, fmt::errorf("unexpected scope: %s", r.scope))
            }
            when kind is {
                EVENT_RANGE_BEGIN => {
                    e.base.typ = tracev2::EV_GC_MARK_ASSIST_BEGIN
                    e.ctx.g = r.scope.goroutine()
                }
                EVENT_RANGE_ACTIVE => {
                    e.base.typ = tracev2::EV_GC_MARK_ASSIST_ACTIVE
                    e.base.args[0] = r.scope.goroutine() as uint64
                }
                EVENT_RANGE_END => {
                    e.base.typ = tracev2::EV_GC_MARK_ASSIST_END
                    e.ctx.g = r.scope.goroutine()
                }
                _ => {
                    return (Event {}, fmt::errorf("unexpected range kind: %s", kind))
                }
            }
        }
        _ => {
            let match = stw_range_regexp.find_string_submatch(r.name)
            if match.length() != 2 {
                return (Event {}, fmt::errorf("unexpected range name: %s", r.name))
            }
            if r.scope.kind != RESOURCE_GOROUTINE {
                return (Event {}, fmt::errorf("unexpected scope: %s", r.scope))
            }
            when kind is {
                EVENT_RANGE_BEGIN => {
                    e.base.typ = tracev2::EV_STW_BEGIN
                    e.ctx.g = r.scope.goroutine()
                }
                EVENT_RANGE_END => {
                    e.base.typ = tracev2::EV_STW_END
                    e.ctx.g = r.scope.goroutine()
                }
                _ => {
                    return (Event {}, fmt::errorf("unexpected range kind: %s", kind))
                }
            }
            e.base.args[0] = e.table.strings.append(match[1]) as uint64
        }
    }
    return (e, nil)
}

function make_state_transition_event(mutable e: Event, t: StateTransition) -> (Event, Error) {
    when t.resource.kind is {
        RESOURCE_PROC => {
            let from = t.old_state as ProcState
            let to = t.new_state as ProcState
            when {
                from == PROC_IDLE and to == PROC_IDLE => {
                    e.base.typ = tracev2::EV_PROC_STEAL
                    e.base.args[0] = t.resource.proc() as uint64
                    e.base.extra(version::GO122)[0] = tracev2::PROC_SYSCALL_ABANDONED as uint64
                }
                from == PROC_IDLE and to == PROC_RUNNING => {
                    e.base.typ = tracev2::EV_PROC_START
                    e.base.args[0] = t.resource.proc() as uint64
                }
                from == PROC_RUNNING and to == PROC_IDLE => {
                    e.base.typ = tracev2::EV_PROC_STOP
                    if t.resource.proc() != e.ctx.p {
                        e.base.typ = tracev2::EV_PROC_STEAL
                        e.base.args[0] = t.resource.proc() as uint64
                    }
                }
                _ => {
                    e.base.typ = tracev2::EV_PROC_STATUS
                    e.base.args[0] = t.resource.proc() as uint64
                    e.base.args[1] = proc_state2_tracev2_proc_status[to] as uint64
                    e.base.extra(version::GO122)[0] = proc_state2_tracev2_proc_status[from] as uint64
                    return (e, nil)
                }
            }
        }
        RESOURCE_GOROUTINE => {
            let from = t.old_state as GoState
            let to = t.new_state as GoState
            let stack = slices::collect(t.stack.frames())
            let goroutine = t.resource.goroutine()
            if (from == GO_UNDETERMINED or from == to) and from != GO_NOT_EXIST {
                e.base.typ = tracev2::EV_GO_STATUS
                if stack.length() > 0 {
                    e.base.typ = tracev2::EV_GO_STATUS_STACK
                }
                e.base.args[0] = goroutine as uint64
                e.base.args[2] = ((from as uint64) << 32) | (go_state2_tracev2_go_status[to] as uint64)
            } else {
                when from is {
                    GO_NOT_EXIST => {
                        when to is {
                            GO_WAITING => {
                                e.base.typ = tracev2::EV_GO_CREATE_BLOCKED
                                e.base.args[0] = goroutine as uint64
                                e.base.args[1] = add_stack(e.table, stack) as uint64
                            }
                            GO_RUNNABLE => {
                                e.base.typ = tracev2::EV_GO_CREATE
                                e.base.args[0] = goroutine as uint64
                                e.base.args[1] = add_stack(e.table, stack) as uint64
                            }
                            GO_SYSCALL => {
                                e.base.typ = tracev2::EV_GO_CREATE_SYSCALL
                                e.base.args[0] = goroutine as uint64
                            }
                            _ => {
                                return (Event {}, fmt::errorf("unexpected transition: %s -> %s", from, to))
                            }
                        }
                    }
                    GO_RUNNABLE => {
                        e.base.typ = tracev2::EV_GO_START
                        e.base.args[0] = goroutine as uint64
                    }
                    GO_RUNNING => {
                        when to is {
                            GO_NOT_EXIST => {
                                e.base.typ = tracev2::EV_GO_DESTROY
                                e.ctx.g = goroutine
                            }
                            GO_RUNNABLE => {
                                e.base.typ = tracev2::EV_GO_STOP
                                e.ctx.g = goroutine
                                e.base.args[0] = e.table.strings.append(t.reason) as uint64
                            }
                            GO_WAITING => {
                                e.base.typ = tracev2::EV_GO_BLOCK
                                e.ctx.g = goroutine
                                e.base.args[0] = e.table.strings.append(t.reason) as uint64
                            }
                            GO_SYSCALL => {
                                e.base.typ = tracev2::EV_GO_SYSCALL_BEGIN
                                e.ctx.g = goroutine
                            }
                            _ => {
                                return (Event {}, fmt::errorf("unexpected transition: %s -> %s", from, to))
                            }
                        }
                    }
                    GO_SYSCALL => {
                        when to is {
                            GO_NOT_EXIST => {
                                e.base.typ = tracev2::EV_GO_DESTROY_SYSCALL
                                e.ctx.g = goroutine
                            }
                            GO_RUNNING => {
                                e.base.typ = tracev2::EV_GO_SYSCALL_END
                                e.ctx.g = goroutine
                            }
                            GO_RUNNABLE => {
                                e.base.typ = tracev2::EV_GO_SYSCALL_END_BLOCKED
                                e.ctx.g = goroutine
                            }
                            _ => {
                                return (Event {}, fmt::errorf("unexpected transition: %s -> %s", from, to))
                            }
                        }
                    }
                    GO_WAITING => {
                        when to is {
                            GO_RUNNABLE => {
                                e.base.typ = tracev2::EV_GO_UNBLOCK
                                e.base.args[0] = goroutine as uint64
                            }
                            _ => {
                                return (Event {}, fmt::errorf("unexpected transition: %s -> %s", from, to))
                            }
                        }
                    }
                    _ => {
                        return (Event {}, fmt::errorf("unexpected transition: %s -> %s", from, to))
                    }
                }
            }
        }
        _ => {
            return (Event {}, fmt::errorf("unsupported state transition resource: %s", t.resource))
        }
    }
    return (e, nil)
}

function make_sync_event(mutable e: Event, s: Sync) -> (Event, Error) {
    e.base.typ = EV_SYNC
    e.base.args[0] = s.n as uint64
    if e.table.exp_batches == nil {
        e.table.exp_batches = ({tracev2::Experiment: [ExperimentalBatch]})::new()
    }
    for (name, batches) in s.experimental_batches {
        let mutable found: boolean = false
        for (id, exp) in tracev2::experiments() {
            if exp == name {
                found = true
                e.table.exp_batches[id as tracev2::Experiment] = batches
                break
            }
        }
        if not found {
            return (Event {}, fmt::errorf("unknown experiment: %s", name))
        }
    }
    if s.clock_snapshot != nil {
        e.table.sync.has_clock_snapshot = true
        e.table.sync.snap_wall = s.clock_snapshot.wall
        e.table.sync.snap_mono = s.clock_snapshot.mono
        e.table.sync.snap_time = s.clock_snapshot.trace as Timestamp
    }
    return (e, nil)
}

function make_task_event(mutable e: Event, kind: EventKind, t: Task) -> (Event, Error) {
    if t.id == NO_TASK {
        return (Event {}, errors::new("task ID cannot be NoTask"))
    }
    e.base.args[0] = t.id as uint64
    when kind is {
        EVENT_TASK_BEGIN => {
            e.base.typ = tracev2::EV_USER_TASK_BEGIN
            e.base.args[1] = t.parent as uint64
            e.base.args[2] = e.table.strings.append(t.type) as uint64
        }
        EVENT_TASK_END => {
            e.base.typ = tracev2::EV_USER_TASK_END
            e.base.extra(version::GO122)[0] = t.parent as uint64
            e.base.extra(version::GO122)[1] = e.table.add_extra_string(t.type) as uint64
        }
        _ => {
            panic("unexpected task kind")
        }
    }
    return (e, nil)
}

function make_region_event(mutable e: Event, kind: EventKind, r: Region) -> (Event, Error) {
    e.base.args[0] = r.task as uint64
    e.base.args[1] = e.table.strings.append(r.type) as uint64
    when kind is {
        EVENT_REGION_BEGIN => {
            e.base.typ = tracev2::EV_USER_REGION_BEGIN
        }
        EVENT_REGION_END => {
            e.base.typ = tracev2::EV_USER_REGION_END
        }
        _ => {
            panic("unexpected region kind")
        }
    }
    return (e, nil)
}

function make_log_event(mutable e: Event, l: Log) -> (Event, Error) {
    e.base.typ = tracev2::EV_USER_LOG
    e.base.args[0] = l.task as uint64
    e.base.args[1] = e.table.strings.append(l.category) as uint64
    e.base.args[2] = e.table.strings.append(l.message) as uint64
    return (e, nil)
}

function make_stack_sample_event(mutable e: Event, s: Stack) -> (Event, Error) {
    e.base.typ = tracev2::EV_CPU_SAMPLE
    let frames = slices::collect(s.frames())
    e.base.args[0] = add_stack(e.table, frames) as uint64
    return (e, nil)
}

function add_stack(mutable table: &EvTable, frames: [StackFrame]) -> StackID {
    let mutable pcs = ([uint64])::with_capacity(frames.length())
    for f in frames {
        table.pcs[f.pc] = Frame { pc: f.pc, func_id: table.strings.append(f.func), file_id: table.strings.append(f.file), line: f.line }
        pcs = pcs.appending(f.pc)
    }
    return table.stacks.append(Stack_inner { pcs: pcs })
}

// Event represents a single event in the trace.
export struct Event {
    table: &EvTable,
    ctx: SchedCtx,
    base: BaseEvent,
}

// Event.kind returns the kind of event that this is.
export function (e: Event).kind() -> EventKind {
    return tracev2_type2_kind[e.base.typ]
}

// Event.time returns the timestamp of the event.
export function (e: Event).time() -> Time {
    return e.base.time
}

// Event.task returns the ID of the task that was executing when
// this event happened. It describes part of the execution context
// for this event.
// Note that for task state transitions this always refers to the
// state before the transition. For example, if a task is just
// starting to run on this thread and/or proc, then this will return
// NoGoroutine. In this case, the task starting to run will be
// can be found at Event.StateTransition().Resource.
export function (e: Event).goroutine() -> GoID {
    return e.ctx.g
}

// Event.proc returns the ID of the proc this event event pertains to.
// Note that for proc state transitions this always refers to the
// state before the transition. For example, if a proc is just
// starting to run on this thread, then this will return NoProc.
export function (e: Event).proc() -> ProcID {
    return e.ctx.p
}

// Event.thread returns the ID of the thread this event pertains to.
// Note that for thread state transitions this always refers to the
// state before the transition. For example, if a thread is just
// starting to run, then this will return NoThread.
// Note: tracking thread state is not currently supported, so this
// will always return a valid thread ID. However thread state transitions
// may be tracked in the future, and callers must be robust to this
// possibility.
export function (e: Event).thread() -> ThreadID {
    return e.ctx.m
}

// Event.stack returns a handle to a stack associated with the event.
// This represents a stack trace at the current moment in time for
// the current execution context.
export function (e: Event).stack() -> Stack {
    if e.base.typ == EV_SYNC {
        return no_stack
    }
    if e.base.typ == tracev2::EV_CPU_SAMPLE {
        return Stack { table: e.table, id: e.base.args[0] as StackID }
    }
    let spec = tracev2::specs()[e.base.typ]
    if spec.stack_i_ds.length() == 0 {
        return no_stack
    }
    let id = e.base.args[spec.stack_i_ds[0] - 1] as StackID
    if id == 0 {
        return no_stack
    }
    return Stack { table: e.table, id: id }
}

// Event.metric returns details about a Metric event.
// Panics if Kind != EventMetric.
export function (e: Event).metric() -> Metric {
    if e.kind() != EVENT_METRIC {
        panic("Metric called on non-Metric event")
    }
    let mutable m = Metric {}
    when e.base.typ is {
        tracev2::EV_PROCS_CHANGE => {
            m.name = "/sched/gomaxprocs:threads"
            m.value = uint64_value(e.base.args[0])
        }
        tracev2::EV_HEAP_ALLOC => {
            m.name = "/memory/classes/heap/objects:bytes"
            m.value = uint64_value(e.base.args[0])
        }
        tracev2::EV_HEAP_GOAL => {
            m.name = "/gc/heap/goal:bytes"
            m.value = uint64_value(e.base.args[0])
        }
        _ => {
            panic(fmt::sprintf("internal error: unexpected wire-format event type for Metric kind: %d", e.base.typ))
        }
    }
    return m
}

// Event.label returns details about a Label event.
// Panics if Kind != EventLabel.
export function (mutable e: Event).label() -> Label {
    if e.kind() != EVENT_LABEL {
        panic("Label called on non-Label event")
    }
    if e.base.typ != tracev2::EV_GO_LABEL {
        panic(fmt::sprintf("internal error: unexpected wire-format event type for Label kind: %d", e.base.typ))
    }
    return Label { label: e.table.strings.must_get(e.base.args[0] as StringID), resource: ResourceID { kind: RESOURCE_GOROUTINE, id: e.ctx.g as int64 } }
}

// Event.range returns details about an EventRangeBegin, EventRangeActive, or EventRangeEnd event.
// Panics if Kind != EventRangeBegin, Kind != EventRangeActive, and Kind != EventRangeEnd.
export function (mutable e: Event).range() -> Range {
    {
        let kind = e.kind()
        if kind != EVENT_RANGE_BEGIN and kind != EVENT_RANGE_ACTIVE and kind != EVENT_RANGE_END {
            panic("Range called on non-Range event")
        }
    }
    let mutable r = Range {}
    when e.base.typ is {
        tracev2::EV_STW_BEGIN | tracev2::EV_STW_END => {
            r.name = "stop-the-world (" + e.table.strings.must_get(e.base.args[0] as StringID) + ")"
            r.scope = ResourceID { kind: RESOURCE_GOROUTINE, id: e.goroutine() as int64 }
        }
        tracev2::EV_GC_BEGIN | tracev2::EV_GC_ACTIVE | tracev2::EV_GC_END => {
            r.name = "GC concurrent mark phase"
            r.scope = ResourceID { kind: RESOURCE_NONE }
        }
        tracev2::EV_GC_SWEEP_BEGIN | tracev2::EV_GC_SWEEP_ACTIVE | tracev2::EV_GC_SWEEP_END => {
            r.name = "GC incremental sweep"
            r.scope = ResourceID { kind: RESOURCE_PROC }
            if e.base.typ == tracev2::EV_GC_SWEEP_ACTIVE {
                r.scope.id = e.base.args[0] as int64
            } else {
                r.scope.id = e.proc() as int64
            }
        }
        tracev2::EV_GC_MARK_ASSIST_BEGIN | tracev2::EV_GC_MARK_ASSIST_ACTIVE | tracev2::EV_GC_MARK_ASSIST_END => {
            r.name = "GC mark assist"
            r.scope = ResourceID { kind: RESOURCE_GOROUTINE }
            if e.base.typ == tracev2::EV_GC_MARK_ASSIST_ACTIVE {
                r.scope.id = e.base.args[0] as int64
            } else {
                r.scope.id = e.goroutine() as int64
            }
        }
        _ => {
            panic(fmt::sprintf("internal error: unexpected wire-event type for Range kind: %d", e.base.typ))
        }
    }
    return r
}

// Event.range_attributes returns attributes for a completed range.
// Panics if Kind != EventRangeEnd.
export function (e: Event).range_attributes() -> [RangeAttribute] {
    if e.kind() != EVENT_RANGE_END {
        panic("Range called on non-Range event")
    }
    if e.base.typ != tracev2::EV_GC_SWEEP_END {
        return nil
    }
    return [RangeAttribute { name: "bytes swept", value: uint64_value(e.base.args[0]) }, RangeAttribute { name: "bytes reclaimed", value: uint64_value(e.base.args[1]) }]
}

// Event.task returns details about a TaskBegin or TaskEnd event.
// Panics if Kind != EventTaskBegin and Kind != EventTaskEnd.
export function (mutable e: Event).task() -> Task {
    {
        let kind = e.kind()
        if kind != EVENT_TASK_BEGIN and kind != EVENT_TASK_END {
            panic("Task called on non-Task event")
        }
    }
    let mutable parent_id = NO_TASK
    let mutable typ: string = ""
    when e.base.typ is {
        tracev2::EV_USER_TASK_BEGIN => {
            parent_id = e.base.args[1] as TaskID
            typ = e.table.strings.must_get(e.base.args[2] as StringID)
        }
        tracev2::EV_USER_TASK_END => {
            parent_id = e.base.extra(version::GO122)[0] as TaskID
            typ = e.table.get_extra_string(e.base.extra(version::GO122)[1] as ExtraStringID)
        }
        _ => {
            panic(fmt::sprintf("internal error: unexpected wire-format event type for Task kind: %d", e.base.typ))
        }
    }
    return Task { id: e.base.args[0] as TaskID, parent: parent_id, type: typ }
}

// Event.region returns details about a RegionBegin or RegionEnd event.
// Panics if Kind != EventRegionBegin and Kind != EventRegionEnd.
export function (mutable e: Event).region() -> Region {
    {
        let kind = e.kind()
        if kind != EVENT_REGION_BEGIN and kind != EVENT_REGION_END {
            panic("Region called on non-Region event")
        }
    }
    if e.base.typ != tracev2::EV_USER_REGION_BEGIN and e.base.typ != tracev2::EV_USER_REGION_END {
        panic(fmt::sprintf("internal error: unexpected wire-format event type for Region kind: %d", e.base.typ))
    }
    return Region { task: e.base.args[0] as TaskID, type: e.table.strings.must_get(e.base.args[1] as StringID) }
}

// Event.log returns details about a Log event.
// Panics if Kind != EventLog.
export function (mutable e: Event).log() -> Log {
    if e.kind() != EVENT_LOG {
        panic("Log called on non-Log event")
    }
    if e.base.typ != tracev2::EV_USER_LOG {
        panic(fmt::sprintf("internal error: unexpected wire-format event type for Log kind: %d", e.base.typ))
    }
    return Log { task: e.base.args[0] as TaskID, category: e.table.strings.must_get(e.base.args[1] as StringID), message: e.table.strings.must_get(e.base.args[2] as StringID) }
}

// Event.state_transition returns details about a StateTransition event.
// Panics if Kind != EventStateTransition.
export function (mutable e: Event).state_transition() -> StateTransition {
    if e.kind() != EVENT_STATE_TRANSITION {
        panic("StateTransition called on non-StateTransition event")
    }
    let mutable s = StateTransition {}
    when e.base.typ is {
        tracev2::EV_PROC_START => {
            s = make_proc_state_transition(e.base.args[0] as ProcID, PROC_IDLE, PROC_RUNNING)
        }
        tracev2::EV_PROC_STOP => {
            s = make_proc_state_transition(e.ctx.p, PROC_RUNNING, PROC_IDLE)
        }
        tracev2::EV_PROC_STEAL => {
            let mutable before_state = PROC_RUNNING
            if e.base.extra(version::GO122)[0] as tracev2::ProcStatus == tracev2::PROC_SYSCALL_ABANDONED {
                before_state = PROC_IDLE
            }
            s = make_proc_state_transition(e.base.args[0] as ProcID, before_state, PROC_IDLE)
        }
        tracev2::EV_PROC_STATUS => {
            s = make_proc_state_transition(e.base.args[0] as ProcID, e.base.extra(version::GO122)[0] as ProcState, tracev2_proc_status2_proc_state[e.base.args[1]])
        }
        tracev2::EV_GO_CREATE | tracev2::EV_GO_CREATE_BLOCKED => {
            let mutable status = GO_RUNNABLE
            if e.base.typ == tracev2::EV_GO_CREATE_BLOCKED {
                status = GO_WAITING
            }
            s = make_go_state_transition(e.base.args[0] as GoID, GO_NOT_EXIST, status)
            s.stack = Stack { table: e.table, id: e.base.args[1] as StackID }
        }
        tracev2::EV_GO_CREATE_SYSCALL => {
            s = make_go_state_transition(e.base.args[0] as GoID, GO_NOT_EXIST, GO_SYSCALL)
        }
        tracev2::EV_GO_START => {
            s = make_go_state_transition(e.base.args[0] as GoID, GO_RUNNABLE, GO_RUNNING)
        }
        tracev2::EV_GO_DESTROY => {
            s = make_go_state_transition(e.ctx.g, GO_RUNNING, GO_NOT_EXIST)
        }
        tracev2::EV_GO_DESTROY_SYSCALL => {
            s = make_go_state_transition(e.ctx.g, GO_SYSCALL, GO_NOT_EXIST)
        }
        tracev2::EV_GO_STOP => {
            s = make_go_state_transition(e.ctx.g, GO_RUNNING, GO_RUNNABLE)
            s.reason = e.table.strings.must_get(e.base.args[0] as StringID)
            s.stack = e.stack()
        }
        tracev2::EV_GO_BLOCK => {
            s = make_go_state_transition(e.ctx.g, GO_RUNNING, GO_WAITING)
            s.reason = e.table.strings.must_get(e.base.args[0] as StringID)
            s.stack = e.stack()
        }
        tracev2::EV_GO_UNBLOCK | tracev2::EV_GO_SWITCH | tracev2::EV_GO_SWITCH_DESTROY => {
            s = make_go_state_transition(e.base.args[0] as GoID, GO_WAITING, GO_RUNNABLE)
        }
        tracev2::EV_GO_SYSCALL_BEGIN => {
            s = make_go_state_transition(e.ctx.g, GO_RUNNING, GO_SYSCALL)
            s.stack = e.stack()
        }
        tracev2::EV_GO_SYSCALL_END => {
            s = make_go_state_transition(e.ctx.g, GO_SYSCALL, GO_RUNNING)
        }
        tracev2::EV_GO_SYSCALL_END_BLOCKED => {
            s = make_go_state_transition(e.ctx.g, GO_SYSCALL, GO_RUNNABLE)
        }
        tracev2::EV_GO_STATUS | tracev2::EV_GO_STATUS_STACK => {
            let packed_status = e.base.args[2]
            let from = packed_status >> 32
            let to = packed_status & ((1 << 32) - 1)
            s = make_go_state_transition(e.base.args[0] as GoID, from as GoState, tracev2_go_status2_go_state[to])
            s.stack = e.stack()
        }
        _ => {
            panic(fmt::sprintf("internal error: unexpected wire-format event type for StateTransition kind: %d", e.base.typ))
        }
    }
    return s
}

// Event.sync returns details that are relevant for the following events, up to but excluding the
// next EventSync event.
export function (e: Event).sync() -> Sync {
    if e.kind() != EVENT_SYNC {
        panic("Sync called on non-Sync event")
    }
    let mutable s = Sync { n: e.base.args[0] as integer }
    if e.table != nil {
        let mutable exp_batches = ({string: [ExperimentalBatch]})::new()
        for (exp, batches) in e.table.exp_batches {
            exp_batches[tracev2::experiments()[exp]] = batches
        }
        s.experimental_batches = exp_batches
        if e.table.sync.has_clock_snapshot {
            s.clock_snapshot = &ClockSnapshot { trace: e.table.sync.freq.mul(e.table.sync.snap_time), wall: e.table.sync.snap_wall, mono: e.table.sync.snap_mono }
        }
    }
    return s
}

// Sync contains details potentially relevant to all the following events, up to but excluding
// the next EventSync event.
export struct Sync {
    export n: integer,
    export clock_snapshot: &ClockSnapshot,
    export experimental_batches: {string: [ExperimentalBatch]},
}

// ClockSnapshot represents a near-simultaneous clock reading of several
// different system clocks. The snapshot can be used as a reference to convert
// timestamps to different clocks, which is helpful for correlating timestamps
// with data captured by other tools.
export struct ClockSnapshot {
    export trace: Time,
    export wall: time::Time,
    export mono: uint64,
}

// Event.experimental returns a view of the raw event for an experimental event.
// Panics if Kind != EventExperimental.
export function (e: Event).experimental() -> ExperimentalEvent {
    if e.kind() != EVENT_EXPERIMENTAL {
        panic("Experimental called on non-Experimental event")
    }
    let spec = tracev2::specs()[e.base.typ]
    let arg_names = spec.args[1..]
    return ExperimentalEvent {
        name: spec.name,
        experiment: tracev2::experiments()[spec.experiment],
        args: arg_names,
        table: e.table,
        arg_values: e.base.args[..<arg_names.length()],
    }
}

const EV_SYNC = ~(0 as tracev2::EventType)

let tracev2_type2_kind: [EventKind; 256] = [
    0, 0, 0, 0, 0, 0, 0, EVENT_STACK_SAMPLE, 0, EVENT_METRIC, EVENT_STATE_TRANSITION,
    EVENT_STATE_TRANSITION, EVENT_STATE_TRANSITION, EVENT_STATE_TRANSITION,
    EVENT_STATE_TRANSITION, EVENT_STATE_TRANSITION, EVENT_STATE_TRANSITION,
    EVENT_STATE_TRANSITION, EVENT_STATE_TRANSITION, EVENT_STATE_TRANSITION,
    EVENT_STATE_TRANSITION, EVENT_STATE_TRANSITION, EVENT_STATE_TRANSITION,
    EVENT_STATE_TRANSITION, EVENT_STATE_TRANSITION, EVENT_STATE_TRANSITION, EVENT_RANGE_BEGIN,
    EVENT_RANGE_END, EVENT_RANGE_ACTIVE, EVENT_RANGE_BEGIN, EVENT_RANGE_END,
    EVENT_RANGE_ACTIVE, EVENT_RANGE_BEGIN, EVENT_RANGE_END, EVENT_RANGE_ACTIVE,
    EVENT_RANGE_BEGIN, EVENT_RANGE_END, EVENT_METRIC, EVENT_METRIC, EVENT_LABEL,
    EVENT_TASK_BEGIN, EVENT_TASK_END, EVENT_REGION_BEGIN, EVENT_REGION_END, EVENT_LOG,
    EVENT_STATE_TRANSITION, EVENT_STATE_TRANSITION, EVENT_STATE_TRANSITION,
    EVENT_STATE_TRANSITION, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    EVENT_EXPERIMENTAL, EVENT_EXPERIMENTAL, EVENT_EXPERIMENTAL, EVENT_EXPERIMENTAL,
    EVENT_EXPERIMENTAL, EVENT_EXPERIMENTAL, EVENT_EXPERIMENTAL, EVENT_EXPERIMENTAL,
    EVENT_EXPERIMENTAL, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, EVENT_SYNC
]

let tracev2_go_status2_go_state: [GoState; 5] = [0, GO_RUNNABLE, GO_RUNNING, GO_SYSCALL, GO_WAITING]

let go_state2_tracev2_go_status: [tracev2::GoStatus; 6] = [0, 0, tracev2::GO_RUNNABLE, tracev2::GO_RUNNING, tracev2::GO_WAITING, tracev2::GO_SYSCALL]

let tracev2_proc_status2_proc_state: [ProcState; 5] = [0, PROC_RUNNING, PROC_IDLE, PROC_RUNNING, PROC_IDLE]

let proc_state2_tracev2_proc_status: [tracev2::ProcStatus; 4] = [0, 0, tracev2::PROC_RUNNING, tracev2::PROC_IDLE]

// Event.string returns the event as a human-readable string.
// The format of the string is intended for debugging and is subject to change.
export function (e: Event).string() -> string {
    let mutable sb = strings::Builder {}
    fmt::fprintf(&sb, "M=%d P=%d G=%d", e.thread(), e.proc(), e.goroutine())
    fmt::fprintf(&sb, " %s Time=%d", e.kind(), e.time())
    {
        let kind = e.kind()
        when kind is {
            EVENT_METRIC => {
                let m = e.metric()
                let mutable v = m.value.string()
                if m.value.kind() == VALUE_STRING {
                    v = strconv::quote(v)
                }
                fmt::fprintf(&sb, " Name=%q Value=%s", m.name, m.value)
            }
            EVENT_LABEL => {
                let l = e.label()
                fmt::fprintf(&sb, " Label=%q Resource=%s", l.label, l.resource)
            }
            EVENT_RANGE_BEGIN | EVENT_RANGE_ACTIVE | EVENT_RANGE_END => {
                let r = e.range()
                fmt::fprintf(&sb, " Name=%q Scope=%s", r.name, r.scope)
                if kind == EVENT_RANGE_END {
                    fmt::fprintf(&sb, " Attributes=[")
                    for (i, attr) in e.range_attributes() {
                        if i != 0 {
                            fmt::fprintf(&sb, " ")
                        }
                        fmt::fprintf(&sb, "%q=%s", attr.name, attr.value)
                    }
                    fmt::fprintf(&sb, "]")
                }
            }
            EVENT_TASK_BEGIN | EVENT_TASK_END => {
                let t = e.task()
                fmt::fprintf(&sb, " ID=%d Parent=%d Type=%q", t.id, t.parent, t.type)
            }
            EVENT_REGION_BEGIN | EVENT_REGION_END => {
                let r = e.region()
                fmt::fprintf(&sb, " Task=%d Type=%q", r.task, r.type)
            }
            EVENT_LOG => {
                let l = e.log()
                fmt::fprintf(&sb, " Task=%d Category=%q Message=%q", l.task, l.category, l.message)
            }
            EVENT_STATE_TRANSITION => {
                let s = e.state_transition()
                when s.resource.kind is {
                    RESOURCE_GOROUTINE => {
                        let id = s.resource.goroutine()
                        let (old, new) = s.goroutine()
                        fmt::fprintf(&sb, " GoID=%d %s->%s", id, old, new)
                    }
                    RESOURCE_PROC => {
                        let id = s.resource.proc()
                        let (old, new) = s.proc()
                        fmt::fprintf(&sb, " ProcID=%d %s->%s", id, old, new)
                    }
                }
                fmt::fprintf(&sb, " Reason=%q", s.reason)
                if s.stack != no_stack {
                    fmt::fprintln(&sb)
                    fmt::fprintln(&sb, "TransitionStack=")
                    print_stack(&sb, "\t", s.stack.frames())
                }
            }
            EVENT_EXPERIMENTAL => {
                let r = e.experimental()
                fmt::fprintf(&sb, " Name=%s Args=[", r.name)
                for (i, arg) in r.args {
                    if i != 0 {
                        fmt::fprintf(&sb, ", ")
                    }
                    fmt::fprintf(&sb, "%s=%s", arg, r.arg_value(i).string())
                }
                fmt::fprintf(&sb, "]")
            }
            EVENT_SYNC => {
                let s = e.sync()
                fmt::fprintf(&sb, " N=%d", s.n)
                if s.clock_snapshot != nil {
                    fmt::fprintf(&sb, " Trace=%d Mono=%d Wall=%s", s.clock_snapshot.trace, s.clock_snapshot.mono, s.clock_snapshot.wall.format(time::RFC3339_NANO))
                }
            }
        }
    }
    {
        let stk = e.stack()
        if stk != no_stack {
            fmt::fprintln(&sb)
            fmt::fprintln(&sb, "Stack=")
            print_stack(&sb, "\t", stk.frames())
        }
    }
    return sb.string()
}

// Event.validate_table_i_ds checks to make sure lookups in e.table
// will work.
function (mutable e: Event).validate_table_i_ds() -> Error {
    if e.base.typ == EV_SYNC {
        return nil
    }
    let spec = tracev2::specs()[e.base.typ]
    for i in spec.stack_i_ds {
        let id = e.base.args[i - 1] as StackID
        let (_, ok) = e.table.stacks.get(id)
        if not ok {
            return fmt::errorf("found invalid stack ID %d for event %s", id, spec.name)
        }
    }
    for i in spec.string_i_ds {
        let id = e.base.args[i - 1] as StringID
        let (_, ok) = e.table.strings.get(id)
        if not ok {
            return fmt::errorf("found invalid string ID %d for event %s", id, spec.name)
        }
    }
    return nil
}

function sync_event(table: &EvTable, ts: Time, n: integer) -> Event {
    let mutable ev = Event { table: table, ctx: SchedCtx { g: NO_GOROUTINE, p: NO_PROC, m: NO_THREAD }, base: BaseEvent { typ: EV_SYNC, time: ts } }
    ev.base.args[0] = n as uint64
    return ev
}
