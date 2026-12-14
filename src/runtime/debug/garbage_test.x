// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/debug/garbage_test.go
module debug_test

import internal.testenv
import os
import runtime
import runtime.debug as .
import testing
import time
import unsafe as _

//go:linkname test_read_gc_stats runtime/debug.TestReadGCStats
export function test_read_gc_stats(mutable t: &testing::T) {
    defer set_gc_percent(set_gc_percent(-1))
    let mutable stats: GCStats = debug::GCStats {}
    let mutable mstats = runtime::MemStats {}
    let mutable minimum: time::Duration = 0
    let mutable maximum: time::Duration = 0
    stats.pause_quantiles = ([time::Duration])::with_length(10)
    read_gc_stats(&stats)
    runtime::gc()
    read_gc_stats(&stats)
    runtime::read_mem_stats(&mstats)
    if stats.num_gc != mstats.num_gc as int64 {
        t.errorf("stats.NumGC = %d, but mstats.NumGC = %d", stats.num_gc, mstats.num_gc)
    }
    if stats.pause_total != mstats.pause_total_ns as time::Duration {
        t.errorf("stats.PauseTotal = %d, but mstats.PauseTotalNs = %d", stats.pause_total, mstats.pause_total_ns)
    }
    if stats.last_gc.unix_nano() != mstats.last_gc as int64 {
        t.errorf("stats.LastGC.UnixNano = %d, but mstats.LastGC = %d", stats.last_gc.unix_nano(), mstats.last_gc)
    }
    let mutable n = mstats.num_gc as integer
    if n > mstats.pause_ns.length() {
        n = mstats.pause_ns.length()
    }
    if stats.pause.length() != n {
        t.errorf("len(stats.Pause) = %d, want %d", stats.pause.length(), n)
    } else {
        let mutable off = ((mstats.num_gc as integer) + mstats.pause_ns.length() - 1) % mstats.pause_ns.length()
        {
            let mutable i = 0
            while i < n {
                let dt = stats.pause[i]
                if dt != mstats.pause_ns[off] as time::Duration {
                    t.errorf("stats.Pause[%d] = %d, want %d", i, dt, mstats.pause_ns[off])
                }
                maximum = max(maximum, dt)
                if i == 0 {
                    minimum = dt
                } else {
                    minimum = min(minimum, dt)
                }
                off = (off + mstats.pause_ns.length() - 1) % mstats.pause_ns.length()
                i += 1
            }
        }
    }
    let q = stats.pause_quantiles
    let nq = q.length()
    if q[0] != minimum or q[nq - 1] != maximum {
        t.errorf("stats.PauseQuantiles = [%d, ..., %d], want [%d, ..., %d]", q[0], q[nq - 1], minimum, maximum)
    }
    {
        let mutable i = 0
        while i < nq - 1 {
            if q[i] > q[i + 1] {
                t.errorf("stats.PauseQuantiles[%d]=%d > stats.PauseQuantiles[%d]=%d", i, q[i], i + 1, q[i + 1])
            }
            i += 1
        }
    }
    if stats.pause_end.length() != n {
        t.fatalf("len(stats.PauseEnd) = %d, want %d", stats.pause_end.length(), n)
    }
    let mutable off = ((mstats.num_gc as integer) + mstats.pause_end.length() - 1) % mstats.pause_end.length()
    {
        let mutable i = 0
        while i < n {
            let dt = stats.pause_end[i]
            if dt.unix_nano() != mstats.pause_end[off] as int64 {
                t.errorf("stats.PauseEnd[%d] = %d, want %d", i, dt.unix_nano(), mstats.pause_end[off])
            }
            off = (off + mstats.pause_end.length() - 1) % mstats.pause_end.length()
            i += 1
        }
    }
}

let mutable big: [byte]

