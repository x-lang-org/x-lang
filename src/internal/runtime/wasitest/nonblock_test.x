// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Not all systems have syscall.Mkfifo.
//go:build !aix && !plan9 && !solaris && !wasm && !windows

// Translated from go1.27.5 src/internal/runtime/wasitest/nonblock_test.go
module wasi_test

import bufio
import fmt
import internal.testenv
import io
import math.rand
import os
import os.exec
import path.filepath
import syscall
import testing
import unsafe as _

struct Fifo {
    file: &os::File,
    path: string,
}

//go:linkname test_nonblock internal/runtime/wasitest.TestNonblock
export function test_nonblock(mutable t: &testing::T) {
    if target != "wasip1/wasm" {
        t.skip()
    }
    when os::getenv("GOWASIRUNTIME") is {
        "wasmer" => {
            t.skip("wasmer does not support non-blocking I/O")
        }
    }
    testenv::must_have_go_run(t)
    for mode in ["os.OpenFile", "os.NewFile"] {
        t.run(mode, function(mutable t: &testing::T) {
            let mutable args = ["run", "./testdata/nonblock.go", mode]
            let mutable fifos = ([&Fifo])::with_length(8)
            for i in 0..<fifos.length() {
                let path = filepath::join(t.temp_dir(), fmt::sprintf("wasip1-nonblock-fifo-%d-%d", rand::uint32_val(), i))
                {
                    let err = syscall::mkfifo(path, 0o666)
                    if err != nil {
                        t.fatal(err)
                    }
                }
                let (mutable file, err) = os::open_file(path, os::O_RDWR, 0)
                if err != nil {
                    t.fatal(err)
                }
                defer file.close()
                args = args.appending(path)
                fifos[fifos.length() - i - 1] = &Fifo { file: file, path: path }
            }
            let mutable sub_process = exec::command(testenv::go_tool_path(t), args...)
            sub_process.env = os::environ().appending_all(["GOOS=wasip1", "GOARCH=wasm"])
            let (pr, mutable pw) = io::pipe()
            defer pw.close()
            sub_process.stderr = pw
            {
                let err = sub_process.start()
                if err != nil {
                    t.fatal(err)
                }
            }
            let mutable scanner = bufio::new_scanner(pr)
            if not scanner.scan() {
                t.fatal("expected line:", scanner.err())
            } else if scanner.text() != "waiting" {
                t.fatal("unexpected output:", scanner.text())
            }
            for fifo in fifos {
                {
                    let (_, err) = fifo.file.write_string(fifo.path + "\n")
                    if err != nil {
                        t.fatal(err)
                    }
                }
                if not scanner.scan() {
                    t.fatal("expected line:", scanner.err())
                } else if scanner.text() != fifo.path {
                    t.fatal("unexpected line:", scanner.text())
                }
            }
            {
                let err = sub_process.wait()
                if err != nil {
                    t.fatal(err)
                }
            }
        })
    }
}
