// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build linux && ppc

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/sys/unix/syscall_linux_ppc.go
module unix

import syscall
import unsafe

//go:linkname fadvise golang.org/x/sys/unix.Fadvise
export function fadvise(fd: integer, offset: int64, length: int64, advice: integer) -> Error {
    let mutable err: Error = nil
    let (_, _, e1) = syscall6(sys_fadvise64_64, fd as uintptr, advice as uintptr, (offset >> 32) as uintptr, offset as uintptr, (length >> 32) as uintptr, length as uintptr)
    if e1 != 0 {
        err = errno_err(e1)
    }
    return err
}

//go:linkname seek_inner golang.org/x/sys/unix.seek
function seek_inner(fd: integer, offset: int64, whence: integer) -> (int64, syscall::Errno) {
    let mutable newoffset: int64 = 0
    let offset_low = (offset & 0xffffffff) as uint32
    let offset_high = ((offset >> 32) & 0xffffffff) as uint32
    let (_, _, err) = syscall6(sys_llseek, fd as uintptr, offset_high as uintptr, offset_low as uintptr, (&newoffset) as unsafe::Pointer as uintptr, whence as uintptr, 0)
    return (newoffset, err)
}

//go:linkname seek golang.org/x/sys/unix.Seek
export function seek(fd: integer, offset: int64, whence: integer) -> (int64, Error) {
    let mutable newoffset: int64 = 0
    let mutable errno: syscall::Errno = 0
    (newoffset, errno) = seek_inner(fd, offset, whence)
    if errno != 0 {
        return (0, errno)
    }
    return (newoffset, nil)
}

//go:linkname fstatfs golang.org/x/sys/unix.Fstatfs
export function fstatfs(fd: integer, buf: &Statfs_t) -> Error {
    let mutable err: Error = nil
    let (_, _, e) = syscall(sys_fstatfs64, fd as uintptr, unsafe::sizeof(*buf), buf as unsafe::Pointer as uintptr)
    if e != 0 {
        err = e
    }
    return err
}

//go:linkname statfs golang.org/x/sys/unix.Statfs
export function statfs(path: string, buf: &Statfs_t) -> Error {
    let mutable err: Error = nil
    let mutable pathp: any = any::zero()
    (pathp, err) = byte_ptr_from_string(path)
    if err != nil {
        return err
    }
    let (_, _, e) = syscall(sys_statfs64, pathp as unsafe::Pointer as uintptr, unsafe::sizeof(*buf), buf as unsafe::Pointer as uintptr)
    if e != 0 {
        err = e
    }
    return err
}

function mmap(addr: uintptr, length: uintptr, prot: integer, flags: integer, fd: integer, offset: int64) -> (uintptr, Error) {
    let page = (offset / 4096) as uintptr
    if offset != (page as int64) * 4096 {
        return (0, einval)
    }
    return mmap2(addr, length, prot, flags, fd, page)
}

//go:linkname set_timespec golang.org/x/sys/unix.setTimespec
function set_timespec(sec: int64, nsec: int64) -> Timespec {
    return Timespec { sec: sec as int32, nsec: nsec as int32 }
}

//go:linkname set_timeval golang.org/x/sys/unix.setTimeval
function set_timeval(sec: int64, usec: int64) -> Timeval {
    return Timeval { sec: sec as int32, usec: usec as int32 }
}

struct Rlimit32 {
    export cur: uint32,
    export max: uint32,
}

const RLIM_INF32 = ~(0 as uint32)

const RLIM_INF64 = ~(0 as uint64)

//go:linkname getrlimit golang.org/x/sys/unix.Getrlimit
export function getrlimit(resource: integer, mutable rlim: &Rlimit) -> Error {
    let mutable err: Error = nil
    err = prlimit(0, resource, nil, rlim)
    if err != enosys {
        return err
    }
    let mutable rl = Rlimit32 {}
    err = getrlimit(resource, &rl)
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

export function (r: &PtraceRegs).pc() -> uint32 {
    return r.nip
}

export function (mutable r: &PtraceRegs).set_pc(pc: uint32) {
    r.nip = pc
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

//go:linkname sync_file_range golang.org/x/sys/unix.SyncFileRange
export function sync_file_range(fd: integer, off: int64, n: int64, flags: integer) -> Error {
    return sync_file_range2(fd, flags, off, n)
}

//go:linkname kexec_file_load golang.org/x/sys/unix.KexecFileLoad
export function kexec_file_load(kernel_fd: integer, initrd_fd: integer, cmdline: string, flags: integer) -> Error {
    let mutable cmdline_len = cmdline.length()
    if cmdline_len > 0 {
        cmdline_len += 1
    }
    return kexec_file_load(kernel_fd, initrd_fd, cmdline_len, cmdline, flags)
}
