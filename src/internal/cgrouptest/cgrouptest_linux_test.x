// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/cgrouptest/cgrouptest_linux_test.go
module cgrouptest

import fmt
import testing

export function test_in_cgroup_v2(mutable t: &testing::T) {
    in_cgroup_v2(t, function(mutable c: &CgroupV2) {
        fmt::println("Created", c.path())
        {
            let err = c.set_cpu_max(500000, 100000)
            if err != nil {
                t.common.errorf("Erroring setting cpu.max: %v", err)
            }
        }
    })
}
