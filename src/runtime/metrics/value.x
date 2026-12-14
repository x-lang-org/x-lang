// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/metrics/value.go
module metrics

import math
import unsafe

// ValueKind is a tag for a metric `Value` which indicates its type.
export type ValueKind = integer

// KIND_BAD indicates that the Value has no type and should not be used.
export const KIND_BAD: ValueKind = 0

// KIND_UINT64 indicates that the type of the Value is a uint64.
export const KIND_UINT64: ValueKind = 1

// KIND_FLOAT64 indicates that the type of the Value is a float64.
export const KIND_FLOAT64: ValueKind = 2

// KIND_FLOAT64_HISTOGRAM indicates that the type of the Value is a *Float64Histogram.
export const KIND_FLOAT64_HISTOGRAM: ValueKind = 3

// Value represents a metric value returned by the runtime.
export struct Value {
    kind_field: ValueKind,
    scalar: uint64,
    pointer: unsafe::Pointer,
}

// Value.kind returns the tag representing the kind of value this is.
export function (v: Value).kind() -> ValueKind {
    return v.kind_field
}

// Value.uint64 returns the internal uint64 value for the metric.
// If v.Kind() != KindUint64, this method panics.
export function (v: Value).uint64() -> uint64 {
    if v.kind_field != KIND_UINT64 {
        panic("called Uint64 on non-uint64 metric value")
    }
    return v.scalar
}

// Value.float64 returns the internal float64 value for the metric.
// If v.Kind() != KindFloat64, this method panics.
export function (v: Value).float64() -> float {
    if v.kind_field != KIND_FLOAT64 {
        panic("called Float64 on non-float64 metric value")
    }
    return math::float64frombits(v.scalar)
}

// Value.float64_histogram returns the internal *Float64Histogram value for the metric.
// If v.Kind() != KindFloat64Histogram, this method panics.
export function (v: Value).float64_histogram() -> &Float64Histogram {
    if v.kind_field != KIND_FLOAT64_HISTOGRAM {
        panic("called Float64Histogram on non-Float64Histogram metric value")
    }
    return v.pointer as &Float64Histogram
}
