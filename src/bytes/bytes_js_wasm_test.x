// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build js && wasm

// Translated from go1.27.5 src/bytes/bytes_js_wasm_test.go
module bytes_test

import bytes
import testing

export function test_issue65571(mutable t: &testing::T) {
    let mutable b = ([byte])::with_length((1 << 31) + 1)
    b[1 << 31] = 1
    let i = bytes::index_byte(b, 1)
    if i != 1 << 31 {
        t.common.errorf("IndexByte(b, 1) = %d; want %d", i, 1 << 31)
    }
}
