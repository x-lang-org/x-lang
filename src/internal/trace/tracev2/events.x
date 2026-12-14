// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/trace/tracev2/events.go
module tracev2

export const EV_NONE: EventType = 0

// Structural events.
export const EV_EVENT_BATCH: EventType = 1

export const EV_STACKS: EventType = 2

export const EV_STACK: EventType = 3

export const EV_STRINGS: EventType = 4

export const EV_STRING: EventType = 5

export const EV_CPU_SAMPLES: EventType = 6

export const EV_CPU_SAMPLE: EventType = 7

export const EV_FREQUENCY: EventType = 8

// Procs.
export const EV_PROCS_CHANGE: EventType = 9

export const EV_PROC_START: EventType = 10

export const EV_PROC_STOP: EventType = 11

export const EV_PROC_STEAL: EventType = 12

export const EV_PROC_STATUS: EventType = 13

// Goroutines.
export const EV_GO_CREATE: EventType = 14

export const EV_GO_CREATE_SYSCALL: EventType = 15

export const EV_GO_START: EventType = 16

export const EV_GO_DESTROY: EventType = 17

export const EV_GO_DESTROY_SYSCALL: EventType = 18

export const EV_GO_STOP: EventType = 19

export const EV_GO_BLOCK: EventType = 20

export const EV_GO_UNBLOCK: EventType = 21

export const EV_GO_SYSCALL_BEGIN: EventType = 22

export const EV_GO_SYSCALL_END: EventType = 23

export const EV_GO_SYSCALL_END_BLOCKED: EventType = 24

export const EV_GO_STATUS: EventType = 25

// STW.
export const EV_STW_BEGIN: EventType = 26

export const EV_STW_END: EventType = 27

// GC events.
export const EV_GC_ACTIVE: EventType = 28

export const EV_GC_BEGIN: EventType = 29

export const EV_GC_END: EventType = 30

export const EV_GC_SWEEP_ACTIVE: EventType = 31

export const EV_GC_SWEEP_BEGIN: EventType = 32

export const EV_GC_SWEEP_END: EventType = 33

export const EV_GC_MARK_ASSIST_ACTIVE: EventType = 34

export const EV_GC_MARK_ASSIST_BEGIN: EventType = 35

export const EV_GC_MARK_ASSIST_END: EventType = 36

export const EV_HEAP_ALLOC: EventType = 37

export const EV_HEAP_GOAL: EventType = 38

// Annotations.
export const EV_GO_LABEL: EventType = 39

export const EV_USER_TASK_BEGIN: EventType = 40

export const EV_USER_TASK_END: EventType = 41

export const EV_USER_REGION_BEGIN: EventType = 42

export const EV_USER_REGION_END: EventType = 43

export const EV_USER_LOG: EventType = 44

// Coroutines. Added in Go 1.23.
export const EV_GO_SWITCH: EventType = 45

export const EV_GO_SWITCH_DESTROY: EventType = 46

export const EV_GO_CREATE_BLOCKED: EventType = 47

// GoStatus with stack. Added in Go 1.23.
export const EV_GO_STATUS_STACK: EventType = 48

// Batch event for an experimental batch with a custom format. Added in Go 1.23.
export const EV_EXPERIMENTAL_BATCH: EventType = 49

// Sync batch. Added in Go 1.25. Previously a lone EvFrequency event.
export const EV_SYNC: EventType = 50

export const EV_CLOCK_SNAPSHOT: EventType = 51

// In-band end-of-generation signal. Added in Go 1.26.
// Used in Go 1.25 only internally.
export const EV_END_OF_GENERATION: EventType = 52

export const NUM_EVENTS: EventType = 53

export function (ev: EventType).experimental() -> boolean {
    return ev > MAX_EVENT and ev < MAX_EXPERIMENTAL_EVENT
}

// ALLOC_FREE is the alloc-free events experiment.
export const ALLOC_FREE: Experiment = 1

export const NUM_EXPERIMENTS: Experiment = 2

export function experiments() -> [string] {
    return experiments_inner[..]
}

