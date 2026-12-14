// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/trace/traceviewer/emitter.go
module traceviewer

import encoding.json
import fmt
import internal.trace
import internal.trace.traceviewer.format
import io
import strconv
import time

export struct TraceConsumer {
    export consume_time_unit: (string) -> unit,
    export consume_viewer_event: (&format::Event, boolean) -> unit,
    export consume_viewer_frame: (string, format::Frame) -> unit,
    export flush: () -> unit,
}

// viewer_data_trace_consumer returns a TraceConsumer that writes to w. The
// startIdx and endIdx are used for splitting large traces. They refer to
// indexes in the traceEvents output array, not the events in the trace input.
export function viewer_data_trace_consumer(w: io::Writer, start_idx: int64, end_idx: int64) -> TraceConsumer {
    let mutable all_frames = ({string: format::Frame})::new()
    let mutable required_frames = ({string: format::Frame})::new()
    let mutable enc = json::new_encoder(w)
    let mutable written = 0
    let mutable index = (-1) as int64
    io::write_string(w, "{")
    return TraceConsumer {
        consume_time_unit: function(unit_val: string) {
            io::write_string(w, "\"displayTimeUnit\":")
            enc.encode(unit_val)
            io::write_string(w, ",")
        },
        consume_viewer_event: function(v: &format::Event, required: boolean) {
            index += 1
            if not required and (index < start_idx or index > end_idx) {
                return
            }
            walk_stack_frames(all_frames, v.stack, function(id: integer) {
                let s = strconv::itoa(id)
                required_frames[s] = all_frames[s]
            })
            walk_stack_frames(all_frames, v.end_stack, function(id: integer) {
                let s = strconv::itoa(id)
                required_frames[s] = all_frames[s]
            })
            if written == 0 {
                io::write_string(w, "\"traceEvents\": [")
            }
            if written > 0 {
                io::write_string(w, ",")
            }
            enc.encode(v)
            written += 1
        },
        consume_viewer_frame: function(k: string, v: format::Frame) {
            all_frames[k] = v
        },
        flush: function() {
            io::write_string(w, "], \"stackFrames\":")
            enc.encode(required_frames)
            io::write_string(w, "}")
        },
    }
}

export function splitting_trace_consumer(max: integer) -> (&Splitter, TraceConsumer) {
    struct EventSz {
        export time: float,
        export sz: integer,
        export frames: [integer],
    }
    let mutable data = format::Data { frames: ({string: format::Frame})::new() }
    let mutable all_frames = ({string: format::Frame})::new()
    let mutable sizes: [EventSz] = nil
    let mutable cw = CountingWriter {}
    let mutable s = &Splitter {}
    return (s, TraceConsumer {
        consume_time_unit: function(unit_val: string) {
            data.time_unit = unit_val
        },
        consume_viewer_event: function(v: &format::Event, required: boolean) {
            if required {
                data.events = data.events.appending(v)
                walk_stack_frames(all_frames, v.stack, function(id: integer) {
                    let s = strconv::itoa(id)
                    data.frames[s] = all_frames[s]
                })
                walk_stack_frames(all_frames, v.end_stack, function(id: integer) {
                    let s = strconv::itoa(id)
                    data.frames[s] = all_frames[s]
                })
                return
            }
            let mutable enc = json::new_encoder(&cw)
            enc.encode(v)
            let mutable size = EventSz { time: v.time, sz: cw.size + 1 }
            walk_stack_frames(all_frames, v.stack, function(id: integer) {
                size.frames = size.frames.appending(id)
            })
            walk_stack_frames(all_frames, v.end_stack, function(id: integer) {
                size.frames = size.frames.appending(id)
            })
            sizes = sizes.appending(size)
            cw.size = 0
        },
        consume_viewer_frame: function(k: string, v: format::Frame) {
            all_frames[k] = v
        },
        flush: function() {
            cw.size = 0
            let mutable enc = json::new_encoder(&cw)
            enc.encode(data)
            let required_size = cw.size
            let mutable start = 0
            let mutable events_size = 0
            let mutable frames = ({string: format::Frame})::new()
            let mutable frames_size = 0
            for (i, ev) in sizes {
                events_size += ev.sz
                for id in ev.frames {
                    let s = strconv::itoa(id)
                    let (_, ok) = frames[s]
                    if ok {
                        continue
                    }
                    let f = all_frames[s]
                    frames[s] = f
                    frames_size += stack_frame_encoded_size(id as uint, f)
                }
                let total = required_size + frames_size + events_size
                if total < max {
                    continue
                }
                let start_time = (sizes[start].time * 1000) as time::Duration
                let end_time = (ev.time * 1000) as time::Duration
                s.ranges = s.ranges.appending(Range {
                    name: fmt::sprintf("%v-%v", start_time, end_time),
                    start: start,
                    end: i + 1,
                    start_time: start_time as int64,
                    end_time: end_time as int64,
                })
                start = i + 1
                frames = ({string: format::Frame})::new()
                frames_size = 0
                events_size = 0
            }
            if s.ranges.length() <= 1 {
                s.ranges = nil
                return
            }
            {
                let end = sizes.length() - 1
                if start < end {
                    s.ranges = s.ranges.appending(Range {
                        name: fmt::sprintf("%v-%v", (sizes[start].time * 1000) as time::Duration, (sizes[end].time * 1000) as time::Duration),
                        start: start,
                        end: end,
                        start_time: (sizes[start].time * 1000) as int64,
                        end_time: (sizes[end].time * 1000) as int64,
                    })
                }
            }
        },
    })
}

