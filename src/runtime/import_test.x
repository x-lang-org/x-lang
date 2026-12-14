// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file and importx_test.go make it possible to write tests in the runtime
// package, which is generally more convenient for testing runtime internals.
// For tests that mostly touch public APIs, it's generally easier to write them
// in the runtime_test package and export any runtime internals via
// export_test.go.
//
// There are a few limitations on runtime package tests that this bridges:
//
// 1. Tests use the signature "XTest<name>(t TestingT)". Since runtime can't import
// testing, test functions can't use testing.T, so instead we have the T
// interface, which *testing.T satisfies. And we start names with "XTest"
// because otherwise go test will complain about Test functions with the wrong
// signature. To actually expose these as test functions, this file contains
// trivial wrappers.
//
// 2. Runtime package tests can't directly import other std packages, so we
// inject any necessary functions from std.
// TODO: Generate this

// Translated from go1.27.5 src/runtime/import_test.go
module runtime_test

import fmt
import internal.testenv
import runtime
import testing
import unsafe as _

function init() {
    runtime::fmt_sprintf = fmt::sprintf
    runtime::testenv_optimization_off = testenv::optimization_off
}

//go:linkname test_inline_unwinder runtime.TestInlineUnwinder
export function test_inline_unwinder(t: &testing::T) {
    runtime::x_test_inline_unwinder(t)
}

//go:linkname test_sp_write runtime.TestSPWrite
export function test_sp_write(t: &testing::T) {
    runtime::x_test_sp_write(t)
}
