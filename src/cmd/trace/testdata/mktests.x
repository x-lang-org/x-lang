// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build ignore

module main

import bytes
import fmt
import internal.trace.raw
import internal.trace.version
import io
import log
import os
import os.exec

function main() {
    let mutable trace: bytes::Buffer = bytes::Buffer {}
    let mutable stderr: bytes::Buffer = bytes::Buffer {}
    let mutable cmd = exec::command("go", "run", "./testprog/main.go")
    cmd.stdout = &trace
    cmd.stderr = &stderr
    fmt::fprintln(os::stderr, "running trace program...")
    {
        let mutable err = cmd.run()
        if err != nil {
            log::fatalf("running trace program: %v:\n%s", err, stderr.string())
        }
    }
    let (mutable f, mutable err_1) = os::create(fmt::sprintf("./go1%d.test", version::CURRENT))
    if err_1 != nil {
        log::fatalf("creating output file: %v", err_1)
    }
    defer f.close()
    let (mutable r, _tmp) = raw::new_reader(&trace)
    err_1 = _tmp
    if err_1 != nil {
        log::fatalf("reading trace: %v", err_1)
    }
    let (mutable w, _tmp_1) = raw::new_text_writer(f, version::CURRENT)
    err_1 = _tmp_1
    loop {
        let (mutable ev, mutable err_2) = r.read_event()
        if err_2 == io::eof {
            break
        }
        if err_2 != nil {
            log::fatalf("reading trace: %v", err_2)
        }
        {
            let mutable err_3 = w.write_event(ev)
            if err_3 != nil {
                log::fatalf("writing trace: %v", err_3)
            }
        }
    }
}
