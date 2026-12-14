// Copyright 2009,2010,2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// OpenBSD system calls.
// This file is compiled as ordinary Go code,
// but it is also input to mksyscall,
// which parses the //sys lines and generates system call stubs.
// Note that sometimes we use a lowercase //sys name and wrap
// it in our own nicer implementation, either here or in
// syscall_bsd.go or syscall_unix.go.

// Translated from go1.27.5 src/syscall/syscall_openbsd.go
module syscall

import internal.abi
import unsafe

//go:linkname dup_trampoline syscall.dupTrampoline
let dup_trampoline = abi::func_pcabi0(libc_dup3_trampoline)

function init() {
    execve_libc = execve
}

//go:linkname syscall_internal syscall.syscallInternal
function syscall_internal(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr, Errno) {
    if trap == SYS_IOCTL {
        return syscall_x(abi::func_pcabi0(libc_ioctl_trampoline), a1, a2, a3)
    }
    return (0, 0, ENOSYS)
}

//go:linkname syscall6_internal syscall.syscall6Internal
function syscall6_internal(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, Errno) {
    if trap == SYS_SYSCTL {
        return syscall6_x(abi::func_pcabi0(libc_sysctl_trampoline), a1, a2, a3, a4, a5, a6)
    }
    return (0, 0, ENOSYS)
}

//go:linkname raw_syscall_internal syscall.rawSyscallInternal
function raw_syscall_internal(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr, Errno) {
    return (0, 0, ENOSYS)
}

//go:linkname raw_syscall6_internal syscall.rawSyscall6Internal
function raw_syscall6_internal(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, Errno) {
    return (0, 0, ENOSYS)
}

//go:linkname syscall9_internal syscall.syscall9Internal
function syscall9_internal(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr, a7: uintptr, a8: uintptr, a9: uintptr) -> (uintptr, uintptr, Errno) {
    return (0, 0, ENOSYS)
}

//go:linkname syscall_inner syscall.syscall
// Implemented in the runtime package (runtime/sys_openbsd.go)
extern function syscall_inner(fn: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr, Errno)

//go:linkname syscall_x syscall.syscallX
extern function syscall_x(fn: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr, Errno)

//go:linkname syscall6_inner syscall.syscall6
extern function syscall6_inner(fn: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, Errno)

//go:linkname syscall6_x syscall.syscall6X
extern function syscall6_x(fn: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, Errno)

extern function syscall10(fn: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr, a7: uintptr, a8: uintptr, a9: uintptr, a10: uintptr) -> (uintptr, uintptr, Errno)

//go:linkname syscall10_x syscall.syscall10X
extern function syscall10_x(fn: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr, a7: uintptr, a8: uintptr, a9: uintptr, a10: uintptr) -> (uintptr, uintptr, Errno)

//go:linkname raw_syscall_inner syscall.rawSyscall
extern function raw_syscall_inner(fn: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr, Errno)

//go:linkname raw_syscall6_inner syscall.rawSyscall6
extern function raw_syscall6_inner(fn: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, Errno)

//go:linkname raw_syscall6_x syscall.rawSyscall6X
extern function raw_syscall6_x(fn: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, Errno)

//go:linkname raw_syscall10_x syscall.rawSyscall10X
extern function raw_syscall10_x(fn: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr, a7: uintptr, a8: uintptr, a9: uintptr, a10: uintptr) -> (uintptr, uintptr, Errno)

//go:linkname syscall9_inner syscall.syscall9
function syscall9_inner(fn: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr, a7: uintptr, a8: uintptr, a9: uintptr) -> (uintptr, uintptr, Errno) {
    return syscall10(fn, a1, a2, a3, a4, a5, a6, a7, a8, a9, 0)
}

//go:linkname syscall9_x syscall.syscall9X
function syscall9_x(fn: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr, a7: uintptr, a8: uintptr, a9: uintptr) -> (uintptr, uintptr, Errno) {
    return syscall10_x(fn, a1, a2, a3, a4, a5, a6, a7, a8, a9, 0)
}

export extern function syscall(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr, Errno)

export extern function syscall6(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, Errno)

