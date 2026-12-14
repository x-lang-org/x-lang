// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/testing/allocs_test.go
module testing_test

import testing

let mutable global: any = nil

let allocs_per_run_tests: [struct { name: string, fn: () -> unit, allocs: float }] = [struct { name: string, fn: () -> unit, allocs: float } { name: "alloc *byte", fn: function() {
    global = &(&byte)::zero()
}, allocs: 1 }, struct { name: string, fn: () -> unit, allocs: float } { name: "alloc complex128", fn: function() {
    global = &complex64::zero()
}, allocs: 1 }, struct { name: string, fn: () -> unit, allocs: float } { name: "alloc float64", fn: function() {
    global = &float::zero()
}, allocs: 1 }, struct { name: string, fn: () -> unit, allocs: float } { name: "alloc int32", fn: function() {
    global = &int32::zero()
}, allocs: 1 }, struct { name: string, fn: () -> unit, allocs: float } { name: "alloc byte", fn: function() {
    global = &byte::zero()
}, allocs: 1 }]

export function test_allocs_per_run(mutable t: &testing::T) {
    for tt in allocs_per_run_tests {
        {
            let allocs = testing::allocs_per_run(100, tt.fn)
            if allocs != tt.allocs {
                t.common.errorf("AllocsPerRun(100, %s) = %v, want %v", tt.name, allocs, tt.allocs)
            }
        }
    }
}
