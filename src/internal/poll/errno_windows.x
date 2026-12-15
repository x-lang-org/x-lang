// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build windows

// X 0.0.2 — src/internal/poll/errno_windows.x
module poll

import syscall
import unsafe as _

//x:linkname err_error_io_pending internal/poll.errERROR_IO_PENDING
let err_error_io_pending: Error = syscall::ERROR_IO_PENDING as syscall::Errno

//x:linkname errno_err internal/poll.errnoErr
// errno_err returns common boxed Errno values, to prevent
// allocations at runtime.
function errno_err(e: syscall::Errno) -> Error {
    when e is {
        0 => {
            return nil
        }
        syscall::ERROR_IO_PENDING => {
            return err_error_io_pending
        }
    }
    return e
}
