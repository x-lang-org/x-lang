// Copyright 2009,2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// NetBSD system calls.
// This file is compiled as ordinary Go code,
// but it is also input to mksyscall,
// which parses the //sys lines and generates system call stubs.
// Note that sometimes we use a lowercase //sys name and wrap
// it in our own nicer implementation, either here or in
// syscall_bsd.go or syscall_unix.go.

// Translated from go1.27.5 src/syscall/syscall_netbsd.go
module syscall

import unsafe

export extern function syscall(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr, Errno)

export extern function syscall6(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, Errno)

export extern function syscall9(num: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr, a7: uintptr, a8: uintptr, a9: uintptr) -> (uintptr, uintptr, Errno)

export extern function raw_syscall(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr, Errno)

export extern function raw_syscall6(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, Errno)

const SYS_DUP3_inner = SYS_DUP3

const F_DUP2_FD_CLOEXEC = 0

export struct SockaddrDatalink {
    export len: uint8,
    export family: uint8,
    export index: uint16,
    export type: uint8,
    export nlen: uint8,
    export alen: uint8,
    export slen: uint8,
    export data: [int8; 12],
    raw: RawSockaddrDatalink,
}

//go:linkname sysctl_nodes syscall.sysctlNodes
function sysctl_nodes(mutable mib: [C_int]) -> ([Sysctlnode], Error) {
    let mutable nodes: [Sysctlnode] = nil
    let mutable err: Error = nil
    let mutable olen: uintptr = 0
    mib = mib.appending(CTL_QUERY)
    let mutable qnode = Sysctlnode { flags: SYSCTL_VERS_1 }
    let qp = (&qnode) as unsafe::Pointer as &byte
    let sz = unsafe::sizeof(qnode)
    {
        err = sysctl_inner(mib, nil, &olen, qp, sz)
        if err != nil {
            return (nil, err)
        }
    }
    nodes = ([Sysctlnode])::with_length(olen / sz)
    let np = (&nodes[0]) as unsafe::Pointer as &byte
    {
        err = sysctl_inner(mib, np, &olen, qp, sz)
        if err != nil {
            return (nil, err)
        }
    }
    return (nodes, nil)
}

function nametomib(name: string) -> ([C_int], Error) {
    let mutable mib: [C_int] = nil
    let mutable parts: [string] = nil
    let mutable last = 0
    {
        let mutable i = 0
        while i < name.length() {
            if name[i] == '.' {
                parts = parts.appending(name[last..<i])
                last = i + 1
            }
            i += 1
        }
    }
    parts = parts.appending(name[last..])
    for (partno, part) in parts {
        let (nodes, err) = sysctl_nodes(mib)
        if err != nil {
            return (nil, err)
        }
        for node in nodes {
            let mutable n = ([byte])::with_length(0)
            for i in 0..<node.name.length() {
                if node.name[i] != 0 {
                    n = n.appending(node.name[i] as byte)
                }
            }
            if n as string == part {
                mib = mib.appending(node.num as C_int)
                break
            }
        }
        if mib.length() != partno + 1 {
            return (nil, EINVAL)
        }
    }
    return (mib, nil)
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
    (nfd, err) = paccept(fd, &rsa, &len, nil, flags)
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
