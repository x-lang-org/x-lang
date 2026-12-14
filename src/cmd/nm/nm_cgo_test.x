// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/nm/nm_cgo_test.go
module main

import internal.testenv
import testing

export function test_internal_linker_cgo_exec(t: &testing::T) {
    testenv::must_have_cgo(t)
    testenv::must_internal_link(t, testenv::SpecialBuildTypes { cgo: true })
    test_go_exec_inner(t, true, false)
}

export function test_external_linker_cgo_exec(t: &testing::T) {
    testenv::must_have_cgo(t)
    test_go_exec_inner(t, true, true)
}

export function test_cgo_lib(t: &testing::T) {
    testenv::must_have_cgo(t)
    test_go_lib_inner(t, true)
}
