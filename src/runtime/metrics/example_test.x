// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/metrics/example_test.go
module metrics_test

import fmt
import runtime.metrics
import unsafe as _

//go:linkname example_read_reading_one_metric runtime/metrics.ExampleRead_readingOneMetric
export function example_read_reading_one_metric() {
    // Name of the metric we want to read.
    const MY_METRIC = "/memory/classes/heap/free:bytes"
    let mutable sample = ([metrics::Sample])::with_length(1)
    sample[0].name = MY_METRIC
    metrics::read(sample)
    if sample[0].value.kind() == metrics::KIND_BAD {
        panic(fmt::sprintf("metric %q no longer supported", MY_METRIC))
    }
    let free_bytes = sample[0].value.uint64()
    fmt::printf("free but not released memory: %d\n", free_bytes)
}

//go:linkname example_read_reading_all_metrics runtime/metrics.ExampleRead_readingAllMetrics
export function example_read_reading_all_metrics() {
    let descs = metrics::all()
    let mutable samples = ([metrics::Sample])::with_length(descs.length())
    for i in 0..<samples.length() {
        samples[i].name = descs[i].name
    }
    metrics::read(samples)
    for sample in samples {
        let name = sample.name
        let value = sample.value
        when value.kind() is {
            metrics::KIND_UINT64 => {
                fmt::printf("%s: %d\n", name, value.uint64())
            }
            metrics::KIND_FLOAT64 => {
                fmt::printf("%s: %f\n", name, value.float64())
            }
            metrics::KIND_FLOAT64_HISTOGRAM => {
                fmt::printf("%s: %f\n", name, median_bucket(value.float64_histogram()))
            }
            metrics::KIND_BAD => {
                panic("bug in runtime/metrics package!")
            }
            _ => {
                fmt::printf("%s: unexpected metric Kind: %v\n", name, value.kind())
            }
        }
    }
}

//go:linkname median_bucket runtime/metrics.medianBucket
function median_bucket(h: &metrics::Float64Histogram) -> float {
    let mutable total = 0 as uint64
    for count in h.counts {
        total += count
    }
    let thresh = total / 2
    total = 0
    for (i, count) in h.counts {
        total += count
        if total >= thresh {
            return h.buckets[i]
        }
    }
    panic("should not happen")
}
