// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/runtime/metrics/histogram.x
module metrics

// Float64Histogram represents a distribution of float64 values.
export struct Float64Histogram {
    export counts: [uint64],
    export buckets: [float],
}
