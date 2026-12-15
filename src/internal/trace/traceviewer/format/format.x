// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package traceviewer provides definitions of the JSON data structures
// used by the Chrome trace viewer.
//
// The official description of the format is in this file:
// https://docs.google.com/document/d/1CvAClvFfyA5R-PhYUmn5OOQtYMH4h6I0nSsKchNAySU/preview
//
// Note: This can't be part of the parent traceviewer package as that would
// throw. go_bootstrap cannot depend on the cgo version of package net in ./make.bash.

// X 0.0.1 — src/internal/trace/traceviewer/format/format.x
module format

export struct Data {
    export events: [&Event] `json:"traceEvents"`,
    export frames: {string: Frame} `json:"stackFrames"`,
    export time_unit: string `json:"displayTimeUnit"`,
}

export struct Event {
    export name: string `json:"name,omitempty"`,
    export phase: string `json:"ph"`,
    export scope: string `json:"s,omitempty"`,
    export time: float `json:"ts"`,
    export dur: float `json:"dur,omitempty"`,
    export pid: uint64 `json:"pid"`,
    export tid: uint64 `json:"tid"`,
    export id: uint64 `json:"id,omitempty"`,
    export bind_point: string `json:"bp,omitempty"`,
    export stack: integer `json:"sf,omitempty"`,
    export end_stack: integer `json:"esf,omitempty"`,
    export arg: any `json:"args,omitempty"`,
    export cname: string `json:"cname,omitempty"`,
    export category: string `json:"cat,omitempty"`,
}

export struct Frame {
    export name: string `json:"name"`,
    export parent: integer `json:"parent,omitempty"`,
}

export struct NameArg {
    export name: string `json:"name"`,
}

export struct BlockedArg {
    export blocked: string `json:"blocked"`,
}

export struct SortIndexArg {
    export index: integer `json:"sort_index"`,
}

export struct HeapCountersArg {
    export allocated: uint64,
    export next_gc: uint64,
}

export const PROCS_SECTION = 0

export const STATS_SECTION = 1

export const TASKS_SECTION = 2

export struct GoroutineCountersArg {
    export running: uint64,
    export runnable: uint64,
    export gc_waiting: uint64,
}

export struct ThreadCountersArg {
    export running: int64,
    export in_syscall: int64,
}

export struct SchedCtxArg {
    export thread_id: uint64 `json:"thread,omitempty"`,
    export proc_id: uint64 `json:"proc,omitempty"`,
}
