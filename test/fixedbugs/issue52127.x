// run
//x:build !js && !wasip1
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 52127: Too many syntax errors in many files can
// cause deadlocks instead of displaying error messages
// correctly.

// X 0.0.1 — test/fixedbugs/issue52127.x
module main

import bytes
import fmt
import os
import os.exec
import path.filepath

function main() {
    let (dir, mutable err) = os::mkdir_temp("", "issue52127")
    if err != nil {
        panic(err)
    }
    defer os::remove_all(dir)
    let mutable args = ["go", "build"]
    let write = function(prefix: string, i: integer, data: string) {
        let filename = filepath::join(dir, fmt::sprintf("%s%d.go", prefix, i))
        {
            let err = os::write_file(filename, data as [byte], 0o644)
            if err != nil {
                panic(err)
            }
        }
        args = args.appending(filename)
    }
    {
        let mutable i = 0
        while i < 100 {
            write("a", i, "package p\n")
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < 100 {
            write("b", i, "package p\nvar\nvar\nvar\nvar\nvar\n")
            i += 1
        }
    }
    let mutable cmd = exec::command(args[0], args[1..]...)
    let mutable output: [byte] = nil
    (output, err) = cmd.combined_output()
    if err == nil {
        panic("compile succeeded unexpectedly")
    }
    if not bytes::contains(output, "syntax error:" as [byte]) {
        panic(fmt::sprintf("missing \"syntax error\" in compiler output; got: \n%s", output))
    }
}
