// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/text/template/link_test.go
module template_test

import bytes
import internal.testenv
import os
import os.exec
import path.filepath
import testing

// Issue 36021: verify that text/template doesn't prevent the linker from removing
// unused methods.
export function test_linker_gc(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("skipping in short mode")
    }
    testenv::must_have_go_build(t)
    const PROG = "package main\n\nimport (\n\t_ \"text/template\"\n)\n\ntype T struct{}\n\nfunc (t *T) Unused() { println(\"THIS SHOULD BE ELIMINATED\") }\nfunc (t *T) Used() {}\n\nvar sink *T\n\nfunc main() {\n\tvar t T\n\tsink = &t\n\tt.Used()\n}\n"
    let td = t.common.temp_dir()
    {
        let err = os::write_file(filepath::join(td, "x.go"), PROG as [byte], 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let mutable cmd = exec::command(testenv::go_tool_path(t), "build", "-o", "x.exe", "x.go")
    cmd.dir = td
    {
        let (out, err) = cmd.combined_output()
        if err != nil {
            t.common.fatalf("go build: %v, %s", err, out)
        }
    }
    let (slurp, err) = os::read_file(filepath::join(td, "x.exe"))
    if err != nil {
        t.common.fatal(err)
    }
    if bytes::contains(slurp, "THIS SHOULD BE ELIMINATED" as [byte]) {
        t.common.error("binary contains code that should be deadcode eliminated")
    }
}
