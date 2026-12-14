// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package linux provides the syscall primitives required for the runtime.

// Translated from go1.27.5 src/internal/runtime/syscall/linux/syscall_linux.go
module linux

import internal.goarch
import unsafe

// syscall6 calls system call number 'num' with arguments a1-6.
export extern function syscall6(num: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, uintptr)

export function epoll_create1(flags: int32) -> (int32, uintptr) {
    let (r1, _, e) = syscall6(SYS_EPOLL_CREATE1, flags as uintptr, 0, 0, 0, 0, 0)
    return (r1 as int32, e)
}

let mutable zero: uintptr = 0

export function epoll_wait(epfd: int32, mutable events: [EpollEvent], maxev: int32, waitms: int32) -> (int32, uintptr) {
    let mutable ev: unsafe::Pointer = nil
    if events.length() > 0 {
        ev = (&events[0]) as unsafe::Pointer
    } else {
        ev = (&zero) as unsafe::Pointer
    }
    let (r1, _, e) = syscall6(SYS_EPOLL_PWAIT, epfd as uintptr, ev as uintptr, maxev as uintptr, waitms as uintptr, 0, 0)
    return (r1 as int32, e)
}

export function epoll_ctl(epfd: int32, op: int32, fd: int32, event: &EpollEvent) -> uintptr {
    let (_, _, e) = syscall6(SYS_EPOLL_CTL, epfd as uintptr, op as uintptr, fd as uintptr, event as unsafe::Pointer as uintptr, 0, 0)
    return e
}

export function eventfd(initval: int32, flags: int32) -> (int32, uintptr) {
    let (r1, _, e) = syscall6(SYS_EVENTFD2, initval as uintptr, flags as uintptr, 0, 0, 0, 0)
    return (r1 as int32, e)
}

export function open(path: &byte, mode: integer, perm: uint32) -> (integer, uintptr) {
    let dfd = AT_FDCWD
    let (r1, _, e) = syscall6(SYS_OPENAT, dfd as uintptr, path as unsafe::Pointer as uintptr, (mode | O_LARGEFILE) as uintptr, perm as uintptr, 0, 0)
    return (r1 as integer, e)
}

export function close(fd: integer) -> uintptr {
    let (_, _, e) = syscall6(SYS_CLOSE, fd as uintptr, 0, 0, 0, 0, 0)
    return e
}

export function read(fd: integer, mutable p: [byte]) -> (integer, uintptr) {
    let mutable p0: unsafe::Pointer = nil
    if p.length() > 0 {
        p0 = (&p[0]) as unsafe::Pointer
    } else {
        p0 = (&zero) as unsafe::Pointer
    }
    let (r1, _, e) = syscall6(SYS_READ, fd as uintptr, p0 as uintptr, p.length() as uintptr, 0, 0, 0)
    return (r1 as integer, e)
}

export function pread(fd: integer, mutable p: [byte], offset: int64) -> (integer, uintptr) {
    let mutable p0: unsafe::Pointer = nil
    if p.length() > 0 {
        p0 = (&p[0]) as unsafe::Pointer
    } else {
        p0 = (&zero) as unsafe::Pointer
    }
    let mutable r1: uintptr = 0
    let mutable e: uintptr = 0
    when goarch::GOARCH is {
        "386" => {
            (r1, _, e) = syscall6(SYS_PREAD64, fd as uintptr, p0 as uintptr, p.length() as uintptr, offset as uintptr, (offset >> 32) as uintptr, 0)
        }
        "arm" | "mipsle" => {
            (r1, _, e) = syscall6(SYS_PREAD64, fd as uintptr, p0 as uintptr, p.length() as uintptr, 0, offset as uintptr, (offset >> 32) as uintptr)
        }
        "mips" => {
            (r1, _, e) = syscall6(SYS_PREAD64, fd as uintptr, p0 as uintptr, p.length() as uintptr, 0, (offset >> 32) as uintptr, offset as uintptr)
        }
        _ => {
            (r1, _, e) = syscall6(SYS_PREAD64, fd as uintptr, p0 as uintptr, p.length() as uintptr, offset as uintptr, 0, 0)
        }
    }
    return (r1 as integer, e)
}

export struct Utsname {
    export sysname: [byte; 65],
    export nodename: [byte; 65],
    export release: [byte; 65],
    export version: [byte; 65],
    export machine: [byte; 65],
    export domainname: [byte; 65],
}

export function uname(buf: &Utsname) -> uintptr {
    let (_, _, e) = syscall6(SYS_UNAME, buf as unsafe::Pointer as uintptr, 0, 0, 0, 0, 0)
    return e
}
