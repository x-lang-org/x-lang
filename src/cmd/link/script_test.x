// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/link/script_test.go
module main

import cmd.internal.script.scripttest
import flag
import internal.testenv
import runtime
import testing

let fix_readme = flag::bool_val("fixreadme", false, "if true, update README for script tests")

export function test_script(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    let mutable do_replacement = true
    when runtime::GOOS is {
        "wasip1" | "js" => {
            do_replacement = false
        }
    }
    let mutable repls: [scripttest::ToolReplacement] = []
    if do_replacement {
        if test_linker == "" {
            t.fatalf("testLinker not set, can't replace")
        }
        repls = [scripttest::ToolReplacement { tool_name: "link", replacement_path: test_linker, env_var: "LINK_TEST_EXEC_LINKER=1" }]
    }
    scripttest::run_tool_script_test(t, repls, "testdata/script", *fix_readme)
}
