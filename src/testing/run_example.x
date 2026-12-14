// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !js && !wasip1
// TODO(@musiol, @odeke-em): re-unify this entire file back into
// example.go when js/wasm gets an os.Pipe implementation
// and no longer needs this separation.

// Translated from go1.27.5 src/testing/run_example.go
module testing

import fmt
import io
import os
import strings
import time

function run_example(mutable eg: InternalExample) -> boolean {
    let mutable ok: boolean = false
    if chatty.on {
        fmt::printf("%s=== RUN   %s\n", chatty.prefix(), eg.name)
    }
    let stdout = os::stdout
    let (mutable r, mutable w, err) = os::pipe()
    if err != nil {
        fmt::fprintln(os::stderr, err)
        os::exit(1)
    }
    os::stdout = w
    let out_c = Channel<string>::new()
    concurrently { function() {
        let mutable buf = strings::Builder {}
        let (_, err) = io::copy(&buf, r)
        r.close()
        if err != nil {
            fmt::fprintf(os::stderr, "testing: copying pipe: %v\n", err)
            os::exit(1)
        }
        out_c.send(buf.string())
    }() }
    let mutable finished = false
    let start = time::now()
    defer function() {
        let time_spent = time::since(start)
        w.close()
        os::stdout = stdout
        let out = out_c.receive()
        let err = recover()
        ok = eg.process_run_result(out, time_spent, finished, err)
    }()
    eg.f()
    finished = true
    return ok
}
