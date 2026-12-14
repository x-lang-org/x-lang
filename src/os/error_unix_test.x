// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix || (js && wasm) || wasip1

// Translated from go1.27.5 src/os/error_unix_test.go
module os_test

import io.fs
import os
import syscall

function init() {
    is_exist_tests = is_exist_tests.appending_all([
        IsExistTest { err: &fs::PathError { err: syscall::EEXIST }, is: true, isnot: false },
        IsExistTest { err: &fs::PathError { err: syscall::ENOTEMPTY }, is: true, isnot: false },
        IsExistTest { err: &os::LinkError { err: syscall::EEXIST }, is: true, isnot: false },
        IsExistTest { err: &os::LinkError { err: syscall::ENOTEMPTY }, is: true, isnot: false },
        IsExistTest { err: &os::SyscallError { err: syscall::EEXIST }, is: true, isnot: false },
        IsExistTest { err: &os::SyscallError { err: syscall::ENOTEMPTY }, is: true, isnot: false }
    ])
    is_permission_tests = is_permission_tests.appending_all([
        IsPermissionTest { err: &fs::PathError { err: syscall::EACCES }, want: true },
        IsPermissionTest { err: &fs::PathError { err: syscall::EPERM }, want: true },
        IsPermissionTest { err: &fs::PathError { err: syscall::EEXIST }, want: false },
        IsPermissionTest { err: &os::LinkError { err: syscall::EACCES }, want: true },
        IsPermissionTest { err: &os::LinkError { err: syscall::EPERM }, want: true },
        IsPermissionTest { err: &os::LinkError { err: syscall::EEXIST }, want: false },
        IsPermissionTest { err: &os::SyscallError { err: syscall::EACCES }, want: true },
        IsPermissionTest { err: &os::SyscallError { err: syscall::EPERM }, want: true },
        IsPermissionTest { err: &os::SyscallError { err: syscall::EEXIST }, want: false }
    ])
}
