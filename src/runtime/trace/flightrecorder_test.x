// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/trace/flightrecorder_test.go
module trace_test

import bytes
import context
import internal.trace as inttrace
import internal.trace.testtrace
import io
import runtime.trace
import slices
import sync
import sync.atomic
import testing
import time
import unsafe as _

//go:linkname test_flight_recorder_double_start runtime/trace.TestFlightRecorderDoubleStart
export function test_flight_recorder_double_start(mutable t: &testing::T) {
    let mutable fr = trace::new_flight_recorder(trace::FlightRecorderConfig {})
    {
        let err = fr.start()
        if err != nil {
            t.fatalf("unexpected error on Start: %v", err)
        }
    }
    {
        let err = fr.start()
        if err == nil {
            t.fatalf("expected error from double Start: %v", err)
        }
    }
    fr.stop()
}

//go:linkname test_flight_recorder_enabled runtime/trace.TestFlightRecorderEnabled
export function test_flight_recorder_enabled(mutable t: &testing::T) {
    let mutable fr = trace::new_flight_recorder(trace::FlightRecorderConfig {})
    if fr.enabled() {
        t.fatal("flight recorder is enabled, but never started")
    }
    {
        let err = fr.start()
        if err != nil {
            t.fatalf("unexpected error on Start: %v", err)
        }
    }
    if not fr.enabled() {
        t.fatal("flight recorder is not enabled, but started")
    }
    fr.stop()
    if fr.enabled() {
        t.fatal("flight recorder is enabled, but stopped")
    }
}

//go:linkname test_flight_recorder_write_to_disabled runtime/trace.TestFlightRecorderWriteToDisabled
export function test_flight_recorder_write_to_disabled(mutable t: &testing::T) {
    let mutable buf = bytes::Buffer {}
    let mutable fr = trace::new_flight_recorder(trace::FlightRecorderConfig {})
    {
        let (n, err) = fr.write_to(&buf)
        if err == nil {
            t.fatalf("successfully wrote %d bytes from disabled flight recorder", n)
        }
    }
    {
        let err = fr.start()
        if err != nil {
            t.fatalf("unexpected error on Start: %v", err)
        }
    }
    fr.stop()
    {
        let (n, err) = fr.write_to(&buf)
        if err == nil {
            t.fatalf("successfully wrote %d bytes from disabled flight recorder", n)
        }
    }
}

//go:linkname test_flight_recorder_concurrent_write_to runtime/trace.TestFlightRecorderConcurrentWriteTo
export function test_flight_recorder_concurrent_write_to(mutable t: &testing::T) {
    let mutable fr = trace::new_flight_recorder(trace::FlightRecorderConfig {})
    {
        let err = fr.start()
        if err != nil {
            t.fatalf("unexpected error on Start: %v", err)
        }
    }
    let mutable bufs: [bytes::Buffer; 2] = ([bytes::Buffer; 2])::zero()
    let mutable wg = sync::WaitGroup {}
    let mutable successes = atomic::Uint32 {}
    for i in 0..<bufs.length() {
        wg.add(1)
        concurrently { function() {
            defer wg.done()
            let (n, err) = fr.write_to(&bufs[i])
            if err != nil and err.error() == "call to WriteTo for trace.FlightRecorder already in progress" {
                if n != 0 {
                    t.errorf("(goroutine %d) WriteTo bytes written is non-zero for early bail out: %d", i, n)
                }
                return
            }
            if err != nil {
                t.errorf("(goroutine %d) failed to write snapshot for unexpected reason: %v", i, err)
            }
            successes.add(1)
            if n == 0 {
                t.errorf("(goroutine %d) wrote invalid trace of zero bytes in size", i)
            }
            if n != bufs[i].len() as int64 {
                t.errorf("(goroutine %d) trace length doesn't match WriteTo result: got %d, want %d", i, n, bufs[i].len() as int64)
            }
        }() }
    }
    wg.wait()
    fr.stop()
    if successes.load() == 0 {
        t.fatal("expected at least one success to write a snapshot, got zero")
    }
    for i in 0..<bufs.length() {
        let mutable buf = &bufs[i]
        if buf.len() == 0 {
            continue
        }
        test_reader(t, buf.bytes(), testtrace::expect_success())
    }
}

//go:linkname test_flight_recorder runtime/trace.TestFlightRecorder
export function test_flight_recorder(t: &testing::T) {
    test_flight_recorder_inner(t, trace::new_flight_recorder(trace::FlightRecorderConfig {}), function(snapshot: () -> unit) {
        snapshot()
    })
}

//go:linkname test_flight_recorder_start_stop runtime/trace.TestFlightRecorderStartStop
export function test_flight_recorder_start_stop(t: &testing::T) {
    let fr = trace::new_flight_recorder(trace::FlightRecorderConfig {})
    {
        let mutable i = 0
        while i < 5 {
            test_flight_recorder_inner(t, fr, function(snapshot: () -> unit) {
                snapshot()
            })
            i += 1
        }
    }
}

//go:linkname test_flight_recorder_log runtime/trace.TestFlightRecorderLog
export function test_flight_recorder_log(mutable t: &testing::T) {
    let tr = test_flight_recorder_inner(t, trace::new_flight_recorder(trace::FlightRecorderConfig {}), function(snapshot: () -> unit) {
        trace::log(context::background(), "message", "hello")
        snapshot()
    })
    let (mutable r, err) = inttrace::new_reader(bytes::new_reader(tr))
    if err != nil {
        t.fatalf("unexpected error creating trace reader: %v", err)
    }
    let mutable found = false
    loop {
        let (ev, err) = r.read_event()
        if err == io::eof {
            break
        }
        if err != nil {
            t.fatalf("unexpected error reading trace: %v", err)
        }
        if not found and ev.kind() == inttrace::EVENT_LOG {
            let log = ev.log()
            found = log.category == "message" and log.message == "hello"
        }
    }
    if not found {
        t.errorf("failed to find expected log message (%q, %q) in snapshot", "message", "hello")
    }
}

