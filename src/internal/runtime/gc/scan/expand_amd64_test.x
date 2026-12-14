// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build amd64

// Translated from go1.27.5 src/internal/runtime/gc/scan/expand_amd64_test.go
module scan_test

import internal.runtime.gc.scan
import testing
import unsafe as _

//go:linkname test_expand_avx512 internal/runtime/gc/scan.TestExpandAVX512
export function test_expand_avx512(mutable t: &testing::T) {
    if not scan::can_avx512() {
        t.skip("no AVX512")
    }
    test_expand(t, scan::expand_avx512)
}
