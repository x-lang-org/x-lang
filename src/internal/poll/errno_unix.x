// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix || wasip1

// Translated from go1.27.5 src/internal/poll/errno_unix.go
module poll

import syscall
import unsafe as _

//go:linkname err_eagain internal/poll.errEAGAIN
let err_eagain: Error = syscall::EAGAIN

//go:linkname err_einval internal/poll.errEINVAL
let err_einval: Error = syscall::EINVAL

//go:linkname err_enoent internal/poll.errENOENT
let err_enoent: Error = syscall::ENOENT

//go:linkname errno_err internal/poll.errnoErr
// errno_err returns common boxed Errno values, to prevent
// allocations at runtime.
function errno_err(e: syscall::Errno) -> Error {
    when e is {
        0 => {
            return nil
        }
        syscall::EAGAIN => {
            return err_eagain
        }
        syscall::EINVAL => {
            return err_einval
        }
        syscall::ENOENT => {
            return err_enoent
        }
    }
    return e
}
