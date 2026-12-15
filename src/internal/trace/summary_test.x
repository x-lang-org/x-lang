// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/internal/trace/summary_test.x
module trace_test

import internal.trace
import internal.trace.testtrace
import io
import testing

export function test_summarize_goroutines_trace(mutable t: &testing::T) {
    let summaries = summarize_trace_test(t, "testdata/tests/go122-gc-stress.test").goroutines
    let mutable has_sched_wait_time: boolean = false
    let mutable has_sync_block_time: boolean = false
    let mutable has_gc_mark_assist_time: boolean = false
    let mutable has_unknown_time: boolean = false
    assert_contains_goroutine(t, summaries, "runtime.gcBgMarkWorker")
    assert_contains_goroutine(t, summaries, "main.main.func1")
    for summary in summaries.values() {
        basic_goroutine_summary_checks(t, summary)
        has_sched_wait_time = has_sched_wait_time or summary.goroutine_exec_stats.sched_wait_time > 0
        {
            let (dt, ok) = summary.goroutine_exec_stats.block_time_by_reason["sync"]
            if ok and dt > 0 {
                has_sync_block_time = true
            }
        }
        {
            let (dt, ok) = summary.goroutine_exec_stats.range_time["GC mark assist"]
            if ok and dt > 0 {
                has_gc_mark_assist_time = true
            }
        }
        has_unknown_time = has_unknown_time or summary.goroutine_exec_stats.unknown_time() > 0
    }
    if not has_sched_wait_time {
        t.error("missing sched wait time")
    }
    if not has_sync_block_time {
        t.error("missing sync block time")
    }
    if not has_gc_mark_assist_time {
        t.error("missing GC mark assist time")
    }
    if has_unknown_time {
        t.error("has time that is unaccounted for")
    }
}

export function test_summarize_goroutines_regions_trace(mutable t: &testing::T) {
    let summaries = summarize_trace_test(t, "testdata/tests/go122-annotations.test").goroutines
    struct Region {
        start_kind: trace::EventKind,
        end_kind: trace::EventKind,
    }
    let want_regions: {string: Region} = {
        "": Region { start_kind: trace::EVENT_STATE_TRANSITION, end_kind: trace::EVENT_STATE_TRANSITION },
        "task0 region": Region { start_kind: trace::EVENT_REGION_BEGIN, end_kind: trace::EVENT_BAD },
        "region0": Region { start_kind: trace::EVENT_REGION_BEGIN, end_kind: trace::EVENT_REGION_END },
        "region1": Region { start_kind: trace::EVENT_REGION_BEGIN, end_kind: trace::EVENT_REGION_END },
        "unended region": Region { start_kind: trace::EVENT_REGION_BEGIN, end_kind: trace::EVENT_STATE_TRANSITION },
        "post-existing region": Region { start_kind: trace::EVENT_REGION_BEGIN, end_kind: trace::EVENT_BAD },
    }
    for summary in summaries.values() {
        basic_goroutine_summary_checks(t, summary)
        for region in summary.regions {
            let (want, ok) = want_regions[region.name]
            if not ok {
                continue
            }
            check_region_events(t, want.start_kind, want.end_kind, summary.id, region)
            want_regions.remove(region.name)
        }
    }
    if want_regions.length() != 0 {
        t.errorf("failed to find regions: %#v", want_regions)
    }
}

