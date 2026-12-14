// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/syscall/unix/kernel_version_solaris.go
module unix

import runtime
import sync
import syscall
import unsafe

let mutable proc_uname: uintptr

// Utsname represents the fields of a struct utsname defined in <sys/utsname.h>.
struct Utsname {
    export sysname: [byte; 257],
    export nodename: [byte; 257],
    export release: [byte; 257],
    export version: [byte; 257],
    export machine: [byte; 257],
}

//go:linkname kernel_version internal/syscall/unix.KernelVersion
// kernel_version returns major and minor kernel version numbers
// parsed from the syscall.Uname's Version field, or (0, 0) if the
// version can't be obtained or parsed.
export function kernel_version() -> (integer, integer) {
    let mutable major: integer = 0
    let mutable minor: integer = 0
    let mutable un = Utsname {}
    let (_, _, errno) = raw_syscall6((&proc_uname) as unsafe::Pointer as uintptr, 1, (&un) as unsafe::Pointer as uintptr, 0, 0, 0, 0, 0)
    if errno != 0 {
        return (0, 0)
    }
    let mutable ver = un.version[..]
    if runtime::GOOS == "illumos" {
        ver = un.release[..]
    }
    let parse_next = function() -> integer {
        let mutable n: integer = 0
        for (i, c) in ver {
            if c == '.' {
                ver = ver[i + 1..]
                return n
            }
            if '0' <= c and c <= '9' {
                n = n * 10 + ((c - '0') as integer)
            }
        }
        ver = nil
        return n
    }
    major = parse_next()
    minor = parse_next()
    return (major, minor)
}

//go:linkname support_sock_nonblock_cloexec internal/syscall/unix.SupportSockNonblockCloexec
// support_sock_nonblock_cloexec tests if SOCK_NONBLOCK and SOCK_CLOEXEC are supported
// for socket() system call, returns true if affirmative.
export let support_sock_nonblock_cloexec = sync::once_value(function() -> boolean {
    let (s, err) = syscall::socket(syscall::AF_INET, syscall::SOCK_STREAM | syscall::SOCK_NONBLOCK | syscall::SOCK_CLOEXEC, 0)
    if err == nil {
        syscall::close(s)
        return true
    }
    if err != syscall::EPROTONOSUPPORT and err != syscall::EINVAL {
        if runtime::GOOS == "illumos" {
            return kernel_version_ge(5, 11)
        }
        return kernel_version_ge(11, 4)
    }
    return false
})

//go:linkname support_accept4 internal/syscall/unix.SupportAccept4
// support_accept4 tests whether accept4 system call is available.
export let support_accept4 = sync::once_value(function() -> boolean {
    loop {
        let (_, _, err) = syscall::accept4(0, syscall::SOCK_NONBLOCK | syscall::SOCK_CLOEXEC)
        if err == syscall::EINTR {
            continue
        }
        return err != syscall::ENOSYS
    }
})

//go:linkname support_tcp_keep_alive_idle_intvl_cnt internal/syscall/unix.SupportTCPKeepAliveIdleIntvlCNT
// support_tcp_keep_alive_idle_intvl_cnt determines whether the TCP_KEEPIDLE, TCP_KEEPINTVL and TCP_KEEPCNT
// are available by checking the kernel version for Solaris 11.4.
export let support_tcp_keep_alive_idle_intvl_cnt = sync::once_value(function() -> boolean {
    return kernel_version_ge(11, 4)
})

//go:linkname proc_uname libc_uname
