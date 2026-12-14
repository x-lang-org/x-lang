// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/metrics/sample.go
module metrics

import runtime as _
import unsafe

// Sample captures a single metric sample.
export struct Sample {
    export name: string,
    export value: Value,
}

//go:linkname runtime_read_metrics runtime/metrics.runtime_readMetrics
// Implemented in the runtime.
extern function runtime_read_metrics(_: unsafe::Pointer, _: integer, _: integer)

//go:linkname read runtime/metrics.Read
// read populates each `Value` field in the given slice of metric samples.
// Desired metrics should be present in the slice with the appropriate name.
// The user of this API is encouraged to re-use the same slice between calls for
// efficiency, but is not required to do so.
// Note that re-use has some caveats. Notably, Values should not be read or
// manipulated while a Read with that value is outstanding; that is a data race.
// This property includes pointer-typed Values (for example, `Float64Histogram`)
// whose underlying storage will be reused by Read when possible. To safely use
// such values in a concurrent setting, all data must be deep-copied.
// It is safe to execute multiple Read calls concurrently, but their arguments
// must share no underlying memory. When in doubt, create a new []Sample from
// scratch, which is always safe, though may be inefficient.
// Sample values with names not appearing in `all` will have their Value populated
// as KindBad to indicate that the name is unknown.
export function read(mutable m: [Sample]) {
    if m.length() == 0 {
        return
    }
    runtime_read_metrics((&m[0]) as unsafe::Pointer, m.length(), m.capacity())
}
