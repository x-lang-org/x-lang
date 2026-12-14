// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/script_test.go
module main

import cmd.internal.script.scripttest
import flag
import internal.testenv
import os
import runtime
import testing

let fix_readme = flag::bool_val("fixreadme", false, "if true, update README for script tests")

let mutable test_compiler: string

// test_main allows this test binary to run as the compiler
// itself, which is helpful for running script tests.
// If COMPILE_TEST_EXEC_COMPILE is set, we treat the run
// as a 'go tool compile' invocation, otherwise behave
// as a normal test binary.
export function test_main(mutable m: &testing::M) {
    if os::getenv("COMPILE_TEST_EXEC_COMPILE") != "" {
        main()
        os::exit(0)
    }
    {
        let (test_exe, err) = os::executable()
        if err == nil {
            test_compiler = test_exe
        }
    }
    os::exit(m.run())
}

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
        if test_compiler == "" {
            t.fatalf("testCompiler not set, can't replace")
        }
        repls = [scripttest::ToolReplacement { tool_name: "compile", replacement_path: test_compiler, env_var: "COMPILE_TEST_EXEC_COMPILE=1" }]
    }
    scripttest::run_tool_script_test(t, repls, "testdata/script", *fix_readme)
}
