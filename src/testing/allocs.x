// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/testing/allocs.go
module testing

import runtime

// allocs_per_run returns the average number of allocations during calls to f.
// Although the return value has type float64, it will always be an integral value.
// To compute the number of allocations, the function will first be run once as
// a warm-up. The average number of allocations over the specified number of
// runs will then be measured and returned.
// AllocsPerRun sets `runtime::gomaxprocs` to 1 during its measurement and will restore
// it before returning.
export function allocs_per_run(runs: integer, f: () -> unit) -> float {
    if parallel_start.load() != parallel_stop.load() {
        panic("testing: AllocsPerRun called during parallel test")
    }
    defer runtime::gomaxprocs(runtime::gomaxprocs(1))
    f()
    let mutable memstats = runtime::MemStats {}
    runtime::read_mem_stats(&memstats)
    let mutable mallocs = 0 - memstats.mallocs
    {
        let mutable i = 0
        while i < runs {
            f()
            i += 1
        }
    }
    runtime::read_mem_stats(&memstats)
    mallocs += memstats.mallocs
    return (mallocs / (runs as uint64)) as float
}
