// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build linux && (mips || mipsle)

// X 0.0.1 — src/cmd/vendor/golang.org/x/sys/unix/syscall_linux_mipsx.x
module unix

import syscall as syscall_pkg
import unsafe

//x:linkname syscall9 cmd/vendor/golang.org/x/sys/unix.Syscall9
export extern function syscall9(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr, a7: uintptr, a8: uintptr, a9: uintptr) -> (uintptr, uintptr, syscall_pkg::Errno)

//x:linkname fstatfs cmd/vendor/golang.org/x/sys/unix.Fstatfs
export function fstatfs(fd: integer, buf: &Statfs_t) -> Error {
    let mutable err: Error = nil
    let (_, _, e) = syscall(SYS_FSTATFS64, fd as uintptr, unsafe::sizeof(*buf), buf as unsafe::Pointer as uintptr)
    if e != 0 {
        err = errno_err(e)
    }
    return err
}

//x:linkname statfs cmd/vendor/golang.org/x/sys/unix.Statfs
export function statfs(path: string, buf: &Statfs_t) -> Error {
    let mutable err: Error = nil
    let (p, _re_0_1) = byte_ptr_from_string(path)
    err = _re_0_1
    if err != nil {
        return err
    }
    let (_, _, e) = syscall(SYS_STATFS64, p as unsafe::Pointer as uintptr, unsafe::sizeof(*buf), buf as unsafe::Pointer as uintptr)
    if e != 0 {
        err = errno_err(e)
    }
    return err
}

//x:linkname seek cmd/vendor/golang.org/x/sys/unix.Seek
export function seek(fd: integer, offset: int64, whence: integer) -> (int64, Error) {
    let mutable off: int64 = 0
    let mutable err: Error = nil
    let (_, _, e) = syscall6(SYS_LLSEEK, fd as uintptr, (offset >> 32) as uintptr, offset as uintptr, (&off) as unsafe::Pointer as uintptr, whence as uintptr, 0)
    if e != 0 {
        err = errno_err(e)
    }
    return (off, err)
}

//x:linkname set_timespec cmd/vendor/golang.org/x/sys/unix.setTimespec
function set_timespec(sec: int64, nsec: int64) -> Timespec {
    return Timespec { sec: sec as int32, nsec: nsec as int32 }
}

//x:linkname set_timeval cmd/vendor/golang.org/x/sys/unix.setTimeval
function set_timeval(sec: int64, usec: int64) -> Timeval {
    return Timeval { sec: sec as int32, usec: usec as int32 }
}

//x:linkname mmap_inner cmd/vendor/golang.org/x/sys/unix.mmap
function mmap_inner(addr: uintptr, length: uintptr, prot: integer, flags: integer, fd: integer, offset: int64) -> (uintptr, Error) {
    let page = (offset / 4096) as uintptr
    if offset != (page as int64) * 4096 {
        return (0, EINVAL)
    }
    return mmap2(addr, length, prot, flags, fd, page)
}

const RLIM_INF32 = ~(0 as uint32)

const RLIM_INF64 = ~(0 as uint64)

struct Rlimit32 {
    export cur: uint32,
    export max: uint32,
}

//x:linkname getrlimit cmd/vendor/golang.org/x/sys/unix.Getrlimit
export function getrlimit(resource: integer, mutable rlim: &Rlimit) -> Error {
    let mutable err: Error = nil
    err = prlimit(0, resource, nil, rlim)
    if err != ENOSYS {
        return err
    }
    let mutable rl = Rlimit32 {}
    err = getrlimit_inner(resource, &rl)
    if err != nil {
        return err
    }
    if rl.cur == RLIM_INF32 {
        rlim.cur = RLIM_INF64
    } else {
        rlim.cur = rl.cur as uint64
    }
    if rl.max == RLIM_INF32 {
        rlim.max = RLIM_INF64
    } else {
        rlim.max = rl.max as uint64
    }
    return err
}

export function (r: &PtraceRegs).pc() -> uint64 {
    return r.epc
}

export function (mutable r: &PtraceRegs).set_pc(pc: uint64) {
    r.epc = pc
}

export function (mutable iov: &Iovec).set_len(length: integer) {
    iov.len = length as uint32
}

export function (mutable msghdr: &Msghdr).set_controllen(length: integer) {
    msghdr.controllen = length as uint32
}

export function (mutable msghdr: &Msghdr).set_iovlen(length: integer) {
    msghdr.iovlen = length as uint32
}

export function (mutable cmsg: &Cmsghdr).set_len(length: integer) {
    cmsg.len = length as uint32
}

export function (mutable rsa: &RawSockaddrNFCLLCP).set_service_name_len(length: integer) {
    rsa.service_name_len = length as uint32
}
