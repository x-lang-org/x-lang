// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// cmp_ssa.go tests compare simplification operations.

module main

import testing

//x:noinline
function eq_ssa(mutable a_1: int64) -> boolean {
    return (4 + a_1) == 10
}

//x:noinline
function neq_ssa(mutable a_1: int64) -> boolean {
    return 10 != (a_1 + 4)
}

function test_cmp_1(mutable t: &testing::T) {
    {
        let (mutable wanted, mutable got) = (true, eq_ssa(6))
        if wanted != got {
            t.errorf("eq_ssa: expected %v, got %v\n", wanted, got)
        }
    }
    {
        let (mutable wanted_1, mutable got_1) = (false, eq_ssa(7))
        if wanted_1 != got_1 {
            t.errorf("eq_ssa: expected %v, got %v\n", wanted_1, got_1)
        }
    }
    {
        let (mutable wanted_2, mutable got_2) = (false, neq_ssa(6))
        if wanted_2 != got_2 {
            t.errorf("neq_ssa: expected %v, got %v\n", wanted_2, got_2)
        }
    }
    {
        let (mutable wanted_3, mutable got_3) = (true, neq_ssa(7))
        if wanted_3 != got_3 {
            t.errorf("neq_ssa: expected %v, got %v\n", wanted_3, got_3)
        }
    }
}

export function test_cmp(mutable t: &testing::T) {
    test_cmp_1(t)
}
