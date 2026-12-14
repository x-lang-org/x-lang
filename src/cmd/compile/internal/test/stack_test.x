// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/test/stack_test.go
module test

import internal.testenv
import testing
import unsafe

// Stack allocation size for variable-sized allocations.
// Matches constant of the same name in ../walk/builtin.go:walkMakeSlice.
const MAX_STACK_SIZE = 32

//go:noinline
function generic_use<T>(s: [T]) {
}

export function test_stack_allocation(mutable t: &testing::T) {
    testenv::skip_if_optimization_off(t)
    struct TestCase {
        f: (integer) -> unit,
        elem_size: uintptr,
    }
    for tc in [TestCase { f: function(n: integer) {
        generic_use(([integer])::with_length(n))
    }, elem_size: unsafe::sizeof(0 as integer) }, TestCase { f: function(n: integer) {
        generic_use(([&byte])::with_length(n))
    }, elem_size: unsafe::sizeof(nil as &byte) }, TestCase { f: function(n: integer) {
        generic_use(([string])::with_length(n))
    }, elem_size: unsafe::sizeof("") }] {
        let max = MAX_STACK_SIZE / (tc.elem_size as integer)
        {
            let n = testing::allocs_per_run(10, function() {
                tc.f(max)
            })
            if n != 0 {
                t.common.fatalf("unexpected allocation: %f", n)
            }
        }
        {
            let n = testing::allocs_per_run(10, function() {
                tc.f(max + 1)
            })
            if n != 1 {
                t.common.fatalf("unexpected allocation: %f", n)
            }
        }
    }
}
