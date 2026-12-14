// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build js || wasip1

// Translated from go1.27.5 src/testing/run_example_wasm.go
module testing

import fmt
import io
import os
import strings
import time

// TODO(@musiol, @odeke-em): unify this code back into
// example.go when js/wasm gets an os.Pipe implementation.
function run_example(mutable eg: InternalExample) -> boolean {
    let mutable ok: boolean = false
    if chatty.on {
        fmt::printf("%s=== RUN   %s\n", chatty.prefix(), eg.name)
    }
    let stdout = os::stdout
    let mutable f = create_temp_file(eg.name)
    os::stdout = f
    let mutable finished = false
    let start = time::now()
    defer function() {
        let time_spent = time::since(start)
        os::stdout = stdout
        let mutable buf = strings::Builder {}
        let (_, seek_err) = f.seek(0, io::SEEK_START)
        let (_, read_err) = io::copy(&buf, f)
        let out = buf.string()
        f.close()
        os::remove(f.name())
        if seek_err != nil {
            fmt::fprintf(os::stderr, "testing: seek temp file: %v\n", seek_err)
            os::exit(1)
        }
        if read_err != nil {
            fmt::fprintf(os::stderr, "testing: read temp file: %v\n", read_err)
            os::exit(1)
        }
        let err = recover()
        ok = eg.process_run_result(out, time_spent, finished, err)
    }()
    eg.f()
    finished = true
    return ok
}

function create_temp_file(example_name: string) -> &os::File {
    {
        let mutable i = 0
        loop {
            let name = fmt::sprintf("%s/go-example-stdout-%s-%d.txt", os::temp_dir(), example_name, i)
            let (f, err) = os::open_file(name, os::O_RDWR | os::O_CREATE | os::O_EXCL, 0o600)
            if err != nil {
                if os::is_exist(err) {
                    i += 1
                    continue
                }
                fmt::fprintf(os::stderr, "testing: open temp file: %v\n", err)
                os::exit(1)
            }
            return f
            i += 1
        }
    }
}
