// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build darwin || dragonfly || freebsd || linux || solaris

// Translated from go1.27.5 src/internal/poll/sendfile_unix.go
module poll

import io
import runtime
import syscall
import unsafe as _

//go:linkname send_file internal/poll.SendFile
// send_file wraps the sendfile system call.
// It copies data from src (a file descriptor) to dstFD,
// starting at the current position of src.
// It updates the current position of src to after the
// copied data.
// If size is zero, it copies the rest of src.
// Otherwise, it copies up to size bytes.
// The handled return parameter indicates whether SendFile
// was able to handle some or all of the operation.
// If handled is false, sendfile was unable to perform the copy,
// has not modified the source or destination,
// and the caller should perform the copy using a fallback implementation.
export function send_file(dst_fd: &FD, src: uintptr, size: int64) -> (int64, Error, boolean) {
    let mutable n: int64 = 0
    let mutable err: Error = nil
    let mutable handled: boolean = false
    {
        let goos = runtime::GOOS
        if goos == "linux" or goos == "android" {
            return send_file_inner(dst_fd, src as integer, nil, size)
        }
    }
    let mutable start: int64 = 0
    (start, err) = ignoring_eintr2(function() -> (int64, Error) {
        return syscall::seek(src as integer, 0, io::SEEK_CURRENT)
    })
    if err != nil {
        return (0, err, false)
    }
    let mutable pos = start
    (n, err, handled) = send_file_inner(dst_fd, src as integer, &pos, size)
    if n > 0 {
        ignoring_eintr2(function() -> (int64, Error) {
            return syscall::seek(src as integer, start + n, io::SEEK_START)
        })
    }
    return (n, err, handled)
}

//go:linkname send_file_inner internal/poll.sendFile
// send_file_inner wraps the sendfile system call.
function send_file_inner(mutable dst_fd: &FD, src: integer, offset: &int64, size: int64) -> (int64, Error, boolean) {
    let mutable written: int64 = 0
    let mutable err: Error = nil
    let handled: boolean = false
    defer function() {
        test_hook_did_send_file(dst_fd, src as uintptr, written, err, handled)
    }()
    {
        let err = dst_fd.write_lock()
        if err != nil {
            return (0, err, false)
        }
    }
    defer dst_fd.write_unlock()
    {
        let err = dst_fd.pd.prepare_write(dst_fd.is_file)
        if err != nil {
            return (0, err, false)
        }
    }
    let dst = dst_fd.sysfd
    loop {
        let mutable chunk = (1 << 31) - 1
        if size > 0 {
            chunk = min(size - written, chunk as int64) as integer
        }
        let mutable n: integer = 0
        (n, err) = send_file_chunk(dst, src, offset, chunk, written)
        if n > 0 {
            written += n as int64
        }
        when err is {
            nil => {
                if n == 0 or (size > 0 and written >= size) {
                    return (written, nil, true)
                }
            }
            syscall::EAGAIN => {
                if size > 0 and written >= size {
                    return (written, nil, true)
                }
                {
                    err = dst_fd.pd.wait_write(dst_fd.is_file)
                    if err != nil {
                        return (written, err, true)
                    }
                }
            }
            syscall::EINTR => {
            }
            syscall::ENOSYS | syscall::EOPNOTSUPP | syscall::EINVAL => {
                return (written, err, written > 0)
            }
            _ => {
                if err == syscall::ENOTSUP {
                    return (written, err, written > 0)
                }
                return (written, err, true)
            }
        }
    }
}

//go:linkname send_file_chunk internal/poll.sendFileChunk
function send_file_chunk(dst: integer, src: integer, mutable offset: &int64, size: integer, written: int64) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    when runtime::GOOS is {
        "linux" | "android" => {
            (n, err) = syscall::sendfile(dst, src, offset, size)
        }
        "solaris" | "illumos" => {
            let start = *offset
            (n, err) = syscall::sendfile(dst, src, offset, size)
            n = (*offset - start) as integer
            if err == syscall::EINVAL and (n > 0 or written > 0) {
                err = nil
            }
        }
        _ => {
            let start = *offset
            (n, err) = syscall::sendfile(dst, src, offset, size)
            if n > 0 {
                *offset = start + (n as int64)
            }
        }
    }
    return (n, err)
}