struct Splitter {
    export ranges: [Range],
}

struct CountingWriter {
    size: integer,
}

export function (mutable cw: &CountingWriter).write(data: [byte]) -> (integer, Error) {
    cw.size += data.length()
    return (data.length(), nil)
}

function stack_frame_encoded_size(mutable id: uint, mutable f: format::Frame) -> integer {
    const BASE_SIZE = "\"".length() + "\":{\"name\":\"".length() + "\"},".length()
    // Don't count the trailing quote on the name, as that is
    // counted in baseSize.
    const PARENT_BASE_SIZE = ",\"parent\":".length()
    let mutable size = BASE_SIZE
    size += f.name.length()
    while id > 0 {
        size += 1
        id /= 10
    }
    if f.parent > 0 {
        size += PARENT_BASE_SIZE
        while f.parent > 0 {
            size += 1
            f.parent /= 10
        }
    }
    return size
}

// walk_stack_frames calls fn for id and all of its parent frames from allFrames.
export function walk_stack_frames(all_frames: {string: format::Frame}, mutable id: integer, fn: (integer) -> unit) {
    while id != 0 {
        let (f, ok) = all_frames[strconv::itoa(id)]
        if not ok {
            break
        }
        fn(id)
        id = f.parent
    }
}

export type Mode = integer

export const MODE_GOROUTINE_ORIENTED: Mode = 1

export const MODE_TASK_ORIENTED: Mode = 2

export const MODE_THREAD_ORIENTED: Mode = 4

// new_emitter returns a new Emitter that writes to c. The rangeStart and
// rangeEnd args are used for splitting large traces.
export function new_emitter(c: TraceConsumer, range_start: time::Duration, range_end: time::Duration) -> &Emitter {
    c.consume_time_unit("ns")
    return &Emitter {
        c: c,
        range_start: range_start,
        range_end: range_end,
        frame_tree: FrameNode { children: ({uint64: FrameNode})::new() },
        resources: ({uint64: string})::new(),
        tasks: ({uint64: Task})::new(),
    }
}

export struct Emitter {
    c: TraceConsumer,
    range_start: time::Duration,
    range_end: time::Duration,
    heap_stats: HeapStats,
    prev_heap_stats: HeapStats,
    gstates: [int64; G_STATE_COUNT],
    prev_gstates: [int64; G_STATE_COUNT],
    thread_stats: [int64; THREAD_STATE_COUNT],
    prev_thread_stats: [int64; THREAD_STATE_COUNT],
    gomaxprocs_field: uint64,
    frame_tree: FrameNode,
    frame_seq: integer,
    arrow_seq: uint64,
    filter: (uint64) -> boolean,
    resource_type: string,
    resources: {uint64: string},
    focus_resource: uint64,
    tasks: {uint64: Task},
    async_slice_seq: uint64,
}

