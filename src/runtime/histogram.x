// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/runtime/histogram.x
module runtime

import internal.runtime.atomic
import internal.runtime.sys
import unsafe

// For the time histogram type, we use an HDR histogram.
// Values are placed in buckets based solely on the most
// significant set bit. Thus, buckets are power-of-2 sized.
// Values are then placed into sub-buckets based on the value of
// the next timeHistSubBucketBits most significant bits. Thus,
// sub-buckets are linear within a bucket.
// Therefore, the number of sub-buckets (timeHistNumSubBuckets)
// defines the error. This error may be computed as
// 1/timeHistNumSubBuckets*100%. For example, for 16 sub-buckets
// per bucket the error is approximately 6%.
// The number of buckets (timeHistNumBuckets), on the
// other hand, defines the range. To avoid producing a large number
// of buckets that are close together, especially for small numbers
// (e.g. 1, 2, 3, 4, 5 ns) that aren't very useful, timeHistNumBuckets
// is defined in terms of the least significant bit (timeHistMinBucketBits)
// that needs to be set before we start bucketing and the most
// significant bit (timeHistMaxBucketBits) that we bucket before we just
// dump it into a catch-all bucket.
// As an example, consider the configuration:
// timeHistMinBucketBits = 9
// timeHistMaxBucketBits = 48
// timeHistSubBucketBits = 2
// Then:
// 011000001
// ^--
// │ ^
// │ └---- Next 2 bits -> sub-bucket 3
// └------- Bit 9 unset -> bucket 0
// 110000001
// ^--
// │ ^
// │ └---- Next 2 bits -> sub-bucket 2
// └------- Bit 9 set -> bucket 1
// 1000000010
// ^-- ^
// │ ^ └-- Lower bits ignored
// │ └---- Next 2 bits -> sub-bucket 0
// └------- Bit 10 set -> bucket 2
// Following this pattern, bucket 38 will have the bit 46 set. We don't
// have any buckets for higher values, so we spill the rest into an overflow
// bucket containing values of 2^47-1 nanoseconds or approx. 1 day or more.
// This range is more than enough to handle durations produced by the runtime.
const TIME_HIST_MIN_BUCKET_BITS_inner = 9

const TIME_HIST_MAX_BUCKET_BITS_inner = 48

const TIME_HIST_SUB_BUCKET_BITS_inner = 2

const TIME_HIST_NUM_SUB_BUCKETS_inner = 1 << TIME_HIST_SUB_BUCKET_BITS_inner

const TIME_HIST_NUM_BUCKETS_inner = TIME_HIST_MAX_BUCKET_BITS_inner - TIME_HIST_MIN_BUCKET_BITS_inner + 1

// Two extra buckets, one for underflow, one for overflow.
const TIME_HIST_TOTAL_BUCKETS = TIME_HIST_NUM_BUCKETS_inner * TIME_HIST_NUM_SUB_BUCKETS_inner + 2

// TimeHistogram_inner represents a distribution of durations in
// nanoseconds.
// The accuracy and range of the histogram is defined by the
// timeHistSubBucketBits and timeHistNumBuckets constants.
// It is an HDR histogram with exponentially-distributed
// buckets and linearly distributed sub-buckets.
// The histogram is safe for concurrent reads and writes.
struct TimeHistogram_inner {
    counts: [atomic::Uint64; TIME_HIST_NUM_BUCKETS_inner * TIME_HIST_NUM_SUB_BUCKETS_inner],
    underflow: atomic::Uint64,
    overflow: atomic::Uint64,
}

// TimeHistogram.record_inner adds the given duration to the distribution.
// Disallow preemptions and stack growths because this function
// may run in sensitive locations.
//x:nosplit
function (mutable h: &TimeHistogram_inner).record_inner(duration: int64) {
    if duration < 0 {
        h.underflow.add(1)
        return
    }
    let mutable bucket_bit: uint = 0
    let mutable bucket: uint = 0
    {
        let l = sys::len64(duration as uint64)
        if l < TIME_HIST_MIN_BUCKET_BITS_inner {
            bucket_bit = TIME_HIST_MIN_BUCKET_BITS_inner
            bucket = 0
        } else {
            bucket_bit = l as uint
            bucket = bucket_bit - TIME_HIST_MIN_BUCKET_BITS_inner + 1
        }
    }
    if bucket >= TIME_HIST_NUM_BUCKETS_inner {
        h.overflow.add(1)
        return
    }
    let sub_bucket = ((duration >> (bucket_bit - 1 - TIME_HIST_SUB_BUCKET_BITS_inner)) as uint) % TIME_HIST_NUM_SUB_BUCKETS_inner
    h.counts[bucket * TIME_HIST_NUM_SUB_BUCKETS_inner + sub_bucket].add(1)
}

// TimeHistogram.write dumps the histogram to the passed metricValue as a float64 histogram.
function (mutable h: &TimeHistogram_inner).write(mutable out: &MetricValue) {
    let mutable hist = out.float64_hist_or_init(time_hist_buckets)
    hist.counts[0] = h.underflow.load()
    for i in 0..<h.counts.length() {
        hist.counts[i + 1] = h.counts[i].load()
    }
    hist.counts[hist.counts.length() - 1] = h.overflow.load()
}

const F_INF = 0x7FF0000000000000

const F_NEG_INF = 0xFFF0000000000000

//x:linkname float64_inf runtime.float64Inf
function float64_inf() -> float {
    let mutable inf = F_INF as uint64
    return *((&inf) as unsafe::Pointer as &float)
}

//x:linkname float64_neg_inf runtime.float64NegInf
function float64_neg_inf() -> float {
    let mutable inf = F_NEG_INF as uint64
    return *((&inf) as unsafe::Pointer as &float)
}

//x:linkname time_histogram_metrics_buckets_inner runtime.timeHistogramMetricsBuckets
// time_histogram_metrics_buckets_inner generates a slice of boundaries for
// the timeHistogram. These boundaries are represented in seconds,
// not nanoseconds like the timeHistogram represents durations.
function time_histogram_metrics_buckets_inner() -> [float] {
    let mutable b = ([float])::with_length(TIME_HIST_TOTAL_BUCKETS + 1)
    b[0] = float64_neg_inf()
    {
        let mutable j = 0
        while j < TIME_HIST_NUM_SUB_BUCKETS_inner {
            let bucket_nanos = (j as uint64) << (TIME_HIST_MIN_BUCKET_BITS_inner - 1 - TIME_HIST_SUB_BUCKET_BITS_inner)
            b[j + 1] = (bucket_nanos as float) / 1e9
            j += 1
        }
    }
    {
        let mutable i = TIME_HIST_MIN_BUCKET_BITS_inner
        while i < TIME_HIST_MAX_BUCKET_BITS_inner {
            {
                let mutable j = 0
                while j < TIME_HIST_NUM_SUB_BUCKETS_inner {
                    let mutable bucket_nanos = (1 as uint64) << (i - 1)
                    bucket_nanos |= (j as uint64) << (i - 1 - TIME_HIST_SUB_BUCKET_BITS_inner)
                    let bucket_index = (i - TIME_HIST_MIN_BUCKET_BITS_inner + 1) * TIME_HIST_NUM_SUB_BUCKETS_inner + j + 1
                    b[bucket_index] = (bucket_nanos as float) / 1e9
                    j += 1
                }
            }
            i += 1
        }
    }
    b[b.length() - 2] = (((1 as uint64) << (TIME_HIST_MAX_BUCKET_BITS_inner - 1)) as float) / 1e9
    b[b.length() - 1] = float64_inf()
    return b
}
