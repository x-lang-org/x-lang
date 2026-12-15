// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build aix && ppc

// X 0.0.1 — src/cmd/vendor/golang.org/x/sys/unix/syscall_aix_ppc.x
module unix

import unsafe as _

//x:linkname set_timespec cmd/vendor/golang.org/x/sys/unix.setTimespec
function set_timespec(sec: int64, nsec: int64) -> Timespec {
    return Timespec { sec: sec as int32, nsec: nsec as int32 }
}

//x:linkname set_timeval cmd/vendor/golang.org/x/sys/unix.setTimeval
function set_timeval(sec: int64, usec: int64) -> Timeval {
    return Timeval { sec: sec as int32, usec: usec as int32 }
}

export function (mutable iov: &Iovec).set_len(length: integer) {
    iov.len = length as uint32
}

export function (mutable msghdr: &Msghdr).set_controllen(length: integer) {
    msghdr.controllen = length as uint32
}

export function (mutable msghdr: &Msghdr).set_iovlen(length: integer) {
    msghdr.iovlen = length as int32
}

export function (mutable cmsg: &Cmsghdr).set_len(length: integer) {
    cmsg.len = length as uint32
}

//x:linkname fstat cmd/vendor/golang.org/x/sys/unix.Fstat
export function fstat(fd: integer, stat: &Stat_t) -> Error {
    return fstat(fd, stat)
}

//x:linkname fstatat cmd/vendor/golang.org/x/sys/unix.Fstatat
export function fstatat(dirfd: integer, path: string, stat: &Stat_t, flags: integer) -> Error {
    return fstatat(dirfd, path, stat, flags)
}

//x:linkname lstat cmd/vendor/golang.org/x/sys/unix.Lstat
export function lstat(path: string, stat: &Stat_t) -> Error {
    return lstat(path, stat)
}

//x:linkname stat cmd/vendor/golang.org/x/sys/unix.Stat
export function stat(path: string, statptr: &Stat_t) -> Error {
    return stat(path, statptr)
}