export function test_summarize_tasks_trace(mutable t: &testing::T) {
    let summaries = summarize_trace_test(t, "testdata/tests/go122-annotations-stress.test").tasks
    struct Task {
        name: string,
        parent: &trace::TaskID,
        children: [trace::TaskID],
        logs: [trace::Log],
        goroutines: [trace::GoID],
    }
    let parent = function(id: trace::TaskID) -> &trace::TaskID {
        let mutable p = &trace::TaskID::zero()
        *p = id
        return p
    }
    let want_tasks: {trace::TaskID: Task} = {
        trace::BACKGROUND_TASK: Task { logs: [trace::Log { task: trace::BACKGROUND_TASK, category: "log", message: "before do" }, trace::Log { task: trace::BACKGROUND_TASK, category: "log", message: "before do" }], goroutines: [1] },
        1: Task { children: [3, 7, 16], logs: [trace::Log { task: 1, category: "log", message: "before do" }, trace::Log { task: 1, category: "log", message: "before do" }], goroutines: [1] },
        2: Task { children: [8, 17], logs: [trace::Log { task: 2, category: "log", message: "before do" }, trace::Log { task: 2, category: "log", message: "before do" }], goroutines: [1] },
        3: Task {
            parent: parent(1),
            children: [10, 19],
            logs: [trace::Log { task: 3, category: "log", message: "before do" }, trace::Log { task: 3, category: "log", message: "before do" }],
            goroutines: [1],
        },
        4: Task { children: [12, 21], logs: [trace::Log { task: 4, category: "log", message: "before do" }, trace::Log { task: 4, category: "log", message: "before do" }], goroutines: [1] },
        12: Task {
            parent: parent(4),
            children: [13],
            logs: [
                trace::Log { task: 12, category: "log2", message: "do" },
                trace::Log { task: 12, category: "log", message: "fanout region4" },
                trace::Log { task: 12, category: "log", message: "fanout region3" },
                trace::Log { task: 12, category: "log", message: "fanout region0" },
                trace::Log { task: 12, category: "log", message: "fanout region2" },
                trace::Log { task: 12, category: "log", message: "before do" },
                trace::Log { task: 12, category: "log", message: "fanout region1" }
            ],
            goroutines: [1, 20, 21, 22, 23, 24],
        },
        13: Task { parent: parent(12), logs: [trace::Log { task: 13, category: "log2", message: "do" }], goroutines: [22] },
    }
    for (id, summary) in summaries {
        let (want, ok) = want_tasks[id]
        if not ok {
            continue
        }
        if id != summary.id {
            t.errorf("ambiguous task %d (or %d?): field likely set incorrectly", id, summary.id)
        }
        if want.parent != nil {
            if summary.parent == nil {
                t.errorf("expected parent %d for task %d without a parent", *want.parent, id)
            } else if summary.parent.id != *want.parent {
                t.errorf("bad parent for task %d: want %d, got %d", id, *want.parent, summary.parent.id)
            }
        } else if summary.parent != nil {
            t.errorf("unexpected parent %d for task %d", summary.parent.id, id)
        }
        let mutable got_children = ({trace::TaskID: struct {}})::new()
        for child in summary.children {
            got_children[child.id] = struct {}
        }
        for want_child in want.children {
            {
                let (_, ok) = got_children[want_child]
                if ok {
                    got_children.remove(want_child)
                } else {
                    t.errorf("expected child task %d for task %d not found", want_child, id)
                }
            }
        }
        if got_children.length() != 0 {
            for child in got_children.keys() {
                t.errorf("unexpected child task %d for task %d", child, id)
            }
        }
        if want.logs.length() != summary.logs.length() {
            t.errorf("wanted %d logs for task %d, got %d logs instead", want.logs.length(), id, summary.logs.length())
        } else {
            for i in 0..<want.logs.length() {
                if want.logs[i] != summary.logs[i].log() {
                    t.errorf("log mismatch: want %#v, got %#v", want.logs[i], summary.logs[i].log())
                }
            }
        }
        if want.goroutines.length() != summary.goroutines.length() {
            t.errorf("wanted %d goroutines for task %d, got %d goroutines instead", want.goroutines.length(), id, summary.goroutines.length())
        } else {
            for goid in want.goroutines {
                let (g, ok) = summary.goroutines[goid]
                if not ok {
                    t.errorf("want goroutine %d for task %d, not found", goid, id)
                    continue
                }
                if g.id != goid {
                    t.errorf("goroutine summary for %d does not match task %d listing of %d", g.id, id, goid)
                }
            }
        }
        want_tasks.remove(id)
    }
    if want_tasks.length() != 0 {
        t.errorf("failed to find tasks: %#v", want_tasks)
    }
}

