// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build aix && ppc

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/sys/unix/syscall_aix_ppc.go
module unix

function set_timespec(sec: int64, nsec: int64) -> Timespec {
    return Timespec { sec as int32, nsec as int32 }
}

function set_timeval(sec: int64, usec: int64) -> Timeval {
    return Timeval { sec as int32, usec as int32 }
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

export function fstat(fd: integer, stat: &Stat_t) -> Error {
    return fstat(fd, stat)
}

export function fstatat(dirfd: integer, path: string, stat: &Stat_t, flags: integer) -> Error {
    return fstatat(dirfd, path, stat, flags)
}

export function lstat(path: string, stat: &Stat_t) -> Error {
    return lstat(path, stat)
}

export function stat(path: string, statptr: &Stat_t) -> Error {
    return stat(path, statptr)
}
