// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/testing/loop_test.go
module testing

import bytes
import strings
import time

export function test_benchmark_b_loop(mutable t: &T) {
    let mutable initial_start = HighPrecisionTime_inner {}
    let mutable first_start = HighPrecisionTime_inner {}
    let mutable scaled_start = HighPrecisionTime_inner {}
    let mutable running_end: boolean = false
    let mutable runs = 0
    let mutable iters = 0
    let mutable first_bn = 0
    let mutable rest_bn = 0
    let mutable final_bn = 0
    let b_ret = benchmark(function(mutable b: &B) {
        initial_start = b.common.start
        runs += 1
        while b.loop() {
            if iters == 0 {
                first_start = b.common.start
                first_bn = b.n
            } else {
                rest_bn = max(rest_bn, b.n)
            }
            if iters == 1 {
                scaled_start = b.common.start
            }
            iters += 1
        }
        final_bn = b.n
        running_end = b.timer_on
    })
    if runs != 1 {
        t.common.errorf("want runs == 1, got %d", runs)
    }
    if iters == 0 {
        t.common.fatalf("no iterations ran")
    }
    if final_bn != iters or b_ret.n != iters {
        t.common.errorf("benchmark iterations mismatch: %d loop iterations, final b.N=%d, bRet.N=%d", iters, final_bn, b_ret.n)
    }
    if first_bn != 0 {
        t.common.errorf("want b.N == 0 on first iteration, got %d", first_bn)
    }
    if rest_bn != 0 {
        t.common.errorf("want b.N == 0 on subsequent iterations, got %d", rest_bn)
    }
    if b_ret.t < bench_time.d {
        t.common.fatalf("benchmark ran for %s, want >= %s", b_ret.t, bench_time.d)
    }
    if first_start == initial_start {
        t.common.errorf("b.Loop did not reset the timer")
    }
    if scaled_start != first_start {
        t.common.errorf("b.Loop stops and restarts the timer during iteration")
    }
    if running_end {
        t.common.errorf("timer was still running after last iteration")
    }
}

export function test_benchmark_b_loop_cheap_early_terminate(mutable t: &T) {
    if short() {
        t.common.skip("B.Loop test needs to run for > 1s to saturate 1e9 iterations")
    }
    let mutable run_cnt = 0
    // Set the benchmark time high enough that we're likely to hit the 1B
    // iteration limit even on very slow hardware.
    // (on an AMD Ryzen 5900X, this benchmark runs in just over a second)
    // Notably, the assertions below shouldn't fail if a test-run is slow
    // enough that it doesn't saturate the limit.
    const MAX_BENCH_TIME = time::SECOND * 30
    let res = benchmark(function(mutable b: &B) {
        b.bench_time.d = MAX_BENCH_TIME
        while b.loop() {
            run_cnt += 1
        }
    })
    if run_cnt > MAX_BENCH_PREDICT_ITERS {
        t.common.errorf("loop body ran more than max (%d) times: %d", MAX_BENCH_PREDICT_ITERS, run_cnt)
        if res.t >= MAX_BENCH_TIME {
            t.common.logf("cheap benchmark exhausted time budget: %s; ran for %s", MAX_BENCH_TIME, res.t)
        }
    }
    if res.n != run_cnt {
        t.common.errorf("disagreeing loop counts: res.N reported %d, while b.Loop() iterated %d times", res.n, run_cnt)
    }
    if res.n > MAX_BENCH_PREDICT_ITERS {
        t.common.errorf("benchmark result claims more runs than max (%d) times: %d", MAX_BENCH_PREDICT_ITERS, res.n)
    }
}

export function test_benchmark_b_loop_break(mutable t: &T) {
    let mutable b_state: &B = nil
    let mutable b_log = bytes::Buffer {}
    let b_ret = benchmark(function(mutable b: &B) {
        b_state = b
        b.common.w = &b_log
        {
            let mutable i = 0
            while b.loop() {
                if i == 2 {
                    break
                }
                i += 1
            }
        }
    })
    if not b_state.common.failed_field {
        t.common.errorf("benchmark should have failed")
    }
    const WANT_LOG = "benchmark function returned without B.Loop"
    {
        let log = b_log.string()
        if not strings::contains(log, WANT_LOG) {
            t.common.errorf("missing error %q in output:\n%s", WANT_LOG, log)
        }
    }
    if b_ret.n != 0 {
        t.common.errorf("want N == 0, got %d", b_ret.n)
    }
}

export function test_benchmark_b_loop_error(mutable t: &T) {
    let mutable b_state: &B = nil
    let mutable b_log = bytes::Buffer {}
    let b_ret = benchmark(function(mutable b: &B) {
        b_state = b
        b.common.w = &b_log
        {
            let mutable i = 0
            while b.loop() {
                b.common.error("error")
                return
                i += 1
            }
        }
    })
    if not b_state.common.failed_field {
        t.common.errorf("benchmark should have failed")
    }
    const NO_WANT_LOG = "benchmark function returned without B.Loop"
    {
        let log = b_log.string()
        if strings::contains(log, NO_WANT_LOG) {
            t.common.errorf("unexpected error %q in output:\n%s", NO_WANT_LOG, log)
        }
    }
    if b_ret.n != 0 {
        t.common.errorf("want N == 0, got %d", b_ret.n)
    }
}

export function test_benchmark_b_loop_stop(mutable t: &T) {
    let mutable b_state: &B = nil
    let mutable b_log = bytes::Buffer {}
    let b_ret = benchmark(function(mutable b: &B) {
        b_state = b
        b.common.w = &b_log
        {
            let mutable i = 0
            while b.loop() {
                b.stop_timer()
                i += 1
            }
        }
    })
    if not b_state.common.failed_field {
        t.common.errorf("benchmark should have failed")
    }
    const WANT_LOG = "B.Loop called with timer stopped"
    {
        let log = b_log.string()
        if not strings::contains(log, WANT_LOG) {
            t.common.errorf("missing error %q in output:\n%s", WANT_LOG, log)
        }
    }
    if b_ret.n != 0 {
        t.common.errorf("want N == 0, got %d", b_ret.n)
    }
}
