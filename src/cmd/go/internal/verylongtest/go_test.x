// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/verylongtest/go_test.go
module verylongtest

import bytes
import flag
import fmt
import internal.testenv
import os
import os.exec
import runtime
import testing

export function test_main(mutable m: &testing::M) {
    flag::parse()
    if testing::short() {
        return
    }
    let (tmpdir, err) = os::mkdir_temp("", "verylongtest")
    if err != nil {
        fmt::fprintf(os::stderr, "failed to create temp gocache: %v\n", err)
        os::exit(1)
    }
    os::setenv("GOCACHE", tmpdir)
    let code = m.run()
    os::remove_all(tmpdir)
    os::exit(code)
}

// Regression test for golang.org/issue/34499: version command should not crash
// when executed in a deleted directory on Linux.
export function test_exec_in_deleted_dir(mutable t: &testing::T) {
    when runtime::GOOS is {
        "windows" | "plan9" | "aix" | "solaris" | "illumos" => {
            t.common.skipf("%v does not support removing the current working directory", runtime::GOOS)
        }
    }
    let gotool = testenv::go_tool_path(t)
    let tmpdir = t.common.temp_dir()
    t.chdir(tmpdir)
    {
        let err = os::remove(tmpdir)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let mutable stdout = bytes::Buffer {}
    let mutable stderr = bytes::Buffer {}
    let mutable cmd = exec::command(gotool, "version")
    cmd.env = os::environ().appending("GO111MODULE=off")
    cmd.stdout = &stdout
    cmd.stderr = &stderr
    {
        let err = cmd.run()
        if err != nil {
            t.common.fatalf("running go version: %v\n[stdout]: %s\n[stderr]: %s", err, stdout.bytes(), stderr.bytes())
        }
    }
}
