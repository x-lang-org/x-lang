// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/fuzztest/script_test.go
module fuzztest

import cmd.internal.script.scripttest
import flag
import internal.testenv
import runtime
import testing

let fix_readme = flag::bool_val("fixreadme", false, "if true, update README for script tests")

export function test_script(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    testenv::skip_if_short_and_slow(t)
    if runtime::GOARCH == "386" and runtime::gomaxprocs(0) > 2 {
        t.setenv("GOMAXPROCS", "2")
    }
    scripttest::run_tool_script_test(t, nil, "testdata/script", *fix_readme)
}