let experiments_inner = ([string; 2]) { "None", "AllocFree" }

export const MAX_EVENT: EventType = 127

// Experimental heap span events. Added in Go 1.23.
export const EV_SPAN: EventType = 128

export const EV_SPAN_ALLOC: EventType = 129

export const EV_SPAN_FREE: EventType = 130

// Experimental heap object events. Added in Go 1.23.
export const EV_HEAP_OBJECT: EventType = 131

export const EV_HEAP_OBJECT_ALLOC: EventType = 132

export const EV_HEAP_OBJECT_FREE: EventType = 133

// Experimental task stack events. Added in Go 1.23.
export const EV_GOROUTINE_STACK: EventType = 134

export const EV_GOROUTINE_STACK_ALLOC: EventType = 135

export const EV_GOROUTINE_STACK_FREE: EventType = 136

export const MAX_EXPERIMENTAL_EVENT: EventType = 137

export const NUM_EXPERIMENTAL_EVENTS = MAX_EXPERIMENTAL_EVENT - MAX_EVENT

// MAX_TIMED_EVENT_ARGS is the maximum number of arguments for timed events.
export const MAX_TIMED_EVENT_ARGS = 5

export function specs() -> [EventSpec] {
    return specs_inner[..]
}

let specs_inner = ([EventSpec; 137]) { EventSpec {}, EventSpec { name: "EventBatch", args: ["gen", "m", "time", "size"] }, EventSpec { name: "Stacks" }, EventSpec { name: "Stack", args: ["id", "nframes"], is_stack: true }, EventSpec { name: "Strings" }, EventSpec { name: "String", args: ["id"], has_data: true }, EventSpec { name: "CPUSamples" }, EventSpec { name: "CPUSample", args: ["time", "m", "p", "g", "stack"], stack_i_ds: [4] }, EventSpec { name: "Frequency", args: ["freq"] }, EventSpec { name: "ProcsChange", args: ["dt", "procs_value", "stack"], is_timed_event: true, stack_i_ds: [2] }, EventSpec { name: "ProcStart", args: ["dt", "p", "p_seq"], is_timed_event: true }, EventSpec { name: "ProcStop", args: ["dt"], is_timed_event: true }, EventSpec { name: "ProcSteal", args: ["dt", "p", "p_seq", "m"], is_timed_event: true }, EventSpec { name: "ProcStatus", args: ["dt", "p", "pstatus"], is_timed_event: true }, EventSpec { name: "GoCreate", args: ["dt", "new_g", "new_stack", "stack"], is_timed_event: true, stack_i_ds: [3, 2] }, EventSpec { name: "GoCreateSyscall", args: ["dt", "new_g"], is_timed_event: true }, EventSpec { name: "GoStart", args: ["dt", "g", "g_seq"], is_timed_event: true }, EventSpec { name: "GoDestroy", args: ["dt"], is_timed_event: true }, EventSpec { name: "GoDestroySyscall", args: ["dt"], is_timed_event: true }, EventSpec {
    name: "GoStop",
    args: ["dt", "reason_string", "stack"],
    is_timed_event: true,
    stack_i_ds: [2],
    string_i_ds: [1],
}, EventSpec {
    name: "GoBlock",
    args: ["dt", "reason_string", "stack"],
    is_timed_event: true,
    stack_i_ds: [2],
    string_i_ds: [1],
}, EventSpec { name: "GoUnblock", args: ["dt", "g", "g_seq", "stack"], is_timed_event: true, stack_i_ds: [3] }, EventSpec { name: "GoSyscallBegin", args: ["dt", "p_seq", "stack"], is_timed_event: true, stack_i_ds: [2] }, EventSpec { name: "GoSyscallEnd", args: ["dt"], start_ev: EV_GO_SYSCALL_BEGIN, is_timed_event: true }, EventSpec { name: "GoSyscallEndBlocked", args: ["dt"], start_ev: EV_GO_SYSCALL_BEGIN, is_timed_event: true }, EventSpec { name: "GoStatus", args: ["dt", "g", "m", "gstatus"], is_timed_event: true }, EventSpec {
    name: "STWBegin",
    args: ["dt", "kind_string", "stack"],
    is_timed_event: true,
    stack_i_ds: [2],
    string_i_ds: [1],
}, EventSpec { name: "STWEnd", args: ["dt"], start_ev: EV_STW_BEGIN, is_timed_event: true }, EventSpec { name: "GCActive", args: ["dt", "gc_seq"], is_timed_event: true, start_ev: EV_GC_BEGIN }, EventSpec { name: "GCBegin", args: ["dt", "gc_seq", "stack"], is_timed_event: true, stack_i_ds: [2] }, EventSpec { name: "GCEnd", args: ["dt", "gc_seq"], start_ev: EV_GC_BEGIN, is_timed_event: true }, EventSpec { name: "GCSweepActive", args: ["dt", "p"], start_ev: EV_GC_SWEEP_BEGIN, is_timed_event: true }, EventSpec { name: "GCSweepBegin", args: ["dt", "stack"], is_timed_event: true, stack_i_ds: [1] }, EventSpec {
    name: "GCSweepEnd",
    args: ["dt", "swept_value", "reclaimed_value"],
    start_ev: EV_GC_SWEEP_BEGIN,
    is_timed_event: true,
}, EventSpec { name: "GCMarkAssistActive", args: ["dt", "g"], start_ev: EV_GC_MARK_ASSIST_BEGIN, is_timed_event: true }, EventSpec { name: "GCMarkAssistBegin", args: ["dt", "stack"], is_timed_event: true, stack_i_ds: [1] }, EventSpec { name: "GCMarkAssistEnd", args: ["dt"], start_ev: EV_GC_MARK_ASSIST_BEGIN, is_timed_event: true }, EventSpec { name: "HeapAlloc", args: ["dt", "heapalloc_value"], is_timed_event: true }, EventSpec { name: "HeapGoal", args: ["dt", "heapgoal_value"], is_timed_event: true }, EventSpec { name: "GoLabel", args: ["dt", "label_string"], is_timed_event: true, string_i_ds: [1] }, EventSpec {
    name: "UserTaskBegin",
    args: ["dt", "task", "parent_task", "name_string", "stack"],
    is_timed_event: true,
    stack_i_ds: [4],
    string_i_ds: [3],
}, EventSpec { name: "UserTaskEnd", args: ["dt", "task", "stack"], is_timed_event: true, stack_i_ds: [2] }, EventSpec {
    name: "UserRegionBegin",
    args: ["dt", "task", "name_string", "stack"],
    is_timed_event: true,
    stack_i_ds: [3],
    string_i_ds: [2],
}, EventSpec {
    name: "UserRegionEnd",
    args: ["dt", "task", "name_string", "stack"],
    start_ev: EV_USER_REGION_BEGIN,
    is_timed_event: true,
    stack_i_ds: [3],
    string_i_ds: [2],
}, EventSpec {
    name: "UserLog",
    args: ["dt", "task", "key_string", "value_string", "stack"],
    is_timed_event: true,
    stack_i_ds: [4],
    string_i_ds: [2, 3],
}, EventSpec { name: "GoSwitch", args: ["dt", "g", "g_seq"], is_timed_event: true }, EventSpec { name: "GoSwitchDestroy", args: ["dt", "g", "g_seq"], is_timed_event: true }, EventSpec {
    name: "GoCreateBlocked",
    args: ["dt", "new_g", "new_stack", "stack"],
    is_timed_event: true,
    stack_i_ds: [3, 2],
}, EventSpec { name: "GoStatusStack", args: ["dt", "g", "m", "gstatus", "stack"], is_timed_event: true, stack_i_ds: [4] }, EventSpec { name: "ExperimentalBatch", args: ["exp", "gen", "m", "time"], has_data: true }, EventSpec { name: "Sync" }, EventSpec { name: "ClockSnapshot", args: ["dt", "mono", "sec", "nsec"], is_timed_event: true }, EventSpec { name: "EndOfGeneration" }, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {}, EventSpec {
    name: "Span",
    args: ["dt", "id", "npages_value", "kindclass"],
    is_timed_event: true,
    experiment: ALLOC_FREE,
}, EventSpec {
    name: "SpanAlloc",
    args: ["dt", "id", "npages_value", "kindclass"],
    is_timed_event: true,
    experiment: ALLOC_FREE,
}, EventSpec { name: "SpanFree", args: ["dt", "id"], is_timed_event: true, experiment: ALLOC_FREE }, EventSpec { name: "HeapObject", args: ["dt", "id", "type"], is_timed_event: true, experiment: ALLOC_FREE }, EventSpec { name: "HeapObjectAlloc", args: ["dt", "id", "type"], is_timed_event: true, experiment: ALLOC_FREE }, EventSpec { name: "HeapObjectFree", args: ["dt", "id"], is_timed_event: true, experiment: ALLOC_FREE }, EventSpec { name: "GoroutineStack", args: ["dt", "id", "order"], is_timed_event: true, experiment: ALLOC_FREE }, EventSpec { name: "GoroutineStackAlloc", args: ["dt", "id", "order"], is_timed_event: true, experiment: ALLOC_FREE }, EventSpec { name: "GoroutineStackFree", args: ["dt", "id"], is_timed_event: true, experiment: ALLOC_FREE } }

