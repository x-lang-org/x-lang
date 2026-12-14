// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build cgo && darwin

// X 0.0.1 — src/cmd/cgo/internal/test/cgo_darwin_test.x
module cgotest

import testing

export function test_issue76023(t: &testing::T) {
    issue76023(t)
}

export function test_global_data_dynimport(t: &testing::T) {
    unsigned_reloc_dynimport(t)
}
