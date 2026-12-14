// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/trace/tracev2/spec.go
module tracev2

// EventType indicates an event's type from which its arguments and semantics can be
// derived. Its representation matches the wire format's representation of the event
// types that precede all event data.
export type EventType = uint8

// EventSpec is a specification for a trace event. It contains sufficient information
// to perform basic parsing of any trace event for any version of Go.
export struct EventSpec {
    export name: string,
    export args: [string],
    export string_i_ds: [integer],
    export stack_i_ds: [integer],
    export start_ev: EventType,
    export is_timed_event: boolean,
    export has_data: boolean,
    export is_stack: boolean,
    export experiment: Experiment,
}

// event_arg_types is a list of valid argument types for use in Args.
// See the documentation of Args for more details.
export let event_arg_types = ([string; 10]) { "seq", "pstatus", "gstatus", "g", "m", "p", "string", "stack", "value", "task" }

// event_names is a helper that produces a mapping of event names to event types.
export function event_names(specs: [EventSpec]) -> {string: EventType} {
    let mutable name_to_type = ({string: EventType})::new()
    for (i, spec) in specs {
        name_to_type[spec.name] = i as byte as EventType
    }
    return name_to_type
}

// Experiment is an experiment ID that events may be associated with.
export type Experiment = uint

// NO_EXPERIMENT is the reserved ID 0 indicating no experiment.
export const NO_EXPERIMENT: Experiment = 0
