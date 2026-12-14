// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/mgcpacer_test.go
module runtime_test

import fmt
import math
import math.rand
import runtime as .
import testing
import time
import unsafe as _

//go:linkname test_gc_pacer runtime.TestGcPacer
export function test_gc_pacer(mutable t: &testing::T) {
    t.parallel()
    const INITIAL_HEAP_BYTES = 256 << 10
    for e in [&GcExecTest {
        name: "Steady",
        gc_percent: 100,
        memory_limit: math::MAX_INT64,
        globals_bytes: 32 << 10,
        n_cores: 8,
        alloc_rate: constant(33.0),
        scan_rate: constant(1024.0),
        growth_rate: constant(2.0).sum(ramp(-1.0, 12)),
        scannable_frac: constant(1.0),
        stack_bytes: constant(8192),
        length: 50,
        checker: function(t: &testing::T, mutable c: [GcCycleResult]) {
            let n = c.length()
            if n >= 25 {
                assert_in_epsilon(t, "GC utilization", c[n - 1].gc_utilization, gc_goal_utilization, 0.005)
                assert_in_epsilon(t, "GC utilization", c[n - 1].gc_utilization, c[n - 2].gc_utilization, 0.005)
                assert_in_range(t, "goal ratio", c[n - 1].goal_ratio(), 0.95, 1.05)
            }
        },
    }, &GcExecTest {
        name: "SteadyBigStacks",
        gc_percent: 100,
        memory_limit: math::MAX_INT64,
        globals_bytes: 32 << 10,
        n_cores: 8,
        alloc_rate: constant(132.0),
        scan_rate: constant(1024.0),
        growth_rate: constant(2.0).sum(ramp(-1.0, 12)),
        scannable_frac: constant(1.0),
        stack_bytes: constant(2048).sum(ramp(128 << 20, 8)),
        length: 50,
        checker: function(t: &testing::T, mutable c: [GcCycleResult]) {
            let n = c.length()
            if n >= 25 {
                assert_in_epsilon(t, "GC utilization", c[n - 1].gc_utilization, gc_goal_utilization, 0.005)
                assert_in_range(t, "goal ratio", c[n - 1].goal_ratio(), 0.95, 1.05)
                assert_in_epsilon(t, "GC utilization", c[n - 1].gc_utilization, c[n - 2].gc_utilization, 0.005)
            }
        },
    }, &GcExecTest {
        name: "SteadyBigGlobals",
        gc_percent: 100,
        memory_limit: math::MAX_INT64,
        globals_bytes: 128 << 20,
        n_cores: 8,
        alloc_rate: constant(132.0),
        scan_rate: constant(1024.0),
        growth_rate: constant(2.0).sum(ramp(-1.0, 12)),
        scannable_frac: constant(1.0),
        stack_bytes: constant(8192),
        length: 50,
        checker: function(t: &testing::T, mutable c: [GcCycleResult]) {
            let n = c.length()
            if n >= 25 {
                assert_in_epsilon(t, "GC utilization", c[n - 1].gc_utilization, gc_goal_utilization, 0.005)
                assert_in_range(t, "goal ratio", c[n - 1].goal_ratio(), 0.95, 1.05)
                assert_in_epsilon(t, "GC utilization", c[n - 1].gc_utilization, c[n - 2].gc_utilization, 0.005)
            }
        },
    }, &GcExecTest {
        name: "StepAlloc",
        gc_percent: 100,
        memory_limit: math::MAX_INT64,
        globals_bytes: 32 << 10,
        n_cores: 8,
        alloc_rate: constant(33.0).sum(ramp(66.0, 1).delay(50)),
        scan_rate: constant(1024.0),
        growth_rate: constant(2.0).sum(ramp(-1.0, 12)),
        scannable_frac: constant(1.0),
        stack_bytes: constant(8192),
        length: 100,
        checker: function(t: &testing::T, mutable c: [GcCycleResult]) {
            let n = c.length()
            if (n >= 25 and n < 50) or n >= 75 {
                assert_in_epsilon(t, "GC utilization", c[n - 1].gc_utilization, c[n - 2].gc_utilization, 0.005)
                assert_in_range(t, "goal ratio", c[n - 1].goal_ratio(), 0.95, 1.05)
            }
        },
    }, &GcExecTest {
        name: "HeavyStepAlloc",
        gc_percent: 100,
        memory_limit: math::MAX_INT64,
        globals_bytes: 32 << 10,
        n_cores: 8,
        alloc_rate: constant(33).sum(ramp(330, 1).delay(50)),
        scan_rate: constant(1024.0),
        growth_rate: constant(2.0).sum(ramp(-1.0, 12)),
        scannable_frac: constant(1.0),
        stack_bytes: constant(8192),
        length: 100,
        checker: function(t: &testing::T, mutable c: [GcCycleResult]) {
            let n = c.length()
            if (n >= 25 and n < 50) or n >= 75 {
                assert_in_epsilon(t, "GC utilization", c[n - 1].gc_utilization, c[n - 2].gc_utilization, 0.005)
                assert_in_range(t, "goal ratio", c[n - 1].goal_ratio(), 0.95, 1.05)
            }
        },
    }, &GcExecTest {
        name: "StepScannableFrac",
        gc_percent: 100,
        memory_limit: math::MAX_INT64,
        globals_bytes: 32 << 10,
        n_cores: 8,
        alloc_rate: constant(128.0),
        scan_rate: constant(1024.0),
        growth_rate: constant(2.0).sum(ramp(-1.0, 12)),
        scannable_frac: constant(0.2).sum(unit_val(0.5).delay(50)),
        stack_bytes: constant(8192),
        length: 100,
        checker: function(t: &testing::T, mutable c: [GcCycleResult]) {
            let n = c.length()
            if (n >= 25 and n < 50) or n >= 75 {
                assert_in_epsilon(t, "GC utilization", c[n - 1].gc_utilization, c[n - 2].gc_utilization, 0.005)
                assert_in_range(t, "goal ratio", c[n - 1].goal_ratio(), 0.95, 1.05)
            }
        },
    }, &GcExecTest {
        name: "HighGOGC",
        gc_percent: 1500,
        memory_limit: math::MAX_INT64,
        globals_bytes: 32 << 10,
        n_cores: 8,
        alloc_rate: random(7, 0x53).offset(165),
        scan_rate: constant(1024.0),
        growth_rate: constant(2.0).sum(ramp(-1.0, 12), random(0.01, 0x1), unit_val(14).delay(25)),
        scannable_frac: constant(1.0),
        stack_bytes: constant(8192),
        length: 50,
        checker: function(t: &testing::T, mutable c: [GcCycleResult]) {
            let n = c.length()
            if n > 12 {
                if n == 26 {
                    assert_in_range(t, "goal ratio", c[n - 1].goal_ratio(), 0.90, 15)
                } else {
                    assert_in_range(t, "goal ratio", c[n - 1].goal_ratio(), 0.90, 1.05)
                }
                assert_in_epsilon(t, "GC utilization", c[n - 1].gc_utilization, gc_goal_utilization, gc_goal_utilization + 0.03)
                assert_in_epsilon(t, "GC utilization", c[n - 1].gc_utilization, c[n - 2].gc_utilization, 0.03)
            }
        },
    }, &GcExecTest {
        name: "OscAlloc",
        gc_percent: 100,
        memory_limit: math::MAX_INT64,
        globals_bytes: 32 << 10,
        n_cores: 8,
        alloc_rate: oscillate(13, 0, 8).offset(67),
        scan_rate: constant(1024.0),
        growth_rate: constant(2.0).sum(ramp(-1.0, 12)),
        scannable_frac: constant(1.0),
        stack_bytes: constant(8192),
        length: 50,
        checker: function(t: &testing::T, mutable c: [GcCycleResult]) {
            let n = c.length()
            if n > 12 {
                assert_in_range(t, "goal ratio", c[n - 1].goal_ratio(), 0.95, 1.05)
                assert_in_range(t, "GC utilization", c[n - 1].gc_utilization, 0.25, 0.3)
            }
        },
    }, &GcExecTest {
        name: "JitterAlloc",
        gc_percent: 100,
        memory_limit: math::MAX_INT64,
        globals_bytes: 32 << 10,
        n_cores: 8,
        alloc_rate: random(13, 0xf).offset(132),
        scan_rate: constant(1024.0),
        growth_rate: constant(2.0).sum(ramp(-1.0, 12), random(0.01, 0xe)),
        scannable_frac: constant(1.0),
        stack_bytes: constant(8192),
        length: 50,
        checker: function(t: &testing::T, mutable c: [GcCycleResult]) {
            let n = c.length()
            if n > 12 {
                assert_in_range(t, "goal ratio", c[n - 1].goal_ratio(), 0.95, 1.025)
                assert_in_range(t, "GC utilization", c[n - 1].gc_utilization, 0.25, 0.275)
            }
        },
    }, &GcExecTest {
        name: "HeavyJitterAlloc",
        gc_percent: 100,
        memory_limit: math::MAX_INT64,
        globals_bytes: 32 << 10,
        n_cores: 8,
        alloc_rate: random(33.0, 0x0).offset(330),
        scan_rate: constant(1024.0),
        growth_rate: constant(2.0).sum(ramp(-1.0, 12), random(0.01, 0x152)),
        scannable_frac: constant(1.0),
        stack_bytes: constant(8192),
        length: 50,
        checker: function(t: &testing::T, mutable c: [GcCycleResult]) {
            let n = c.length()
            if n > 13 {
                assert_in_range(t, "goal ratio", c[n - 1].goal_ratio(), 0.95, 1.05)
                assert_in_epsilon(t, "GC utilization", c[n - 1].gc_utilization, c[n - 2].gc_utilization, 0.05)
                assert_in_epsilon(t, "GC utilization", c[n - 1].gc_utilization, c[11].gc_utilization, 0.05)
            }
        },
    }, &GcExecTest {
        name: "SmallHeapSlowAlloc",
        gc_percent: 100,
        memory_limit: math::MAX_INT64,
        globals_bytes: 32 << 10,
        n_cores: 8,
        alloc_rate: constant(1.0),
        scan_rate: constant(2048.0),
        growth_rate: constant(2.0).sum(ramp(-1.0, 3)),
        scannable_frac: constant(0.01),
        stack_bytes: constant(8192),
        length: 50,
        checker: function(t: &testing::T, mutable c: [GcCycleResult]) {
            let n = c.length()
            if n > 4 {
                assert_in_range(t, "goal ratio", c[n - 1].goal_ratio(), 0.925, 1.025)
                assert_in_range(t, "trigger ratio", c[n - 1].trigger_ratio(), 0.925, 0.975)
            }
            if n > 25 {
                assert_in_epsilon(t, "GC utilization", c[n - 1].gc_utilization, gc_goal_utilization, 0.005)
                assert_in_epsilon(t, "GC utilization", c[n - 1].gc_utilization, c[n - 2].gc_utilization, 0.05)
                assert_in_epsilon(t, "GC utilization", c[n - 1].gc_utilization, c[11].gc_utilization, 0.05)
            }
        },
    }, &GcExecTest {
        name: "MediumHeapSlowAlloc",
        gc_percent: 100,
        memory_limit: math::MAX_INT64,
        globals_bytes: 32 << 10,
        n_cores: 8,
        alloc_rate: constant(1.0),
        scan_rate: constant(2048.0),
        growth_rate: constant(2.0).sum(ramp(-1.0, 8)),
        scannable_frac: constant(0.01),
        stack_bytes: constant(8192),
        length: 50,
        checker: function(t: &testing::T, mutable c: [GcCycleResult]) {
            let n = c.length()
            if n > 9 {
                assert_in_range(t, "goal ratio", c[n - 1].goal_ratio(), 0.925, 1.025)
                assert_in_range(t, "trigger ratio", c[n - 1].trigger_ratio(), 0.925, 0.975)
            }
            if n > 25 {
                assert_in_epsilon(t, "GC utilization", c[n - 1].gc_utilization, gc_goal_utilization, 0.005)
                assert_in_epsilon(t, "GC utilization", c[n - 1].gc_utilization, c[n - 2].gc_utilization, 0.05)
                assert_in_epsilon(t, "GC utilization", c[n - 1].gc_utilization, c[11].gc_utilization, 0.05)
            }
        },
    }, &GcExecTest {
        name: "LargeHeapSlowAlloc",
        gc_percent: 100,
        memory_limit: math::MAX_INT64,
        globals_bytes: 32 << 10,
        n_cores: 8,
        alloc_rate: constant(1.0),
        scan_rate: constant(2048.0),
        growth_rate: constant(4.0).sum(ramp(-3.0, 12)),
        scannable_frac: constant(0.01),
        stack_bytes: constant(8192),
        length: 50,
        checker: function(t: &testing::T, mutable c: [GcCycleResult]) {
            let n = c.length()
            if n > 13 {
                assert_in_range(t, "goal ratio", c[n - 1].goal_ratio(), 0.95, 1.05)
                assert_in_range(t, "runway", c[n - 1].runway(), default_heap_minimum - (64 << 10), default_heap_minimum + (64 << 10))
            }
            if n > 25 {
                assert_in_epsilon(t, "GC utilization", c[n - 1].gc_utilization, gc_goal_utilization, 0.005)
                assert_in_epsilon(t, "GC utilization", c[n - 1].gc_utilization, c[n - 2].gc_utilization, 0.05)
                assert_in_epsilon(t, "GC utilization", c[n - 1].gc_utilization, c[11].gc_utilization, 0.05)
            }
        },
    }, &GcExecTest {
        name: "SteadyMemoryLimit",
        gc_percent: 100,
        memory_limit: 512 << 20,
        globals_bytes: 32 << 10,
        n_cores: 8,
        alloc_rate: constant(33.0),
        scan_rate: constant(1024.0),
        growth_rate: constant(2.0).sum(ramp(-1.0, 12)),
        scannable_frac: constant(1.0),
        stack_bytes: constant(8192),
        length: 50,
        checker: function(mutable t: &testing::T, mutable c: [GcCycleResult]) {
            let n = c.length()
            {
                let peak = c[n - 1].heap_peak
                if peak >= apply_memory_limit_heap_goal_headroom(512 << 20) {
                    t.errorf("peak heap size reaches heap limit: %d", peak)
                }
            }
            if n >= 25 {
                assert_in_epsilon(t, "GC utilization", c[n - 1].gc_utilization, gc_goal_utilization, 0.005)
                assert_in_epsilon(t, "GC utilization", c[n - 1].gc_utilization, c[n - 2].gc_utilization, 0.005)
                assert_in_range(t, "goal ratio", c[n - 1].goal_ratio(), 0.95, 1.05)
            }
        },
    }, &GcExecTest {
        name: "SteadyMemoryLimitNoGCPercent",
        gc_percent: -1,
        memory_limit: 512 << 20,
        globals_bytes: 32 << 10,
        n_cores: 8,
        alloc_rate: constant(33.0),
        scan_rate: constant(1024.0),
        growth_rate: constant(2.0).sum(ramp(-1.0, 12)),
        scannable_frac: constant(1.0),
        stack_bytes: constant(8192),
        length: 50,
        checker: function(mutable t: &testing::T, mutable c: [GcCycleResult]) {
            let n = c.length()
            {
                let goal = c[n - 1].heap_goal
                if goal != apply_memory_limit_heap_goal_headroom(512 << 20) {
                    t.errorf("heap goal is not the heap limit: %d", goal)
                }
            }
            if n >= 25 {
                assert_in_epsilon(t, "GC utilization", c[n - 1].gc_utilization, gc_goal_utilization, 0.005)
                assert_in_epsilon(t, "GC utilization", c[n - 1].gc_utilization, c[n - 2].gc_utilization, 0.005)
                assert_in_range(t, "goal ratio", c[n - 1].goal_ratio(), 0.95, 1.05)
            }
        },
    }, &GcExecTest {
        name: "ExceedMemoryLimit",
        gc_percent: 100,
        memory_limit: 512 << 20,
        globals_bytes: 32 << 10,
        n_cores: 8,
        alloc_rate: constant(33.0),
        scan_rate: constant(1024.0),
        growth_rate: constant(3.5).sum(ramp(-2.5, 12)),
        scannable_frac: constant(1.0),
        stack_bytes: constant(8192),
        length: 50,
        checker: function(mutable t: &testing::T, c: [GcCycleResult]) {
            let n = c.length()
            if n > 12 {
                {
                    let goal = c[n - 1].heap_goal
                    let live = c[n - 1].heap_live
                    if goal != live {
                        t.errorf("heap goal is not equal to live heap: %d != %d", goal, live)
                    }
                }
            }
            if n >= 25 {
                assert_in_epsilon(t, "GC utilization", c[n - 1].gc_utilization, 1.0, 0.005)
                assert_in_epsilon(t, "GC utilization", c[n - 1].gc_utilization, c[n - 2].gc_utilization, 0.005)
            }
        },
    }, &GcExecTest {
        name: "ExceedMemoryLimitNoGCPercent",
        gc_percent: -1,
        memory_limit: 512 << 20,
        globals_bytes: 32 << 10,
        n_cores: 8,
        alloc_rate: constant(33.0),
        scan_rate: constant(1024.0),
        growth_rate: constant(3.5).sum(ramp(-2.5, 12)),
        scannable_frac: constant(1.0),
        stack_bytes: constant(8192),
        length: 50,
        checker: function(mutable t: &testing::T, c: [GcCycleResult]) {
            let n = c.length()
            if n < 10 {
                {
                    let goal = c[n - 1].heap_goal
                    if goal != apply_memory_limit_heap_goal_headroom(512 << 20) {
                        t.errorf("heap goal is not the heap limit: %d", goal)
                    }
                }
            }
            if n > 12 {
                {
                    let goal = c[n - 1].heap_goal
                    let live = c[n - 1].heap_live
                    if goal != live {
                        t.errorf("heap goal is not equal to live heap: %d != %d", goal, live)
                    }
                }
            }
            if n >= 25 {
                assert_in_epsilon(t, "GC utilization", c[n - 1].gc_utilization, 1.0, 0.005)
                assert_in_epsilon(t, "GC utilization", c[n - 1].gc_utilization, c[n - 2].gc_utilization, 0.005)
            }
        },
    }, &GcExecTest {
        name: "MaintainMemoryLimit",
        gc_percent: 100,
        memory_limit: 512 << 20,
        globals_bytes: 32 << 10,
        n_cores: 8,
        alloc_rate: constant(33.0),
        scan_rate: constant(1024.0),
        growth_rate: constant(3.0).sum(ramp(-2.0, 12)),
        scannable_frac: constant(1.0),
        stack_bytes: constant(8192),
        length: 50,
        checker: function(mutable t: &testing::T, mutable c: [GcCycleResult]) {
            let n = c.length()
            if n > 12 {
                {
                    let goal = c[n - 1].heap_goal
                    if goal != apply_memory_limit_heap_goal_headroom(512 << 20) {
                        t.errorf("heap goal is not the heap limit: %d", goal)
                    }
                }
            }
            if n >= 25 {
                assert_in_epsilon(t, "GC utilization", c[n - 1].gc_utilization, gc_goal_utilization, 0.005)
                assert_in_epsilon(t, "GC utilization", c[n - 1].gc_utilization, c[n - 2].gc_utilization, 0.005)
                assert_in_range(t, "goal ratio", c[n - 1].goal_ratio(), 0.95, 1.05)
            }
        },
    }, &GcExecTest {
        name: "MaintainMemoryLimitNoGCPercent",
        gc_percent: -1,
        memory_limit: 512 << 20,
        globals_bytes: 32 << 10,
        n_cores: 8,
        alloc_rate: constant(33.0),
        scan_rate: constant(1024.0),
        growth_rate: constant(3.0).sum(ramp(-2.0, 12)),
        scannable_frac: constant(1.0),
        stack_bytes: constant(8192),
        length: 50,
        checker: function(mutable t: &testing::T, mutable c: [GcCycleResult]) {
            let n = c.length()
            {
                let goal = c[n - 1].heap_goal
                if goal != apply_memory_limit_heap_goal_headroom(512 << 20) {
                    t.errorf("heap goal is not the heap limit: %d", goal)
                }
            }
            if n >= 25 {
                assert_in_epsilon(t, "GC utilization", c[n - 1].gc_utilization, gc_goal_utilization, 0.005)
                assert_in_epsilon(t, "GC utilization", c[n - 1].gc_utilization, c[n - 2].gc_utilization, 0.005)
                assert_in_range(t, "goal ratio", c[n - 1].goal_ratio(), 0.95, 1.05)
            }
        },
    }] {
        t.run(e.name, function(mutable t: &testing::T) {
            t.parallel()
            let c = new_gc_controller(e.gc_percent, e.memory_limit)
            let mutable bytes_allocated_black_last: int64 = 0
            let mutable results = ([GcCycleResult])::with_capacity(e.length)
            {
                let mutable i = 0
                while i < e.length {
                    let cycle = e.next()
                    c.start_cycle(cycle.stack_bytes, e.globals_bytes, cycle.scannable_frac, e.n_cores)
                    const REVISE_PERIOD = 500 * time::MICROSECOND
                    const RATE_CONV = 1024 * (REVISE_PERIOD as float) / (time::MILLISECOND as float)
                    let mutable next_heap_marked: int64 = 0
                    if i == 0 {
                        next_heap_marked = INITIAL_HEAP_BYTES
                    } else {
                        next_heap_marked = ((((c.heap_marked() as int64) - bytes_allocated_black_last) as float) * cycle.growth_rate) as int64
                    }
                    let mutable globals_scan_work_left = e.globals_bytes as int64
                    let mutable stack_scan_work_left = cycle.stack_bytes as int64
                    let mutable heap_scan_work_left = ((next_heap_marked as float) * cycle.scannable_frac) as int64
                    let do_work = function(mutable work: int64) -> (int64, int64, int64) {
                        let mutable deltas: [int64; 3] = ([int64; 3])::zero()
                        for (i, work_left) in [&globals_scan_work_left, &stack_scan_work_left, &heap_scan_work_left] {
                            if *work_left == 0 {
                                continue
                            }
                            if *work_left > work {
                                deltas[i] += work
                                *work_left -= work
                                work = 0
                                break
                            } else {
                                deltas[i] += *work_left
                                work -= *work_left
                                *work_left = 0
                            }
                        }
                        return (deltas[0], deltas[1], deltas[2])
                    }
                    let mutable gc_duration: int64 = 0
                    let mutable assist_time: int64 = 0
                    let mutable bytes_allocated_black: int64 = 0
                    while heap_scan_work_left + stack_scan_work_left + globals_scan_work_left > 0 {
                        let assist_ratio = c.assist_work_per_byte()
                        let mutable utilization = assist_ratio * cycle.alloc_rate / (assist_ratio * cycle.alloc_rate + cycle.scan_rate)
                        if utilization < gc_background_utilization {
                            utilization = gc_background_utilization
                        }
                        let bytes_scanned = (cycle.scan_rate * RATE_CONV * (e.n_cores as float) * utilization) as int64
                        let bytes_allocated = (cycle.alloc_rate * RATE_CONV * (e.n_cores as float) * (1 - utilization)) as int64
                        let (globals_scanned, stack_scanned, heap_scanned) = do_work(bytes_scanned)
                        let mutable actual_elapsed = REVISE_PERIOD
                        let mutable actual_allocated = bytes_allocated
                        {
                            let actual_scanned = globals_scanned + stack_scanned + heap_scanned
                            if actual_scanned < bytes_scanned {
                                actual_elapsed = ((actual_scanned as float) * (REVISE_PERIOD as float) / (cycle.scan_rate * RATE_CONV * (e.n_cores as float) * utilization)) as time::Duration
                                actual_allocated = (cycle.alloc_rate * RATE_CONV * (actual_elapsed as float) / (REVISE_PERIOD as float) * (e.n_cores as float) * (1 - utilization)) as int64
                            }
                        }
                        c.revise(GCControllerReviseDelta {
                            heap_live: actual_allocated,
                            heap_scan: ((actual_allocated as float) * cycle.scannable_frac) as int64,
                            heap_scan_work: heap_scanned,
                            stack_scan_work: stack_scanned,
                            globals_scan_work: globals_scanned,
                        })
                        assist_time += ((actual_elapsed as float) * (e.n_cores as float) * (utilization - gc_background_utilization)) as int64
                        gc_duration += actual_elapsed as int64
                        bytes_allocated_black += actual_allocated
                    }
                    let mutable result = GcCycleResult {
                        cycle: i + 1,
                        heap_live: c.heap_marked(),
                        heap_scannable: ((((c.heap_marked() as int64) - bytes_allocated_black_last) as float) * cycle.scannable_frac) as int64,
                        heap_trigger: c.triggered(),
                        heap_peak: c.heap_live(),
                        heap_goal: c.heap_goal(),
                        gc_utilization: (assist_time as float) / ((gc_duration as float) * (e.n_cores as float)) + gc_background_utilization,
                    }
                    t.log("GC", result.string())
                    results = results.appending(result)
                    e.check(t, results)
                    c.end_cycle((next_heap_marked + bytes_allocated_black) as uint64, assist_time, gc_duration, e.n_cores)
                    bytes_allocated_black_last = bytes_allocated_black
                    i += 1
                }
            }
        })
    }
}

