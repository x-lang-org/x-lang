// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build unix || wasip1

// X 0.0.3 — src/internal/poll/errno_unix.x
module poll

import syscall
import unsafe as _

//x:linkname err_eagain internal/poll.errEAGAIN
let err_eagain: Error = syscall::EAGAIN

//x:linkname err_einval internal/poll.errEINVAL
let err_einval: Error = syscall::EINVAL

//x:linkname err_enoent internal/poll.errENOENT
let err_enoent: Error = syscall::ENOENT

//x:linkname errno_err internal/poll.errnoErr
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