//go:linkname test_flight_recorder_generation_count runtime/trace.TestFlightRecorderGenerationCount
export function test_flight_recorder_generation_count(mutable t: &testing::T) {
    let test = function(mutable t: &testing::T, fr: &trace::FlightRecorder) {
        let tr = test_flight_recorder_inner(t, fr, function(snapshot: () -> unit) {
            time::sleep(3 * time::SECOND)
            snapshot()
        })
        let (mutable r, err) = inttrace::new_reader(bytes::new_reader(tr))
        if err != nil {
            t.fatalf("unexpected error creating trace reader: %v", err)
        }
        let mutable syncs: [integer] = nil
        let mutable evs = 0
        loop {
            let (ev, err) = r.read_event()
            if err == io::eof {
                break
            }
            if err != nil {
                t.fatalf("unexpected error reading trace: %v", err)
            }
            if ev.kind() == inttrace::EVENT_SYNC {
                syncs = syncs.appending(evs)
            }
            evs += 1
        }
        const WANT_MAX_SYNCS = 3
        if syncs.length() > WANT_MAX_SYNCS {
            t.errorf("expected at most %d sync events, found %d at %d", WANT_MAX_SYNCS, syncs.length(), syncs)
        }
        let ends = [syncs[0], syncs[syncs.length() - 1]]
        {
            let want_ends = [0, evs - 1]
            if not slices::equal(want_ends, ends) {
                t.errorf("expected a sync event at each end of the trace, found sync events at %d instead of %d", ends, want_ends)
            }
        }
    }
    t.run("MinAge", function(t: &testing::T) {
        let fr = trace::new_flight_recorder(trace::FlightRecorderConfig { min_age: time::MILLISECOND })
        test(t, fr)
    })
    t.run("MaxBytes", function(t: &testing::T) {
        let fr = trace::new_flight_recorder(trace::FlightRecorderConfig { max_bytes: 16 })
        test(t, fr)
    })
}

type FlightRecorderTestFunc = (() -> unit) -> unit

//go:linkname test_flight_recorder_inner runtime/trace.testFlightRecorder
function test_flight_recorder_inner(mutable t: &testing::T, mutable fr: &trace::FlightRecorder, f: FlightRecorderTestFunc) -> [byte] {
    if trace::is_enabled() {
        t.skip("cannot run flight recorder tests when tracing is enabled")
    }
    {
        let err = fr.start()
        if err != nil {
            t.fatalf("unexpected error on Start: %v", err)
        }
    }
    let mutable buf = bytes::Buffer {}
    let callback = function() {
        let (n, err) = fr.write_to(&buf)
        if err != nil {
            t.errorf("unexpected failure during flight recording: %v", err)
            return
        }
        if n < 16 {
            t.errorf("expected a trace size of at least 16 bytes, got %d", n)
        }
        if n != buf.len() as int64 {
            t.errorf("WriteTo result doesn't match trace size: got %d, want %d", n, buf.len() as int64)
        }
    }
    f(callback)
    fr.stop()
    let trace_bytes = buf.bytes()
    test_reader(t, trace_bytes, testtrace::expect_success())
    return trace_bytes
}

//go:linkname test_reader runtime/trace.testReader
function test_reader(mutable t: &testing::T, tb: [byte], mutable exp: &testtrace::Expectation) {
    let (mutable r, err) = inttrace::new_reader(bytes::new_reader(tb))
    if err != nil {
        {
            let err = exp.check(err)
            if err != nil {
                t.error(err)
            }
        }
        return
    }
    let mutable v = testtrace::new_validator()
    v.skip_clock_snapshot_checks()
    loop {
        let (ev, err) = r.read_event()
        if err == io::eof {
            break
        }
        if err != nil {
            {
                let err = exp.check(err)
                if err != nil {
                    t.error(err)
                }
            }
            return
        }
        {
            let err = v.event(ev)
            if err != nil {
                t.error(err)
            }
        }
    }
    {
        let err = exp.check(nil)
        if err != nil {
            t.error(err)
        }
    }
    if t.failed() or *dump_traces {
        testtrace::dump(t, "trace", tb, *dump_traces)
    }
}

//go:linkname test_trace_and_flight_recorder runtime/trace.TestTraceAndFlightRecorder
export function test_trace_and_flight_recorder(mutable t: &testing::T) {
    let mutable t_buf = bytes::Buffer {}
    let mutable fr_buf = bytes::Buffer {}
    {
        let err = trace::start(&t_buf)
        if err != nil {
            t.errorf("unable to start execution tracer: %s", err)
        }
    }
    let mutable fr = trace::new_flight_recorder(trace::FlightRecorderConfig { max_bytes: 16 })
    fr.start()
    fr.write_to(&fr_buf)
    fr.stop()
    trace::stop()
    if t_buf.len() == 0 or fr_buf.len() == 0 {
        t.errorf("None of these should be equal to zero: %d %d", t_buf.len(), fr_buf.len())
    }
    if t_buf.len() <= fr_buf.len() {
        t.errorf("trace should be longer than the flight recorder: trace=%d flight record=%d", t_buf.len(), fr_buf.len())
    }
}
