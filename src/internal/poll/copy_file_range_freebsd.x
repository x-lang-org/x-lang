// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/poll/copy_file_range_freebsd.go
module poll

import internal.syscall.unix
import syscall
import unsafe as _

//go:linkname support_copy_file_range internal/poll.supportCopyFileRange
function support_copy_file_range() -> boolean {
    return unix::support_copy_file_range()
}

// For best performance, call copy_file_range() with the largest len value
// possible. It is interruptible on most file systems, so there is no penalty
// for using very large len values, even SSIZE_MAX.
const MAX_COPY_FILE_RANGE_ROUND = (1 << 31) - 1

//go:linkname handle_copy_file_range_err internal/poll.handleCopyFileRangeErr
function handle_copy_file_range_err(err: Error, copied: int64, written: int64) -> (boolean, Error) {
    when err is {
        syscall::ENOSYS => {
            return (false, nil)
        }
        syscall::EFBIG | syscall::EINVAL | syscall::EIO => {
            return (false, nil)
        }
    }
    return (true, err)
}
