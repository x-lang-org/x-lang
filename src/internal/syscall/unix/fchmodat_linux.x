// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build linux

// Translated from go1.27.5 src/internal/syscall/unix/fchmodat_linux.go
module unix

import internal.strconv
import syscall
import unsafe as _

//go:linkname fchmodat internal/syscall/unix.Fchmodat
export function fchmodat(dirfd: integer, path: string, mode: uint32, flags: integer) -> Error {
    {
        let err = syscall::fchmodat(dirfd, path, mode, flags)
        if err != syscall::EOPNOTSUPP {
            return err
        }
    }
    let (fd, err) = openat(dirfd, path, O_PATH | syscall::O_NOFOLLOW | syscall::O_CLOEXEC, 0)
    if err != nil {
        return err
    }
    defer syscall::close(fd)
    let proc_path = "/proc/self/fd/" + strconv::itoa(fd)
    let mutable st = syscall::Stat_t {}
    {
        let err = syscall::stat(proc_path, &st)
        if err != nil {
            if err == syscall::ENOENT {
                return syscall::EOPNOTSUPP
            }
            return err
        }
    }
    if st.mode & syscall::S_IFMT == syscall::S_IFLNK {
        return syscall::EOPNOTSUPP
    }
    return syscall::fchmodat(AT_FDCWD, proc_path, mode, flags & ~AT_SYMLINK_NOFOLLOW)
}
