// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build amd64

// Translated from go1.27.5 src/internal/runtime/gc/scan/filter_amd64_test.go
module scan_test

import internal.runtime.gc.scan
import testing
import unsafe as _

//go:linkname test_filter_nil_avx512 internal/runtime/gc/scan.TestFilterNilAVX512
export function test_filter_nil_avx512(mutable t: &testing::T) {
    if not scan::can_avx512() {
        t.skip("AVX512 is required for TestFilterNilAVX512")
    }
    run_test_filter_nil(t, scan::filter_nil_avx512)
}
