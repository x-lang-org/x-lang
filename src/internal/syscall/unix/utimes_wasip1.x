// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build wasip1

// Translated from go1.27.5 src/internal/syscall/unix/utimes_wasip1.go
module unix

import syscall
import unsafe

//go:wasmimport wasi_snapshot_preview1 path_filestat_set_times
//go:noescape
extern function path_filestat_set_times(fd: int32, flags: uint32, path: &byte, path_len: Size, atim: uint64, mtim: uint64, fstflags: uint32) -> syscall::Errno

//go:linkname utimensat internal/syscall/unix.Utimensat
export function utimensat(dirfd: integer, path: string, times: &[syscall::Timespec; 2], flag: integer) -> Error {
    if path == "" {
        return syscall::EINVAL
    }
    let atime = syscall::timespec_to_nsec(times[0])
    let mtime = syscall::timespec_to_nsec(times[1])
    let mutable fflag: uint32 = 0
    if times[0].nsec != UTIME_OMIT {
        fflag |= syscall::FILESTAT_SET_ATIM
    }
    if times[1].nsec != UTIME_OMIT {
        fflag |= syscall::FILESTAT_SET_MTIM
    }
    let errno = path_filestat_set_times(dirfd as int32, syscall::LOOKUP_SYMLINK_FOLLOW, unsafe::string_data(path), path.length() as Size, atime as uint64, mtime as uint64, fflag)
    return errno_err(errno)
}
