// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/runtime/histogram_test.x
module runtime_test

import math
import runtime as .
import testing

let mutable dummy_time_histogram: TimeHistogram

export function test_time_histogram(mutable t: &testing::T) {
    let mutable h = &dummy_time_histogram
    {
        let mutable j = 0
        while j < TIME_HIST_NUM_SUB_BUCKETS {
            let v = (j as int64) << (TIME_HIST_MIN_BUCKET_BITS - 1 - TIME_HIST_SUB_BUCKET_BITS)
            {
                let mutable k = 0
                while k < j {
                    h.record(v)
                    k += 1
                }
            }
            j += 1
        }
    }
    {
        let mutable i = TIME_HIST_MIN_BUCKET_BITS
        while i < TIME_HIST_MAX_BUCKET_BITS {
            let base = (1 as int64) << (i - 1)
            {
                let mutable j = 0
                while j < TIME_HIST_NUM_SUB_BUCKETS {
                    let v = (j as int64) << (i - 1 - TIME_HIST_SUB_BUCKET_BITS)
                    {
                        let mutable k = 0
                        while k < (i + 1 - TIME_HIST_MIN_BUCKET_BITS) * TIME_HIST_NUM_SUB_BUCKETS + j {
                            h.record(base + v)
                            k += 1
                        }
                    }
                    j += 1
                }
            }
            i += 1
        }
    }
    h.record((-1) as int64)
    h.record(math::MAX_INT64)
    h.record(math::MAX_INT64)
    {
        let mutable i = 0
        while i < TIME_HIST_NUM_BUCKETS {
            {
                let mutable j = 0
                while j < TIME_HIST_NUM_SUB_BUCKETS {
                    let (c, ok) = h.count(i, j)
                    if not ok {
                        t.errorf("unexpected invalid bucket: (%d, %d)", i, j)
                    } else {
                        {
                            let idx = (i * TIME_HIST_NUM_SUB_BUCKETS + j) as uint64
                            if c != idx {
                                t.errorf("bucket (%d, %d) has count that is not %d: %d", i, j, idx, c)
                            }
                        }
                    }
                    j += 1
                }
            }
            i += 1
        }
    }
    let (mutable c, mutable ok) = h.count(-1, 0)
    if ok {
        t.errorf("expected to hit underflow bucket: (%d, %d)", -1, 0)
    }
    if c != 1 {
        t.errorf("overflow bucket has count that is not 1: %d", c)
    }
    (c, ok) = h.count(TIME_HIST_NUM_BUCKETS + 1, 0)
    if ok {
        t.errorf("expected to hit overflow bucket: (%d, %d)", TIME_HIST_NUM_BUCKETS + 1, 0)
    }
    if c != 2 {
        t.errorf("overflow bucket has count that is not 2: %d", c)
    }
    dummy_time_histogram = TimeHistogram {}
}

export function test_time_histogram_metrics_buckets(mutable t: &testing::T) {
    let buckets = time_histogram_metrics_buckets()
    let non_inf_buckets_len = TIME_HIST_NUM_SUB_BUCKETS * TIME_HIST_NUM_BUCKETS
    let exp_buckets_len = non_inf_buckets_len + 3
    if buckets.length() != exp_buckets_len {
        t.fatalf("unexpected length of buckets: got %d, want %d", buckets.length(), exp_buckets_len)
    }
    let idx_to_bucket: {integer: float} = {
        0: math::inf(-1),
        1: 0.0,
        2: (0x040 as float) / 1e9,
        3: (0x080 as float) / 1e9,
        4: (0x0c0 as float) / 1e9,
        5: (0x100 as float) / 1e9,
        6: (0x140 as float) / 1e9,
        7: (0x180 as float) / 1e9,
        8: (0x1c0 as float) / 1e9,
        9: (0x200 as float) / 1e9,
        10: (0x280 as float) / 1e9,
        11: (0x300 as float) / 1e9,
        12: (0x380 as float) / 1e9,
        13: (0x400 as float) / 1e9,
        15: (0x600 as float) / 1e9,
        81: (0x8000000 as float) / 1e9,
        82: (0xa000000 as float) / 1e9,
        108: (0x380000000 as float) / 1e9,
        exp_buckets_len - 2: ((0x1 << 47) as float) / 1e9,
        exp_buckets_len - 1: math::inf(1),
    }
    for (idx, bucket) in idx_to_bucket {
        {
            let got = buckets[idx]
            let want = bucket
            if got != want {
                t.errorf("expected bucket %d to have value %e, got %e", idx, want, got)
            }
        }
    }
}
