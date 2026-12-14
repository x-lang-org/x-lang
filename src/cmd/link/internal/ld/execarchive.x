// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !wasm && !windows

// Translated from go1.27.5 src/cmd/link/internal/ld/execarchive.go
module ld

import os
import os.exec
import path.filepath
import syscall

const SYSCALL_EXEC_SUPPORTED = true

// Link.exec_archive invokes the archiver tool with syscall.Exec(), with
// the expectation that this is the last thing that takes place
// in the linking operation.
function (mutable ctxt: &Link).exec_archive(argv: [string]) {
    let mutable err: Error = nil
    let mutable argv0 = argv[0]
    if filepath::base(argv0) == argv0 {
        (argv0, err) = exec::look_path(argv0)
        if err != nil {
            exitf("cannot find %s: %v", argv[0], err)
        }
    }
    if ctxt.debugvlog != 0 {
        ctxt.logf("invoking archiver with syscall.Exec()\n")
    }
    err = syscall::exec(argv0, argv, os::environ())
    if err != nil {
        exitf("running %s failed: %v", argv[0], err)
    }
}
