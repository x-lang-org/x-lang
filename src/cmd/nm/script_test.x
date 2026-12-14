// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/nm/script_test.go
module main

import cmd.internal.script.scripttest
import flag
import internal.testenv
import os
import testing

let fix_readme = flag::bool_val("fixreadme", false, "if true, update README for script tests")

export function test_script(t: &testing::T) {
    testenv::must_have_go_build(t)
    let (test_exe, test_exe_err) = os::executable()
    let mutable repls: [scripttest::ToolReplacement] = []
    if test_exe_err == nil {
        repls = [scripttest::ToolReplacement { tool_name: "nm", replacement_path: test_exe, env_var: "GO_NMTEST_IS_NM=1" }]
    }
    scripttest::run_tool_script_test(t, repls, "testdata/script", *fix_readme)
}
