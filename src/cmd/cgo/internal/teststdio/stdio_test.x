// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/cgo/internal/teststdio/stdio_test.go
module stdio_test

import bytes
import cmd.cgo.internal.cgotest
import internal.testenv
import log
import os
import os.exec
import path.filepath
import strings
import testing

export function test_main(m: &testing::M) {
    log::set_flags(log::LSHORTFILE)
    os::exit(test_main_inner(m))
}

function test_main_inner(mutable m: &testing::M) -> integer {
    let (gopath, err) = os::mkdir_temp("", "cgostdio")
    if err != nil {
        log::panic(err)
    }
    defer os::remove_all(gopath)
    os::setenv("GOPATH", gopath)
    let mod_root = filepath::join(gopath, "src", "cgostdio")
    {
        let err = cgotest::overlay_dir(mod_root, "testdata")
        if err != nil {
            log::panic(err)
        }
    }
    {
        let err = os::chdir(mod_root)
        if err != nil {
            log::panic(err)
        }
    }
    os::setenv("PWD", mod_root)
    {
        let err = os::write_file("go.mod", "module cgostdio\n" as [byte], 0o666)
        if err != nil {
            log::panic(err)
        }
    }
    return m.run()
}

// test_test_run runs a cgo test that doesn't depend on non-standard libraries.
export function test_test_run(mutable t: &testing::T) {
    testenv::must_have_go_run(t)
    testenv::must_have_cgo(t)
    for file in ["chain.go", "fib.go", "hello.go"] {
        let want_file = strings::replace(file, ".go", ".out", 1)
        t.run(file, function(mutable t: &testing::T) {
            let mutable cmd = exec::command(testenv::go_tool_path(t), "run", file)
            let (mutable got, mutable err) = cmd.combined_output()
            if err != nil {
                t.common.fatalf("%v: %s\n%s", cmd, err, got)
            }
            got = bytes::replace_all(got, "\r\n" as [byte], "\n" as [byte])
            let mutable want: [byte] = nil
            (want, err) = os::read_file(want_file)
            if err != nil {
                t.common.fatal("reading golden output:", err)
            }
            if not bytes::equal(got, want) {
                t.common.errorf("'%v' output does not match expected in %s. Instead saw:\n%s", cmd, want_file, got)
            }
        })
    }
}
