// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/internal/trace/resources.x
module trace

import fmt

// ThreadID is the runtime-internal M structure's ID. This is unique
// for each OS thread.
export type ThreadID = int64

// NO_THREAD indicates that the relevant events don't correspond to any
// thread in particular.
export const NO_THREAD = (-1) as ThreadID

// ProcID is the runtime-internal G structure's id field. This is unique
// for each P.
export type ProcID = int64

// NO_PROC indicates that the relevant events don't correspond to any
// P in particular.
export const NO_PROC = (-1) as ProcID

// GoID is the runtime-internal G structure's goid field. This is unique
// for each task.
export type GoID = int64

// NO_GOROUTINE indicates that the relevant events don't correspond to any
// task in particular.
export const NO_GOROUTINE = (-1) as GoID

// GoState represents the state of a task.
// New GoStates may be added in the future. Users of this type must be robust
// to that possibility.
export type GoState = uint8

export const GO_UNDETERMINED: GoState = 0

export const GO_NOT_EXIST: GoState = 1

export const GO_RUNNABLE: GoState = 2

export const GO_RUNNING: GoState = 3

export const GO_WAITING: GoState = 4

export const GO_SYSCALL: GoState = 5

// GoState.executing returns true if the state indicates that the task is executing
// and bound to its thread.
export function (s: GoState).executing() -> boolean {
    return s == GO_RUNNING or s == GO_SYSCALL
}

// GoState.string returns a human-readable representation of a GoState.
// The format of the returned string is for debugging purposes and is subject to change.
export function (s: GoState).string() -> string {
    when s is {
        GO_UNDETERMINED => {
            return "Undetermined"
        }
        GO_NOT_EXIST => {
            return "NotExist"
        }
        GO_RUNNABLE => {
            return "Runnable"
        }
        GO_RUNNING => {
            return "Running"
        }
        GO_WAITING => {
            return "Waiting"
        }
        GO_SYSCALL => {
            return "Syscall"
        }
    }
    return "Bad"
}

// ProcState represents the state of a proc.
// New ProcStates may be added in the future. Users of this type must be robust
// to that possibility.
export type ProcState = uint8

export const PROC_UNDETERMINED: ProcState = 0

export const PROC_NOT_EXIST: ProcState = 1

export const PROC_RUNNING: ProcState = 2

export const PROC_IDLE: ProcState = 3

// ProcState.executing returns true if the state indicates that the proc is executing
// and bound to its thread.
export function (s: ProcState).executing() -> boolean {
    return s == PROC_RUNNING
}

// ProcState.string returns a human-readable representation of a ProcState.
// The format of the returned string is for debugging purposes and is subject to change.
export function (s: ProcState).string() -> string {
    when s is {
        PROC_UNDETERMINED => {
            return "Undetermined"
        }
        PROC_NOT_EXIST => {
            return "NotExist"
        }
        PROC_RUNNING => {
            return "Running"
        }
        PROC_IDLE => {
            return "Idle"
        }
    }
    return "Bad"
}

// ResourceKind indicates a kind of resource that has a state machine.
// New ResourceKinds may be added in the future. Users of this type must be robust
// to that possibility.
export type ResourceKind = uint8

export const RESOURCE_NONE: ResourceKind = 0

export const RESOURCE_GOROUTINE: ResourceKind = 1

export const RESOURCE_PROC: ResourceKind = 2

export const RESOURCE_THREAD: ResourceKind = 3

// ResourceKind.string returns a human-readable representation of a ResourceKind.
// The format of the returned string is for debugging purposes and is subject to change.
export function (r: ResourceKind).string() -> string {
    when r is {
        RESOURCE_NONE => {
            return "None"
        }
        RESOURCE_GOROUTINE => {
            return "Goroutine"
        }
        RESOURCE_PROC => {
            return "Proc"
        }
        RESOURCE_THREAD => {
            return "Thread"
        }
    }
    return "Bad"
}