struct GcExecTest {
    name: string,
    gc_percent: integer,
    memory_limit: int64,
    globals_bytes: uint64,
    n_cores: integer,
    alloc_rate: Float64Stream,
    scan_rate: Float64Stream,
    growth_rate: Float64Stream,
    scannable_frac: Float64Stream,
    stack_bytes: Float64Stream,
    length: integer,
    checker: (&testing::T, [GcCycleResult]) -> unit,
}

// MIN_RATE is an arbitrary minimum for allocRate, scanRate, and growthRate.
// These values just cannot be zero.
const MIN_RATE = 0.0001

function (e: &GcExecTest).next() -> GcCycle {
    return GcCycle {
        alloc_rate: e.alloc_rate.min(MIN_RATE)(),
        scan_rate: e.scan_rate.min(MIN_RATE)(),
        growth_rate: e.growth_rate.min(MIN_RATE)(),
        scannable_frac: e.scannable_frac.limit(0, 1)(),
        stack_bytes: e.stack_bytes.quantize(2048).min(0)() as uint64,
    }
}

function (e: &GcExecTest).check(mutable t: &testing::T, results: [GcCycleResult]) {
    t.helper()
    let n = results.length()
    when n is {
        0 => {
            t.fatal("no results passed to check")
            return
        }
        1 => {
            if results[0].cycle != 1 {
                t.error("first cycle has incorrect number")
            }
        }
        _ => {
            if results[n - 1].cycle != results[n - 2].cycle + 1 {
                t.error("cycle numbers out of order")
            }
        }
    }
    {
        let u = results[n - 1].gc_utilization
        if u < 0 or u > 1 {
            t.fatal("GC utilization not within acceptable bounds")
        }
    }
    {
        let s = results[n - 1].heap_scannable
        if s < 0 {
            t.fatal("heapScannable is negative")
        }
    }
    if e.checker == nil {
        t.fatal("test-specific checker is missing")
    }
    e.checker(t, results)
}

