// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Serving of pprof-like profiles.

// Translated from go1.27.5 src/cmd/trace/pprof.go
module main

import cmp
import fmt
import internal.trace
import internal.trace.traceviewer
import net.http
import slices
import strings
import time

function pprof_by_goroutine(compute: ComputePprofFunc, t: &ParsedTrace) -> traceviewer::ProfileFunc {
    return function(mutable r: &http::Request) -> ([traceviewer::ProfileRecord], Error) {
        let name = r.form_value("name")
        let (g_to_intervals, err) = pprof_matching_goroutines(name, t)
        if err != nil {
            return (nil, err)
        }
        return compute(g_to_intervals, t.events)
    }
}

function pprof_by_region(compute: ComputePprofFunc, t: &ParsedTrace) -> traceviewer::ProfileFunc {
    return function(r: &http::Request) -> ([traceviewer::ProfileRecord], Error) {
        let (filter, mutable err) = new_region_filter(r)
        if err != nil {
            return (nil, err)
        }
        let mutable g_to_intervals: {trace::GoID: [Interval]} = nil
        (g_to_intervals, err) = pprof_matching_regions(filter, t)
        if err != nil {
            return (nil, err)
        }
        return compute(g_to_intervals, t.events)
    }
}

// pprof_matching_goroutines returns the ids of tasks of the matching name and its interval.
// If the id string is empty, returns nil without an error.
function pprof_matching_goroutines(name: string, mutable t: &ParsedTrace) -> ({trace::GoID: [Interval]}, Error) {
    let mutable res = ({trace::GoID: [Interval]})::new()
    for g in t.summary.goroutines.values() {
        if name != "" and g.name != name {
            continue
        }
        let mutable end_time = g.end_time
        if g.end_time == 0 {
            end_time = t.end_time()
        }
        res[g.id] = [Interval { start: g.start_time, end: end_time }]
    }
    if res.length() == 0 {
        return (nil, fmt::errorf("failed to find matching goroutines for name: %s", name))
    }
    return (res, nil)
}

// pprof_matching_regions returns the time intervals of matching regions
// grouped by the task id. If the filter is nil, returns nil without an error.
function pprof_matching_regions(mutable filter: &RegionFilter, t: &ParsedTrace) -> ({trace::GoID: [Interval]}, Error) {
    if filter == nil {
        return (nil, nil)
    }
    let mutable g_to_intervals = ({trace::GoID: [Interval]})::new()
    for g in t.summary.goroutines.values() {
        for r in g.regions {
            if not filter.match(t, r) {
                continue
            }
            g_to_intervals[g.id] = g_to_intervals[g.id].appending(region_interval(t, r))
        }
    }
    for (g, intervals) in g_to_intervals {
        slices::sort_func(intervals, function(a: Interval, b: Interval) -> integer {
            {
                let c = cmp::compare(a.start, b.start)
                if c != 0 {
                    return c
                }
            }
            return cmp::compare(a.end, b.end)
        })
        let mutable last_timestamp: trace::Time = 0
        let mutable n: integer = 0
        for i in intervals {
            if last_timestamp <= i.start {
                intervals[n] = i
                last_timestamp = i.end
                n += 1
            }
        }
        g_to_intervals[g] = intervals[..<n]
    }
    return (g_to_intervals, nil)
}

type ComputePprofFunc = ({trace::GoID: [Interval]}, [trace::Event]) -> ([traceviewer::ProfileRecord], Error)

// compute_pprof_io returns a computePprofFunc that generates IO pprof-like profile (time spent in
// IO wait, currently only network blocking event).
function compute_pprof_io() -> ComputePprofFunc {
    return make_compute_pprof_func(trace::GO_WAITING, function(reason: string) -> boolean {
        return reason == "network"
    })
}

// compute_pprof_block returns a computePprofFunc that generates blocking pprof-like profile
// (time spent blocked on synchronization primitives).
function compute_pprof_block() -> ComputePprofFunc {
    return make_compute_pprof_func(trace::GO_WAITING, function(reason: string) -> boolean {
        return strings::contains(reason, "chan") or strings::contains(reason, "sync") or strings::contains(reason, "select")
    })
}

// compute_pprof_syscall returns a computePprofFunc that generates a syscall pprof-like
// profile (time spent in syscalls).
function compute_pprof_syscall() -> ComputePprofFunc {
    return make_compute_pprof_func(trace::GO_SYSCALL, function(_: string) -> boolean {
        return true
    })
}

// compute_pprof_sched returns a computePprofFunc that generates a scheduler latency pprof-like profile
// (time between a task become runnable and actually scheduled for execution).
function compute_pprof_sched() -> ComputePprofFunc {
    return make_compute_pprof_func(trace::GO_RUNNABLE, function(_: string) -> boolean {
        return true
    })
}

