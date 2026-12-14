// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/sysinfo/sysinfo_test.go
module sysinfo_test

import internal.sysinfo as .
import testing

export function test_cpu_name(mutable t: &testing::T) {
    t.common.logf("CPUName: %s", cpu_name())
    t.common.logf("osCPUInfoName: %s", xos_cpu_info_name())
}
