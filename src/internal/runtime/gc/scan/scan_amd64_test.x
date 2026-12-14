// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build amd64

// X 0.0.1 — src/internal/runtime/gc/scan/scan_amd64_test.x
module scan_test

import internal.runtime.gc.scan
import testing
import unsafe as _

//x:linkname test_scan_span_packed_avx512 internal/runtime/gc/scan.TestScanSpanPackedAVX512
export function test_scan_span_packed_avx512(mutable t: &testing::T) {
    if not scan::can_avx512() {
        t.skip("no AVX512")
    }
    test_scan_span_packed(t, scan::scan_span_packed_avx512)
}
