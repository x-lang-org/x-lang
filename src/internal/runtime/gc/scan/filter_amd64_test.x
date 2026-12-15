// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build amd64

// X 0.0.3 — src/internal/runtime/gc/scan/filter_amd64_test.x
module scan_test

import internal.runtime.gc.scan
import testing

export function test_filter_nil_avx512(mutable t: &testing::T) {
    if not scan::can_avx512() {
        t.skip("AVX512 is required for TestFilterNilAVX512")
    }
    run_test_filter_nil(t, scan::filter_nil_avx512)
}