struct GcCycle {
    alloc_rate: float,
    scan_rate: float,
    growth_rate: float,
    scannable_frac: float,
    stack_bytes: uint64,
}

struct GcCycleResult {
    cycle: integer,
    heap_live: uint64,
    heap_trigger: uint64,
    heap_goal: uint64,
    heap_peak: uint64,
    heap_scannable: int64,
    gc_utilization: float,
}

function (r: &GcCycleResult).goal_ratio() -> float {
    return (r.heap_peak as float) / (r.heap_goal as float)
}

function (r: &GcCycleResult).runway() -> float {
    return (r.heap_goal - r.heap_trigger) as float
}

function (r: &GcCycleResult).trigger_ratio() -> float {
    return ((r.heap_trigger - r.heap_live) as float) / ((r.heap_goal - r.heap_live) as float)
}

export function (r: &GcCycleResult).string() -> string {
    return fmt::sprintf("%d %2.1f%% %d->%d->%d (goal: %d)", r.cycle, r.gc_utilization * 100, r.heap_live, r.heap_trigger, r.heap_peak, r.heap_goal)
}

//go:linkname assert_in_epsilon runtime.assertInEpsilon
function assert_in_epsilon(mutable t: &testing::T, name: string, a: float, b: float, epsilon: float) {
    t.helper()
    assert_in_range(t, name, a, b - epsilon, b + epsilon)
}

