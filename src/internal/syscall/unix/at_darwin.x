// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build darwin

// Translated from go1.27.5 src/internal/syscall/unix/at_darwin.go
module unix

import internal.abi
import syscall
import unsafe

extern function libc_readlinkat_trampoline()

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
    let (n, _, errno) = syscall_syscall6(abi::func_pcabi0(libc_readlinkat_trampoline), dirfd as uintptr, p0 as unsafe::Pointer as uintptr, p1 as uintptr, buf.length() as uintptr, 0, 0)
    if errno != 0 {
        return (0, errno)
    }
    return (n as integer, nil)
}

extern function libc_mkdirat_trampoline()

//go:linkname mkdirat internal/syscall/unix.Mkdirat
export function mkdirat(dirfd: integer, path: string, mode: uint32) -> Error {
    let (p, err) = syscall::byte_ptr_from_string(path)
    if err != nil {
        return err
    }
    let (_, _, errno) = syscall_syscall(abi::func_pcabi0(libc_mkdirat_trampoline), dirfd as uintptr, p as unsafe::Pointer as uintptr, mode as uintptr)
    if errno != 0 {
        return errno
    }
    return nil
}

extern function libc_fchmodat_trampoline()

//go:linkname fchmodat internal/syscall/unix.Fchmodat
export function fchmodat(dirfd: integer, path: string, mode: uint32, flags: integer) -> Error {
    let (p, err) = syscall::byte_ptr_from_string(path)
    if err != nil {
        return err
    }
    let (_, _, errno) = syscall_syscall6(abi::func_pcabi0(libc_fchmodat_trampoline), dirfd as uintptr, p as unsafe::Pointer as uintptr, mode as uintptr, flags as uintptr, 0, 0)
    if errno != 0 {
        return errno
    }
    return nil
}

extern function libc_fchownat_trampoline()

//go:linkname fchownat internal/syscall/unix.Fchownat
export function fchownat(dirfd: integer, path: string, uid: integer, gid: integer, flags: integer) -> Error {
    let (p, err) = syscall::byte_ptr_from_string(path)
    if err != nil {
        return err
    }
    let (_, _, errno) = syscall_syscall6(abi::func_pcabi0(libc_fchownat_trampoline), dirfd as uintptr, p as unsafe::Pointer as uintptr, uid as uintptr, gid as uintptr, flags as uintptr, 0)
    if errno != 0 {
        return errno
    }
    return nil
}

extern function libc_renameat_trampoline()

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
    let (_, _, errno) = syscall_syscall6(abi::func_pcabi0(libc_renameat_trampoline), olddirfd as uintptr, oldp as unsafe::Pointer as uintptr, newdirfd as uintptr, newp as unsafe::Pointer as uintptr, 0, 0)
    if errno != 0 {
        return errno
    }
    return nil
}

extern function libc_linkat_trampoline()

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
    let (_, _, errno) = syscall_syscall6(abi::func_pcabi0(libc_linkat_trampoline), olddirfd as uintptr, oldp as unsafe::Pointer as uintptr, newdirfd as uintptr, newp as unsafe::Pointer as uintptr, flag as uintptr, 0)
    if errno != 0 {
        return errno
    }
    return nil
}

extern function libc_symlinkat_trampoline()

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
    let (_, _, errno) = syscall_syscall6(abi::func_pcabi0(libc_symlinkat_trampoline), oldp as unsafe::Pointer as uintptr, newdirfd as uintptr, newp as unsafe::Pointer as uintptr, 0, 0, 0)
    if errno != 0 {
        return errno
    }
    return nil
}

//go:cgo_import_dynamic libc_readlinkat readlinkat "/usr/lib/libSystem.B.dylib"
//go:cgo_import_dynamic libc_mkdirat mkdirat "/usr/lib/libSystem.B.dylib"
//go:cgo_import_dynamic libc_fchmodat fchmodat "/usr/lib/libSystem.B.dylib"
//go:cgo_import_dynamic libc_fchownat fchownat "/usr/lib/libSystem.B.dylib"
//go:cgo_import_dynamic libc_renameat renameat "/usr/lib/libSystem.B.dylib"
//go:cgo_import_dynamic libc_linkat linkat "/usr/lib/libSystem.B.dylib"
//go:cgo_import_dynamic libc_symlinkat symlinkat "/usr/lib/libSystem.B.dylib"