// GoStatus is the status of a task.
// They correspond directly to the various task states.
export type GoStatus = uint8

export const GO_BAD: GoStatus = 0

export const GO_RUNNABLE: GoStatus = 1

export const GO_RUNNING: GoStatus = 2

export const GO_SYSCALL: GoStatus = 3

export const GO_WAITING: GoStatus = 4

export function (s: GoStatus).string() -> string {
    when s is {
        GO_RUNNABLE => {
            return "Runnable"
        }
        GO_RUNNING => {
            return "Running"
        }
        GO_SYSCALL => {
            return "Syscall"
        }
        GO_WAITING => {
            return "Waiting"
        }
    }
    return "Bad"
}

// ProcStatus is the status of a P.
// They mostly correspond to the various P states.
export type ProcStatus = uint8

export const PROC_BAD: ProcStatus = 0

export const PROC_RUNNING: ProcStatus = 1

export const PROC_IDLE: ProcStatus = 2

export const PROC_SYSCALL: ProcStatus = 3

// PROC_SYSCALL_ABANDONED is a special case of
// ProcSyscall. It's used in the very specific case
// where the first a P is mentioned in a generation is
// part of a ProcSteal event. If that's the first time
// it's mentioned, then there's no GoSyscallBegin to
// connect the P stealing back to at that point. This
// special state indicates this to the parser, so it
// doesn't try to find a GoSyscallEndBlocked that
// corresponds with the ProcSteal.
export const PROC_SYSCALL_ABANDONED: ProcStatus = 4

