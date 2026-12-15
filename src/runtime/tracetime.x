// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Trace time and clock.

// X 0.0.3 — src/runtime/tracetime.x
module runtime

import internal.goarch
import internal.trace.tracev2
import unsafe as _

// Timestamps in trace are produced through either nanotime or cputicks
// and divided by traceTimeDiv. nanotime is used everywhere except on
// platforms where osHasLowResClock is true, because the system clock
// isn't granular enough to get useful information out of a trace in
// many cases.
// This makes absolute values of timestamp diffs smaller, and so they are
// encoded in fewer bytes.
// The target resolution in all cases is 64 nanoseconds.
// This is based on the fact that fundamentally the execution tracer won't emit
// events more frequently than roughly every 200 ns or so, because that's roughly
// how long it takes to call through the scheduler.
// We could be more aggressive and bump this up to 128 ns while still getting
// useful data, but the extra bit doesn't save us that much and the headroom is
// nice to have.
// Hitting this target resolution is easy in the nanotime case: just pick a
// division of 64. In the cputicks case it's a bit more complex.
// For x86, on a 3 GHz machine, we'd want to divide by 3*64 to hit our target.
// To keep the division operation efficient, we round that up to 4*64, or 256.
// Given what cputicks represents, we use this on all other platforms except
// for PowerPC.
// The suggested increment frequency for PowerPC's time base register is
// 512 MHz according to Power ISA v2.07 section 6.2, so we use 32 on ppc64
// and ppc64le.
const TRACE_TIME_DIV = (1 - OS_HAS_LOW_RES_CLOCK_INT) * 64 + OS_HAS_LOW_RES_CLOCK_INT * (256 - 224 * (goarch::IS_PPC64 | goarch::IS_PPC64LE))

// TraceTime represents a timestamp for the trace.
type TraceTime = uint64

// trace_clock_now returns a monotonic timestamp. The clock this function gets
// the timestamp from is specific to tracing, and shouldn't be mixed with other
// clock sources.
// nosplit because it's called from exitsyscall and various trace writing functions,
// which are nosplit.
// traceClockNow is called by runtime/trace and golang.org/x/exp/trace using linkname.
//x:linkname trace_clock_now runtime.traceClockNow
//x:nosplit
function trace_clock_now() -> TraceTime {
    if OS_HAS_LOW_RES_CLOCK {
        return (cputicks_inner() / TRACE_TIME_DIV) as TraceTime
    }
    return (nanotime_inner() / TRACE_TIME_DIV) as TraceTime
}

// trace_clock_units_per_second estimates the number of trace clock units per
// second that elapse.
//x:linkname trace_clock_units_per_second runtime/trace.runtime_traceClockUnitsPerSecond
function trace_clock_units_per_second() -> uint64 {
    if OS_HAS_LOW_RES_CLOCK {
        return (ticks_per_second() / TRACE_TIME_DIV) as uint64
    }
    return (1.0 / (TRACE_TIME_DIV as float) * 1e9) as uint64
}

//x:linkname trace_sync_batch runtime.traceSyncBatch
function trace_sync_batch(gen: uintptr, frequency: uint64) {
    let mutable w = unsafe_trace_writer(gen, nil)
    (w, _) = w.ensure(3 + 5 * TRACE_BYTES_PER_NUMBER)
    w.trace_buf.byte(tracev2::EV_SYNC as byte)
    w.trace_buf.byte(tracev2::EV_FREQUENCY as byte)
    w.trace_buf.varint(frequency)
    let (sec, nsec, mono) = time_now()
    let mutable ts = trace_clock_now()
    if ts <= w.trace_buf.trace_buf_header.last_time {
        ts = w.trace_buf.trace_buf_header.last_time + 1
    }
    let ts_diff = (ts - w.trace_buf.trace_buf_header.last_time) as uint64
    w.trace_buf.trace_buf_header.last_time = ts
    w.trace_buf.byte(tracev2::EV_CLOCK_SNAPSHOT as byte)
    w.trace_buf.varint(ts_diff)
    w.trace_buf.varint(mono as uint64)
    w.trace_buf.varint(sec as uint64)
    w.trace_buf.varint(nsec as uint64)
    systemstack(function() {
        lock_inner(&trace.lock)
        trace_buf_flush(w.trace_buf, gen)
        unlock_inner(&trace.lock)
    })
}
