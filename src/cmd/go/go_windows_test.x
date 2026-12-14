// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/go_windows_test.go
module main_test

import internal.testenv
import os
import path.filepath
import strings
import testing
import cmd.internal.robustio

export function test_absolute_path(mutable t: &testing::T) {
    let mutable tg = testgo(t)
    defer tg.cleanup()
    tg.parallel()
    let (tmp, mutable err) = os::mkdir_temp("", "TestAbsolutePath")
    if err != nil {
        t.common.fatal(err)
    }
    defer robustio::remove_all(tmp)
    let file = filepath::join(tmp, "a.go")
    err = os::write_file(file, [], 0o644)
    if err != nil {
        t.common.fatal(err)
    }
    let dir = filepath::join(tmp, "dir")
    err = os::mkdir(dir, 0o777)
    if err != nil {
        t.common.fatal(err)
    }
    let no_volume = file[filepath::volume_name(file).length()..]
    let wrong_path = filepath::join(dir, no_volume)
    let mutable cmd = testenv::command(t, tg.go_tool(), "build", no_volume)
    cmd.dir = dir
    let mutable output: [byte] = nil
    (output, err) = cmd.combined_output()
    if err == nil {
        t.common.fatal("build should fail")
    }
    if strings::contains(output as string, wrong_path) {
        t.common.fatalf("wrong output found: %v %v", err, output as string)
    }
}
