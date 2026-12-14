// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build dragonfly || freebsd || linux || netbsd

// Translated from go1.27.5 src/internal/syscall/unix/at.go
module unix

import syscall
import unsafe

//go:linkname unlinkat internal/syscall/unix.Unlinkat
export function unlinkat(dirfd: integer, path: string, flags: integer) -> Error {
    let (p, err) = syscall::byte_ptr_from_string(path)
    if err != nil {
        return err
    }
    let (_, _, errno) = syscall::syscall(UNLINKAT_TRAP, dirfd as uintptr, p as unsafe::Pointer as uintptr, flags as uintptr)
    if errno != 0 {
        return errno
    }
    return nil
}

//go:linkname openat internal/syscall/unix.Openat
export function openat(dirfd: integer, path: string, flags: integer, perm: uint32) -> (integer, Error) {
    let (p, err) = syscall::byte_ptr_from_string(path)
    if err != nil {
        return (0, err)
    }
    let (fd, _, errno) = syscall::syscall6(OPENAT_TRAP, dirfd as uintptr, p as unsafe::Pointer as uintptr, flags as uintptr, perm as uintptr, 0, 0)
    if errno != 0 {
        return (0, errno)
    }
    return (fd as integer, nil)
}

//go:linkname readlinkat internal/syscall/unix.Readlinkat
export function readlinkat(dirfd: integer, path: string, mutable buf: [byte]) -> (integer, Error) {
    let (p0, err) = syscall::byte_ptr_from_string(path)
    if err != nil {
        return (0, err)
    }
    let mutable p1: unsafe::Pointer = nil
    if buf.length() > 0 {
        p1 = (&buf[0]) as unsafe::Pointer
    } else {
        p1 = (&zero) as unsafe::Pointer
    }
    let (n, _, errno) = syscall::syscall6(READLINKAT_TRAP, dirfd as uintptr, p0 as unsafe::Pointer as uintptr, p1 as uintptr, buf.length() as uintptr, 0, 0)
    if errno != 0 {
        return (0, errno)
    }
    return (n as integer, nil)
}

//go:linkname mkdirat internal/syscall/unix.Mkdirat
export function mkdirat(dirfd: integer, path: string, mode: uint32) -> Error {
    let (p, err) = syscall::byte_ptr_from_string(path)
    if err != nil {
        return err
    }
    let (_, _, errno) = syscall::syscall6(MKDIRAT_TRAP, dirfd as uintptr, p as unsafe::Pointer as uintptr, mode as uintptr, 0, 0, 0)
    if errno != 0 {
        return errno
    }
    return nil
}

//go:linkname fchownat internal/syscall/unix.Fchownat
export function fchownat(dirfd: integer, path: string, uid: integer, gid: integer, flags: integer) -> Error {
    let (p, err) = syscall::byte_ptr_from_string(path)
    if err != nil {
        return err
    }
    let (_, _, errno) = syscall::syscall6(FCHOWNAT_TRAP, dirfd as uintptr, p as unsafe::Pointer as uintptr, uid as uintptr, gid as uintptr, flags as uintptr, 0)
    if errno != 0 {
        return errno
    }
    return nil
}

//go:linkname renameat internal/syscall/unix.Renameat
export function renameat(olddirfd: integer, oldpath: string, newdirfd: integer, newpath: string) -> Error {
    let (oldp, mutable err) = syscall::byte_ptr_from_string(oldpath)
    if err != nil {
        return err
    }
    let mutable newp: &byte = nil
    (newp, err) = syscall::byte_ptr_from_string(newpath)
    if err != nil {
        return err
    }
    let (_, _, errno) = syscall::syscall6(RENAMEAT_TRAP, olddirfd as uintptr, oldp as unsafe::Pointer as uintptr, newdirfd as uintptr, newp as unsafe::Pointer as uintptr, 0, 0)
    if errno != 0 {
        return errno
    }
    return nil
}

//go:linkname linkat internal/syscall/unix.Linkat
export function linkat(olddirfd: integer, oldpath: string, newdirfd: integer, newpath: string, flag: integer) -> Error {
    let (oldp, mutable err) = syscall::byte_ptr_from_string(oldpath)
    if err != nil {
        return err
    }
    let mutable newp: &byte = nil
    (newp, err) = syscall::byte_ptr_from_string(newpath)
    if err != nil {
        return err
    }
    let (_, _, errno) = syscall::syscall6(LINKAT_TRAP, olddirfd as uintptr, oldp as unsafe::Pointer as uintptr, newdirfd as uintptr, newp as unsafe::Pointer as uintptr, flag as uintptr, 0)
    if errno != 0 {
        return errno
    }
    return nil
}

//go:linkname symlinkat internal/syscall/unix.Symlinkat
export function symlinkat(oldpath: string, newdirfd: integer, newpath: string) -> Error {
    let (oldp, mutable err) = syscall::byte_ptr_from_string(oldpath)
    if err != nil {
        return err
    }
    let mutable newp: &byte = nil
    (newp, err) = syscall::byte_ptr_from_string(newpath)
    if err != nil {
        return err
    }
    let (_, _, errno) = syscall::syscall(SYMLINKAT_TRAP, oldp as unsafe::Pointer as uintptr, newdirfd as uintptr, newp as unsafe::Pointer as uintptr)
    if errno != 0 {
        return errno
    }
    return nil
}
