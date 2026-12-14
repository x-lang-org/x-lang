// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/testenv/testenv_windows.go
module testenv

import errors
import os
import path.filepath
import sync
import syscall

let has_symlink_inner = sync::once_values(function() -> (boolean, string) {
    let (tmpdir, mutable err) = os::mkdir_temp("", "symtest")
    if err != nil {
        panic("failed to create temp directory: " + err.error())
    }
    defer os::remove_all(tmpdir)
    err = os::symlink("target", filepath::join(tmpdir, "symlink"))
    when {
        err == nil => {
            return (true, "")
        }
        errors::is(err, syscall::EWINDOWS) => {
            return (false, ": symlinks are not supported on your version of Windows")
        }
        errors::is(err, syscall::ERROR_PRIVILEGE_NOT_HELD) => {
            return (false, ": you don't have enough privileges to create symlinks")
        }
    }
    return (false, "")
})
