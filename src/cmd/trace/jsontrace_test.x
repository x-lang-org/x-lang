// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/trace/jsontrace_test.go
module main

import bytes
import encoding.json
import io
import net.http.httptest
import os
import path.filepath
import slices
import strconv
import strings
import testing
import time
import internal.trace.raw
import internal.trace.traceviewer
import internal.trace.traceviewer.format

export function test_json_trace_handler(mutable t: &testing::T) {
    let (test_paths, err) = filepath::glob("./testdata/*.test")
    if err != nil {
        t.common.fatalf("discovering tests: %v", err)
    }
    for test_path in test_paths {
        t.run(filepath::base(test_path), function(t: &testing::T) {
            let parsed = get_test_trace(t, test_path)
            let data = record_json_trace_handler_response(t, parsed)
            check_execution_times(t, data)
            check_plausible_heap_metrics(t, data)
            check_meta_names_emitted(t, data, "process_name", ["STATS", "PROCS"])
            check_meta_names_emitted(t, data, "thread_name", ["GC", "Network", "Timers", "Syscalls", "Proc 0"])
            check_proc_start_stop(t, data)
            check_syscalls(t, data)
            check_network_unblock(t, data)
        })
    }
}

function check_syscalls(mutable t: &testing::T, mutable data: format::Data) {
    data = filter_viewer_trace(data, filter_event_name("syscall"), filter_stack_root_func("main.blockingSyscall"))
    if data.events.length() <= 1 {
        t.common.errorf("got %d events, want > 1", data.events.length())
    }
    data = filter_viewer_trace(data, filter_blocked("yes"))
    if data.events.length() != 1 {
        t.common.errorf("got %d events, want 1", data.events.length())
    }
}

type EventFilterFn = (&format::Event, &format::Data) -> boolean

function filter_event_name(name: string) -> EventFilterFn {
    return function(e: &format::Event, _: &format::Data) -> boolean {
        return e.name == name
    }
}

// filter_go_routine_name returns an event filter that returns true if the event's
// task name is equal to name.
function filter_go_routine_name(name: string) -> EventFilterFn {
    return function(e: &format::Event, _: &format::Data) -> boolean {
        return parse_goroutine_name(e) == name
    }
}

// parse_goroutine_name returns the task name from the event's name field.
// E.g. if e.Name is "G42 main.cpu10", this returns "main.cpu10".
function parse_goroutine_name(e: &format::Event) -> string {
    let parts = strings::split_n(e.name, " ", 2)
    if parts.length() != 2 or not strings::has_prefix(parts[0], "G") {
        return ""
    }
    return parts[1]
}

// filter_blocked returns an event filter that returns true if the event's
// "blocked" argument is equal to blocked.
function filter_blocked(blocked: string) -> EventFilterFn {
    return function(e: &format::Event, _: &format::Data) -> boolean {
        let (m, ok) = try_as<{string: any}>(e.arg)
        if not ok {
            return false
        }
        return m["blocked"] == blocked
    }
}

// filter_stack_root_func returns an event filter that returns true if the function
// at the root of the stack trace is named name.
function filter_stack_root_func(name: string) -> EventFilterFn {
    return function(e: &format::Event, data: &format::Data) -> boolean {
        let frames = stack_frames(data, e.stack)
        let root_frame = frames[frames.length() - 1]
        return strings::has_prefix(root_frame, name + ":")
    }
}

// filter_viewer_trace returns a copy of data with only the events that pass all
// of the given filters.
function filter_viewer_trace(data: format::Data, fns: [EventFilterFn]...) -> format::Data {
    let mutable filtered = format::Data {}
    filtered = data
    filtered.events = nil
    for e in data.events {
        let mutable keep = true
        for fn in fns {
            keep = keep and fn(e, &filtered)
        }
        if keep {
            filtered.events = filtered.events.appending(e)
        }
    }
    return filtered
}

function stack_frames(data: &format::Data, mutable stack_id: integer) -> [string] {
    let mutable frames: [string] = nil
    loop {
        let (frame, ok) = data.frames[strconv::itoa(stack_id)]
        if not ok {
            return frames
        }
        frames = frames.appending(frame.name)
        stack_id = frame.parent
    }
}

function check_proc_start_stop(mutable t: &testing::T, data: format::Data) {
    let mutable proc_started = ({uint64: boolean})::new()
    for e in data.events {
        if e.name == "proc start" {
            if proc_started[e.tid] == true {
                t.common.errorf("proc started twice: %d", e.tid)
            }
            proc_started[e.tid] = true
        }
        if e.name == "proc stop" {
            if proc_started[e.tid] == false {
                t.common.errorf("proc stopped twice: %d", e.tid)
            }
            proc_started[e.tid] = false
        }
    }
    {
        let got = proc_started.length()
        let want = 8
        if got != want {
            t.common.errorf("wrong number of procs started/stopped got=%d want=%d", got, want)
        }
    }
}

