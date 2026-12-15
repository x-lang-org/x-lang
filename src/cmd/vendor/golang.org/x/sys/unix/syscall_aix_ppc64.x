// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build aix && ppc64

// X 0.0.1 — src/cmd/vendor/golang.org/x/sys/unix/syscall_aix_ppc64.x
module unix

import unsafe as _

//x:linkname set_timespec cmd/vendor/golang.org/x/sys/unix.setTimespec
function set_timespec(sec: int64, nsec: int64) -> Timespec {
    return Timespec { sec: sec, nsec: nsec }
}

//x:linkname set_timeval cmd/vendor/golang.org/x/sys/unix.setTimeval
function set_timeval(sec: int64, usec: int64) -> Timeval {
    return Timeval { sec: sec as int64, usec: usec as int32 }
}

export function (mutable iov: &Iovec).set_len(length: integer) {
    iov.len = length as uint64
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

//x:linkname fix_stat_tim_fields cmd/vendor/golang.org/x/sys/unix.fixStatTimFields
// In order to only have Timespec structure, type of Stat_t's fields
// Atim, Mtim and Ctim is changed from StTimespec to Timespec during
// ztypes generation.
// On ppc64, Timespec.Nsec is an int64 while StTimespec.Nsec is an
// int32, so the fields' value must be modified.
function fix_stat_tim_fields(mutable stat: &Stat_t) {
    stat.atim.nsec >>= 32
    stat.mtim.nsec >>= 32
    stat.ctim.nsec >>= 32
}

//x:linkname fstat cmd/vendor/golang.org/x/sys/unix.Fstat
export function fstat(fd: integer, stat: &Stat_t) -> Error {
    let err = fstat_inner(fd, stat)
    if err != nil {
        return err
    }
    fix_stat_tim_fields(stat)
    return nil
}

//x:linkname fstatat cmd/vendor/golang.org/x/sys/unix.Fstatat
export function fstatat(dirfd: integer, path: string, stat: &Stat_t, flags: integer) -> Error {
    let err = fstatat_inner(dirfd, path, stat, flags)
    if err != nil {
        return err
    }
    fix_stat_tim_fields(stat)
    return nil
}

//x:linkname lstat cmd/vendor/golang.org/x/sys/unix.Lstat
export function lstat(path: string, stat: &Stat_t) -> Error {
    let err = lstat_inner(path, stat)
    if err != nil {
        return err
    }
    fix_stat_tim_fields(stat)
    return nil
}

//x:linkname stat cmd/vendor/golang.org/x/sys/unix.Stat
export function stat(path: string, statptr: &Stat_t) -> Error {
    let err = stat_inner(path, statptr)
    if err != nil {
        return err
    }
    fix_stat_tim_fields(statptr)
    return nil
}
