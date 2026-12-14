// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/test/free_test.go
module test

import internal.asan
import internal.goexperiment
import internal.msan
import internal.race
import testing

export function test_free_append_allocations(mutable t: &testing::T) {
    t.run("slice-no-alias", function(mutable t: &testing::T) {
        if not goexperiment::RUNTIME_FREEGC {
            t.common.skip("skipping allocation test when runtime.freegc is disabled")
        }
        if race::ENABLED or msan::ENABLED or asan::ENABLED {
            t.common.skip("skipping allocation test under race detector and other sanitizers")
        }
        let allocs = testing::allocs_per_run(100, function() {
            let mutable s: [int64] = nil
            for i in 0..<100 {
                s = s.appending(i as int64)
            }
            _ = s
        })
        t.common.logf("allocs: %v", allocs)
        if allocs != 1 {
            t.common.errorf("allocs: %v, want 1", allocs)
        }
    })
    t.run("slice-aliased", function(mutable t: &testing::T) {
        let allocs = testing::allocs_per_run(100, function() {
            let mutable s: [int64] = nil
            let mutable alias: [int64] = nil
            for i in 0..<100 {
                s = s.appending(i as int64)
                alias = s
            }
            _ = alias
        })
        t.common.logf("allocs: %v", allocs)
        if allocs < 2 {
            t.common.errorf("allocs: %v, want >= 2", allocs)
        }
    })
}
