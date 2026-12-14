// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/executable_test.go
module os_test

import fmt
import internal.testenv
import os
import path.filepath
import runtime
import testing
import unsafe as _

//go:linkname test_executable os.TestExecutable
export function test_executable(mutable t: &testing::T) {
    const HELPER_ENV_VAR = "OSTEST_OUTPUT_EXECPATH"
    if os::getenv(HELPER_ENV_VAR) != "" {
        let mutable dir = "/"
        if runtime::GOOS == "windows" {
            let (cwd, err) = os::getwd()
            if err != nil {
                panic(err)
            }
            dir = filepath::volume_name(cwd)
        }
        os::chdir(dir)
        {
            let (ep, err) = os::executable()
            if err != nil {
                fmt::fprint(os::stderr, "ERROR: ", err)
            } else {
                fmt::fprint(os::stderr, ep)
            }
        }
        os::exit(0)
    }
    t.parallel()
    let ep = testenv::executable(t)
    let dir = filepath::dir(filepath::dir(ep))
    let (fn, mutable err) = filepath::rel(dir, ep)
    if err != nil {
        t.fatalf("filepath.Rel: %v", err)
    }
    let mutable cmd = testenv::command(t, fn, "-test.run=^" + t.name() + "$")
    cmd.dir = dir
    cmd.path = fn
    if runtime::GOOS == "openbsd" or runtime::GOOS == "aix" {
    } else {
        cmd.args[0] = "-"
    }
    cmd.env = cmd.environ().appending(fmt::sprintf("%s=1", HELPER_ENV_VAR))
    let mutable out: [byte] = nil
    (out, err) = cmd.combined_output()
    if err != nil {
        t.fatalf("exec(self) failed: %v", err)
    }
    let outs = out as string
    if not filepath::is_abs(outs) {
        t.fatalf("Child returned %q, want an absolute path", out)
    }
    if not same_file(outs, ep) {
        t.fatalf("Child returned %q, not the same file as %q", out, ep)
    }
}

//go:linkname same_file os.sameFile
function same_file(fn1: string, fn2: string) -> boolean {
    let (fi1, mutable err) = os::stat(fn1)
    if err != nil {
        return false
    }
    let mutable fi2: os::FileInfo = nil
    (fi2, err) = os::stat(fn2)
    if err != nil {
        return false
    }
    return os::same_file(fi1, fi2)
}

//go:linkname test_executable_deleted os.TestExecutableDeleted
export function test_executable_deleted(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    when runtime::GOOS is {
        "windows" | "plan9" => {
            t.skipf("%v does not support deleting running binary", runtime::GOOS)
        }
        "openbsd" | "freebsd" | "aix" => {
            t.skipf("%v does not support reading deleted binary name", runtime::GOOS)
        }
    }
    t.parallel()
    let dir = t.temp_dir()
    let src = filepath::join(dir, "testdel.go")
    let exe = filepath::join(dir, "testdel.exe")
    let mutable err = os::write_file(src, TEST_EXECUTABLE_DELETION as [byte], 0o666)
    if err != nil {
        t.fatal(err)
    }
    let mutable out: [byte] = nil
    (out, err) = testenv::command(t, testenv::go_tool_path(t), "build", "-o", exe, src).combined_output()
    t.logf("build output:\n%s", out)
    if err != nil {
        t.fatal(err)
    }
    (out, err) = testenv::command(t, exe).combined_output()
    t.logf("exec output:\n%s", out)
    if err != nil {
        t.fatal(err)
    }
}

const TEST_EXECUTABLE_DELETION = "package main\n\nimport (\n\t\"fmt\"\n\t\"os\"\n)\n\nfunc main() {\n\tbefore, err := os.Executable()\n\tif err != nil {\n\t\tfmt.Fprintf(os.Stderr, \"failed to read executable name before deletion: %v\\n\", err)\n\t\tos.Exit(1)\n\t}\n\n\terr = os.Remove(before)\n\tif err != nil {\n\t\tfmt.Fprintf(os.Stderr, \"failed to remove executable: %v\\n\", err)\n\t\tos.Exit(1)\n\t}\n\n\tafter, err := os.Executable()\n\tif err != nil {\n\t\tfmt.Fprintf(os.Stderr, \"failed to read executable name after deletion: %v\\n\", err)\n\t\tos.Exit(1)\n\t}\n\n\tif before != after {\n\t\tfmt.Fprintf(os.Stderr, \"before and after do not match: %v != %v\\n\", before, after)\n\t\tos.Exit(1)\n\t}\n}\n"
