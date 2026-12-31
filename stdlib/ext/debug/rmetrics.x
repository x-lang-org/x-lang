// X standard library compatibility layer: Go runtime/metrics (module rmetrics)
//
// Metrics are backed by the instrumented X runtime GC and OS services:
//   /gc/cycles/total:gc-cycles      uint64     cumulative
//   /gc/gogc:percent                uint64
//   /gc/gomemlimit:bytes            uint64
//   /gc/heap/allocs:bytes           uint64     cumulative
//   /gc/heap/live:bytes             uint64
//   /gc/heap/goal:bytes             uint64
//   /gc/heap/objects:objects        uint64
//   /gc/pauses:seconds              float64histogram cumulative
//   /sched/gomaxprocs:threads       uint64
//   /memory/classes/heap/objects:bytes uint64
//
// All returns these descriptions; Read populates each Sample.Value in place
// according to its Name and sets unknown names to KindBad (matching Go).
// /gc/pauses:seconds is a real histogram of the runtime's recorded GC pause
// durations with fixed bucket boundaries in seconds.  Value.Kind/Uint64/
// Float64/Float64Histogram panic when called on a value of another kind,
// as in Go.

module rmetrics

import os
import math
import errors

alias GoMetricsValueKind = integer

constant RMETRICS_KIND_BAD = 0
constant RMETRICS_KIND_UINT64 = 1
constant RMETRICS_KIND_FLOAT64 = 2
constant RMETRICS_KIND_FLOAT64_HISTOGRAM = 3

record GoMetricsDescription {
    name: string,
    description: string,
    kind: GoMetricsValueKind,
    cumulative: boolean,
}

record GoMetricsFloat64Histogram {
    counts: [integer],
    buckets: [float],
}

record GoMetricsValue {
    kind: GoMetricsValueKind,
    uint_value: integer,
    float_value: float,
    histogram: Option<GoMetricsFloat64Histogram>,
}

record GoMetricsSample {
    name: string,
    value: GoMetricsValue,
}

function rmetrics_bad_value() -> GoMetricsValue {
    return GoMetricsValue(kind: 0, uint_value: 0, float_value: 0.0, histogram: Option.none)
}

function rmetrics_uint_value(value: integer) -> GoMetricsValue {
    return GoMetricsValue(kind: 1, uint_value: value, float_value: 0.0, histogram: Option.none)
}

function rmetrics_float_value(value: float) -> GoMetricsValue {
    return GoMetricsValue(kind: 2, uint_value: 0, float_value: value, histogram: Option.none)
}

function rmetrics_histogram_value(hist: GoMetricsFloat64Histogram) -> GoMetricsValue {
    return GoMetricsValue(
        kind: 3,
        uint_value: 0,
        float_value: 0.0,
        histogram: Option.some(value: hist))
}

function rmetrics_value_kind(value: GoMetricsValue) -> GoMetricsValueKind {
    return value.kind
}

function rmetrics_value_uint64(value: GoMetricsValue) -> integer {
    if value.kind != 1 then {
        errors.panic("rmetrics: called Uint64 on non-uint64 metric value")
    }
    return value.uint_value
}

function rmetrics_value_float64(value: GoMetricsValue) -> float {
    if value.kind != 2 then {
        errors.panic("rmetrics: called Float64 on non-float64 metric value")
    }
    return value.float_value
}

function rmetrics_value_float64_histogram(value: GoMetricsValue) -> GoMetricsFloat64Histogram {
    if value.kind != 3 then {
        errors.panic("rmetrics: called Float64Histogram on non-histogram metric value")
    }
    when value.histogram is {
        Option.some(value: hist) => { return hist }
        Option.none => {
            errors.panic("rmetrics: missing histogram")
        }
    }
    return GoMetricsFloat64Histogram(counts: [], buckets: [])
}

function rmetrics_pause_buckets() -> [float] {
    let inf = math.inf(1)
    return [
        -inf,
        0.0000001,
        0.000001,
        0.00001,
        0.0001,
        0.001,
        0.01,
        0.1,
        1.0,
        inf
    ]
}

function rmetrics_pause_histogram() -> GoMetricsFloat64Histogram {
    let buckets = rmetrics_pause_buckets()
    let bucket_count = buckets.length() - 1
    let mutable counts: [integer] = []
    let mutable i = 0
    while i < bucket_count {
        counts.push(0)
        i += 1
    }
    let durations = _runtime_gc_pause_durations()
    let mutable p = 0
    while p < durations.length() {
        let seconds = (durations[p] as float) / 1000000000.0
        let mutable b = 0
        let mutable placed = false
        while b < bucket_count and not placed {
            if seconds < buckets[b + 1] then {
                counts[b] += 1
                placed = true
            }
            b += 1
        }
        if not placed then {
            counts[bucket_count - 1] += 1
        }
        p += 1
    }
    return GoMetricsFloat64Histogram(counts: counts, buckets: buckets)
}

