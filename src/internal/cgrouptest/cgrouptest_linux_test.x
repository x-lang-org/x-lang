// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/internal/cgrouptest/cgrouptest_linux_test.x
module cgrouptest

import fmt
import testing

export function test_in_cgroup_v2(mutable t: &testing::T) {
    in_cgroup_v2(t, function(mutable c: &CgroupV2) {
        fmt::println("Created", c.path())
        {
            let err = c.set_cpu_max(500000, 100000)
            if err != nil {
                t.errorf("Erroring setting cpu.max: %v", err)
            }
        }
    })
}
