// run
//x:build !nacl && !js && !wasip1 && gc
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 11771: Magic comments should ignore carriage returns.

// X 0.0.1 — test/fixedbugs/issue11771.x
module main

import bytes
import fmt
import io.ioutil
import log
import os
import os.exec
import path.filepath
import runtime

function main() {
    if runtime::COMPILER != "gc" {
        return
    }
    let (dir, mutable err) = ioutil::temp_dir("", "go-issue11771")
    if err != nil {
        log::fatalf("creating temp dir: %v\n", err)
    }
    defer os::remove_all(dir)
    let mutable buf = bytes::Buffer {}
    fmt::fprintln(&buf, "\npackage main\n\nfunc main() {\n}\n")
    fmt::fprintln(&buf, "//go:nowritebarrier\r")
    fmt::fprintln(&buf, "\nfunc x() {\n}\n")
    {
        let err = ioutil::write_file(filepath::join(dir, "x.go"), buf.bytes(), 0o666)
        if err != nil {
            log::fatal(err)
        }
    }
    let mutable cmd = exec::command("go", "tool", "compile", "-p=p", "x.go")
    cmd.dir = dir
    let mutable output: [byte] = nil
    (output, err) = cmd.combined_output()
    if err == nil {
        log::fatal("compile succeeded unexpectedly")
    }
    if not bytes::contains(output, "only allowed in runtime" as [byte]) {
        log::fatalf("wrong error message from compiler; got:\n%s\n", output)
    }
}
