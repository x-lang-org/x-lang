// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/cgo/internal/testgodefs/testgodefs_test.go
module testgodefs

import bytes
import internal.testenv
import os
import os.exec
import path.filepath
import runtime
import strings
import testing

// We are testing cgo -godefs, which translates Go files that use
// import "C" into Go files with Go definitions of types defined in the
// import "C" block.  Add more tests here.
let file_prefixes = [
    "anonunion", "bitfields", "issue8478", "fieldtypedef", "issue37479", "issue37621",
    "issue38649", "issue39534", "issue48396"
]

export function test_go_defs(mutable t: &testing::T) {
    testenv::must_have_go_run(t)
    testenv::must_have_cgo(t)
    let (testdata, mutable err) = filepath::abs("testdata")
    if err != nil {
        t.common.fatal(err)
    }
    let mutable gopath: string = ""
    (gopath, err) = os::mkdir_temp("", "testgodefs-gopath")
    if err != nil {
        t.common.fatal(err)
    }
    defer os::remove_all(gopath)
    let dir = filepath::join(gopath, "src", "testgodefs")
    {
        let err = os::mkdir_all(dir, 0o755)
        if err != nil {
            t.common.fatal(err)
        }
    }
    for fp in file_prefixes {
        let mutable cmd = exec::command(testenv::go_tool_path(t), "tool", "cgo", "-godefs", "-srcdir", testdata, "-objdir", dir, fp + ".go")
        cmd.stderr = &bytes::Buffer {}
        let (out, err) = cmd.output()
        if err != nil {
            t.common.fatalf("%#q: %v\n%s", cmd, err, cmd.stderr)
        }
        let fn = fp + "_defs.go"
        {
            let err = os::write_file(filepath::join(dir, fn), out, 0o644)
            if err != nil {
                t.common.fatal(err)
            }
        }
        let mutable has_generated_by_comment = false
        for line in strings::split(strings::trim_space(out as string), "\n") {
            let mutable cgo_exe = "cgo"
            if runtime::GOOS == "windows" {
                cgo_exe = "cgo.exe"
            }
            if not strings::has_prefix(line, "// " + cgo_exe + " -godefs") {
                continue
            }
            {
                let want = "// " + cgo_exe + " " + strings::join(cmd.args[3..], " ")
                if line != want {
                    t.common.errorf("%s: got generated comment %q, want %q", fn, line, want)
                }
            }
            has_generated_by_comment = true
            break
        }
        if not has_generated_by_comment {
            t.common.errorf("%s: comment with generating cgo -godefs command not found", fn)
        }
    }
    let mutable main: [byte] = nil
    (main, err) = os::read_file(filepath::join("testdata", "main.go"))
    if err != nil {
        t.common.fatal(err)
    }
    {
        let err = os::write_file(filepath::join(dir, "main.go"), main, 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = os::write_file(filepath::join(dir, "go.mod"), "module testgodefs\ngo 1.14\n" as [byte], 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let mutable cmd = exec::command(testenv::go_tool_path(t), "run", ".")
    cmd.env = os::environ().appending("GOPATH=" + gopath)
    cmd.dir = dir
    {
        let (out, err) = cmd.combined_output()
        if err != nil {
            t.common.fatalf("%#q [%s]: %v\n%s", cmd, dir, err, out)
        }
    }
}
