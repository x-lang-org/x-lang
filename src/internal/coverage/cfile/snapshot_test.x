// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build SELECT_USING_THIS_TAG

// Translated from go1.27.5 src/internal/coverage/cfile/snapshot_test.go
module cfile

import testing

let mutable func_invoked: boolean = false

//go:noinline
function this_function_only_called_from_snapshot_test(n: integer) -> integer {
    if func_invoked {
        panic("bad")
    }
    func_invoked = true
    let mutable t = 0
    {
        let mutable i = 0
        while i < n {
            {
                let mutable j = 0
                while j < i {
                    t += i ^ j
                    j += 1
                }
            }
            i += 1
        }
    }
    return t
}

// Tests runtime/coverage.snapshot() directly. Note that if
// coverage is not enabled, the hook is designed to just return
// zero.
export function test_coverage_snapshot_impl(mutable t: &testing::T) {
    let c1 = snapshot()
    this_function_only_called_from_snapshot_test(15)
    let c2 = snapshot()
    let mutable cond = "C1 > C2"
    let mutable val = c1 > c2
    if testing::cover_mode() != "" {
        cond = "C1 >= C2"
        val = c1 >= c2
    }
    t.common.logf("%f %f\n", c1, c2)
    if val {
        t.common.errorf("erroneous snapshots, %s = true C1=%f C2=%f", cond, c1, c2)
    }
}