struct Task {
    name: string,
    sort_index: integer,
}

export function (mutable e: &Emitter).gomaxprocs(v: uint64) {
    if v > e.gomaxprocs_field {
        e.gomaxprocs_field = v
    }
}

export function (mutable e: &Emitter).resource(id: uint64, name: string) {
    if e.filter != nil and not e.filter(id) {
        return
    }
    e.resources[id] = name
}

export function (mutable e: &Emitter).set_resource_type(name: string) {
    e.resource_type = name
}

export function (mutable e: &Emitter).set_resource_filter(filter: (uint64) -> boolean) {
    e.filter = filter
}

export function (mutable e: &Emitter).task(id: uint64, name: string, sort_index: integer) {
    e.tasks[id] = Task { name: name, sort_index: sort_index }
}

export function (mutable e: &Emitter).slice(s: SliceEvent) {
    if e.filter != nil and not e.filter(s.resource) {
        return
    }
    e.slice_inner(s, format::PROCS_SECTION, "")
}

export function (mutable e: &Emitter).task_slice(s: SliceEvent) {
    e.slice_inner(s, format::TASKS_SECTION, pick_task_color(s.resource))
}

function (mutable e: &Emitter).slice_inner(s: SliceEvent, section_id: uint64, cname: string) {
    if not e.ts_within_range(s.ts) and not e.ts_within_range(s.ts + s.dur) {
        return
    }
    e.optional_event(&format::Event {
        name: s.name,
        phase: "X",
        time: viewer_time(s.ts),
        dur: viewer_time(s.dur),
        pid: section_id,
        tid: s.resource,
        stack: s.stack,
        end_stack: s.end_stack,
        arg: s.arg,
        cname: cname,
    })
}

export struct SliceEvent {
    export name: string,
    export ts: time::Duration,
    export dur: time::Duration,
    export resource: uint64,
    export stack: integer,
    export end_stack: integer,
    export arg: any,
}

export function (mutable e: &Emitter).async_slice(s: AsyncSliceEvent) {
    if not e.ts_within_range(s.slice_event.ts) and not e.ts_within_range(s.slice_event.ts + s.slice_event.dur) {
        return
    }
    if e.filter != nil and not e.filter(s.slice_event.resource) {
        return
    }
    let mutable cname = ""
    if s.task_color_index != 0 {
        cname = pick_task_color(s.task_color_index)
    }
    e.async_slice_seq += 1
    e.optional_event(&format::Event {
        category: s.category,
        name: s.slice_event.name,
        phase: "b",
        time: viewer_time(s.slice_event.ts),
        tid: s.slice_event.resource,
        id: e.async_slice_seq,
        scope: s.scope,
        stack: s.slice_event.stack,
        cname: cname,
    })
    e.optional_event(&format::Event {
        category: s.category,
        name: s.slice_event.name,
        phase: "e",
        time: viewer_time(s.slice_event.ts + s.slice_event.dur),
        tid: s.slice_event.resource,
        id: e.async_slice_seq,
        scope: s.scope,
        stack: s.slice_event.end_stack,
        arg: s.slice_event.arg,
        cname: cname,
    })
}

export struct AsyncSliceEvent {
    export slice_event: SliceEvent,
    export category: string,
    export scope: string,
    export task_color_index: uint64,
}

export function (mutable e: &Emitter).instant(i: InstantEvent) {
    if not e.ts_within_range(i.ts) {
        return
    }
    if e.filter != nil and not e.filter(i.resource) {
        return
    }
    let cname = ""
    e.optional_event(&format::Event {
        name: i.name,
        category: i.category,
        phase: "I",
        scope: "t",
        time: viewer_time(i.ts),
        pid: format::PROCS_SECTION,
        tid: i.resource,
        stack: i.stack,
        cname: cname,
        arg: i.arg,
    })
}