function check_network_unblock(mutable t: &testing::T, data: format::Data) {
    let mutable count = 0
    let mutable net_block_ev: &format::Event = nil
    for e in data.events {
        if e.tid == traceviewer::NETPOLL_P and e.name == "unblock (network)" and e.phase == "I" and e.scope == "t" {
            count += 1
            net_block_ev = e
        }
    }
    if net_block_ev == nil {
        t.common.error("failed to find a network unblock")
    }
    if count == 0 {
        t.common.errorf("found zero network block events, want at least one")
    }
}

function check_execution_times(mutable t: &testing::T, data: format::Data) {
    let cpu10 = sum_execution_time(filter_viewer_trace(data, filter_go_routine_name("main.cpu10")))
    let cpu20 = sum_execution_time(filter_viewer_trace(data, filter_go_routine_name("main.cpu20")))
    if cpu10 <= 0 or cpu20 <= 0 or cpu10 >= cpu20 {
        t.common.errorf("bad execution times: cpu10=%v, cpu20=%v", cpu10, cpu20)
    }
}

function check_meta_names_emitted(mutable t: &testing::T, data: format::Data, category: string, want: [string]) {
    t.common.helper()
    let names = meta_event_name_args(category, data)
    for want_name in want {
        if not slices::contains(names, want_name) {
            t.common.errorf("%s: names=%v, want %q", category, names, want_name)
        }
    }
}

function meta_event_name_args(category: string, data: format::Data) -> [string] {
    let mutable names: [string] = nil
    for e in data.events {
        if e.name == category and e.phase == "M" {
            names = names.appending(assert_as<string>(assert_as<{string: any}>(e.arg)["name"]))
        }
    }
    return names
}

function check_plausible_heap_metrics(mutable t: &testing::T, data: format::Data) {
    let hms = heap_metrics(data)
    let mutable non_zero_allocated: boolean = false
    let mutable non_zero_next_gc: boolean = false
    for hm in hms {
        if hm.allocated > 0 {
            non_zero_allocated = true
        }
        if hm.next_gc > 0 {
            non_zero_next_gc = true
        }
    }
    if not non_zero_allocated {
        t.common.errorf("nonZeroAllocated=%v, want true", non_zero_allocated)
    }
    if not non_zero_next_gc {
        t.common.errorf("nonZeroNextGC=%v, want true", non_zero_next_gc)
    }
}

function heap_metrics(data: format::Data) -> [format::HeapCountersArg] {
    let mutable metrics: [format::HeapCountersArg] = nil
    for e in data.events {
        if e.phase == "C" and e.name == "Heap" {
            let (j, _) = json::marshal(e.arg)
            let mutable metric = format::HeapCountersArg {}
            json::unmarshal(j, &metric)
            metrics = metrics.appending(metric)
        }
    }
    return metrics
}

function record_json_trace_handler_response(mutable t: &testing::T, parsed: &ParsedTrace) -> format::Data {
    let h = json_trace_handler(parsed)
    let mutable recorder = httptest::new_recorder()
    let r = httptest::new_request("GET", "/jsontrace", nil)
    h.serve_http(recorder, r)
    let mutable data = format::Data {}
    {
        let err = json::unmarshal(recorder.body.bytes(), &data)
        if err != nil {
            t.common.fatal(err)
        }
    }
    return data
}

function sum_execution_time(data: format::Data) -> time::Duration {
    let mutable sum: time::Duration = 0
    for e in data.events {
        sum += (e.dur as time::Duration) * time::MICROSECOND
    }
    return sum
}

function get_test_trace(mutable t: &testing::T, test_path: string) -> &ParsedTrace {
    t.common.helper()
    let (f, mutable err) = os::open(test_path)
    if err != nil {
        t.common.fatalf("failed to open test %s: %v", test_path, err)
    }
    let mutable r: &raw::TextReader = nil
    (r, err) = raw::new_text_reader(f)
    if err != nil {
        t.common.fatalf("failed to read test %s: %v", test_path, err)
    }
    let mutable trace = bytes::Buffer {}
    let mutable w: &raw::Writer = nil
    (w, err) = raw::new_writer(&trace, r.version())
    if err != nil {
        t.common.fatalf("failed to write out test %s: %v", test_path, err)
    }
    loop {
        let (ev, err) = r.read_event()
        if err == io::eof {
            break
        }
        if err != nil {
            t.common.fatalf("failed to read test %s: %v", test_path, err)
        }
        {
            let err = w.write_event(ev)
            if err != nil {
                t.common.fatalf("failed to write out test %s: %v", test_path, err)
            }
        }
    }
    let mutable parsed: &ParsedTrace = nil
    (parsed, err) = parse_trace(&trace, trace.len() as int64)
    if err != nil {
        t.common.fatalf("failed to parse trace: %v", err)
    }
    return parsed
}
