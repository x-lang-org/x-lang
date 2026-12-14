// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix

// Translated from go1.27.5 src/os/exec/lp_unix_test.go
module exec_test

import os
import os.exec
import testing

export function test_look_path_unix_empty_path(mutable t: &testing::T) {
    let tmp = t.common.temp_dir()
    t.chdir(tmp)
    let (mutable f, mutable err) = os::open_file("exec_me", os::O_CREATE | os::O_EXCL, 0o700)
    if err != nil {
        t.common.fatal("OpenFile failed: ", err)
    }
    err = f.close()
    if err != nil {
        t.common.fatal("Close failed: ", err)
    }
    t.setenv("PATH", "")
    let mutable path: string = ""
    (path, err) = exec::look_path("exec_me")
    if err == nil {
        t.common.fatal("LookPath found exec_me in empty $PATH")
    }
    if path != "" {
        t.common.fatalf("LookPath path == %q when err != nil", path)
    }
}