export struct InstantEvent {
    export ts: time::Duration,
    export name: string,
    export category: string,
    export resource: uint64,
    export stack: integer,
    export arg: any,
}

export function (mutable e: &Emitter).arrow(a: ArrowEvent) {
    if e.filter != nil and (not e.filter(a.from_resource) or not e.filter(a.to_resource)) {
        return
    }
    e.arrow_inner(a, format::PROCS_SECTION)
}

export function (mutable e: &Emitter).task_arrow(a: ArrowEvent) {
    e.arrow_inner(a, format::TASKS_SECTION)
}

function (mutable e: &Emitter).arrow_inner(a: ArrowEvent, section_id: uint64) {
    if not e.ts_within_range(a.start) or not e.ts_within_range(a.end) {
        return
    }
    e.arrow_seq += 1
    e.optional_event(&format::Event {
        name: a.name,
        phase: "s",
        tid: a.from_resource,
        pid: section_id,
        id: e.arrow_seq,
        time: viewer_time(a.start),
        stack: a.from_stack,
    })
    e.optional_event(&format::Event {
        name: a.name,
        phase: "t",
        tid: a.to_resource,
        pid: section_id,
        id: e.arrow_seq,
        time: viewer_time(a.end),
    })
}

export struct ArrowEvent {
    export name: string,
    export start: time::Duration,
    export end: time::Duration,
    export from_resource: uint64,
    export from_stack: integer,
    export to_resource: uint64,
}

export function (e: &Emitter).event(ev: &format::Event) {
    e.c.consume_viewer_event(ev, true)
}

export function (mutable e: &Emitter).heap_alloc(ts: time::Duration, v: uint64) {
    e.heap_stats.heap_alloc = v
    e.emit_heap_counters(ts)
}

export function (mutable e: &Emitter).focus(id: uint64) {
    e.focus_resource = id
}

export function (mutable e: &Emitter).goroutine_transition(ts: time::Duration, from: GState, to: GState) {
    e.gstates[from] -= 1
    e.gstates[to] += 1
    if e.prev_gstates == e.gstates {
        return
    }
    if e.ts_within_range(ts) {
        e.optional_event(&format::Event {
            name: "Goroutines",
            phase: "C",
            time: viewer_time(ts),
            pid: 1,
            arg: &format::GoroutineCountersArg { running: e.gstates[G_RUNNING] as uint64, runnable: e.gstates[G_RUNNABLE] as uint64, gc_waiting: e.gstates[G_WAITING_GC] as uint64 },
        })
    }
    e.prev_gstates = e.gstates
}

export function (mutable e: &Emitter).inc_thread_state_count(ts: time::Duration, state: ThreadState, delta: int64) {
    e.thread_stats[state] += delta
    if e.prev_thread_stats == e.thread_stats {
        return
    }
    if e.ts_within_range(ts) {
        e.optional_event(&format::Event {
            name: "Threads",
            phase: "C",
            time: viewer_time(ts),
            pid: 1,
            arg: &format::ThreadCountersArg { running: e.thread_stats[THREAD_STATE_RUNNING] as int64, in_syscall: e.thread_stats[THREAD_STATE_IN_SYSCALL] as int64 },
        })
    }
    e.prev_thread_stats = e.thread_stats
}

export function (mutable e: &Emitter).heap_goal(ts: time::Duration, mutable v: uint64) {
    // This cutoff at 1 PiB is a Workaround for https://github.com/golang/go/issues/63864.
    // TODO(mknyszek): Remove this once the problem has been fixed.
    const PB = 1 << 50
    if v > PB {
        v = 0
    }
    e.heap_stats.next_gc = v
    e.emit_heap_counters(ts)
}

function (mutable e: &Emitter).emit_heap_counters(ts: time::Duration) {
    if e.prev_heap_stats == e.heap_stats {
        return
    }
    let mutable diff = 0 as uint64
    if e.heap_stats.next_gc > e.heap_stats.heap_alloc {
        diff = e.heap_stats.next_gc - e.heap_stats.heap_alloc
    }
    if e.ts_within_range(ts) {
        e.optional_event(&format::Event {
            name: "Heap",
            phase: "C",
            time: viewer_time(ts),
            pid: 1,
            arg: &format::HeapCountersArg { allocated: e.heap_stats.heap_alloc, next_gc: diff },
        })
    }
    e.prev_heap_stats = e.heap_stats
}

