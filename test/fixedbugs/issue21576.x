// run
//x:build !nacl && !js && !wasip1 && !gccgo
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//
// Ensure that deadlock detection can still
// run even with an import of "_ os/signal".

// X 0.0.1 — test/fixedbugs/issue21576.x
module main

import bytes
import context
import io.ioutil
import log
import os
import os.exec
import path.filepath
import time

const PROG = "\npackage main\n\nimport _ \"os/signal\"\n\nfunc main() {\n  c := make(chan int)\n  c <- 1\n}\n"

function main() {
    let (dir, mutable err) = ioutil::temp_dir("", "21576")
    if err != nil {
        log::fatal(err)
    }
    defer os::remove_all(dir)
    let file = filepath::join(dir, "main.go")
    {
        let err = ioutil::write_file(file, PROG as [byte], 0o655)
        if err != nil {
            log::fatalf("Write error %v", err)
        }
    }
    let (ctx, cancel) = context::with_timeout(context::background(), time::MINUTE)
    defer cancel()
    let mutable cmd = exec::command_context(ctx, "go", "run", file)
    let mutable output: [byte] = nil
    (output, err) = cmd.combined_output()
    if err == nil {
        log::fatalf("Passed, expected an error")
    }
    let want = "fatal error: all goroutines are asleep - deadlock!" as [byte]
    if not bytes::contains(output, want) {
        log::fatalf("Unmatched error message %q:\nin\n%s\nError: %v", want, output, err)
    }
}