//go:linkname test_free_os_memory runtime/debug.TestFreeOSMemory
export function test_free_os_memory(mutable t: &testing::T) {
    const BIG_BYTES = 32 << 20
    big = ([byte])::with_length(BIG_BYTES)
    runtime::gc()
    let mutable before = runtime::MemStats {}
    runtime::read_mem_stats(&before)
    big = nil
    free_os_memory()
    let mutable after = runtime::MemStats {}
    runtime::read_mem_stats(&after)
    if after.heap_released <= before.heap_released {
        t.fatalf("no memory released: %d -> %d", before.heap_released, after.heap_released)
    }
    let mutable slack = (BIG_BYTES / 2) as uint64
    let page_size = os::getpagesize() as uint64
    if page_size > 8 << 10 {
        slack += page_size * 2
    }
    if slack > BIG_BYTES {
        return
    }
    if after.heap_released - before.heap_released < BIG_BYTES - slack {
        t.fatalf("less than %d released: %d -> %d", BIG_BYTES - slack, before.heap_released, after.heap_released)
    }
}

//go:linkname set_gc_percent_ballast runtime/debug.setGCPercentBallast
let mutable set_gc_percent_ballast: any

//go:linkname set_gc_percent_sink runtime/debug.setGCPercentSink
let mutable set_gc_percent_sink: any

//go:linkname test_set_gc_percent runtime/debug.TestSetGCPercent
export function test_set_gc_percent(mutable t: &testing::T) {
    testenv::skip_flaky(t, 20076)
    let old = set_gc_percent(123)
    let new = set_gc_percent(old)
    if new != 123 {
        t.errorf("SetGCPercent(123); SetGCPercent(x) = %d, want 123", new)
    }
    defer function() {
        set_gc_percent(old)
        (set_gc_percent_ballast, set_gc_percent_sink) = (nil, nil)
    }()
    set_gc_percent(100)
    runtime::gc()
    // Create 100 MB of live heap as a baseline.
    const BASELINE = 100 << 20
    let mutable ms = runtime::MemStats {}
    runtime::read_mem_stats(&ms)
    set_gc_percent_ballast = ([byte])::with_length(BASELINE - ms.alloc)
    runtime::gc()
    runtime::read_mem_stats(&ms)
    if abs64(BASELINE - (ms.alloc as int64)) > 10 << 20 {
        t.fatalf("failed to set up baseline live heap; got %d MB, want %d MB", ms.alloc >> 20, BASELINE >> 20)
    }
    // NextGC should be ~200 MB.
    const THRESH = 20 << 20
    {
        let want = (2 * BASELINE) as int64
        if abs64(want - (ms.next_gc as int64)) > THRESH {
            t.errorf("NextGC = %d MB, want %d±%d MB", ms.next_gc >> 20, want >> 20, THRESH >> 20)
        }
    }
    {
        let mutable i = 0
        while i < (1.2 * BASELINE) as integer {
            set_gc_percent_sink = ([byte])::with_length(1 << 10)
            i += 1 << 10
        }
    }
    set_gc_percent_sink = nil
    set_gc_percent(50)
    runtime::read_mem_stats(&ms)
    {
        let want = (1.5 * BASELINE) as int64
        if abs64(want - (ms.next_gc as int64)) > THRESH {
            t.errorf("NextGC = %d MB, want %d±%d MB", ms.next_gc >> 20, want >> 20, THRESH >> 20)
        }
    }
    set_gc_percent(100)
    runtime::gc()
    set_gc_percent_sink = ([byte])::with_length((0.2 * BASELINE) as integer)
    runtime::read_mem_stats(&ms)
    let ngc1 = ms.num_gc
    set_gc_percent(10)
    set_gc_percent_sink = ([byte])::with_length(1 << 20)
    runtime::read_mem_stats(&ms)
    let ngc2 = ms.num_gc
    if ngc1 == ngc2 {
        t.errorf("expected GC to run but it did not")
    }
}

function abs64(a: int64) -> int64 {
    if a < 0 {
        return -a
    }
    return a
}

//go:linkname test_set_max_threads_ovf runtime/debug.TestSetMaxThreadsOvf
export function test_set_max_threads_ovf(t: &testing::T) {
    let nt = set_max_threads(1 << (30 + (~(0 as uint) >> 63)))
    set_max_threads(nt)
}