//go:linkname assert_in_range runtime.assertInRange
function assert_in_range(mutable t: &testing::T, name: string, a: float, min: float, max: float) {
    t.helper()
    if a < min or a > max {
        t.errorf("%s not in range (%f, %f): %f", name, min, max, a)
    }
}

// Float64Stream is a function that generates an infinite stream of
// float64 values when called repeatedly.
type Float64Stream = () -> float

// constant returns a stream that generates the value c.
function constant(c: float) -> Float64Stream {
    return function() -> float {
        return c
    }
}

//go:linkname unit_val runtime.unit
// unit_val returns a stream that generates a single peak with
// amplitude amp, followed by zeroes.
// In another manner of speaking, this is the Kronecker delta.
function unit_val(amp: float) -> Float64Stream {
    let mutable dropped = false
    return function() -> float {
        if dropped {
            return 0
        }
        dropped = true
        return amp
    }
}

// oscillate returns a stream that oscillates sinusoidally
// with the given amplitude, phase, and period.
function oscillate(amp: float, phase: float, period: integer) -> Float64Stream {
    let mutable cycle: integer = 0
    return function() -> float {
        let p = (cycle as float) / (period as float) * 2 * math::PI + phase
        cycle += 1
        if cycle == period {
            cycle = 0
        }
        return math::sin(p) * amp
    }
}

