// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/mgclimit_test.go
module runtime_test

import runtime as .
import testing
import time

export function test_gccpu_limiter(mutable t: &testing::T) {
    const PROCS = 14
    let mutable ticks = 0 as int64
    let advance = function(d: time::Duration) -> int64 {
        t.common.helper()
        ticks += d as int64
        return ticks
    }
    let assist_time = function(d: time::Duration, frac: float) -> int64 {
        t.common.helper()
        return (frac * (d as float) * PROCS) as int64
    }
    let l = new_gccpu_limiter(ticks, PROCS)
    let mutable base_overflow: uint64 = 0
    {
        let mutable i = 0
        while i < 2 {
            t.common.logf("Iteration %d", i + 1)
            if l.capacity() != PROCS * capacity_per_proc {
                t.common.fatalf("unexpected capacity: %d", l.capacity())
            }
            if l.fill() != 0 {
                t.common.fatalf("expected empty bucket to start")
            }
            l.update(advance(10 * time::MILLISECOND))
            l.update(advance(1 * time::SECOND))
            l.update(advance(1 * time::HOUR))
            if l.fill() != 0 {
                t.common.fatalf("expected empty bucket from only accumulating mutator time, got fill of %d cpu-ns", l.fill())
            }
            if l.need_update(advance(gccpu_limiter_update_period / 2)) {
                t.common.fatal("need update even though updated half a period ago")
            }
            if not l.need_update(advance(gccpu_limiter_update_period)) {
                t.common.fatal("doesn't need update even though updated 1.5 periods ago")
            }
            l.update(advance(0))
            if l.need_update(advance(0)) {
                t.common.fatal("need update even though just updated")
            }
            l.start_gc_transition(true, advance(109 * time::MILLISECOND))
            l.finish_gc_transition(advance(2 * time::MILLISECOND + 1 * time::MICROSECOND))
            {
                let expect = ((2 * time::MILLISECOND + 1 * time::MICROSECOND) * PROCS) as uint64
                if l.fill() != expect {
                    t.common.fatalf("expected fill of %d, got %d cpu-ns", expect, l.fill())
                }
            }
            let factor = 1 / (1 - 2 * gc_background_utilization)
            let fill = (2 * time::MILLISECOND + 1 * time::MICROSECOND) * PROCS
            l.update(advance((factor * ((fill - PROCS) as float) / PROCS) as time::Duration))
            if l.fill() != PROCS {
                t.common.fatalf("expected fill %d cpu-ns from draining after a GC started, got fill of %d cpu-ns", PROCS, l.fill())
            }
            l.update(advance(2 * PROCS * capacity_per_proc))
            if l.fill() != 0 {
                t.common.fatalf("expected empty bucket from draining, got fill of %d cpu-ns", l.fill())
            }
            l.add_assist_time(assist_time(10 * time::MILLISECOND, 0.5 - gc_background_utilization))
            l.update(advance(10 * time::MILLISECOND))
            if l.fill() != 0 {
                t.common.fatalf("expected empty bucket from 50%% GC work, got fill of %d cpu-ns", l.fill())
            }
            l.add_assist_time(assist_time(time::MILLISECOND, 1.0 - gc_background_utilization))
            l.update(advance(time::MILLISECOND))
            {
                let expect = (PROCS * time::MILLISECOND) as uint64
                if l.fill() != expect {
                    t.common.errorf("expected %d fill from 100%% GC CPU, got fill of %d cpu-ns", expect, l.fill())
                }
            }
            if l.limiting() {
                t.common.errorf("limiter is enabled after filling bucket but shouldn't be")
            }
            if t.common.failed() {
                t.common.fail_now()
            }
            l.add_assist_time(assist_time(capacity_per_proc - time::MILLISECOND, 1.0 - gc_background_utilization))
            l.update(advance(capacity_per_proc - time::MILLISECOND))
            if l.fill() != l.capacity() {
                t.common.errorf("expected bucket filled to capacity %d, got %d", l.capacity(), l.fill())
            }
            if not l.limiting() {
                t.common.errorf("limiter is not enabled after filling bucket but should be")
            }
            if l.overflow() != 0 + base_overflow {
                t.common.errorf("bucket filled exactly should not have overflow, found %d", l.overflow())
            }
            if t.common.failed() {
                t.common.fail_now()
            }
            l.add_assist_time(assist_time(1 * time::SECOND, 0.5 - gc_background_utilization))
            l.update(advance(1 * time::SECOND))
            if l.fill() != l.capacity() {
                t.common.errorf("expected bucket filled to capacity %d, got %d", l.capacity(), l.fill())
            }
            if not l.limiting() {
                t.common.errorf("limiter is not enabled after filling bucket but should be")
            }
            if l.overflow() != 0 + base_overflow {
                t.common.errorf("bucket filled exactly should not have overflow, found %d", l.overflow())
            }
            if t.common.failed() {
                t.common.fail_now()
            }
            l.add_assist_time(assist_time(capacity_per_proc, 0))
            l.update(advance(capacity_per_proc))
            {
                let expect = l.capacity() / 2
                if l.fill() != expect {
                    t.common.errorf("failed to drain to %d, got fill %d", expect, l.fill())
                }
            }
            if l.limiting() {
                t.common.errorf("limiter is enabled after draining bucket but shouldn't be")
            }
            if t.common.failed() {
                t.common.fail_now()
            }
            l.add_assist_time(assist_time(capacity_per_proc, 1.0 - gc_background_utilization))
            l.update(advance(capacity_per_proc))
            if l.fill() != l.capacity() {
                t.common.errorf("failed to fill to capacity %d, got fill %d", l.capacity(), l.fill())
            }
            if not l.limiting() {
                t.common.errorf("limiter is not enabled after overfill but should be")
            }
            {
                let expect = (capacity_per_proc * PROCS / 2) as uint64
                if l.overflow() != expect + base_overflow {
                    t.common.errorf("bucket overfilled should have overflow %d, found %d", expect, l.overflow())
                }
            }
            if t.common.failed() {
                t.common.fail_now()
            }
            l.add_assist_time(assist_time(1 * time::MILLISECOND, 1.0 - gc_background_utilization))
            l.start_gc_transition(false, advance(1 * time::MILLISECOND))
            if l.fill() != l.capacity() {
                t.common.errorf("failed to maintain fill to capacity %d, got fill %d", l.capacity(), l.fill())
            }
            if not l.limiting() {
                t.common.errorf("limiter is not enabled after overfill but should be")
            }
            {
                let expect = ((capacity_per_proc / 2 + time::MILLISECOND) * PROCS) as uint64
                if l.overflow() != expect + base_overflow {
                    t.common.errorf("bucket overfilled should have overflow %d, found %d", expect, l.overflow())
                }
            }
            if t.common.failed() {
                t.common.fail_now()
            }
            l.finish_gc_transition(advance(5 * time::MILLISECOND))
            if l.fill() != l.capacity() {
                t.common.errorf("failed to maintain fill to capacity %d, got fill %d", l.capacity(), l.fill())
            }
            if not l.limiting() {
                t.common.errorf("limiter is not enabled after overfill but should be")
            }
            {
                let expect = ((capacity_per_proc / 2 + 6 * time::MILLISECOND) * PROCS) as uint64
                if l.overflow() != expect + base_overflow {
                    t.common.errorf("bucket overfilled should have overflow %d, found %d", expect, l.overflow())
                }
            }
            if t.common.failed() {
                t.common.fail_now()
            }
            let expect_fill = l.capacity()
            l.reset_capacity(advance(0), PROCS + 10)
            if l.fill() != expect_fill {
                t.common.errorf("failed to maintain fill at old capacity %d, got fill %d", expect_fill, l.fill())
            }
            if l.limiting() {
                t.common.errorf("limiter is enabled after resetting capacity higher")
            }
            {
                let expect = ((capacity_per_proc / 2 + 6 * time::MILLISECOND) * PROCS) as uint64
                if l.overflow() != expect + base_overflow {
                    t.common.errorf("bucket overflow %d should have remained constant, found %d", expect, l.overflow())
                }
            }
            if t.common.failed() {
                t.common.fail_now()
            }
            l.reset_capacity(advance(0), PROCS - 10)
            if l.fill() != l.capacity() {
                t.common.errorf("failed lower fill to new capacity %d, got fill %d", l.capacity(), l.fill())
            }
            if not l.limiting() {
                t.common.errorf("limiter is disabled after resetting capacity lower")
            }
            {
                let expect = ((capacity_per_proc / 2 + 6 * time::MILLISECOND) * PROCS) as uint64
                if l.overflow() != expect + base_overflow {
                    t.common.errorf("bucket overflow %d should have remained constant, found %d", expect, l.overflow())
                }
            }
            if t.common.failed() {
                t.common.fail_now()
            }
            l.reset_capacity(advance(capacity_per_proc * PROCS), PROCS)
            base_overflow += ((capacity_per_proc / 2 + 6 * time::MILLISECOND) * PROCS) as uint64
            i += 1
        }
    }
}