// Emitter.err returns an error if the emitter is in an invalid state.
export function (e: &Emitter).err() -> Error {
    if e.gstates[G_RUNNABLE] < 0 or e.gstates[G_RUNNING] < 0 or e.thread_stats[THREAD_STATE_IN_SYSCALL] < 0 or e.thread_stats[THREAD_STATE_IN_SYSCALL_RUNTIME] < 0 {
        return fmt::errorf("runnable=%d running=%d insyscall=%d insyscallRuntime=%d", e.gstates[G_RUNNABLE], e.gstates[G_RUNNING], e.thread_stats[THREAD_STATE_IN_SYSCALL], e.thread_stats[THREAD_STATE_IN_SYSCALL_RUNTIME])
    }
    return nil
}

function (e: &Emitter).ts_within_range(ts: time::Duration) -> boolean {
    return e.range_start <= ts and ts <= e.range_end
}

// Emitter.optional_event emits ev if it's within the time range of the consumer, i.e.
// the selected trace split range.
export function (e: &Emitter).optional_event(ev: &format::Event) {
    e.c.consume_viewer_event(ev, false)
}

export function (mutable e: &Emitter).flush() {
    e.process_meta(format::STATS_SECTION, "STATS", 0)
    if e.tasks.length() != 0 {
        e.process_meta(format::TASKS_SECTION, "TASKS", 1)
    }
    for (id, task) in e.tasks {
        e.thread_meta(format::TASKS_SECTION, id, task.name, task.sort_index)
    }
    e.process_meta(format::PROCS_SECTION, e.resource_type, 2)
    e.thread_meta(format::PROCS_SECTION, GCP, "GC", -6)
    e.thread_meta(format::PROCS_SECTION, NETPOLL_P, "Network", -5)
    e.thread_meta(format::PROCS_SECTION, TIMER_P, "Timers", -4)
    e.thread_meta(format::PROCS_SECTION, SYSCALL_P, "Syscalls", -3)
    for (id, name) in e.resources {
        let mutable priority = id as integer
        if e.focus_resource != 0 and id == e.focus_resource {
            priority = -2
        }
        e.thread_meta(format::PROCS_SECTION, id, name, priority)
    }
    e.c.flush()
}

function (mutable e: &Emitter).thread_meta(section_id: uint64, tid: uint64, name: string, priority: integer) {
    e.event(&format::Event { name: "thread_name", phase: "M", pid: section_id, tid: tid, arg: &format::NameArg { name: name } })
    e.event(&format::Event {
        name: "thread_sort_index",
        phase: "M",
        pid: section_id,
        tid: tid,
        arg: &format::SortIndexArg { index: priority },
    })
}

function (mutable e: &Emitter).process_meta(section_id: uint64, name: string, priority: integer) {
    e.event(&format::Event { name: "process_name", phase: "M", pid: section_id, arg: &format::NameArg { name: name } })
    e.event(&format::Event {
        name: "process_sort_index",
        phase: "M",
        pid: section_id,
        arg: &format::SortIndexArg { index: priority },
    })
}

// Emitter.stack emits the given frames and returns a unique id for the stack. No
// pointers to the given data are being retained beyond the call to Stack.
export function (mutable e: &Emitter).stack(stk: [trace::StackFrame]) -> integer {
    return e.build_branch(e.frame_tree, stk)
}

// Emitter.build_branch builds one branch in the prefix tree rooted at ctx.frameTree.
function (mutable e: &Emitter).build_branch(mutable parent: FrameNode, mutable stk: [trace::StackFrame]) -> integer {
    if stk.length() == 0 {
        return parent.id
    }
    let last = stk.length() - 1
    let frame = stk[last]
    stk = stk[..<last]
    let (mutable node, ok) = parent.children[frame.pc]
    if not ok {
        e.frame_seq += 1
        node.id = e.frame_seq
        node.children = ({uint64: FrameNode})::new()
        parent.children[frame.pc] = node
        e.c.consume_viewer_frame(strconv::itoa(node.id), format::Frame { name: fmt::sprintf("%v:%v", frame.func, frame.line), parent: parent.id })
    }
    return e.build_branch(node, stk)
}

