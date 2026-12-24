// X standard library compatibility layer: Go runtime/trace (module rtrace)
//
// Real event tracing with a documented minimal text format:
//
//   x-trace v1
//   start_wall_ns: <unix ns at Start>
//   duration_ns: <monotonic elapsed ns>
//   events: <count>
//   <offset_ns>\t<kind>\t<category>\t<task_id>\t<escaped message>
//
//   * Start(w)/Stop(): Start enables tracing to the writer handle and records
//     the monotonic/wall start times; Stop writes the captured annotations
//     (Log/Logf, task begin/end, region begin/end) with real monotonic
//     offsets to w.  IsEnabled reflects active tracing or flight recorders.
//   * Task/StartRegion/WithRegion allocate ids, attach task ids to contexts
//     and emit begin/end events; Region.End measures real elapsed duration.
//   * FlightRecorder implements a bounded window (MaxBytes, MinAge defaults
//     10 MiB / 10 s), trims old events from the front, records annotation
//     events while active, and WriteTo snapshots a valid trace to a writer.
//   * Logf supports %v, %s, %d, %f and %% substitution.
//
// X profiles/traces do not target Go's internal binary trace format; the
// output above is a self-describing real capture of the events that occurred.

module rtrace

import bytes
import context
import errors
import io
import lists
import time

record GoTraceEvent {
    offset_ns: integer,
    kind: string,
    category: string,
    message: string,
    task_id: integer,
}

record GoTraceTask {
    id: integer,
    task_type: string,
    start_ns: integer,
    ended: boolean,
}

record GoTraceRegion {
    id: integer,
    region_type: string,
    start_ns: integer,
    ended: boolean,
    task_id: integer,
}

record GoTraceFlightRecorderConfig {
    max_bytes: integer,
    min_age: Duration,
}

record GoTraceFlightRecorder {
    id: integer,
    config: GoTraceFlightRecorderConfig,
    max_bytes: integer,
    min_age_ns: integer,
    enabled: boolean,
    start_ns: integer,
    start_wall_ns: integer,
    events: [GoTraceEvent],
}

record GoTraceState {
    enabled: boolean,
    handle: integer,
    start_ns: integer,
    start_wall_ns: integer,
    events: [GoTraceEvent],
    next_id: integer,
    recorders: [GoTraceFlightRecorder],
}

constant RTRACE_STATE = GoTraceState(
    enabled: false,
    handle: 0,
    start_ns: 0,
    start_wall_ns: 0,
    events: [],
    next_id: 1,
    recorders: [])

constant RTRACE_TASK_KEY = "runtime/trace.taskID"

// ---- state helpers ----

function rtrace_state_append(mutable state: GoTraceState, event: GoTraceEvent) {
    state.events.push(event)
}

function rtrace_state_start(mutable state: GoTraceState, handle: integer, start_ns: integer, wall_ns: integer) {
    state.enabled = true
    state.handle = handle
    state.start_ns = start_ns
    state.start_wall_ns = wall_ns
    state.events = []
}

function rtrace_state_stop(mutable state: GoTraceState) {
    state.enabled = false
    state.handle = 0
    state.start_ns = 0
    state.start_wall_ns = 0
    state.events = []
}

function rtrace_next_id(mutable state: GoTraceState) -> integer {
    let id = state.next_id
    state.next_id = id + 1
    return id
}

function rtrace_state_add_recorder(mutable state: GoTraceState, recorder: GoTraceFlightRecorder) {
    state.recorders.push(recorder)
}

function rtrace_state_remove_recorder(mutable state: GoTraceState, id: integer) {
    let mutable i = 0
    while i < state.recorders.length() {
        if state.recorders[i].id == id then {
            let removed = lists.remove(state.recorders, i)
            return
        }
        i += 1
    }
}

function rtrace_recorder_set_started(mutable recorder: GoTraceFlightRecorder, start_ns: integer, wall_ns: integer) {
    recorder.enabled = true
    recorder.start_ns = start_ns
    recorder.start_wall_ns = wall_ns
    recorder.events = []
}

function rtrace_recorder_set_stopped(mutable recorder: GoTraceFlightRecorder) {
    recorder.enabled = false
    recorder.events = []
}

function rtrace_recorder_push(mutable recorder: GoTraceFlightRecorder, event: GoTraceEvent) {
    recorder.events.push(event)
    // Drop events older than MinAge relative to the newest event.
    let newest = event.offset_ns
    let mutable drop = 0
    while drop < recorder.events.length() and recorder.events[drop].offset_ns < newest - recorder.min_age_ns {
        drop += 1
    }
    let mutable dropped = 0
    while dropped < drop {
        let removed = lists.remove(recorder.events, 0)
        dropped += 1
    }
    // Enforce MaxBytes by evicting the oldest events.
    let mutable total = 0
    let mutable i = 0
    while i < recorder.events.length() {
        let e = recorder.events[i]
        total += 64 + e.kind.length() + e.category.length() + e.message.length()
        i += 1
    }
    while total > recorder.max_bytes and recorder.events.length() > 0 {
        let oldest = recorder.events[0]
        total -= 64 + oldest.kind.length() + oldest.category.length() + oldest.message.length()
        let removed = lists.remove(recorder.events, 0)
    }
}