function rmetrics_all() -> [GoMetricsDescription] {
    return [
        GoMetricsDescription(
            name: "/gc/cycles/total:gc-cycles",
            description: "The total number of completed GC cycles.",
            kind: 1,
            cumulative: true),
        GoMetricsDescription(
            name: "/gc/gogc:percent",
            description: "The current GC growth target percentage.",
            kind: 1,
            cumulative: false),
        GoMetricsDescription(
            name: "/gc/gomemlimit:bytes",
            description: "The current soft memory limit in bytes.",
            kind: 1,
            cumulative: false),
        GoMetricsDescription(
            name: "/gc/heap/allocs:bytes",
            description: "Cumulative bytes allocated for heap objects.",
            kind: 1,
            cumulative: true),
        GoMetricsDescription(
            name: "/gc/heap/live:bytes",
            description: "Heap bytes occupied by live objects.",
            kind: 1,
            cumulative: false),
        GoMetricsDescription(
            name: "/gc/heap/goal:bytes",
            description: "The current GC heap goal in bytes.",
            kind: 1,
            cumulative: false),
        GoMetricsDescription(
            name: "/gc/heap/objects:objects",
            description: "Number of live heap objects.",
            kind: 1,
            cumulative: false),
        GoMetricsDescription(
            name: "/gc/pauses:seconds",
            description: "Distribution of GC pause durations in seconds.",
            kind: 3,
            cumulative: true),
        GoMetricsDescription(
            name: "/sched/gomaxprocs:threads",
            description: "Number of OS threads that can execute user code simultaneously.",
            kind: 1,
            cumulative: false),
        GoMetricsDescription(
            name: "/memory/classes/heap/objects:bytes",
            description: "Memory occupied by live and not-yet-reclaimed heap objects.",
            kind: 1,
            cumulative: false)
    ]
}

function rmetrics_read_value(mutable value: GoMetricsValue, name: string) {
    let snapshot = _runtime_gc_stats()
    if name == "/gc/cycles/total:gc-cycles" then {
        value.kind = 1
        value.uint_value = snapshot[0]
    } else if name == "/gc/gogc:percent" then {
        value.kind = 1
        value.uint_value = snapshot[7]
    } else if name == "/gc/gomemlimit:bytes" then {
        value.kind = 1
        value.uint_value = snapshot[8]
    } else if name == "/gc/heap/allocs:bytes" then {
        value.kind = 1
        value.uint_value = snapshot[4]
    } else if name == "/gc/heap/live:bytes" then {
        value.kind = 1
        value.uint_value = snapshot[3]
    } else if name == "/gc/heap/goal:bytes" then {
        value.kind = 1
        value.uint_value = snapshot[5]
    } else if name == "/gc/heap/objects:objects" then {
        value.kind = 1
        value.uint_value = snapshot[6]
    } else if name == "/gc/pauses:seconds" then {
        value.kind = 3
        value.histogram = Option.some(value: rmetrics_pause_histogram())
    } else if name == "/sched/gomaxprocs:threads" then {
        value.kind = 1
        value.uint_value = os.available_parallelism()
    } else if name == "/memory/classes/heap/objects:bytes" then {
        value.kind = 1
        value.uint_value = snapshot[3]
    } else {
        value.kind = 0
        value.uint_value = 0
        value.float_value = 0.0
        value.histogram = Option.none
    }
}

function rmetrics_read(mutable samples: [GoMetricsSample]) {
    let mutable i = 0
    while i < samples.length() {
        let sample = samples[i]
        let mutable value = sample.value
        rmetrics_read_value(value, sample.name)
        samples[i] = GoMetricsSample(name: sample.name, value: value)
        i += 1
    }
}

function rmetrics_description_name(description: GoMetricsDescription) -> string {
    return description.name
}

function rmetrics_description_description(description: GoMetricsDescription) -> string {
    return description.description
}

function rmetrics_description_kind(description: GoMetricsDescription) -> GoMetricsValueKind {
    return description.kind
}

function rmetrics_description_cumulative(description: GoMetricsDescription) -> boolean {
    return description.cumulative
}

function rmetrics_sample_name(sample: GoMetricsSample) -> string {
    return sample.name
}

function rmetrics_sample_value(sample: GoMetricsSample) -> GoMetricsValue {
    return sample.value
}

function rmetrics_histogram_counts(hist: GoMetricsFloat64Histogram) -> [integer] {
    return hist.counts
}

function rmetrics_histogram_buckets(hist: GoMetricsFloat64Histogram) -> [float] {
    return hist.buckets
}
