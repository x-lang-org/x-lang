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

// Translated from go1.27.5 src/internal/trace/traceviewer/format/format.go
module format

export struct Data {
    export events: [&Event],
    export frames: {string: Frame},
    export time_unit: string,
}

export struct Event {
    export name: string,
    export phase: string,
    export scope: string,
    export time: float,
    export dur: float,
    export pid: uint64,
    export tid: uint64,
    export id: uint64,
    export bind_point: string,
    export stack: integer,
    export end_stack: integer,
    export arg: any,
    export cname: string,
    export category: string,
}

export struct Frame {
    export name: string,
    export parent: integer,
}

export struct NameArg {
    export name: string,
}

export struct BlockedArg {
    export blocked: string,
}

export struct SortIndexArg {
    export index: integer,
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
    export thread_id: uint64,
    export proc_id: uint64,
}