function rtrace_task_from_context(ctx: Context) -> integer {
    let found = context.value(ctx, RTRACE_TASK_KEY)
    when found is {
        Option.some(value: entry) => {
            return entry.integer_value
        }
        Option.none => {}
    }
    return 0
}

function rtrace_emit(kind: string, category: string, message: string, task_id: integer) {
    let now = _runtime_time_monotonic_ns()
    if RTRACE_STATE.enabled then {
        rtrace_state_append(RTRACE_STATE, GoTraceEvent(
            offset_ns: now - RTRACE_STATE.start_ns,
            kind: kind,
            category: category,
            message: message,
            task_id: task_id))
    }
    let mutable i = 0
    while i < RTRACE_STATE.recorders.length() {
        let recorder = RTRACE_STATE.recorders[i]
        if recorder.enabled then {
            rtrace_recorder_push(recorder, GoTraceEvent(
                offset_ns: now - recorder.start_ns,
                kind: kind,
                category: category,
                message: message,
                task_id: task_id))
        }
        i += 1
    }
}

// ---- formatting ----

function rtrace_any_string(value: any) -> string {
    return "{value}"
}

function rtrace_escape(text: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < text.length() {
        let code = text[i] as integer
        if code == 10 then {
            out.append_string("\\n")
        } else if code == 13 then {
            out.append_string("\\r")
        } else if code == 9 then {
            out.append_string("\\t")
        } else if code == 92 then {
            out.append_string("\\\\")
        } else {
            out.append_char(text[i])
        }
        i += 1
    }
    return out.to_string()
}

function rtrace_format(format: string, args: [any]) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    let mutable arg_index = 0
    while i < format.length() {
        let ch = format[i]
        if (ch as integer) == 37 and i + 1 < format.length() then {
            let spec = format[i + 1]
            let code = spec as integer
            if code == 37 then {
                out.append_char('%')
                i += 2
            } else if code == 118 or code == 115 or code == 100 or code == 102 then {
                if arg_index < args.length() then {
                    out.append_string(rtrace_any_string(args[arg_index]))
                    arg_index += 1
                } else {
                    out.append_string("%!")
                    out.append_char(spec)
                }
                i += 2
            } else {
                out.append_char(ch)
                i += 1
            }
        } else {
            out.append_char(ch)
            i += 1
        }
    }
    return out.to_string()
}

// ---- trace file encoding ----

function rtrace_build_trace(start_wall_ns: integer, duration_ns: integer, events: [GoTraceEvent]) -> Bytes {
    let mutable out = new_string_builder()
    out.append_string("x-trace v1\n")
    out.append_string("start_wall_ns: {start_wall_ns}\n")
    out.append_string("duration_ns: {duration_ns}\n")
    out.append_string("events: {events.length()}\n")
    let mutable i = 0
    while i < events.length() {
        let e = events[i]
        out.append_string("{e.offset_ns}\t{e.kind}\t{e.category}\t{e.task_id}\t{rtrace_escape(e.message)}\n")
        i += 1
    }
    return bytes.from_string(out.to_string())
}

// ---- top-level tracing ----

function rtrace_start(handle: integer) -> Result<unit, Error> {
    if RTRACE_STATE.enabled then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.already_exists,
            message: "trace: tracing already enabled"))
    }
    let start_ns = _runtime_time_monotonic_ns()
    let wall_ns = _runtime_time_wall_ns()
    rtrace_state_start(RTRACE_STATE, handle, start_ns, wall_ns)
    return Result.ok(value: ())
}

function rtrace_stop() {
    if not RTRACE_STATE.enabled then {
        return
    }
    let now = _runtime_time_monotonic_ns()
    let mutable duration = now - RTRACE_STATE.start_ns
    if duration < 0 then {
        duration = 0
    }
    let handle = RTRACE_STATE.handle
    let wall = RTRACE_STATE.start_wall_ns
    let events = RTRACE_STATE.events
    let data = rtrace_build_trace(wall, duration, events)
    rtrace_state_stop(RTRACE_STATE)
    let result = io.write_all(handle, data)
    when result is {
        Result.ok(value: ok) => {}
        Result.error(problem: e) => {}
    }
}

function rtrace_is_enabled() -> boolean {
    if RTRACE_STATE.enabled then {
        return true
    }
    return RTRACE_STATE.recorders.length() > 0
}

// ---- annotations ----

function rtrace_log(ctx: Context, category: string, message: string) {
    if not rtrace_is_enabled() then {
        return
    }
    rtrace_emit("log", category, message, rtrace_task_from_context(ctx))
}