// ramp returns a stream that moves from zero to height
// over the course of length steps.
function ramp(height: float, length: integer) -> Float64Stream {
    let mutable cycle: integer = 0
    return function() -> float {
        let h = height * (cycle as float) / (length as float)
        if cycle < length {
            cycle += 1
        }
        return h
    }
}

// random returns a stream that generates random numbers
// between -amp and amp.
function random(amp: float, seed: int64) -> Float64Stream {
    let mutable r = rand::new(rand::new_source(seed))
    return function() -> float {
        return (r.float64() - 0.5) * 2 * amp
    }
}

// Float64Stream.delay returns a new stream which is a buffered version
// of f: it returns zero for cycles steps, followed by f.
function (f: Float64Stream).delay(cycles: integer) -> Float64Stream {
    let mutable zeroes = 0
    return function() -> float {
        if zeroes < cycles {
            zeroes += 1
            return 0
        }
        return f()
    }
}

// Float64Stream.scale returns a new stream that is f, but attenuated by a
// constant factor.
function (f: Float64Stream).scale(amt: float) -> Float64Stream {
    return function() -> float {
        return f() * amt
    }
}

// Float64Stream.offset returns a new stream that is f but offset by amt
// at each step.
function (f: Float64Stream).offset(amt: float) -> Float64Stream {
    return function() -> float {
        let old = f()
        return old + amt
    }
}

