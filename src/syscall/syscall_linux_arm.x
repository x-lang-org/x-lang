// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/syscall/syscall_linux_arm.go
module syscall

import unsafe

const SYS_SETGROUPS_inner = SYS_SETGROUPS32

const SYS_CLONE3 = 435

const SYS_FACCESSAT2 = 439

const SYS_FCHMODAT2 = 452

//go:linkname set_timespec syscall.setTimespec
function set_timespec(sec: int64, nsec: int64) -> Timespec {
    return Timespec { sec: sec as int32, nsec: nsec as int32 }
}

//go:linkname set_timeval syscall.setTimeval
function set_timeval(sec: int64, usec: int64) -> Timeval {
    return Timeval { sec: sec as int32, usec: usec as int32 }
}

// Underlying system call writes to newoffset via pointer.
// Implemented in assembly to avoid allocation.
// Accessed via assembly in x/sys/unix.
//go:linkname seek_inner syscall.seek
extern function seek_inner(fd: integer, offset: int64, whence: integer) -> (int64, Errno)

//go:linkname seek syscall.Seek
export function seek(fd: integer, offset: int64, whence: integer) -> (int64, Error) {
    let mutable newoffset: int64 = 0
    let mutable errno: Errno = 0
    (newoffset, errno) = seek_inner(fd, offset, whence)
    if errno != 0 {
        return (0, errno)
    }
    return (newoffset, nil)
}

//go:linkname stat syscall.Stat
export function stat(path: string, stat: &Stat_t) -> Error {
    return fstatat(AT_FDCWD, path, stat, 0)
}

//go:linkname lchown syscall.Lchown
export function lchown(path: string, uid: integer, gid: integer) -> Error {
    return fchownat(AT_FDCWD, path, uid, gid, AT_SYMLINK_NOFOLLOW)
}

//go:linkname lstat syscall.Lstat
export function lstat(path: string, stat: &Stat_t) -> Error {
    return fstatat(AT_FDCWD, path, stat, AT_SYMLINK_NOFOLLOW)
}

//go:linkname fstatfs syscall.Fstatfs
export function fstatfs(fd: integer, buf: &Statfs_t) -> Error {
    let mutable err: Error = nil
    let (_, _, e) = syscall(SYS_FSTATFS64, fd as uintptr, unsafe::sizeof(*buf), buf as unsafe::Pointer as uintptr)
    if e != 0 {
        err = e
    }
    return err
}

//go:linkname statfs syscall.Statfs
export function statfs(path: string, buf: &Statfs_t) -> Error {
    let mutable err: Error = nil
    let mutable pathp: &byte = nil
    (pathp, err) = byte_ptr_from_string(path)
    if err != nil {
        return err
    }
    let (_, _, e) = syscall(SYS_STATFS64, pathp as unsafe::Pointer as uintptr, unsafe::sizeof(*buf), buf as unsafe::Pointer as uintptr)
    if e != 0 {
        err = e
    }
    return err
}

function mmap_inner(addr: uintptr, length: uintptr, prot: integer, flags: integer, fd: integer, offset: int64) -> (uintptr, Error) {
    let page = (offset / 4096) as uintptr
    if offset != (page as int64) * 4096 {
        return (0, EINVAL)
    }
    return mmap2(addr, length, prot, flags, fd, page)
}

export function (r: &PtraceRegs).pc() -> uint64 {
    return r.uregs[15] as uint64
}

export function (mutable r: &PtraceRegs).set_pc(pc: uint64) {
    r.uregs[15] = pc as uint32
}

export function (mutable iov: &Iovec).set_len(length: integer) {
    iov.len = length as uint32
}

export function (mutable msghdr: &Msghdr).set_controllen(length: integer) {
    msghdr.controllen = length as uint32
}

export function (mutable cmsg: &Cmsghdr).set_len(length: integer) {
    cmsg.len = length as uint32
}