export extern function syscall9(num: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr, a7: uintptr, a8: uintptr, a9: uintptr) -> (uintptr, uintptr, Errno)

export extern function raw_syscall(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr, Errno)

export extern function raw_syscall6(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, Errno)

export struct SockaddrDatalink {
    export len: uint8,
    export family: uint8,
    export index: uint16,
    export type: uint8,
    export nlen: uint8,
    export alen: uint8,
    export slen: uint8,
    export data: [int8; 24],
    raw: RawSockaddrDatalink,
}

function nametomib(name: string) -> ([C_int], Error) {
    let mutable left = 0
    let mutable right = sysctl_mib.length() - 1
    loop {
        let idx = (((left + right) as uint) >> 1) as integer
        when {
            name == sysctl_mib[idx].ctlname => {
                return (sysctl_mib[idx].ctloid, nil)
            }
            name > sysctl_mib[idx].ctlname => {
                left = idx + 1
            }
            _ => {
                right = idx - 1
            }
        }
        if left > right {
            break
        }
    }
    return (nil, EINVAL)
}

//go:linkname dirent_ino syscall.direntIno
function dirent_ino(buf: [byte]) -> (uint64, boolean) {
    return read_int(buf, unsafe::offsetof(Dirent {}.fileno), unsafe::sizeof(Dirent {}.fileno))
}

//go:linkname dirent_reclen syscall.direntReclen
function dirent_reclen(buf: [byte]) -> (uint64, boolean) {
    return read_int(buf, unsafe::offsetof(Dirent {}.reclen), unsafe::sizeof(Dirent {}.reclen))
}

//go:linkname dirent_namlen syscall.direntNamlen
function dirent_namlen(buf: [byte]) -> (uint64, boolean) {
    return read_int(buf, unsafe::offsetof(Dirent {}.namlen), unsafe::sizeof(Dirent {}.namlen))
}

//go:linkname pipe syscall.Pipe
export function pipe(p: [integer]) -> Error {
    return pipe2(p, 0)
}

//go:linkname pipe2 syscall.Pipe2
export function pipe2(mutable p: [integer], flags: integer) -> Error {
    if p.length() != 2 {
        return EINVAL
    }
    let mutable pp: [C_int; 2] = ([C_int; 2])::zero()
    let err = pipe2_inner(&pp, flags)
    if err == nil {
        p[0] = pp[0] as integer
        p[1] = pp[1] as integer
    }
    return err
}

//go:linkname accept4 syscall.Accept4
export function accept4(fd: integer, flags: integer) -> (integer, Sockaddr, Error) {
    let mutable nfd: integer = 0
    let mutable sa: Sockaddr = nil
    let mutable err: Error = nil
    let mutable rsa = RawSockaddrAny {}
    let mutable len: Socklen = SIZEOF_SOCKADDR_ANY
    (nfd, err) = accept4_inner(fd, &rsa, &len, flags)
    if err != nil {
        return (nfd, sa, err)
    }
    if len > SIZEOF_SOCKADDR_ANY {
        panic("RawSockaddrAny too small")
    }
    (sa, err) = any_to_sockaddr(&rsa)
    if err != nil {
        close(nfd)
        nfd = 0
    }
    return (nfd, sa, err)
}

//go:linkname getdirentries syscall.Getdirentries
export function getdirentries(fd: integer, buf: [byte], basep: &uintptr) -> (integer, Error) {
    return getdents(fd, buf)
}

//go:linkname sendfile_inner syscall.sendfile
// TODO, see golang.org/issue/5847
function sendfile_inner(outfd: integer, infd: integer, offset: &int64, count: integer) -> (integer, Error) {
    return (-1, ENOSYS)
}

//go:linkname getfsstat syscall.Getfsstat
export function getfsstat(mutable buf: [Statfs_t], flags: integer) -> (integer, Error) {
    let mutable bufptr: &Statfs_t = nil
    let mutable bufsize: uintptr = 0
    if buf.length() > 0 {
        bufptr = &buf[0]
        bufsize = unsafe::sizeof(Statfs_t {}) * (buf.length() as uintptr)
    }
    return getfsstat_inner(bufptr, bufsize, flags)
}