export function (s: ProcStatus).string() -> string {
    when s is {
        PROC_RUNNING => {
            return "Running"
        }
        PROC_IDLE => {
            return "Idle"
        }
        PROC_SYSCALL => {
            return "Syscall"
        }
        PROC_SYSCALL_ABANDONED => {
            return "SyscallAbandoned"
        }
    }
    return "Bad"
}

// MAX_BATCH_SIZE sets the maximum size that a batch can be.
// Directly controls the trace batch size in the runtime.
// NOTE: If this number decreases, the trace format version must change.
export const MAX_BATCH_SIZE = 64 << 10

// Maximum number of PCs in a single stack trace.
// Since events contain only stack ID rather than whole stack trace,
// we can allow quite large values here.
// Directly controls the maximum number of frames per stack
// in the runtime.
// NOTE: If this number decreases, the trace format version must change.
export const MAX_FRAMES_PER_STACK = 128

// MAX_EVENT_TRAILER_DATA_SIZE controls the amount of trailer data that
// an event can have in bytes. Must be smaller than MaxBatchSize.
// Controls the maximum string size in the trace.
// Directly controls the maximum such value in the runtime.
// NOTE: If this number decreases, the trace format version must change.
export const MAX_EVENT_TRAILER_DATA_SIZE = 1 << 10
