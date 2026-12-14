// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/syscall/syscall_linux_amd64.go
module syscall

import unsafe as _

const SYS_SETGROUPS_inner = SYS_SETGROUPS

const SYS_CLONE3 = 435

const SYS_FACCESSAT2 = 439

const SYS_FCHMODAT2 = 452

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

// Accessed via assembly in x/sys/unix.
//go:noescape
//go:linkname gettimeofday_inner syscall.gettimeofday
extern function gettimeofday_inner(tv: &Timeval) -> Errno

//go:linkname gettimeofday syscall.Gettimeofday
export function gettimeofday(tv: &Timeval) -> Error {
    let errno = gettimeofday_inner(tv)
    if errno != 0 {
        return errno
    }
    return nil
}

//go:linkname time syscall.Time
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

//go:linkname set_timespec syscall.setTimespec
function set_timespec(sec: int64, nsec: int64) -> Timespec {
    return Timespec { sec: sec, nsec: nsec }
}

//go:linkname set_timeval syscall.setTimeval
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

export function (mutable cmsg: &Cmsghdr).set_len(length: integer) {
    cmsg.len = length as uint64
}
