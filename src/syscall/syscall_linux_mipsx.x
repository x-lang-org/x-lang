// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build linux && (mips || mipsle)

// Translated from go1.27.5 src/syscall/syscall_linux_mipsx.go
module syscall

import unsafe

const SYS_SETGROUPS_inner = SYS_SETGROUPS

const SYS_CLONE3 = 4435

const SYS_FACCESSAT2 = 4439

const SYS_FCHMODAT2 = 4452

export extern function syscall9(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr, a7: uintptr, a8: uintptr, a9: uintptr) -> (uintptr, uintptr, Errno)

//go:linkname fstatfs syscall.Fstatfs
export function fstatfs(fd: integer, buf: &Statfs_t) -> Error {
    let mutable err: Error = nil
    let (_, _, e) = syscall(SYS_FSTATFS64, fd as uintptr, unsafe::sizeof(*buf), buf as unsafe::Pointer as uintptr)
    if e != 0 {
        err = errno_err(e)
    }
    return err
}

//go:linkname statfs syscall.Statfs
export function statfs(path: string, buf: &Statfs_t) -> Error {
    let mutable err: Error = nil
    let mutable p: &byte = nil
    (p, err) = byte_ptr_from_string(path)
    if err != nil {
        return err
    }
    let (_, _, e) = syscall(SYS_STATFS64, p as unsafe::Pointer as uintptr, unsafe::sizeof(*buf), buf as unsafe::Pointer as uintptr)
    if e != 0 {
        err = errno_err(e)
    }
    return err
}

//go:linkname seek syscall.Seek
export function seek(fd: integer, offset: int64, whence: integer) -> (int64, Error) {
    let mutable off: int64 = 0
    let mutable err: Error = nil
    let (_, _, e) = syscall6(SYS_LLSEEK, fd as uintptr, (offset >> 32) as uintptr, offset as uintptr, (&off) as unsafe::Pointer as uintptr, whence as uintptr, 0)
    if e != 0 {
        err = errno_err(e)
    }
    return (off, err)
}

//go:linkname set_timespec syscall.setTimespec
function set_timespec(sec: int64, nsec: int64) -> Timespec {
    return Timespec { sec: sec as int32, nsec: nsec as int32 }
}

//go:linkname set_timeval syscall.setTimeval
function set_timeval(sec: int64, usec: int64) -> Timeval {
    return Timeval { sec: sec as int32, usec: usec as int32 }
}

function mmap_inner(addr: uintptr, length: uintptr, prot: integer, flags: integer, fd: integer, offset: int64) -> (uintptr, Error) {
    let page = (offset / 4096) as uintptr
    if offset != (page as int64) * 4096 {
        return (0, EINVAL)
    }
    return mmap2(addr, length, prot, flags, fd, page)
}

export function (r: &PtraceRegs).pc() -> uint64 {
    return r.regs[64] as uint64
}

export function (mutable r: &PtraceRegs).set_pc(pc: uint64) {
    r.regs[64] = pc as uint32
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

//go:linkname syscall9 syscall.Syscall9