function assert_contains_goroutine(mutable t: &testing::T, summaries: {trace::GoID: &trace::GoroutineSummary}, name: string) {
    for summary in summaries.values() {
        if summary.name == name {
            return
        }
    }
    t.errorf("missing goroutine %s", name)
}

function basic_goroutine_summary_checks(mutable t: &testing::T, mutable summary: &trace::GoroutineSummary) {
    if summary.id == trace::NO_GOROUTINE {
        t.error("summary found for no goroutine")
        return
    }
    if (summary.start_time != 0 and summary.creation_time > summary.start_time) or (summary.start_time != 0 and summary.end_time != 0 and summary.start_time > summary.end_time) {
        t.errorf("bad summary creation/start/end times for G %d: creation=%d start=%d end=%d", summary.id, summary.creation_time, summary.start_time, summary.end_time)
    }
    if (summary.pc != 0 and summary.name == "") or (summary.pc == 0 and summary.name != "") {
        t.errorf("bad name and/or PC for G %d: pc=0x%x name=%q", summary.id, summary.pc, summary.name)
    }
    basic_goroutine_exec_stats_checks(t, &summary.goroutine_exec_stats)
    for region in summary.regions {
        basic_goroutine_exec_stats_checks(t, &region.goroutine_exec_stats)
    }
}

function summarize_trace_test(mutable t: &testing::T, test_path: string) -> &trace::Summary {
    let (trc, _, _, mutable err) = testtrace::parse_file(test_path)
    if err != nil {
        t.fatalf("malformed test %s: bad trace file: %v", test_path, err)
    }
    let mutable s = trace::new_summarizer()
    let (mutable r, _re_0_1) = trace::new_reader(trc)
    err = _re_0_1
    if err != nil {
        t.fatalf("failed to create trace reader for %s: %v", test_path, err)
    }
    loop {
        let (mutable ev, err) = r.read_event()
        if err == io::eof {
            break
        }
        if err != nil {
            t.fatalf("failed to process trace %s: %v", test_path, err)
        }
        s.event(&ev)
    }
    return s.finalize()
}

function check_region_events(mutable t: &testing::T, want_start: trace::EventKind, want_end: trace::EventKind, goid: trace::GoID, region: &trace::UserRegionSummary) {
    when want_start is {
        trace::EVENT_BAD => {
            if region.start != nil {
                t.errorf("expected nil region start event, got\n%s", region.start.string())
            }
        }
        trace::EVENT_STATE_TRANSITION | trace::EVENT_REGION_BEGIN => {
            if region.start == nil {
                t.error("expected non-nil region start event, got nil")
            }
            let kind = region.start.kind()
            if kind != want_start {
                t.errorf("wanted region start event %s, got %s", want_start, kind)
            }
            if kind == trace::EVENT_REGION_BEGIN {
                if region.start.region().type != region.name {
                    t.errorf("region name mismatch: event has %s, summary has %s", region.start.region().type, region.name)
                }
            } else {
                let st = region.start.state_transition()
                if st.resource.kind != trace::RESOURCE_GOROUTINE {
                    t.errorf("found region start event for the wrong resource: %s", st.resource)
                }
                if st.resource.goroutine() != goid {
                    t.errorf("found region start event for the wrong resource: wanted goroutine %d, got %s", goid, st.resource)
                }
                {
                    let (old, _) = st.goroutine()
                    if old != trace::GO_NOT_EXIST and old != trace::GO_UNDETERMINED {
                        t.errorf("expected transition from GoNotExist or GoUndetermined, got transition from %s instead", old)
                    }
                }
            }
        }
        _ => {
            t.errorf("unexpected want start event type: %s", want_start)
        }
    }
    when want_end is {
        trace::EVENT_BAD => {
            if region.end != nil {
                t.errorf("expected nil region end event, got\n%s", region.end.string())
            }
        }
        trace::EVENT_STATE_TRANSITION | trace::EVENT_REGION_END => {
            if region.end == nil {
                t.error("expected non-nil region end event, got nil")
            }
            let kind = region.end.kind()
            if kind != want_end {
                t.errorf("wanted region end event %s, got %s", want_end, kind)
            }
            if kind == trace::EVENT_REGION_END {
                if region.end.region().type != region.name {
                    t.errorf("region name mismatch: event has %s, summary has %s", region.end.region().type, region.name)
                }
            } else {
                let st = region.end.state_transition()
                if st.resource.kind != trace::RESOURCE_GOROUTINE {
                    t.errorf("found region end event for the wrong resource: %s", st.resource)
                }
                if st.resource.goroutine() != goid {
                    t.errorf("found region end event for the wrong resource: wanted goroutine %d, got %s", goid, st.resource)
                }
                {
                    let (_, new) = st.goroutine()
                    if new != trace::GO_NOT_EXIST {
                        t.errorf("expected transition to GoNotExist, got transition to %s instead", new)
                    }
                }
            }
        }
        _ => {
            t.errorf("unexpected want end event type: %s", want_end)
        }
    }
}

