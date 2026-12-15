// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build unix

// X 0.0.2 — src/internal/testenv/testenv_unix.x
module testenv

import errors
import io.fs
import syscall

// sigquit is the signal to send to kill a hanging subprocess.
// Send SIGQUIT to get a stack trace.
export let sigquit = syscall::SIGQUIT

function syscall_is_not_supported_inner(err: Error) -> boolean {
    if err == nil {
        return false
    }
    {
        let (errno, ok) = errors::as_type<syscall::Errno>(err)
        if ok {
            when errno is {
                syscall::EPERM | syscall::EROFS => {
                    return true
                }
                syscall::EINVAL => {
                    return true
                }
            }
        }
    }
    if errors::is(err, fs::err_permission) or errors::is(err, errors::err_unsupported) {
        return true
    }
    return false
}
