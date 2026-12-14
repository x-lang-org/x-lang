// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/test/clobberdead_test.go
module test

import internal.testenv
import os
import path.filepath
import testing

const HELLO_SRC = "\npackage main\nimport \"fmt\"\nfunc main() { fmt.Println(\"hello\") }\n"

export function test_clobber_dead(t: &testing::T) {
    run_hello(t, "-clobberdead")
}

export function test_clobber_dead_reg(t: &testing::T) {
    run_hello(t, "-clobberdeadreg")
}

function run_hello(mutable t: &testing::T, flag: string) {
    if testing::short() {
        t.common.skip("skip in short mode")
    }
    testenv::must_have_go_run(t)
    t.parallel()
    let tmpdir = t.common.temp_dir()
    let src = filepath::join(tmpdir, "x.go")
    let mutable err = os::write_file(src, HELLO_SRC as [byte], 0o644)
    if err != nil {
        t.common.fatalf("write file failed: %v", err)
    }
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "run", "-gcflags=all=" + flag, src)
    let mutable out: [byte] = nil
    (out, err) = cmd.combined_output()
    if err != nil {
        t.common.fatalf("go run failed: %v\n%s", err, out)
    }
    if out as string != "hello\n" {
        t.common.errorf("wrong output: got %q, want %q", out, "hello\n")
    }
}