// Float64Stream.sum returns a new stream that is the sum of all input streams
// at each step.
function (f: Float64Stream).sum(fs: [Float64Stream]...) -> Float64Stream {
    return function() -> float {
        let mutable sum = f()
        for s in fs {
            sum += s()
        }
        return sum
    }
}

// Float64Stream.quantize returns a new stream that rounds f to a multiple
// of mult at each step.
function (f: Float64Stream).quantize(mult: float) -> Float64Stream {
    return function() -> float {
        let r = f() / mult
        if r < 0 {
            return math::ceil(r) * mult
        }
        return math::floor(r) * mult
    }
}

// Float64Stream.min returns a new stream that replaces all values produced
// by f lower than min with min.
function (f: Float64Stream).min(min: float) -> Float64Stream {
    return function() -> float {
        return math::max(min, f())
    }
}

// Float64Stream.max returns a new stream that replaces all values produced
// by f higher than max with max.
function (f: Float64Stream).max(max: float) -> Float64Stream {
    return function() -> float {
        return math::min(max, f())
    }
}

// Float64Stream.limit returns a new stream that replaces all values produced
// by f lower than min with min and higher than max with max.
function (f: Float64Stream).limit(min: float, max: float) -> Float64Stream {
    return function() -> float {
        let mutable v = f()
        if v < min {
            v = min
        } else if v > max {
            v = max
        }
        return v
    }
}

