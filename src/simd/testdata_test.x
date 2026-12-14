// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.simd

// Translated from go1.27.5 src/simd/testdata_test.go
module simd_test

import internal.testenv
import os
import runtime
import strings
import testing

function common(mutable t: &testing::T, dir: string, what: string, fail_with: string, more_env: [string]...) {
    t.common.helper()
    t.common.logf("subprocess test in testdata")
    testenv::must_have_go_run(t)
    let mutable args = ["test", "-C", dir]
    if testing::verbose() {
        args = args.appending("-v")
    }
    args = args.appending(what)
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), args...)
    let mutable goexp = os::getenv("GOEXPERIMENT")
    if not strings::contains("," + goexp + ",", ",simd,") {
        if goexp != "" {
            goexp += ","
        }
        goexp += "simd"
    }
    cmd.env = cmd.environ().appending("GOEXPERIMENT=" + goexp)
    cmd.env = cmd.env.extend(more_env)
    if fail_with == "" {
        cmd.stdout = os::stdout
        cmd.stderr = os::stderr
        {
            let err = cmd.run()
            if err != nil {
                t.common.error(err)
            }
        }
    } else {
        let (combined, err) = cmd.combined_output()
        let combined_string = combined as string
        let saw_failure = strings::contains(combined_string, fail_with)
        if err == nil and not saw_failure {
            t.common.errorf("Saw no error and did not see expected failure string '%s' in '%s'", fail_with, combined_string)
        } else if err == nil and saw_failure {
            t.common.errorf("Saw no error but did see expected failure string '%s'", fail_with)
        } else if err != nil and not saw_failure {
            t.common.errorf("Saw error %v but did see expected failure string '%s' in '%s'", err, fail_with, combined_string)
        } else {
            t.common.logf("Saw error %v and expected failure string '%s'", err, fail_with)
        }
    }
}

export function test_i_face(t: &testing::T) {
    common(t, "testdata", "iface_test.go", "")
}

export function test_sizeof(t: &testing::T) {
    common(t, "testdata", "sizeof_test.go", "")
}

export function test_compile_ok(t: &testing::T) {
    common(t, "testdata", "compiles_test.go", "")
}

export function test_compile_error(t: &testing::T) {
    common(t, "testdata", "errors_test.go", "array length unsafe.Sizeof(v_from_simd) (value of type uintptr) must be constant")
}

export function test_to_string(t: &testing::T) {
    common(t, "testdata", "tostring_test.go", "")
    if runtime::GOARCH == "amd64" or runtime::GOARCH == "arm64" {
        common(t, "testdata", "tostring_test.go", "", "GODEBUG=simd=0")
    }
}
