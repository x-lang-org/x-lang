// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/trace/recorder.go
module trace

import fmt
import slices
import time
import unsafe as _

// A recorder receives bytes from the runtime tracer, processes it.
struct Recorder {
    r: &FlightRecorder,
    header_received: boolean,
}

export function (mutable w: &Recorder).write(b: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    let mutable r = w.r
    defer function() {
        if err != nil {
            if r.err == nil {
                r.err = err
            }
        }
    }()
    if not w.header_received {
        if b.length() < r.header.length() {
            return (0, fmt::errorf("expected at least %d bytes in the first write", r.header.length()))
        }
        r.header = b[..<16] as [byte; 16]
        n += 16
        w.header_received = true
    }
    if b.length() == n {
        return (n, nil)
    }
    let mutable ba = Batch {}
    let mutable nb: uint64 = 0
    (ba, nb, err) = read_batch(b[n..])
    if err != nil {
        return (b.length() - (nb as integer) - n, err)
    }
    n += nb as integer
    if ba.gen != 0 and r.active.gen == 0 {
        r.active.gen = ba.gen
    }
    if ba.time != 0 and (r.active.min_time == 0 or r.active.min_time > r.freq.mul(ba.time)) {
        r.active.min_time = r.freq.mul(ba.time)
    }
    r.active.size += ba.data.length()
    r.active.batches = r.active.batches.appending(ba.data)
    return (b.length(), nil)
}

function (w: &Recorder).end_generation() {
    let mutable r = w.r
    r.ring_mu.lock()
    let now = trace_time_now(r.freq)
    let mutable new_ring: [RawGeneration] = [r.active]
    let mutable size = r.active.size
    {
        let mutable i = r.ring.length() - 1
        while i >= 0 {
            if size as uint64 > r.want_size or now.sub(new_ring[new_ring.length() - 1].min_time) > r.want_dur {
                break
            }
            size += r.ring[i].size
            new_ring = new_ring.appending(r.ring[i])
            i -= 1
        }
    }
    slices::reverse(new_ring)
    r.ring = new_ring
    r.ring_mu.unlock()
    r.active = RawGeneration {}
}

struct RawGeneration {
    gen: uint64,
    size: integer,
    min_time: EventTime,
    batches: [[byte]],
}

//go:linkname trace_time_now runtime/trace.traceTimeNow
function trace_time_now(freq: Frequency) -> EventTime {
    return freq.mul(runtime_trace_clock_now() as Timestamp)
}

//go:linkname runtime_trace_clock_now runtime.traceClockNow
extern function runtime_trace_clock_now() -> uint64

// Frequency is nanoseconds per timestamp unit.
type Frequency = float

// Frequency.mul multiplies an unprocessed timestamp to produce a time in nanoseconds.
function (f: Frequency).mul(t: Timestamp) -> EventTime {
    return ((t as float) * (f as float)) as EventTime
}

// EventTime is a timestamp in nanoseconds.
// It corresponds to the monotonic clock on the platform that the
// trace was taken, and so is possible to correlate with timestamps
// for other traces taken on the same machine using the same clock
// (i.e. no reboots in between).
// The actual absolute value of the timestamp is only meaningful in
// relation to other timestamps from the same clock.
// BUG: Timestamps coming from traces on Windows platforms are
// only comparable with timestamps from the same trace. Timestamps
// across traces cannot be compared, because the system clock is
// not used as of Go 1.22.
// BUG: Traces produced by Go versions 1.21 and earlier cannot be
// compared with timestamps from other traces taken on the same
// machine. This is because the system clock was not used at all
// to collect those timestamps.
type EventTime = int64

// EventTime.sub subtracts t0 from t, returning the duration in nanoseconds.
export function (t: EventTime).sub(t0: EventTime) -> time::Duration {
    return ((t as int64) - (t0 as int64)) as time::Duration
}
