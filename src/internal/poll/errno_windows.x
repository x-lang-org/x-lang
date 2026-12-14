// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build windows

// Translated from go1.27.5 src/internal/poll/errno_windows.go
module poll

import syscall
import unsafe as _

//go:linkname err_error_io_pending internal/poll.errERROR_IO_PENDING
let err_error_io_pending: Error = syscall::ERROR_IO_PENDING as syscall::Errno

//go:linkname errno_err internal/poll.errnoErr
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