function rtrace_logf(ctx: Context, category: string, format: string, args: [any]) {
    if not rtrace_is_enabled() then {
        return
    }
    let message = rtrace_format(format, args)
    rtrace_emit("log", category, message, rtrace_task_from_context(ctx))
}

function rtrace_new_task(ctx: Context, task_type: string) -> (Context, GoTraceTask) {
    let id = rtrace_next_id(RTRACE_STATE)
    let start_ns = _runtime_time_monotonic_ns()
    rtrace_emit("task_begin", task_type, "", id)
    let task_ctx = context.with_value(ctx, RTRACE_TASK_KEY, context.integer_value(id))
    return (task_ctx, GoTraceTask(id: id, task_type: task_type, start_ns: start_ns, ended: false))
}

function rtrace_task_end(mutable task: GoTraceTask) {
    if task.ended then {
        return
    }
    task.ended = true
    let now = _runtime_time_monotonic_ns()
    let mutable duration = now - task.start_ns
    if duration < 0 then {
        duration = 0
    }
    rtrace_emit("task_end", task.task_type, "duration_ns={duration}", task.id)
}

function rtrace_start_region(ctx: Context, region_type: string) -> GoTraceRegion {
    let task_id = rtrace_task_from_context(ctx)
    if not rtrace_is_enabled() then {
        return GoTraceRegion(id: 0, region_type: region_type, start_ns: 0, ended: true, task_id: task_id)
    }
    let id = rtrace_next_id(RTRACE_STATE)
    let start_ns = _runtime_time_monotonic_ns()
    rtrace_emit("region_begin", region_type, "", task_id)
    return GoTraceRegion(id: id, region_type: region_type, start_ns: start_ns, ended: false, task_id: task_id)
}

function rtrace_region_end(mutable region: GoTraceRegion) {
    if region.ended or region.id == 0 then {
        return
    }
    region.ended = true
    let now = _runtime_time_monotonic_ns()
    let mutable duration = now - region.start_ns
    if duration < 0 then {
        duration = 0
    }
    rtrace_emit("region_end", region.region_type, "duration_ns={duration}", region.task_id)
}

function rtrace_with_region(ctx: Context, region_type: string, f: function() -> unit) {
    let mutable region = rtrace_start_region(ctx, region_type)
    try {
        f()
    } catch problem {
        rtrace_region_end(region)
        throw problem
    }
    rtrace_region_end(region)
}

// ---- flight recorder ----

function rtrace_new_flight_recorder(config: GoTraceFlightRecorderConfig) -> GoTraceFlightRecorder {
    let mutable max_bytes = config.max_bytes
    if max_bytes <= 0 then {
        max_bytes = 10485760
    }
    let mutable min_age_ns = config.min_age.nanoseconds
    if min_age_ns <= 0 then {
        min_age_ns = 10000000000
    }
    let id = rtrace_next_id(RTRACE_STATE)
    return GoTraceFlightRecorder(
        id: id,
        config: config,
        max_bytes: max_bytes,
        min_age_ns: min_age_ns,
        enabled: false,
        start_ns: 0,
        start_wall_ns: 0,
        events: [])
}

function rtrace_flight_recorder_start(mutable recorder: GoTraceFlightRecorder) -> Result<unit, Error> {
    if recorder.enabled then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.already_exists,
            message: "cannot enable a enabled flight recorder"))
    }
    let start_ns = _runtime_time_monotonic_ns()
    let wall_ns = _runtime_time_wall_ns()
    rtrace_recorder_set_started(recorder, start_ns, wall_ns)
    rtrace_state_add_recorder(RTRACE_STATE, recorder)
    return Result.ok(value: ())
}

function rtrace_flight_recorder_stop(mutable recorder: GoTraceFlightRecorder) {
    if not recorder.enabled then {
        return
    }
    rtrace_state_remove_recorder(RTRACE_STATE, recorder.id)
    rtrace_recorder_set_stopped(recorder)
}

function rtrace_flight_recorder_enabled(recorder: GoTraceFlightRecorder) -> boolean {
    return recorder.enabled
}

function rtrace_flight_recorder_write_to(recorder: GoTraceFlightRecorder, handle: integer) -> Result<integer, Error> {
    if not recorder.enabled then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_state,
            message: "cannot snapshot a disabled flight recorder"))
    }
    let now = _runtime_time_monotonic_ns()
    let mutable duration = now - recorder.start_ns
    if duration < 0 then {
        duration = 0
    }
    let data = rtrace_build_trace(recorder.start_wall_ns, duration, recorder.events)
    let count = bytes.length(data)
    let written = io.write_all(handle, data)
    when written is {
        Result.ok(value: ok) => {
            return Result.ok(value: count)
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
    return Result.error(problem: errors.new(
        kind: ErrorKind.io_failure,
        message: "flight recorder write failed"))
}

function rtrace_flight_recorder_count(recorder: GoTraceFlightRecorder) -> integer {
    return recorder.events.length()
}
