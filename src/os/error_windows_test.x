// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build windows

// Translated from go1.27.5 src/os/error_windows_test.go
module os_test

import io.fs
import os
import syscall

function init() {
    const ERROR_BAD_NETPATH = 53 as syscall::Errno
    is_exist_tests = is_exist_tests.appending_all([
        IsExistTest { err: &fs::PathError { err: syscall::ERROR_FILE_NOT_FOUND }, is: false, isnot: true },
        IsExistTest { err: &os::LinkError { err: syscall::ERROR_FILE_NOT_FOUND }, is: false, isnot: true },
        IsExistTest { err: &os::SyscallError { err: syscall::ERROR_FILE_NOT_FOUND }, is: false, isnot: true },
        IsExistTest { err: &fs::PathError { err: ERROR_BAD_NETPATH }, is: false, isnot: true },
        IsExistTest { err: &os::LinkError { err: ERROR_BAD_NETPATH }, is: false, isnot: true },
        IsExistTest { err: &os::SyscallError { err: ERROR_BAD_NETPATH }, is: false, isnot: true },
        IsExistTest { err: &fs::PathError { err: syscall::ERROR_PATH_NOT_FOUND }, is: false, isnot: true },
        IsExistTest { err: &os::LinkError { err: syscall::ERROR_PATH_NOT_FOUND }, is: false, isnot: true },
        IsExistTest { err: &os::SyscallError { err: syscall::ERROR_PATH_NOT_FOUND }, is: false, isnot: true },
        IsExistTest { err: &fs::PathError { err: syscall::ERROR_DIR_NOT_EMPTY }, is: true, isnot: false },
        IsExistTest { err: &os::LinkError { err: syscall::ERROR_DIR_NOT_EMPTY }, is: true, isnot: false },
        IsExistTest { err: &os::SyscallError { err: syscall::ERROR_DIR_NOT_EMPTY }, is: true, isnot: false }
    ])
    is_permission_tests = is_permission_tests.appending_all([IsPermissionTest { err: &fs::PathError { err: syscall::ERROR_ACCESS_DENIED }, want: true }, IsPermissionTest { err: &os::LinkError { err: syscall::ERROR_ACCESS_DENIED }, want: true }, IsPermissionTest { err: &os::SyscallError { err: syscall::ERROR_ACCESS_DENIED }, want: true }])
}
