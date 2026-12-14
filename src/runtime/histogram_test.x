// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/histogram_test.go
module runtime_test

import math
import runtime as .
import testing
import unsafe as _

//go:linkname dummy_time_histogram runtime.dummyTimeHistogram
let mutable dummy_time_histogram: TimeHistogram

//go:linkname test_time_histogram runtime.TestTimeHistogram
export function test_time_histogram(mutable t: &testing::T) {
    let h = &dummy_time_histogram
    {
        let mutable j = 0
        while j < time_hist_num_sub_buckets {
            let v = (j as int64) << (time_hist_min_bucket_bits - 1 - time_hist_sub_bucket_bits)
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
        let mutable i = time_hist_min_bucket_bits
        while i < time_hist_max_bucket_bits {
            let base = (1 as int64) << (i - 1)
            {
                let mutable j = 0
                while j < time_hist_num_sub_buckets {
                    let v = (j as int64) << (i - 1 - time_hist_sub_bucket_bits)
                    {
                        let mutable k = 0
                        while k < (i + 1 - time_hist_min_bucket_bits) * time_hist_num_sub_buckets + j {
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
        while i < time_hist_num_buckets {
            {
                let mutable j = 0
                while j < time_hist_num_sub_buckets {
                    let (c, ok) = h.count(i, j)
                    if not ok {
                        t.errorf("unexpected invalid bucket: (%d, %d)", i, j)
                    } else {
                        {
                            let idx = (i * time_hist_num_sub_buckets + j) as uint64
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
    (c, ok) = h.count(time_hist_num_buckets + 1, 0)
    if ok {
        t.errorf("expected to hit overflow bucket: (%d, %d)", time_hist_num_buckets + 1, 0)
    }
    if c != 2 {
        t.errorf("overflow bucket has count that is not 2: %d", c)
    }
    dummy_time_histogram = TimeHistogram {}
}

//go:linkname test_time_histogram_metrics_buckets runtime.TestTimeHistogramMetricsBuckets
export function test_time_histogram_metrics_buckets(mutable t: &testing::T) {
    let buckets = time_histogram_metrics_buckets()
    let non_inf_buckets_len = time_hist_num_sub_buckets * time_hist_num_buckets
    let exp_buckets_len = non_inf_buckets_len + 3
    if buckets.length() != exp_buckets_len {
        t.fatalf("unexpected length of buckets: got %d, want %d", buckets.length(), exp_buckets_len)
    }
    let idx_to_bucket = {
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
        exp_buckets_len - 2: float64_val(0x1 << 47) / 1e9,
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
