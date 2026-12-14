// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build amd64 && linux

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/sys/unix/syscall_linux_amd64.go
module unix

import unsafe as _

//go:linkname lstat golang.org/x/sys/unix.Lstat
export function lstat(path: string, stat: &Stat_t) -> Error {
    return fstatat(AT_FDCWD, path, stat, AT_SYMLINK_NOFOLLOW)
}

//go:linkname select golang.org/x/sys/unix.Select
export function select(nfd: integer, r: &FdSet, w: &FdSet, e: &FdSet, timeout: &Timeval) -> (integer, Error) {
    let mutable ts: &Timespec = nil
    if timeout != nil {
        ts = &Timespec { sec: timeout.sec, nsec: timeout.usec * 1000 }
    }
    return pselect6(nfd, r, w, e, ts, nil)
}

//go:linkname stat golang.org/x/sys/unix.Stat
export function stat(path: string, stat: &Stat_t) -> Error {
    return fstatat(AT_FDCWD, path, stat, 0)
}

//go:linkname gettimeofday golang.org/x/sys/unix.Gettimeofday
export function gettimeofday(tv: &Timeval) -> Error {
    let errno = gettimeofday_inner(tv)
    if errno != 0 {
        return errno
    }
    return nil
}

//go:linkname time golang.org/x/sys/unix.Time
export function time(mutable t: &Time_t) -> (Time_t, Error) {
    let mutable tv = Timeval {}
    let errno = gettimeofday_inner(&tv)
    if errno != 0 {
        return (0, errno)
    }
    if t != nil {
        *t = tv.sec as Time_t
    }
    return (tv.sec as Time_t, nil)
}

//go:linkname set_timespec golang.org/x/sys/unix.setTimespec
function set_timespec(sec: int64, nsec: int64) -> Timespec {
    return Timespec { sec: sec, nsec: nsec }
}

//go:linkname set_timeval golang.org/x/sys/unix.setTimeval
function set_timeval(sec: int64, usec: int64) -> Timeval {
    return Timeval { sec: sec, usec: usec }
}

export function (r: &PtraceRegs).pc() -> uint64 {
    return r.rip
}

export function (mutable r: &PtraceRegs).set_pc(pc: uint64) {
    r.rip = pc
}

export function (mutable iov: &Iovec).set_len(length: integer) {
    iov.len = length as uint64
}

export function (mutable msghdr: &Msghdr).set_controllen(length: integer) {
    msghdr.controllen = length as uint64
}

export function (mutable msghdr: &Msghdr).set_iovlen(length: integer) {
    msghdr.iovlen = length as uint64
}

export function (mutable cmsg: &Cmsghdr).set_len(length: integer) {
    cmsg.len = length as uint64
}

export function (mutable rsa: &RawSockaddrNFCLLCP).set_service_name_len(length: integer) {
    rsa.service_name_len = length as uint64
}

//go:linkname kexec_file_load golang.org/x/sys/unix.KexecFileLoad
export function kexec_file_load(kernel_fd: integer, initrd_fd: integer, cmdline: string, flags: integer) -> Error {
    let mutable cmdline_len = cmdline.length()
    if cmdline_len > 0 {
        cmdline_len += 1
    }
    return kexec_file_load_inner(kernel_fd, initrd_fd, cmdline_len, cmdline, flags)
}
