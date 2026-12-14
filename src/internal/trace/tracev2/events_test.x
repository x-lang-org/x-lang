// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/trace/tracev2/events_test.go
module tracev2_test

import internal.trace.tracev2
import iter
import regexp
import slices
import strings
import testing

let mutable arg_name_regexp = regexp::must_compile("((?P<name>[A-Za-z]+)_)?(?P<type>[A-Za-z]+)")

export function test_specs(mutable t: &testing::T) {
    if tracev2::NUM_EVENTS <= 0 {
        t.common.fatalf("no trace events?")
    }
    if tracev2::MAX_EXPERIMENTAL_EVENT < tracev2::MAX_EVENT {
        t.common.fatalf("max experimental event (%d) is < max event (%d)", tracev2::MAX_EXPERIMENTAL_EVENT, tracev2::MAX_EVENT)
    }
    let mutable specs = tracev2::specs()
    for ev in all_events() {
        let spec = &specs[ev]
        if spec.name == "" {
            t.common.errorf("expected event %d to be defined in specs", ev)
            continue
        }
        if spec.is_timed_event and spec.args[0] != "dt" {
            t.common.errorf("%s is a timed event, but its first argument is not 'dt'", spec.name)
        }
        if spec.has_data and spec.name != "String" and spec.name != "ExperimentalBatch" {
            t.common.errorf("%s has data, but is not a special kind of event (unsupported, but could be)", spec.name)
        }
        if spec.is_stack and spec.name != "Stack" {
            t.common.errorf("%s listed as being a stack, but is not the Stack event (unsupported)", spec.name)
        }
        if spec.is_timed_event and spec.args.length() > tracev2::MAX_TIMED_EVENT_ARGS {
            t.common.errorf("%s has too many timed event args: have %d, want %d at most", spec.name, spec.args.length(), tracev2::MAX_TIMED_EVENT_ARGS)
        }
        if ev.experimental() and spec.experiment == tracev2::NO_EXPERIMENT {
            t.common.errorf("experimental event %s must have an experiment", spec.name)
        }
        for arg in spec.args {
            let matches = arg_name_regexp.find_string_submatch(arg)
            if matches.length() == 0 {
                t.common.errorf("malformed argument %s for event %s", arg, spec.name)
            }
        }
        for i in spec.stack_i_ds {
            if not strings::has_suffix(spec.args[i], "stack") {
                t.common.errorf("stack argument listed at %d in %s, but argument name %s does not imply stack type", i, spec.name, spec.args[i])
            }
        }
        for (i, arg) in spec.args {
            if not strings::has_suffix(spec.args[i], "stack") {
                continue
            }
            if not slices::contains(spec.stack_i_ds, i) {
                t.common.errorf("found stack argument %s in %s at index %d not listed in StackIDs", arg, spec.name, i)
            }
        }
        for i in spec.string_i_ds {
            if not strings::has_suffix(spec.args[i], "string") {
                t.common.errorf("string argument listed at %d in %s, but argument name %s does not imply string type", i, spec.name, spec.args[i])
            }
        }
        for (i, arg) in spec.args {
            if not strings::has_suffix(spec.args[i], "string") {
                continue
            }
            if not slices::contains(spec.string_i_ds, i) {
                t.common.errorf("found string argument %s in %s at index %d not listed in StringIDs", arg, spec.name, i)
            }
        }
    }
}

function all_events() -> iter::Seq<tracev2::EventType> {
    return function(yield: (tracev2::EventType) -> boolean) {
        {
            let mutable ev = tracev2::EV_NONE + 1
            while ev < tracev2::NUM_EVENTS {
                if not yield(ev) {
                    return
                }
                ev += 1
            }
        }
        {
            let mutable ev = tracev2::MAX_EVENT + 1
            while ev < tracev2::NUM_EXPERIMENTAL_EVENTS {
                if not yield(ev) {
                    return
                }
                ev += 1
            }
        }
    }
}
