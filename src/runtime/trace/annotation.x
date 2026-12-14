// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/trace/annotation.go
module trace

import context
import fmt
import sync.atomic
import unsafe as _

struct TraceContextKey {}

//go:linkname new_task runtime/trace.NewTask
// new_task creates a task instance with the type taskType and returns
// it along with a Context that carries the task.
// If the input context contains a task, the new task is its subtask.
// The taskType is used to classify task instances. Analysis tools
// like the Go execution tracer may assume there are only a bounded
// number of unique task types in the system.
// The returned Task's `Task.end` method is used to mark the task's end.
// The trace tool measures task latency as the time between task creation
// and when the End method is called, and provides the latency
// distribution per task type.
// If the End method is called multiple times, only the first
// call is used in the latency measurement.
// ctx, task := trace.NewTask(ctx, "awesomeTask")
// trace.WithRegion(ctx, "preparation", prepWork)
// // preparation of the task
// go func() {  // continue processing the task in a separate task.
// defer task.End()
// trace.WithRegion(ctx, "remainingWork", remainingWork)
// }()
export function new_task(pctx: context::Context, task_type: string) -> (context::Context, &Task) {
    let pid = from_context(pctx).id
    let id = new_id()
    user_task_create(id, pid, task_type)
    let s = &Task { id: id }
    return (context::with_value(pctx, TraceContextKey {}, s), s)
}

//go:linkname from_context runtime/trace.fromContext
function from_context(ctx: context::Context) -> &Task {
    {
        let (s, ok) = try_as<&Task>(ctx.value(TraceContextKey {}))
        if ok {
            return s
        }
    }
    return &bg_task
}

// Task is a data type for tracing a user-defined, logical operation.
export struct Task {
    id: uint64,
}

// Task.end marks the end of the operation represented by the `Task`.
export function (t: &Task).end() {
    user_task_end(t.id)
}

//go:linkname last_task_id runtime/trace.lastTaskID
let mutable last_task_id: uint64 = 0

//go:linkname new_id runtime/trace.newID
function new_id() -> uint64 {
    return atomic::add_uint64(&last_task_id, 1)
}

//go:linkname bg_task runtime/trace.bgTask
let mutable bg_task = Task { id: 0 as uint64 }

//go:linkname log runtime/trace.Log
// log emits a one-off event with the given category and message.
// Category can be empty and the API assumes there are only a handful of
// unique categories in the system.
export function log(ctx: context::Context, category: string, message: string) {
    let id = from_context(ctx).id
    user_log(id, category, message)
}

//go:linkname logf runtime/trace.Logf
// logf is like `log`, but the value is formatted using the specified format spec.
export function logf(ctx: context::Context, category: string, format: string, args: [any]...) {
    if is_enabled() {
        let id = from_context(ctx).id
        user_log(id, category, fmt::sprintf(format, args...))
    }
}

const REGION_START_CODE = 0 as uint64

const REGION_END_CODE = 1 as uint64

//go:linkname with_region runtime/trace.WithRegion
// with_region starts a region associated with its calling task, runs fn,
// and then ends the region. If the context carries a task, the region is
// associated with the task. Otherwise, the region is attached to the background
// task.
// The regionType is used to classify regions, so there should be only a
// handful of unique region types.
export function with_region(ctx: context::Context, region_type: string, fn: () -> unit) {
    let id = from_context(ctx).id
    user_region(id, REGION_START_CODE, region_type)
    defer user_region(id, REGION_END_CODE, region_type)
    fn()
}

//go:linkname start_region runtime/trace.StartRegion
// start_region starts a region and returns it.
// The returned Region's `Region.end` method must be called
// from the same task where the region was started.
// Within each task, regions must nest. That is, regions started
// after this region must be ended before this region can be ended.
// Recommended usage is
// defer trace.StartRegion(ctx, "myTracedRegion").End()
export function start_region(ctx: context::Context, region_type: string) -> &Region {
    if not is_enabled() {
        return noop_region
    }
    let id = from_context(ctx).id
    user_region(id, REGION_START_CODE, region_type)
    return &Region { id: id, region_type: region_type }
}

// Region is a region of code whose execution time interval is traced.
export struct Region {
    id: uint64,
    region_type: string,
}

//go:linkname noop_region runtime/trace.noopRegion
let noop_region = &Region {}

// Region.end marks the end of the traced code region.
export function (r: &Region).end() {
    if r == noop_region {
        return
    }
    user_region(r.id, REGION_END_CODE, r.region_type)
}

//go:linkname is_enabled runtime/trace.IsEnabled
// is_enabled reports whether tracing is enabled.
// The information is advisory only. The tracing status
// may have changed by the time this function returns.
export function is_enabled() -> boolean {
    return tracing.enabled.load()
}

//go:linkname user_task_create runtime/trace.userTaskCreate
// emits UserTaskCreate event.
extern function user_task_create(id: uint64, parent_id: uint64, task_type: string)

//go:linkname user_task_end runtime/trace.userTaskEnd
// emits UserTaskEnd event.
extern function user_task_end(id: uint64)

//go:linkname user_region runtime/trace.userRegion
// emits UserRegion event.
extern function user_region(id: uint64, mode: uint64, region_type: string)

//go:linkname user_log runtime/trace.userLog
// emits UserLog event.
extern function user_log(id: uint64, category: string, message: string)
