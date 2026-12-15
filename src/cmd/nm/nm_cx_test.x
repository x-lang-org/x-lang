// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/cmd/nm/nm_cx_test.x
module main

import internal.testenv
import testing

export function test_internal_linker_cx_exec(t: &testing::T) {
    testenv::must_have_cx(t)
    testenv::must_internal_link(t, testenv::SpecialBuildTypes { cx: true })
    test_go_exec_inner(t, true, false)
}

export function test_external_linker_cx_exec(t: &testing::T) {
    testenv::must_have_cx(t)
    test_go_exec_inner(t, true, true)
}

export function test_cx_lib(t: &testing::T) {
    testenv::must_have_cx(t)
    test_go_lib_inner(t, true)
}
