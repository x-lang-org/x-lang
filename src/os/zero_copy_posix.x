// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix || js || wasip1 || windows

// Translated from go1.27.5 src/os/zero_copy_posix.go
module os

import io
import syscall
import unsafe as _

//go:linkname wrap_syscall_error os.wrapSyscallError
// wrap_syscall_error takes an error and a syscall name. If the error is
// a syscall.Errno, it wraps it in an os.SyscallError using the syscall name.
function wrap_syscall_error(name: string, mutable err: Error) -> Error {
    {
        let (_, ok) = try_as<syscall::Errno>(err)
        if ok {
            err = new_syscall_error(name, err)
        }
    }
    return err
}

//go:linkname try_limited_reader os.tryLimitedReader
// try_limited_reader tries to assert the io.Reader to io.LimitedReader, it returns the io.LimitedReader,
// the underlying io.Reader and the remaining amount of bytes if the assertion succeeds,
// otherwise it just returns the original io.Reader and the theoretical unlimited remaining amount of bytes.
function try_limited_reader(r: io::Reader) -> (&io::LimitedReader, io::Reader, int64) {
    let mutable remain: int64 = (1 << 63) - 1
    let (lr, ok) = try_as<&io::LimitedReader>(r)
    if not ok {
        return (nil, r, remain)
    }
    remain = lr.n
    return (lr, lr.r, remain)
}
