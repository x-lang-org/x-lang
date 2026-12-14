// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/poll/copy_file_range_linux.go
module poll

import internal.syscall.unix
import sync
import syscall
import unsafe as _

//go:linkname support_copy_file_range internal/poll.supportCopyFileRange
let support_copy_file_range = sync::once_value(function() -> boolean {
    return unix::kernel_version_ge(5, 3)
})

// For best performance, call copy_file_range() with the largest len value
// possible. Linux sets up a limitation of data transfer for most of its I/O
// system calls, as MAX_RW_COUNT (INT_MAX & PAGE_MASK). This value equals to
// the maximum integer value minus a page size that is typically 2^12=4096 bytes.
// That is to say, it's the maximum integer value with the lowest 12 bits unset,
// which is 0x7ffff000.
const MAX_COPY_FILE_RANGE_ROUND = 0x7ffff000

//go:linkname handle_copy_file_range_err internal/poll.handleCopyFileRangeErr
function handle_copy_file_range_err(err: Error, copied: int64, written: int64) -> (boolean, Error) {
    when err is {
        syscall::ENOSYS => {
            return (false, nil)
        }
        syscall::EXDEV | syscall::EINVAL | syscall::EIO | syscall::EOPNOTSUPP | syscall::EPERM => {
            return (false, nil)
        }
        nil => {
            if copied == 0 {
                if written == 0 {
                    return (false, nil)
                }
            }
        }
    }
    return (true, err)
}
