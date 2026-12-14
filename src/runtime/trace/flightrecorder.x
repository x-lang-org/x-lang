// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/trace/flightrecorder.go
module trace

import fmt
import io
import sync
import time
import unsafe as _

// FlightRecorder represents a single consumer of a Go execution
// trace.
// It tracks a moving window over the execution trace produced by
// the runtime, always containing the most recent trace data.
// At most one flight recorder may be active at any given time,
// though flight recording is allowed to be concurrently active
// with a trace consumer using trace.Start.
// This restriction of only a single flight recorder may be removed
// in the future.
export struct FlightRecorder {
    err: Error,
    header: [byte; 16],
    active: RawGeneration,
    ring_mu: sync::Mutex,
    ring: [RawGeneration],
    freq: Frequency,
    target_size: uint64,
    target_period: time::Duration,
    enabled_field: boolean,
    writing: sync::Mutex,
    want_size: uint64,
    want_dur: time::Duration,
}

//go:linkname new_flight_recorder runtime/trace.NewFlightRecorder
// new_flight_recorder creates a new flight recorder from the provided configuration.
export function new_flight_recorder(cfg: FlightRecorderConfig) -> &FlightRecorder {
    let mutable fr = &FlightRecorder {}
    if cfg.max_bytes != 0 {
        fr.target_size = cfg.max_bytes
    } else {
        fr.target_size = 10 << 20
    }
    if cfg.min_age != 0 {
        fr.target_period = cfg.min_age
    } else {
        fr.target_period = 10 * time::SECOND
    }
    return fr
}

// FlightRecorder.start activates the flight recorder and begins recording trace data.
// Only one call to trace.Start may be active at any given time.
// In addition, currently only one flight recorder may be active in the program.
// Returns an error if the flight recorder cannot be started or is already started.
export function (mutable fr: &FlightRecorder).start() -> Error {
    if fr.enabled_field {
        return fmt::errorf("cannot enable a enabled flight recorder")
    }
    fr.want_size = fr.target_size
    fr.want_dur = fr.target_period
    fr.err = nil
    fr.freq = (1.0 / ((runtime_trace_clock_units_per_second() as float) / 1e9)) as Frequency
    {
        let err = tracing.subscribe_flight_recorder(&Recorder { r: fr })
        if err != nil {
            return err
        }
    }
    fr.enabled_field = true
    return nil
}

// FlightRecorder.stop ends recording of trace data. It blocks until any concurrent WriteTo calls complete.
export function (mutable fr: &FlightRecorder).stop() {
    if not fr.enabled_field {
        return
    }
    fr.enabled_field = false
    tracing.unsubscribe_flight_recorder()
    fr.active = RawGeneration {}
    fr.ring = nil
}

// FlightRecorder.enabled returns true if the flight recorder is active.
// Specifically, it will return true if Start did not return an error, and Stop has not yet been called.
// It is safe to call from multiple tasks simultaneously.
export function (fr: &FlightRecorder).enabled() -> boolean {
    return fr.enabled_field
}

// FlightRecorder.write_to snapshots the moving window tracked by the flight recorder.
// The snapshot is expected to contain data that is up-to-date as of when WriteTo is called,
// though this is not a hard guarantee.
// Only one task may execute WriteTo at a time.
// An error is returned upon failure to write to w, if another WriteTo call is already in-progress,
// or if the flight recorder is inactive.
export function (mutable fr: &FlightRecorder).write_to(w: io::Writer) -> (int64, Error) {
    let mutable n: int64 = 0
    let mutable err: Error = nil
    if not fr.enabled_field {
        return (0, fmt::errorf("cannot snapshot a disabled flight recorder"))
    }
    if not fr.writing.try_lock() {
        return (0, fmt::errorf("call to WriteTo for trace.FlightRecorder already in progress"))
    }
    defer fr.writing.unlock()
    runtime_trace_advance(false)
    fr.ring_mu.lock()
    let gens = fr.ring
    fr.ring_mu.unlock()
    let mutable nw: integer = 0
    (nw, err) = w.write(fr.header[..])
    if err != nil {
        return (nw as int64, err)
    }
    n += nw as int64
    for gen in gens {
        for data in gen.batches {
            (nw, err) = w.write(data)
            n += nw as int64
            if err != nil {
                return (n, err)
            }
        }
    }
    return (n, nil)
}

export struct FlightRecorderConfig {
    export min_age: time::Duration,
    export max_bytes: uint64,
}

//go:linkname runtime_trace_clock_units_per_second runtime/trace.runtime_traceClockUnitsPerSecond
extern function runtime_trace_clock_units_per_second() -> uint64

//go:linkname runtime_trace_advance runtime.traceAdvance
extern function runtime_trace_advance(stop_trace: boolean)
