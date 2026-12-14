// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/internal/runtime/gc/scan/scan_generic_test.x
module scan_test

import internal.runtime.gc.scan
import testing
import unsafe as _

//x:linkname test_scan_span_packed_go internal/runtime/gc/scan.TestScanSpanPackedGo
export function test_scan_span_packed_go(t: &testing::T) {
    test_scan_span_packed(t, scan::scan_span_packed_go)
}
