// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/trace/subscribe_test.go
module trace_test

import bytes
import internal.trace as inttrace
import internal.trace.testtrace
import io
import runtime
import runtime.trace
import slices
import testing

export function test_subscribers(mutable t: &testing::T) {
    let validate = function(mutable t: &testing::T, source: string, tr: [byte]) {
        t.common.log("validating", source)
        defer function() {
            if t.common.failed() {
                testtrace::dump(t, "TestSubscribers." + source, tr, *dump_traces)
            }
        }()
        let (mutable r, err) = inttrace::new_reader(bytes::new_reader(tr))
        if err != nil {
            t.common.errorf("unexpected error creating trace reader for %s: %v", source, err)
            return
        }
        let mutable v = testtrace::new_validator()
        if runtime::GOOS == "windows" or runtime::GOARCH == "wasm" {
            v.skip_clock_snapshot_checks()
        }
        let mutable syncs: [integer] = nil
        let mutable evs = 0
        loop {
            let (ev, err) = r.read_event()
            if err == io::eof {
                break
            }
            if err != nil {
                t.common.errorf("unexpected error reading trace for %s: %v", source, err)
                break
            }
            {
                let err = v.event(ev)
                if err != nil {
                    t.common.errorf("event validation failed: %s", err)
                    break
                }
            }
            if ev.kind() == inttrace::EVENT_SYNC {
                syncs = syncs.appending(evs)
            }
            evs += 1
        }
        if not t.common.failed() {
            let ends = [syncs[0], syncs[syncs.length() - 1]]
            {
                let want_ends = [0, evs - 1]
                if not slices::equal(want_ends, ends) {
                    t.common.errorf("expected a sync event at each end of the trace, found sync events at %d instead of %d for %s", ends, want_ends, source)
                }
            }
        }
    }
    let validate_traces = function(t: &testing::T, mutable trace: &bytes::Buffer, mutable fr_trace: &bytes::Buffer) {
        validate(t, "tracer", trace.bytes())
        validate(t, "flightRecorder", fr_trace.bytes())
    }
    let start_flight_recorder = function(mutable t: &testing::T) -> &trace::FlightRecorder {
        let mutable fr = trace::new_flight_recorder(trace::FlightRecorderConfig {})
        {
            let err = fr.start()
            if err != nil {
                t.common.fatalf("unexpected error creating flight recorder: %v", err)
            }
        }
        return fr
    }
    let start_trace = function(mutable t: &testing::T, w: io::Writer) {
        {
            let err = trace::start(w)
            if err != nil {
                t.common.fatalf("unexpected error starting flight recorder: %v", err)
            }
        }
    }
    let stop_flight_recorder = function(mutable t: &testing::T, mutable fr: &trace::FlightRecorder, w: io::Writer) {
        {
            let (_, err) = fr.write_to(w)
            if err != nil {
                t.common.fatalf("unexpected error writing trace from flight recorder: %v", err)
            }
        }
        fr.stop()
    }
    let stop_trace = function() {
        trace::stop()
    }
    t.run("start(flight)_start(trace)_stop(trace)_stop(flight)", function(mutable t: &testing::T) {
        if trace::is_enabled() {
            t.common.skip("skipping because trace is already enabled")
        }
        let fr_buf = &bytes::Buffer {}
        let t_buf = &bytes::Buffer {}
        let mutable fr = start_flight_recorder(t)
        defer fr.stop()
        start_trace(t, t_buf)
        defer trace::stop()
        stop_trace()
        stop_flight_recorder(t, fr, fr_buf)
        validate_traces(t, t_buf, fr_buf)
    })
    t.run("start(trace)_start(flight)_stop(trace)_stop(flight)", function(mutable t: &testing::T) {
        if trace::is_enabled() {
            t.common.skip("skipping because trace is already enabled")
        }
        let fr_buf = &bytes::Buffer {}
        let t_buf = &bytes::Buffer {}
        start_trace(t, t_buf)
        defer trace::stop()
        let mutable fr = start_flight_recorder(t)
        defer fr.stop()
        stop_trace()
        stop_flight_recorder(t, fr, fr_buf)
        validate_traces(t, t_buf, fr_buf)
    })
    t.run("start(flight)_stop(flight)_start(trace)_stop(trace)", function(mutable t: &testing::T) {
        if trace::is_enabled() {
            t.common.skip("skipping because trace is already enabled")
        }
        let fr_buf = &bytes::Buffer {}
        let t_buf = &bytes::Buffer {}
        let mutable fr = start_flight_recorder(t)
        defer fr.stop()
        stop_flight_recorder(t, fr, fr_buf)
        start_trace(t, t_buf)
        defer trace::stop()
        stop_trace()
        validate_traces(t, t_buf, fr_buf)
    })
    t.run("start(flight)_stop(flight)_start(trace)_stop(trace)", function(mutable t: &testing::T) {
        if trace::is_enabled() {
            t.common.skip("skipping because trace is already enabled")
        }
        let fr_buf = &bytes::Buffer {}
        let t_buf = &bytes::Buffer {}
        let mutable fr = start_flight_recorder(t)
        defer fr.stop()
        stop_flight_recorder(t, fr, fr_buf)
        start_trace(t, t_buf)
        defer trace::stop()
        stop_trace()
        validate_traces(t, t_buf, fr_buf)
    })
    t.run("start(flight)_start(trace)_stop(flight)_stop(trace)", function(mutable t: &testing::T) {
        if trace::is_enabled() {
            t.common.skip("skipping because trace is already enabled")
        }
        let fr_buf = &bytes::Buffer {}
        let t_buf = &bytes::Buffer {}
        let mutable fr = start_flight_recorder(t)
        defer fr.stop()
        start_trace(t, t_buf)
        defer trace::stop()
        stop_flight_recorder(t, fr, fr_buf)
        stop_trace()
        validate_traces(t, t_buf, fr_buf)
    })
}
