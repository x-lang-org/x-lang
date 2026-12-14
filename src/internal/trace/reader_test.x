// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/trace/reader_test.go
module trace_test

import bytes
import flag
import io
import path.filepath
import runtime
import testing
import time
import internal.trace
import internal.trace.testtrace

let log_events = flag::bool("log-events", false, "whether to log high-level events; significantly slows down tests")

let dump_traces = flag::bool("dump-traces", false, "dump traces even on success")

let alloc_free = flag::bool("alloc-free", false, "run alloc/free trace experiment tests")

export function test_reader_golden(mutable t: &testing::T) {
    let (matches, err) = filepath::glob("./testdata/tests/*.test")
    if err != nil {
        t.common.fatalf("failed to glob for tests: %v", err)
    }
    for test_path in matches {
        let (test_name, err) = filepath::rel("./testdata", test_path)
        if err != nil {
            t.common.fatalf("failed to relativize testdata path: %v", err)
        }
        t.run(test_name, function(mutable t: &testing::T) {
            let (tr, ver, exp, err) = testtrace::parse_file(test_path)
            if err != nil {
                t.common.fatalf("failed to parse test file at %s: %v", test_path, err)
            }
            let mutable v = testtrace::new_validator()
            v.go_version = ver
            test_reader(t, tr, v, exp)
        })
    }
}

export function fuzz_reader(mutable f: &testing::F) {
    // Currently disabled because the parser doesn't do much validation and most
    // getters can be made to panic. Turn this on once the parser is meant to
    // reject invalid traces.
    const TEST_GETTERS = false
    f.fuzz(function(t: &testing::T, b: [byte]) {
        let (mutable r, err) = trace::new_reader(bytes::new_reader(b))
        if err != nil {
            return
        }
        loop {
            let (ev, err) = r.read_event()
            if err != nil {
                break
            }
            if not TEST_GETTERS {
                continue
            }
            when ev.kind() is {
                trace::EVENT_LABEL => {
                    ev.label()
                }
                trace::EVENT_LOG => {
                    ev.log()
                }
                trace::EVENT_METRIC => {
                    ev.metric()
                }
                trace::EVENT_RANGE_ACTIVE | trace::EVENT_RANGE_BEGIN => {
                    ev.range()
                }
                trace::EVENT_RANGE_END => {
                    ev.range()
                    ev.range_attributes()
                }
                trace::EVENT_STATE_TRANSITION => {
                    ev.state_transition()
                }
                trace::EVENT_REGION_BEGIN | trace::EVENT_REGION_END => {
                    ev.region()
                }
                trace::EVENT_TASK_BEGIN | trace::EVENT_TASK_END => {
                    ev.task()
                }
                trace::EVENT_SYNC => {
                }
                trace::EVENT_STACK_SAMPLE => {
                }
                trace::EVENT_BAD => {
                }
            }
        }
    })
}

function test_reader(mutable t: &testing::T, tr: io::Reader, mutable v: &testtrace::Validator, mutable exp: &testtrace::Expectation) {
    let (mutable r, err) = trace::new_reader(tr)
    if err != nil {
        {
            let err = exp.check(err)
            if err != nil {
                t.common.error(err)
            }
        }
        return
    }
    loop {
        let (ev, err) = r.read_event()
        if err == io::eof {
            break
        }
        v.go_version = r.go_version()
        if runtime::GOOS == "windows" or runtime::GOARCH == "wasm" {
            v.skip_clock_snapshot_checks()
        }
        if err != nil {
            {
                let err = exp.check(err)
                if err != nil {
                    t.common.error(err)
                }
            }
            return
        }
        if *log_events {
            t.common.log(ev.string())
        }
        {
            let err = v.event(ev)
            if err != nil {
                t.common.error(err)
            }
        }
    }
    {
        let err = exp.check(nil)
        if err != nil {
            t.common.error(err)
        }
    }
}

export function test_trace_gen_sync(mutable t: &testing::T) {
    struct Sync {
        export time: trace::Time,
        export clock_snapshot: &trace::ClockSnapshot,
    }
    let run_test = function(test_name: string, want_syncs: [Sync]) {
        t.run(test_name, function(mutable t: &testing::T) {
            let test_path = "testdata/tests/" + test_name
            let (r, _, _, mutable err) = testtrace::parse_file(test_path)
            if err != nil {
                t.common.fatalf("malformed test %s: bad trace file: %v", test_path, err)
            }
            let mutable tr: &trace::Reader = nil
            (tr, err) = trace::new_reader(r)
            if err != nil {
                t.common.fatalf("malformed test %s: bad trace file: %v", test_path, err)
            }
            let mutable sync_events: [trace::Event] = nil
            loop {
                let (ev, err) = tr.read_event()
                if err == io::eof {
                    break
                }
                if err != nil {
                    t.common.fatalf("malformed test %s: bad trace file: %v", test_path, err)
                }
                if ev.kind() == trace::EVENT_SYNC {
                    sync_events = sync_events.appending(ev)
                }
            }
            {
                let got = sync_events.length()
                let want = want_syncs.length()
                if got != want {
                    t.common.errorf("got %d sync events, want %d", got, want)
                }
            }
            for (i, want) in want_syncs {
                let got = sync_events[i]
                let got_sync = sync_events[i].sync()
                if got.time() != want.time {
                    t.common.errorf("sync=%d got time %d, want %d", i + 1, got.time(), want.time)
                }
                if got_sync.clock_snapshot == nil and want.clock_snapshot == nil {
                    continue
                }
                if got_sync.clock_snapshot.trace != want.clock_snapshot.trace {
                    t.common.errorf("sync=%d got trace time %d, want %d", i + 1, got_sync.clock_snapshot.trace, want.clock_snapshot.trace)
                }
                if not got_sync.clock_snapshot.wall.equal(want.clock_snapshot.wall) {
                    t.common.errorf("sync=%d got wall time %s, want %s", i + 1, got_sync.clock_snapshot.wall, want.clock_snapshot.wall)
                }
                if got_sync.clock_snapshot.mono != want.clock_snapshot.mono {
                    t.common.errorf("sync=%d got mono time %d, want %d", i + 1, got_sync.clock_snapshot.mono, want.clock_snapshot.mono)
                }
            }
        })
    }
    run_test("go123-sync.test", [Sync { time: 10, clock_snapshot: nil }, Sync { time: 40, clock_snapshot: nil }, Sync { time: 60, clock_snapshot: nil }, Sync { time: 63, clock_snapshot: nil }])
    run_test("go125-sync.test", [Sync { time: 9, clock_snapshot: &trace::ClockSnapshot { trace: 10, mono: 99, wall: time::date(2025, 2, 28, 15, 4, 9, 123, time::utc) } }, Sync { time: 38, clock_snapshot: &trace::ClockSnapshot { trace: 40, mono: 199, wall: time::date(2025, 2, 28, 15, 4, 10, 123, time::utc) } }, Sync { time: 58, clock_snapshot: &trace::ClockSnapshot { trace: 60, mono: 299, wall: time::date(2025, 2, 28, 15, 4, 11, 123, time::utc) } }, Sync { time: 83, clock_snapshot: nil }])
}
