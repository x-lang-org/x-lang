// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix

// Translated from go1.27.5 src/internal/poll/writev.go
module poll

import io
import runtime
import syscall

// FD.writev wraps the writev system call.
export function (mutable fd: &FD).writev(v: &[[byte]]) -> (int64, Error) {
    {
        let err = fd.write_lock()
        if err != nil {
            return (0, err)
        }
    }
    defer fd.write_unlock()
    {
        let err = fd.pd.prepare_write(fd.is_file)
        if err != nil {
            return (0, err)
        }
    }
    let mutable iovecs: [syscall::Iovec] = nil
    if fd.sys_file.iovecs != nil {
        iovecs = *fd.sys_file.iovecs
    }
    let mutable max_vec = 1024
    if runtime::GOOS == "aix" or runtime::GOOS == "solaris" {
        max_vec = 16
    }
    let mutable n: int64 = 0
    let mutable err: Error = nil
    while (*v).length() > 0 {
        iovecs = iovecs[..<0]
        for chunk in *v {
            if chunk.length() == 0 {
                continue
            }
            iovecs = iovecs.appending(new_iovec_with_base(&chunk[0]))
            if fd.is_stream and chunk.length() > 1 << 30 {
                iovecs[iovecs.length() - 1].set_len(1 << 30)
                break
            }
            iovecs[iovecs.length() - 1].set_len(chunk.length())
            if iovecs.length() == max_vec {
                break
            }
        }
        if iovecs.length() == 0 {
            break
        }
        if fd.sys_file.iovecs == nil {
            fd.sys_file.iovecs = &([syscall::Iovec])::zero()
        }
        *fd.sys_file.iovecs = iovecs
        let mutable wrote: uintptr = 0
        (wrote, err) = writev(fd.sysfd, iovecs)
        if wrote == ~(0 as uintptr) {
            wrote = 0
        }
        test_hook_did_writev(wrote as integer)
        n += wrote as int64
        consume(v, wrote as int64)
        iovecs.clear()
        if err != nil {
            if err == syscall::EINTR {
                continue
            }
            if err == syscall::EAGAIN {
                {
                    err = fd.pd.wait_write(fd.is_file)
                    if err == nil {
                        continue
                    }
                }
            }
            break
        }
        if n == 0 {
            err = io::err_unexpected_eof
            break
        }
    }
    return (n, err)
}
