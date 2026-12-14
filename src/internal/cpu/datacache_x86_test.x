// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build 386 || amd64

// Translated from go1.27.5 src/internal/cpu/datacache_x86_test.go
module cpu_test

import internal.cpu
import testing
import unsafe as _

//go:linkname test_data_cache_sizes internal/cpu.TestDataCacheSizes
// Tests fetching data cache sizes. This test only checks that DataCacheSizes
// won't explode. Otherwise it's just informational, and dumps the current
// data cache sizes.
export function test_data_cache_sizes(mutable t: &testing::T) {
    let caches = cpu::data_cache_sizes()
    for (i, size) in caches {
        t.logf("L%d: %d", i + 1, size)
    }
}