// ResourceID represents a generic resource ID.
export struct ResourceID {
    export kind: ResourceKind,
    id: int64,
}

// make_resource_id creates a general resource ID from a specific resource's ID.
export function make_resource_id<T: GoID | ProcID | ThreadID>(id: T) -> ResourceID {
    let mutable rd = ResourceID {}
    let a: any = id
    when a is {
        GoID => {
            rd.kind = RESOURCE_GOROUTINE
        }
        ProcID => {
            rd.kind = RESOURCE_PROC
        }
        ThreadID => {
            rd.kind = RESOURCE_THREAD
        }
    }
    rd.id = id as int64
    return rd
}

// ResourceID.task obtains a GoID from the resource ID.
// r.Kind must be ResourceGoroutine or this function will panic.
export function (r: ResourceID).goroutine() -> GoID {
    if r.kind != RESOURCE_GOROUTINE {
        panic(fmt::sprintf("attempted to get GoID from %s resource ID", r.kind))
    }
    return r.id as GoID
}

// ResourceID.proc obtains a ProcID from the resource ID.
// r.Kind must be ResourceProc or this function will panic.
export function (r: ResourceID).proc() -> ProcID {
    if r.kind != RESOURCE_PROC {
        panic(fmt::sprintf("attempted to get ProcID from %s resource ID", r.kind))
    }
    return r.id as ProcID
}

// ResourceID.thread obtains a ThreadID from the resource ID.
// r.Kind must be ResourceThread or this function will panic.
export function (r: ResourceID).thread() -> ThreadID {
    if r.kind != RESOURCE_THREAD {
        panic(fmt::sprintf("attempted to get ThreadID from %s resource ID", r.kind))
    }
    return r.id as ThreadID
}

// ResourceID.string returns a human-readable string representation of the ResourceID.
// This representation is subject to change and is intended primarily for debugging.
export function (r: ResourceID).string() -> string {
    if r.kind == RESOURCE_NONE {
        return r.kind.string()
    }
    return fmt::sprintf("%s(%d)", r.kind, r.id)
}

// StateTransition provides details about a StateTransition event.
export struct StateTransition {
    export resource: ResourceID,
    export reason: string,
    export stack: Stack,
    old_state: uint8,
    new_state: uint8,
}

// make_go_state_transition creates a task state transition.
export function make_go_state_transition(id: GoID, from: GoState, to: GoState) -> StateTransition {
    return StateTransition { resource: ResourceID { kind: RESOURCE_GOROUTINE, id: id as int64 }, old_state: from as uint8, new_state: to as uint8 }
}

// make_proc_state_transition creates a proc state transition.
export function make_proc_state_transition(id: ProcID, from: ProcState, to: ProcState) -> StateTransition {
    return StateTransition { resource: ResourceID { kind: RESOURCE_PROC, id: id as int64 }, old_state: from as uint8, new_state: to as uint8 }
}

// StateTransition.task returns the state transition for a task.
// Transitions to and from states that are Executing are special in that
// they change the future execution context. In other words, future events
// on the same thread will feature the same task until it stops running.
// Panics if d.Resource.Kind is not ResourceGoroutine.
export function (d: StateTransition).goroutine() -> (GoState, GoState) {
    if d.resource.kind != RESOURCE_GOROUTINE {
        panic("Goroutine called on non-Goroutine state transition")
    }
    return (d.old_state as GoState, d.new_state as GoState)
}

// StateTransition.proc returns the state transition for a proc.
// Transitions to and from states that are Executing are special in that
// they change the future execution context. In other words, future events
// on the same thread will feature the same task until it stops running.
// Panics if d.Resource.Kind is not ResourceProc.
export function (d: StateTransition).proc() -> (ProcState, ProcState) {
    if d.resource.kind != RESOURCE_PROC {
        panic("Proc called on non-Proc state transition")
    }
    return (d.old_state as ProcState, d.new_state as ProcState)
}
