// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/cgo/internal/testlife/life_test.go
module life_test

import bytes
import cmd.cgo.internal.cgotest
import internal.testenv
import log
import os
import os.exec
import path.filepath
import testing

export function test_main(m: &testing::M) {
    log::set_flags(log::LSHORTFILE)
    os::exit(test_main_inner(m))
}

function test_main_inner(mutable m: &testing::M) -> integer {
    let (gopath, err) = os::mkdir_temp("", "cgolife")
    if err != nil {
        log::panic(err)
    }
    defer os::remove_all(gopath)
    os::setenv("GOPATH", gopath)
    let mod_root = filepath::join(gopath, "src", "cgolife")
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
        let err = os::write_file("go.mod", "module cgolife\n" as [byte], 0o666)
        if err != nil {
            log::panic(err)
        }
    }
    return m.run()
}

// test_test_run runs a test case for cgo //export.
export function test_test_run(mutable t: &testing::T) {
    testenv::must_have_go_run(t)
    testenv::must_have_cgo(t)
    let mutable cmd = exec::command(testenv::go_tool_path(t), "run", "main.go")
    let (got, mutable err) = cmd.combined_output()
    if err != nil {
        t.common.fatalf("%v: %s\n%s", cmd, err, got)
    }
    let mutable want: [byte] = nil
    (want, err) = os::read_file("main.out")
    if err != nil {
        t.common.fatal("reading golden output:", err)
    }
    if not bytes::equal(got, want) {
        t.common.errorf("'%v' output does not match expected in main.out. Instead saw:\n%s", cmd, got)
    }
}