//go:linkname apply_memory_limit_heap_goal_headroom runtime.applyMemoryLimitHeapGoalHeadroom
function apply_memory_limit_heap_goal_headroom(mutable goal: uint64) -> uint64 {
    let mutable headroom = goal / 100 * memory_limit_heap_goal_headroom_percent
    if headroom < memory_limit_min_heap_goal_headroom {
        headroom = memory_limit_min_heap_goal_headroom
    }
    if goal < headroom or goal - headroom < headroom {
        goal = headroom
    } else {
        goal -= headroom
    }
    return goal
}

//go:linkname test_idle_mark_worker_count runtime.TestIdleMarkWorkerCount
export function test_idle_mark_worker_count(mutable t: &testing::T) {
    const WORKERS = 10
    let c = new_gc_controller(100, math::MAX_INT64)
    c.set_max_idle_mark_workers(WORKERS)
    {
        let mutable i = 0
        while i < WORKERS {
            if not c.need_idle_mark_worker() {
                t.fatalf("expected to need idle mark workers: i=%d", i)
            }
            if not c.add_idle_mark_worker() {
                t.fatalf("expected to be able to add an idle mark worker: i=%d", i)
            }
            i += 1
        }
    }
    if c.need_idle_mark_worker() {
        t.fatalf("expected to not need idle mark workers")
    }
    if c.add_idle_mark_worker() {
        t.fatalf("expected to not be able to add an idle mark worker")
    }
    {
        let mutable i = 0
        while i < WORKERS {
            c.remove_idle_mark_worker()
            if not c.need_idle_mark_worker() {
                t.fatalf("expected to need idle mark workers after removal: i=%d", i)
            }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < WORKERS - 1 {
            if not c.add_idle_mark_worker() {
                t.fatalf("expected to be able to add idle mark workers after adding again: i=%d", i)
            }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < 10 {
            if not c.add_idle_mark_worker() {
                t.fatalf("expected to be able to add idle mark workers interleaved: i=%d", i)
            }
            if c.add_idle_mark_worker() {
                t.fatalf("expected to not be able to add idle mark workers interleaved: i=%d", i)
            }
            c.remove_idle_mark_worker()
            i += 1
        }
    }
    c.set_max_idle_mark_workers(0)
    if c.need_idle_mark_worker() {
        t.fatalf("expected to not need idle mark workers after capacity set to 0")
    }
    if c.add_idle_mark_worker() {
        t.fatalf("expected to not be able to add idle mark workers after capacity set to 0")
    }
    {
        let mutable i = 0
        while i < WORKERS - 1 {
            c.remove_idle_mark_worker()
            i += 1
        }
    }
    if c.need_idle_mark_worker() {
        t.fatalf("expected to not need idle mark workers after capacity set to 0")
    }
    if c.add_idle_mark_worker() {
        t.fatalf("expected to not be able to add idle mark workers after capacity set to 0")
    }
    c.set_max_idle_mark_workers(1)
    if not c.need_idle_mark_worker() {
        t.fatalf("expected to need idle mark workers after capacity set to 1")
    }
    if not c.add_idle_mark_worker() {
        t.fatalf("expected to be able to add idle mark workers after capacity set to 1")
    }
}
