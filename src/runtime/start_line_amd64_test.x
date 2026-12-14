// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/start_line_amd64_test.go
module runtime_test

import internal.runtime.startlinetest
import testing
import unsafe as _

//go:linkname test_start_line_asm runtime.TestStartLineAsm
// test_start_line_asm tests the start line metadata of an assembly function. This
// is only tested on amd64 to avoid the need for a proliferation of per-arch
// copies of this function.
export function test_start_line_asm(mutable t: &testing::T) {
    startlinetest::caller_start_line = caller_start_line
    const WANT_LINE = 23
    let got = startlinetest::asm_func()
    if got != WANT_LINE {
        t.errorf("start line got %d want %d", got, WANT_LINE)
    }
}
