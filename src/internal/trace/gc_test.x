// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/internal/trace/gc_test.x
module trace_test

import internal.trace
import internal.trace.testtrace
import io
import math
import testing
import time

// aeq returns true if x and y are equal up to 8 digits (1 part in 100
// million).
function aeq(mutable x: float, mutable y: float) -> boolean {
    if x < 0 and y < 0 {
        (x, y) = (-x, -y)
    }
    const DIGITS = 8
    let factor = 1 - math::pow(10, -DIGITS + 1)
    return x * factor <= y and y * factor <= x
}

export function test_mmu(mutable t: &testing::T) {
    t.parallel()
    let util: [[trace::MutatorUtil]] = [[
        trace::MutatorUtil { time: 0e9, util: 1 }, trace::MutatorUtil { time: 1e9, util: 0 },
        trace::MutatorUtil { time: 2e9, util: 1 }, trace::MutatorUtil { time: 3e9, util: 0 },
        trace::MutatorUtil { time: 4e9, util: 1 }, trace::MutatorUtil { time: 5e9, util: 0 }
    ]]
    let mutable mmu_curve = trace::new_mmu_curve(util)
    for test in (([struct { window: time::Duration, want: float, worst: [float] }]) { struct { window: time::Duration, want: float, worst: [float] } { window: 0, want: 0, worst: ([float])::with_length(0) }, struct { window: time::Duration, want: float, worst: [float] } { window: time::MILLISECOND, want: 0, worst: ([float]) { 0, 0 } }, struct { window: time::Duration, want: float, worst: [float] } { window: time::SECOND, want: 0, worst: ([float]) { 0, 0 } }, struct { window: time::Duration, want: float, worst: [float] } { window: 2 * time::SECOND, want: 0.5, worst: [0.5, 0.5] }, struct { window: time::Duration, want: float, worst: [float] } { window: 3 * time::SECOND, want: 1 / 3.0, worst: ([float]) { 1 / 3.0 } }, struct { window: time::Duration, want: float, worst: [float] } { window: 4 * time::SECOND, want: 0.5, worst: [0.5] }, struct { window: time::Duration, want: float, worst: [float] } { window: 5 * time::SECOND, want: 3 / 5.0, worst: ([float]) { 3 / 5.0 } }, struct { window: time::Duration, want: float, worst: [float] } { window: 6 * time::SECOND, want: 3 / 5.0, worst: ([float]) { 3 / 5.0 } } }) {
        {
            let got = mmu_curve.mmu(test.window)
            if not aeq(test.want, got) {
                t.errorf("for %s window, want mu = %f, got %f", test.window, test.want, got)
            }
        }
        let worst = mmu_curve.examples(test.window, 2)
        if worst.length() != test.worst.length() {
            t.errorf("for %s window, want worst %v, got %v", test.window, test.worst, worst)
        } else {
            for i in 0..<worst.length() {
                if worst[i].mutator_util != test.worst[i] {
                    t.errorf("for %s window, want worst %v, got %v", test.window, test.worst, worst)
                    break
                }
            }
        }
    }
}

export function test_mmu_trace(mutable t: &testing::T) {
    if testing::short() {
        t.skip("skipping in -short mode")
    }
    let check = function(mutable t: &testing::T, mu: [[trace::MutatorUtil]]) {
        let mutable mmu_curve = trace::new_mmu_curve(mu)
        {
            let mutable window = time::NANOSECOND
            while window < 10 * time::SECOND {
                let want = mmu_slow(mu[0], window)
                let got = mmu_curve.mmu(window)
                if not aeq(want, got) {
                    t.errorf("want %f, got %f mutator utilization in window %s", want, got, window)
                }
                window *= 10
            }
        }
        defer function(old: integer) {
            trace::bands_per_series = old
        }(trace::bands_per_series)
        trace::bands_per_series = 1
        let mutable mmu_curve2 = trace::new_mmu_curve(mu)
        let quantiles = ([float]) { 0, 1 - .999, 1 - .99 }
        {
            let mutable window = time::MICROSECOND
            while window < time::SECOND {
                let mud1 = mmu_curve.mud(window, quantiles)
                let mud2 = mmu_curve2.mud(window, quantiles)
                for i in 0..<mud1.length() {
                    if not aeq(mud1[i], mud2[i]) {
                        t.errorf("for quantiles %v at window %v, want %v, got %v", quantiles, window, mud2, mud1)
                        break
                    }
                }
                window *= 10
            }
        }
    }
    t.run("V2", function(mutable t: &testing::T) {
        let test_path = "testdata/tests/go122-gc-stress.test"
        let (r, _, _, mutable err) = testtrace::parse_file(test_path)
        if err != nil {
            t.fatalf("malformed test %s: bad trace file: %v", test_path, err)
        }
        let mutable events: [trace::Event] = nil
        let (mutable tr, _re_0_1) = trace::new_reader(r)
        err = _re_0_1
        if err != nil {
            t.fatalf("malformed test %s: bad trace file: %v", test_path, err)
        }
        loop {
            let (ev, err) = tr.read_event()
            if err == io::eof {
                break
            }
            if err != nil {
                t.fatalf("malformed test %s: bad trace file: %v", test_path, err)
            }
            events = events.appending(ev)
        }
        check(t, trace::mutator_utilization_v2(events, trace::UTIL_STW | trace::UTIL_BACKGROUND | trace::UTIL_ASSIST))
    })
}

function mmu_slow(mutable util: [trace::MutatorUtil], mutable window: time::Duration) -> float {
    let mutable mmu: float = 0.0
    {
        let max = (util[util.length() - 1].time - util[0].time) as time::Duration
        if window > max {
            window = max
        }
    }
    mmu = 1.0
    let mu_in_window = function(util: [trace::MutatorUtil], end: int64) -> float {
        let mutable total = 0.0
        let mutable prev_u = trace::MutatorUtil {}
        for u in util {
            if u.time > end {
                total += prev_u.util * ((end - prev_u.time) as float)
                break
            }
            total += prev_u.util * ((u.time - prev_u.time) as float)
            prev_u = u
        }
        return total / ((end - util[0].time) as float)
    }
    let update = function() {
        for (i, u) in util {
            if u.time + (window as int64) > util[util.length() - 1].time {
                break
            }
            mmu = math::min(mmu, mu_in_window(util[i..], u.time + (window as int64)))
        }
    }
    update()
    let mutable rutil = ([trace::MutatorUtil])::with_length(util.length())
    if util[util.length() - 1].util != 0 {
        panic("irreversible trace")
    }
    for (i, u) in util {
        let mutable util1 = 0.0
        if i != 0 {
            util1 = util[i - 1].util
        }
        rutil[rutil.length() - i - 1] = trace::MutatorUtil { time: -u.time, util: util1 }
    }
    util = rutil
    update()
    return mmu
}
