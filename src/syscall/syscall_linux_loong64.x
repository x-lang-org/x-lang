// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/syscall/syscall_linux_loong64.go
module syscall

import unsafe

const SYS_SETGROUPS_inner = SYS_SETGROUPS

const SYS_CLONE3 = 435

const SYS_FACCESSAT2_inner = 439

const SYS_FCHMODAT2 = 452

// makedev makes C dev_t from major and minor numbers the glibc way:
// 0xMMMM_MMMM 0xmmmm_mmmm -> 0xMMMM_Mmmm_mmmM_MMmm
function makedev(major: uint32, minor: uint32) -> uint64 {
    let major_h = (major >> 12) as uint64
    let major_l = (major & 0xfff) as uint64
    let minor_h = (minor >> 8) as uint64
    let minor_l = (minor & 0xff) as uint64
    return (major_h << 44) | (minor_h << 20) | (major_l << 8) | minor_l
}

//go:linkname timespec_from_statx_timestamp syscall.timespecFromStatxTimestamp
function timespec_from_statx_timestamp(x: StatxTimestamp) -> Timespec {
    return Timespec { sec: x.sec, nsec: x.nsec as int64 }
}

//go:linkname fstatat_inner syscall.fstatat
function fstatat_inner(dirfd: integer, path: string, mutable stat: &Stat_t, flags: integer) -> Error {
    let mutable err: Error = nil
    let mutable r = Statx_t {}
    {
        err = statx(dirfd, path, AT_NO_AUTOMOUNT | flags, STATX_BASIC_STATS, &r)
        if err != nil {
            return err
        }
    }
    stat.dev = makedev(r.dev_major, r.dev_minor)
    stat.ino = r.ino
    stat.mode = r.mode as uint32
    stat.nlink = r.nlink
    stat.uid = r.uid
    stat.gid = r.gid
    stat.rdev = makedev(r.rdev_major, r.rdev_minor)
    stat.size = r.size as int64
    stat.blksize = r.blksize as int32
    stat.blocks = r.blocks as int64
    stat.atim = timespec_from_statx_timestamp(r.atime)
    stat.mtim = timespec_from_statx_timestamp(r.mtime)
    stat.ctim = timespec_from_statx_timestamp(r.ctime)
    return nil
}

//go:linkname fstatat syscall.Fstatat
export function fstatat(fd: integer, path: string, stat: &Stat_t, flags: integer) -> Error {
    return fstatat_inner(fd, path, stat, flags)
}

//go:linkname fstat syscall.Fstat
export function fstat(fd: integer, stat: &Stat_t) -> Error {
    return fstatat_inner(fd, "", stat, AT_EMPTY_PATH)
}

//go:linkname stat syscall.Stat
export function stat(path: string, stat: &Stat_t) -> Error {
    return fstatat_inner(AT_FDCWD, path, stat, 0)
}

//go:linkname lchown syscall.Lchown
export function lchown(path: string, uid: integer, gid: integer) -> Error {
    return fchownat(AT_FDCWD, path, uid, gid, AT_SYMLINK_NOFOLLOW)
}

//go:linkname lstat syscall.Lstat
export function lstat(path: string, stat: &Stat_t) -> Error {
    return fstatat_inner(AT_FDCWD, path, stat, AT_SYMLINK_NOFOLLOW)
}

struct Sigset_t {
    export x_val: [uint64; 16],
}

//go:linkname select syscall.Select
export function select(nfd: integer, r: &FdSet, w: &FdSet, e: &FdSet, timeout: &Timeval) -> (integer, Error) {
    let mutable ts: &Timespec = nil
    if timeout != nil {
        ts = &Timespec { sec: timeout.sec, nsec: timeout.usec * 1000 }
    }
    return pselect(nfd, r, w, e, ts, nil)
}

//go:linkname set_timespec syscall.setTimespec
function set_timespec(sec: int64, nsec: int64) -> Timespec {
    return Timespec { sec: sec, nsec: nsec }
}

//go:linkname set_timeval syscall.setTimeval
function set_timeval(sec: int64, usec: int64) -> Timeval {
    return Timeval { sec: sec, usec: usec }
}

//go:linkname futimesat_inner syscall.futimesat
function futimesat_inner(dirfd: integer, path: string, tv: &[Timeval; 2]) -> Error {
    if tv == nil {
        return utimensat(dirfd, path, nil, 0)
    }
    let mutable ts: [Timespec] = [nsec_to_timespec(timeval_to_nsec(tv[0])), nsec_to_timespec(timeval_to_nsec(tv[1]))]
    return utimensat(dirfd, path, (&ts[0]) as unsafe::Pointer as &[Timespec; 2], 0)
}

//go:linkname time syscall.Time
export function time(mutable t: &Time_t) -> (Time_t, Error) {
    let mutable tv = Timeval {}
    let err = gettimeofday(&tv)
    if err != nil {
        return (0, err)
    }
    if t != nil {
        *t = tv.sec as Time_t
    }
    return (tv.sec as Time_t, nil)
}

//go:linkname utime syscall.Utime
export function utime(path: string, buf: &Utimbuf) -> Error {
    if buf == nil {
        return utimes(path, nil)
    }
    let tv: [Timeval] = [Timeval { sec: buf.actime }, Timeval { sec: buf.modtime }]
    return utimes(path, tv)
}

//go:linkname utimes_inner syscall.utimes
function utimes_inner(path: string, tv: &[Timeval; 2]) -> Error {
    if tv == nil {
        return utimensat(AT_FDCWD, path, nil, 0)
    }
    let mutable ts: [Timespec] = [nsec_to_timespec(timeval_to_nsec(tv[0])), nsec_to_timespec(timeval_to_nsec(tv[1]))]
    return utimensat(AT_FDCWD, path, (&ts[0]) as unsafe::Pointer as &[Timespec; 2], 0)
}

export function (r: &PtraceRegs).get_era() -> uint64 {
    return r.era
}

export function (mutable r: &PtraceRegs).set_era(era: uint64) {
    r.era = era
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

//go:linkname inotify_init syscall.InotifyInit
export function inotify_init() -> (integer, Error) {
    return inotify_init1(0)
}

//go:linkname pause syscall.Pause
export function pause() -> Error {
    let (_, err) = ppoll(nil, 0, nil, nil)
    return err
}