// make_compute_pprof_func returns a computePprofFunc that generates a profile of time tasks spend
// in a particular state for the specified reasons.
function make_compute_pprof_func(state: trace::GoState, track_reason: (string) -> boolean) -> ComputePprofFunc {
    return function(g_to_intervals: {trace::GoID: [Interval]}, mutable events: [trace::Event]) -> ([traceviewer::ProfileRecord], Error) {
        let mutable stacks = new_stack_map()
        let mutable tracking = ({trace::GoID: &trace::Event})::new()
        for i in 0..<events.length() {
            let ev = &events[i]
            if ev.kind() != trace::EVENT_STATE_TRANSITION {
                continue
            }
            let st = ev.state_transition()
            if st.resource.kind != trace::RESOURCE_GOROUTINE {
                continue
            }
            let id = st.resource.goroutine()
            let (_, new) = st.goroutine()
            let start_ev = tracking[id]
            if start_ev == nil {
                if new == state and track_reason(st.reason) {
                    tracking[id] = ev
                }
                continue
            }
            if new == state {
                continue
            }
            tracking.remove(id)
            let overlapping = pprof_overlapping_duration(g_to_intervals, id, Interval { start: start_ev.time(), end: ev.time() })
            if overlapping > 0 {
                let mutable rec = stacks.get_or_add(start_ev.stack())
                rec.count += 1
                rec.time += overlapping
            }
        }
        return (stacks.profile(), nil)
    }
}

// pprof_overlapping_duration returns the overlapping duration between
// the time intervals in gToIntervals and the specified event.
// If gToIntervals is nil, this simply returns the event's duration.
function pprof_overlapping_duration(g_to_intervals: {trace::GoID: [Interval]}, id: trace::GoID, sample: Interval) -> time::Duration {
    if g_to_intervals == nil {
        return sample.duration()
    }
    let intervals = g_to_intervals[id]
    if intervals.length() == 0 {
        return 0
    }
    let mutable overlapping: time::Duration = 0
    for i in intervals {
        {
            let o = i.overlap(sample)
            if o > 0 {
                overlapping += o
            }
        }
    }
    return overlapping
}

// Interval represents a time interval in the trace.
struct Interval {
    start: trace::Time,
    end: trace::Time,
}

function (i: Interval).duration() -> time::Duration {
    return i.end.sub(i.start)
}

function (mutable i1: Interval).overlap(i2: Interval) -> time::Duration {
    if i1.end < i2.start or i2.end < i1.start {
        return 0
    }
    if i1.start < i2.start {
        i1.start = i2.start
    }
    if i1.end > i2.end {
        i1.end = i2.end
    }
    return i1.duration()
}

// PPROF_MAX_STACK is the extent of the deduplication we're willing to do.
// Because slices aren't comparable and we want to leverage maps for deduplication,
// we have to choose a fixed constant upper bound on the amount of frames we want
// to support. In practice this is fine because there's a maximum depth to these
// stacks anyway.
const PPROF_MAX_STACK = 128

// StackMap is a map of trace.Stack to some value V.
struct StackMap {
    stacks: {trace::Stack: &traceviewer::ProfileRecord},
    pcs: {[uint64; PPROF_MAX_STACK]: trace::Stack},
}

function new_stack_map() -> &StackMap {
    return &StackMap { stacks: ({trace::Stack: &traceviewer::ProfileRecord})::new(), pcs: ({[uint64; PPROF_MAX_STACK]: trace::Stack})::new() }
}

function (mutable m: &StackMap).get_or_add(stack: trace::Stack) -> &traceviewer::ProfileRecord {
    {
        let (rec, ok) = m.stacks[stack]
        if ok {
            return rec
        }
    }
    let mutable pcs: [uint64; PPROF_MAX_STACK] = ([uint64; 128])::zero()
    pcs_for_stack(stack, &pcs)
    let mutable rec: &traceviewer::ProfileRecord = nil
    {
        let (existing, ok) = m.pcs[pcs]
        if ok {
            rec = m.stacks[existing]
            m.stacks.remove(existing)
        } else {
            rec = &traceviewer::ProfileRecord {}
        }
    }
    m.pcs[pcs] = stack
    m.stacks[stack] = rec
    return rec
}

function (m: &StackMap).profile() -> [traceviewer::ProfileRecord] {
    let mutable prof = ([traceviewer::ProfileRecord])::with_capacity(m.stacks.length())
    for (stack, record) in m.stacks {
        let mutable rec = *record
        let mutable i: integer = 0
        for frame in stack.frames() {
            rec.stack = rec.stack.appending(frame)
            i += 1
            if i >= PPROF_MAX_STACK {
                break
            }
        }
        prof = prof.appending(rec)
    }
    return prof
}

// pcs_for_stack extracts the first pprofMaxStack PCs from stack into pcs.
function pcs_for_stack(stack: trace::Stack, mutable pcs: &[uint64; PPROF_MAX_STACK]) {
    for (i, frame) in slices::collect(stack.frames()) {
        if i >= pcs.length() {
            break
        }
        pcs[i] = frame.pc
    }
}