struct HeapStats {
    heap_alloc: uint64,
    next_gc: uint64,
}

function viewer_time(t: time::Duration) -> float {
    return (t as float) / (time::MICROSECOND as float)
}

export type GState = integer

export const G_DEAD: GState = 0

export const G_RUNNABLE: GState = 1

export const G_RUNNING: GState = 2

export const G_WAITING: GState = 3

export const G_WAITING_GC: GState = 4

const G_STATE_COUNT: GState = 5

export type ThreadState = integer

export const THREAD_STATE_IN_SYSCALL: ThreadState = 0

export const THREAD_STATE_IN_SYSCALL_RUNTIME: ThreadState = 1

export const THREAD_STATE_RUNNING: ThreadState = 2

const THREAD_STATE_COUNT: ThreadState = 3

struct FrameNode {
    id: integer,
    children: {uint64: FrameNode},
}

const COLOR_LIGHT_MAUVE = "thread_state_uninterruptible"

const COLOR_ORANGE = "thread_state_iowait"

const COLOR_SEAFOAM_GREEN = "thread_state_running"

const COLOR_VISTA_BLUE = "thread_state_runnable"

const COLOR_TAN = "thread_state_unknown"

const COLOR_IRIS_BLUE = "background_memory_dump"

const COLOR_MIDNIGHT_BLUE = "light_memory_dump"

const COLOR_DEEP_MAGENTA = "detailed_memory_dump"

const COLOR_BLUE = "vsync_highlight_color"

const COLOR_GREY = "generic_work"

const COLOR_GREEN = "good"

const COLOR_DARK_GOLDENROD = "bad"

const COLOR_PEACH = "terrible"

const COLOR_BLACK = "black"

const COLOR_LIGHT_GREY = "grey"

const COLOR_WHITE = "white"

const COLOR_YELLOW = "yellow"

const COLOR_OLIVE = "olive"

const COLOR_CORNFLOWER_BLUE = "rail_response"

const COLOR_SUNSET_ORANGE = "rail_animation"

const COLOR_TANGERINE = "rail_idle"

const COLOR_SHAMROCK_GREEN = "rail_load"

const COLOR_GREENISH_YELLOW = "startup"

const COLOR_DARK_GREY = "heap_dump_stack_frame"

const COLOR_TAWNY = "heap_dump_child_node_arrow"

const COLOR_LEMON = "cq_build_running"

const COLOR_LIME = "cq_build_passed"

const COLOR_PINK = "cq_build_failed"

const COLOR_SILVER = "cq_build_abandoned"

const COLOR_MANZ_GREEN = "cq_build_attempt_runnig"

const COLOR_KELLY_GREEN = "cq_build_attempt_passed"

const COLOR_ANOTHER_GREY = "cq_build_attempt_failed"

let color_for_task = [
    COLOR_LIGHT_MAUVE, COLOR_ORANGE, COLOR_SEAFOAM_GREEN, COLOR_VISTA_BLUE, COLOR_TAN,
    COLOR_MIDNIGHT_BLUE, COLOR_IRIS_BLUE, COLOR_DEEP_MAGENTA, COLOR_GREEN,
    COLOR_DARK_GOLDENROD, COLOR_PEACH, COLOR_OLIVE, COLOR_CORNFLOWER_BLUE, COLOR_SUNSET_ORANGE,
    COLOR_TANGERINE, COLOR_SHAMROCK_GREEN, COLOR_TAWNY, COLOR_LEMON, COLOR_LIME, COLOR_PINK,
    COLOR_SILVER, COLOR_MANZ_GREEN, COLOR_KELLY_GREEN
]

function pick_task_color(id: uint64) -> string {
    let idx = id % (color_for_task.length() as uint64)
    return color_for_task[idx]
}
