// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/trace/subscribe.go
module trace

import fmt
import internal.trace.tracev2
import io
import runtime
import sync
import sync.atomic
import unsafe as _

let mutable tracing = TraceMultiplexer {}

struct TraceMultiplexer {
    export mutex: sync::Mutex,
    enabled: atomic::Bool,
    subscribers: integer,
    subscribers_mu: sync::Mutex,
    trace_start_writer: io::Writer,
    flight_recorder: &Recorder,
}

export function (self_recv: &TraceMultiplexer).lock() {
    self_recv.mutex.lock()
}

export function (self_recv: &TraceMultiplexer).try_lock() -> boolean {
    return self_recv.mutex.try_lock()
}

export function (self_recv: &TraceMultiplexer).unlock() {
    self_recv.mutex.unlock()
}

function (mutable t: &TraceMultiplexer).subscribe_flight_recorder(r: &Recorder) -> Error {
    t.mutex.lock()
    defer t.mutex.unlock()
    t.subscribers_mu.lock()
    if t.flight_recorder != nil {
        t.subscribers_mu.unlock()
        return fmt::errorf("flight recorder already enabled")
    }
    t.flight_recorder = r
    t.subscribers_mu.unlock()
    {
        let err = t.added_subscriber()
        if err != nil {
            t.subscribers_mu.lock()
            t.flight_recorder = nil
            t.subscribers_mu.unlock()
            return err
        }
    }
    return nil
}

function (mutable t: &TraceMultiplexer).unsubscribe_flight_recorder() -> Error {
    t.mutex.lock()
    defer t.mutex.unlock()
    t.removing_subscriber()
    t.subscribers_mu.lock()
    if t.flight_recorder == nil {
        t.subscribers_mu.unlock()
        return fmt::errorf("attempt to unsubscribe missing flight recorder")
    }
    t.flight_recorder = nil
    t.subscribers_mu.unlock()
    t.removed_subscriber()
    return nil
}

function (mutable t: &TraceMultiplexer).subscribe_trace_start_writer(w: io::Writer) -> Error {
    t.mutex.lock()
    defer t.mutex.unlock()
    t.subscribers_mu.lock()
    if t.trace_start_writer != nil {
        t.subscribers_mu.unlock()
        return fmt::errorf("execution tracer already enabled")
    }
    t.trace_start_writer = w
    t.subscribers_mu.unlock()
    {
        let err = t.added_subscriber()
        if err != nil {
            t.subscribers_mu.lock()
            t.trace_start_writer = nil
            t.subscribers_mu.unlock()
            return err
        }
    }
    return nil
}

function (mutable t: &TraceMultiplexer).unsubscribe_trace_start_writer() {
    t.mutex.lock()
    defer t.mutex.unlock()
    t.removing_subscriber()
    t.subscribers_mu.lock()
    if t.trace_start_writer == nil {
        t.subscribers_mu.unlock()
        return
    }
    t.trace_start_writer = nil
    t.subscribers_mu.unlock()
    t.removed_subscriber()
    return
}

function (mutable t: &TraceMultiplexer).added_subscriber() -> Error {
    if t.enabled.load() {
        runtime_trace_advance(false)
    } else {
        {
            let err = t.start_locked()
            if err != nil {
                return err
            }
        }
    }
    t.subscribers += 1
    return nil
}

function (mutable t: &TraceMultiplexer).removing_subscriber() {
    if t.subscribers == 0 {
        return
    }
    t.subscribers -= 1
    if t.subscribers == 0 {
        runtime::stop_trace()
        t.enabled.store(false)
    } else {
        runtime_trace_advance(false)
    }
}

function (t: &TraceMultiplexer).removed_subscriber() {
    if t.subscribers > 0 {
        runtime_trace_advance(false)
    }
}

function (mutable t: &TraceMultiplexer).start_locked() -> Error {
    {
        let err = runtime::start_trace()
        if err != nil {
            return err
        }
    }
    t.subscribers_mu.lock()
    let mutable flight_recorder = t.flight_recorder
    let mutable trace_start_writer = t.trace_start_writer
    t.subscribers_mu.unlock()
    concurrently { function() {
        let header = runtime::read_trace()
        if trace_start_writer != nil {
            trace_start_writer.write(header)
        }
        if flight_recorder != nil {
            flight_recorder.write(header)
        }
        loop {
            let data = runtime::read_trace()
            if data == nil {
                break
            }
            if trace_start_writer != nil {
                trace_start_writer.write(data)
            }
            if flight_recorder != nil {
                flight_recorder.write(data)
            }
            if data.length() == 1 and data[0] as tracev2::EventType == tracev2::EV_END_OF_GENERATION {
                if flight_recorder != nil {
                    flight_recorder.end_generation()
                }
                t.subscribers_mu.lock()
                let fr_is_new = flight_recorder != t.flight_recorder and t.flight_recorder != nil
                let tr_is_new = trace_start_writer != t.trace_start_writer and t.trace_start_writer != nil
                flight_recorder = t.flight_recorder
                trace_start_writer = t.trace_start_writer
                t.subscribers_mu.unlock()
                if tr_is_new {
                    trace_start_writer.write(header)
                }
                if fr_is_new {
                    flight_recorder.write(header)
                }
            }
        }
    }() }
    t.enabled.store(true)
    return nil
}
