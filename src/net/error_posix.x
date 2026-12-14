// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix || js || wasip1 || windows

// Translated from go1.27.5 src/net/error_posix.go
module net

import os
import syscall

// wrap_syscall_error takes an error and a syscall name. If the error is
// a syscall.Errno, it wraps it in an os.SyscallError using the syscall name.
function wrap_syscall_error(name: string, mutable err: Error) -> Error {
    {
        let (_, ok) = try_as<syscall::Errno>(err)
        if ok {
            err = os::new_syscall_error(name, err)
        }
    }
    return err
}
