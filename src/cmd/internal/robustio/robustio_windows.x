// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/robustio/robustio_windows.go
module robustio

import errors
import internal.syscall.windows
import syscall

const ERR_FILE_NOT_FOUND = syscall::ERROR_FILE_NOT_FOUND

// is_ephemeral_error returns true if err may be resolved by waiting.
function is_ephemeral_error(err: Error) -> boolean {
    {
        let (errno, ok) = errors::as_type<syscall::Errno>(err)
        if ok {
            when errno is {
                syscall::ERROR_ACCESS_DENIED | syscall::ERROR_FILE_NOT_FOUND | windows::ERROR_SHARING_VIOLATION => {
                    return true
                }
            }
        }
    }
    return false
}
