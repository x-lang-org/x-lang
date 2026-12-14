// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/link/internal/ld/nooptcgolink_test.go
module ld

import internal.testenv
import path.filepath
import testing

export function test_noopt_cgo_build(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("skipping test in short mode.")
    }
    t.parallel()
    testenv::must_have_go_build(t)
    testenv::must_have_cgo(t)
    let dir = t.common.temp_dir()
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "build", "-gcflags=-N -l", "-o", filepath::join(dir, "a.out"))
    cmd.dir = filepath::join(testenv::goroot(t), "src", "runtime", "testdata", "testprogcgo")
    let (out, err) = cmd.combined_output()
    if err != nil {
        t.common.logf("go build output: %s", out)
        t.common.fatal(err)
    }
}
