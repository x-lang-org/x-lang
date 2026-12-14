// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build freebsd || linux

// Translated from go1.27.5 src/internal/poll/copy_file_range_unix.go
module poll

import internal.syscall.unix
import unsafe as _

//go:linkname copy_file_range internal/poll.CopyFileRange
// copy_file_range copies at most remain bytes of data from src to dst, using
// the copy_file_range system call. dst and src must refer to regular files.
export function copy_file_range(dst: &FD, src: &FD, mutable remain: int64) -> (int64, boolean, Error) {
    let mutable written: int64 = 0
    let mutable handled: boolean = false
    let mutable err: Error = nil
    if not support_copy_file_range() {
        return (0, false, nil)
    }
    while remain > 0 {
        let max = min(remain, MAX_COPY_FILE_RANGE_ROUND)
        let (n, e) = copy_file_range_inner(dst, src, max as integer)
        if n > 0 {
            remain -= n
            written += n
        }
        (handled, err) = handle_copy_file_range_err(e, n, written)
        if n == 0 or not handled or err != nil {
            return (written, handled, err)
        }
    }
    return (written, true, nil)
}

//go:linkname copy_file_range_inner internal/poll.copyFileRange
// copy_file_range_inner performs one round of copy_file_range(2).
function copy_file_range_inner(mutable dst: &FD, mutable src: &FD, max: integer) -> (int64, Error) {
    {
        let err = dst.write_lock()
        if err != nil {
            return (0, err)
        }
    }
    defer dst.write_unlock()
    {
        let err = src.read_lock()
        if err != nil {
            return (0, err)
        }
    }
    defer src.read_unlock()
    return ignoring_eintr2(function() -> (int64, Error) {
        let (n, err) = unix::copy_file_range(src.sysfd, nil, dst.sysfd, nil, max, 0)
        return (n as int64, err)
    })
}