function basic_goroutine_exec_stats_checks(mutable t: &testing::T, stats: &trace::GoroutineExecStats) {
    if stats.exec_time < 0 {
        t.error("found negative ExecTime")
    }
    if stats.sched_wait_time < 0 {
        t.error("found negative SchedWaitTime")
    }
    if stats.syscall_time < 0 {
        t.error("found negative SyscallTime")
    }
    if stats.syscall_block_time < 0 {
        t.error("found negative SyscallBlockTime")
    }
    if stats.total_time < 0 {
        t.error("found negative TotalTime")
    }
    for (reason, dt) in stats.block_time_by_reason {
        if dt < 0 {
            t.errorf("found negative BlockTimeByReason for %s", reason)
        }
    }
    for (name, dt) in stats.range_time {
        if dt < 0 {
            t.errorf("found negative RangeTime for range %s", name)
        }
    }
}

export function test_related_goroutines_v2_trace(mutable t: &testing::T) {
    let test_path = "testdata/tests/go122-gc-stress.test"
    let (trc, _, _, mutable err) = testtrace::parse_file(test_path)
    if err != nil {
        t.fatalf("malformed test %s: bad trace file: %v", test_path, err)
    }
    let (mutable r, _re_1_1) = trace::new_reader(trc)
    err = _re_1_1
    if err != nil {
        t.fatalf("failed to create trace reader for %s: %v", test_path, err)
    }
    let mutable events: [trace::Event] = nil
    loop {
        let (ev, err) = r.read_event()
        if err == io::eof {
            break
        }
        if err != nil {
            t.fatalf("failed to process trace %s: %v", test_path, err)
        }
        events = events.appending(ev)
    }
    let targetg = 13 as trace::GoID
    let got = trace::related_goroutines_v2(events, targetg)
    let want: {trace::GoID: struct {}} = {
        13 as trace::GoID: struct {},
        14 as trace::GoID: struct {},
        15 as trace::GoID: struct {},
        16 as trace::GoID: struct {},
        19 as trace::GoID: struct {},
        39 as trace::GoID: struct {},
        41 as trace::GoID: struct {},
        44 as trace::GoID: struct {},
    }
    for goid in got.keys() {
        {
            let (_, ok) = want[goid]
            if ok {
                want.remove(goid)
            } else {
                t.errorf("unexpected goroutine %d found in related goroutines for %d in test %s", goid, targetg, test_path)
            }
        }
    }
    if want.length() != 0 {
        for goid in want.keys() {
            t.errorf("failed to find related goroutine %d for goroutine %d in test %s", goid, targetg, test_path)
        }
    }
}
