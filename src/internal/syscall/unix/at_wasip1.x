// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build wasip1

// Translated from go1.27.5 src/internal/syscall/unix/at_wasip1.go
module unix

import syscall
import unsafe

// UTIME_OMIT is the sentinel value to indicate that a time value should not
// be changed. It is useful for example to indicate for example with UtimesNano
// to avoid changing AccessTime or ModifiedTime.
// Its value must match syscall/fs_wasip1.go
export const UTIME_OMIT = -0x2

export const AT_REMOVEDIR = 0x200

export const AT_SYMLINK_NOFOLLOW = 0x100

//go:linkname unlinkat internal/syscall/unix.Unlinkat
export function unlinkat(dirfd: integer, path: string, flags: integer) -> Error {
    if flags & AT_REMOVEDIR == 0 {
        return errno_err(path_unlink_file(dirfd as int32, unsafe::string_data(path), path.length() as Size))
    } else {
        return errno_err(path_remove_directory(dirfd as int32, unsafe::string_data(path), path.length() as Size))
    }
}

//go:wasmimport wasi_snapshot_preview1 path_unlink_file
//go:noescape
extern function path_unlink_file(fd: int32, path: &byte, path_len: Size) -> syscall::Errno

//go:wasmimport wasi_snapshot_preview1 path_remove_directory
//go:noescape
extern function path_remove_directory(fd: int32, path: &byte, path_len: Size) -> syscall::Errno

//go:linkname openat internal/syscall/unix.Openat
export function openat(dirfd: integer, path: string, flags: integer, perm: uint32) -> (integer, Error) {
    return syscall::openat(dirfd, path, flags, perm)
}

//go:linkname fstatat internal/syscall/unix.Fstatat
export function fstatat(dirfd: integer, path: string, stat: &syscall::Stat_t, flags: integer) -> Error {
    let mutable filestat_flags: uint32 = 0
    if flags & AT_SYMLINK_NOFOLLOW == 0 {
        filestat_flags |= syscall::LOOKUP_SYMLINK_FOLLOW
    }
    return errno_err(path_filestat_get(dirfd as int32, filestat_flags as uint32, unsafe::string_data(path), path.length() as Size, stat as unsafe::Pointer))
}

//go:wasmimport wasi_snapshot_preview1 path_filestat_get
//go:noescape
extern function path_filestat_get(fd: int32, flags: uint32, path: &byte, path_len: Size, buf: unsafe::Pointer) -> syscall::Errno

//go:linkname readlinkat internal/syscall/unix.Readlinkat
export function readlinkat(dirfd: integer, path: string, mutable buf: [byte]) -> (integer, Error) {
    let mutable nwritten: Size = 0
    let errno = path_readlink(dirfd as int32, unsafe::string_data(path), path.length() as Size, &buf[0], buf.length() as Size, &nwritten)
    return (nwritten as integer, errno_err(errno))
}

alias Size = uint32

//go:wasmimport wasi_snapshot_preview1 path_readlink
//go:noescape
extern function path_readlink(fd: int32, path: &byte, path_len: Size, buf: &byte, buf_len: Size, nwritten: &Size) -> syscall::Errno

//go:linkname mkdirat internal/syscall/unix.Mkdirat
export function mkdirat(dirfd: integer, path: string, mode: uint32) -> Error {
    if path == "" {
        return syscall::EINVAL
    }
    return errno_err(path_create_directory(dirfd as int32, unsafe::string_data(path), path.length() as Size))
}

//go:wasmimport wasi_snapshot_preview1 path_create_directory
//go:noescape
extern function path_create_directory(fd: int32, path: &byte, path_len: Size) -> syscall::Errno

//go:linkname fchmodat internal/syscall/unix.Fchmodat
export function fchmodat(dirfd: integer, path: string, mode: uint32, flags: integer) -> Error {
    return syscall::ENOSYS
}

//go:linkname fchownat internal/syscall/unix.Fchownat
export function fchownat(dirfd: integer, path: string, uid: integer, gid: integer, flags: integer) -> Error {
    return syscall::ENOSYS
}

//go:linkname renameat internal/syscall/unix.Renameat
export function renameat(olddirfd: integer, oldpath: string, newdirfd: integer, newpath: string) -> Error {
    if oldpath == "" or newpath == "" {
        return syscall::EINVAL
    }
    return errno_err(path_rename(olddirfd as int32, unsafe::string_data(oldpath), oldpath.length() as Size, newdirfd as int32, unsafe::string_data(newpath), newpath.length() as Size))
}

//go:wasmimport wasi_snapshot_preview1 path_rename
//go:noescape
extern function path_rename(old_fd: int32, old_path: &byte, old_path_len: Size, new_fd: int32, new_path: &byte, new_path_len: Size) -> syscall::Errno

//go:linkname linkat internal/syscall/unix.Linkat
export function linkat(olddirfd: integer, oldpath: string, newdirfd: integer, newpath: string, flag: integer) -> Error {
    if oldpath == "" or newpath == "" {
        return syscall::EINVAL
    }
    return errno_err(path_link(olddirfd as int32, 0, unsafe::string_data(oldpath), oldpath.length() as Size, newdirfd as int32, unsafe::string_data(newpath), newpath.length() as Size))
}

//go:wasmimport wasi_snapshot_preview1 path_link
//go:noescape
extern function path_link(old_fd: int32, old_flags: uint32, old_path: &byte, old_path_len: Size, new_fd: int32, new_path: &byte, new_path_len: Size) -> syscall::Errno

//go:linkname symlinkat internal/syscall/unix.Symlinkat
export function symlinkat(oldpath: string, newdirfd: integer, newpath: string) -> Error {
    if oldpath == "" or newpath == "" {
        return syscall::EINVAL
    }
    return errno_err(path_symlink(unsafe::string_data(oldpath), oldpath.length() as Size, newdirfd as int32, unsafe::string_data(newpath), newpath.length() as Size))
}

//go:wasmimport wasi_snapshot_preview1 path_symlink
//go:noescape
extern function path_symlink(old_path: &byte, old_path_len: Size, fd: int32, new_path: &byte, new_path_len: Size) -> syscall::Errno

//go:linkname errno_err internal/syscall/unix.errnoErr
function errno_err(errno: syscall::Errno) -> Error {
    if errno == 0 {
        return nil
    }
    return errno
}
