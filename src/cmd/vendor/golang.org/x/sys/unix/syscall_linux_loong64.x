// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build loong64 && linux

// X 0.0.1 — src/cmd/vendor/golang.org/x/sys/unix/syscall_linux_loong64.x
module unix

import unsafe

//x:linkname select cmd/vendor/golang.org/x/sys/unix.Select
export function select(nfd: integer, r: &FdSet, w: &FdSet, e: &FdSet, timeout: &Timeval) -> (integer, Error) {
    let mutable ts: &Timespec = nil
    if timeout != nil {
        ts = &Timespec { sec: timeout.sec, nsec: timeout.usec * 1000 }
    }
    return pselect6(nfd, r, w, e, ts, nil)
}

//x:linkname timespec_from_statx_timestamp cmd/vendor/golang.org/x/sys/unix.timespecFromStatxTimestamp
function timespec_from_statx_timestamp(x: StatxTimestamp) -> Timespec {
    return Timespec { sec: x.sec, nsec: x.nsec as int64 }
}

//x:linkname fstatat cmd/vendor/golang.org/x/sys/unix.Fstatat
export function fstatat(fd: integer, path: string, mutable stat: &Stat_t, flags: integer) -> Error {
    let mutable r = Statx_t {}
    {
        let err = statx(fd, path, AT_NO_AUTOMOUNT | flags, STATX_BASIC_STATS, &r)
        if err != nil {
            return err
        }
    }
    stat.dev = mkdev(r.dev_major, r.dev_minor)
    stat.ino = r.ino
    stat.mode = r.mode as uint32
    stat.nlink = r.nlink
    stat.uid = r.uid
    stat.gid = r.gid
    stat.rdev = mkdev(r.rdev_major, r.rdev_minor)
    stat.size = r.size as int64
    stat.blksize = r.blksize as int32
    stat.blocks = r.blocks as int64
    stat.atim = timespec_from_statx_timestamp(r.atime)
    stat.mtim = timespec_from_statx_timestamp(r.mtime)
    stat.ctim = timespec_from_statx_timestamp(r.ctime)
    return nil
}

//x:linkname fstat cmd/vendor/golang.org/x/sys/unix.Fstat
export function fstat(fd: integer, stat: &Stat_t) -> Error {
    return fstatat(fd, "", stat, AT_EMPTY_PATH)
}

//x:linkname stat cmd/vendor/golang.org/x/sys/unix.Stat
export function stat(path: string, stat: &Stat_t) -> Error {
    return fstatat(AT_FDCWD, path, stat, 0)
}

//x:linkname lchown cmd/vendor/golang.org/x/sys/unix.Lchown
export function lchown(path: string, uid: integer, gid: integer) -> Error {
    return fchownat(AT_FDCWD, path, uid, gid, AT_SYMLINK_NOFOLLOW)
}

//x:linkname lstat cmd/vendor/golang.org/x/sys/unix.Lstat
export function lstat(path: string, stat: &Stat_t) -> Error {
    return fstatat(AT_FDCWD, path, stat, AT_SYMLINK_NOFOLLOW)
}

//x:linkname ustat cmd/vendor/golang.org/x/sys/unix.Ustat
export function ustat(dev: integer, ubuf: &Ustat_t) -> Error {
    return ENOSYS
}

//x:linkname set_timespec cmd/vendor/golang.org/x/sys/unix.setTimespec
function set_timespec(sec: int64, nsec: int64) -> Timespec {
    return Timespec { sec: sec, nsec: nsec }
}

//x:linkname set_timeval cmd/vendor/golang.org/x/sys/unix.setTimeval
function set_timeval(sec: int64, usec: int64) -> Timeval {
    return Timeval { sec: sec, usec: usec }
}

//x:linkname getrlimit cmd/vendor/golang.org/x/sys/unix.Getrlimit
export function getrlimit(resource: integer, rlim: &Rlimit) -> Error {
    let mutable err: Error = nil
    err = prlimit(0, resource, nil, rlim)
    return err
}

//x:linkname futimesat_inner cmd/vendor/golang.org/x/sys/unix.futimesat
function futimesat_inner(dirfd: integer, path: string, tv: &[Timeval; 2]) -> Error {
    if tv == nil {
        return utimensat(dirfd, path, nil, 0)
    }
    let mutable ts: [Timespec] = [nsec_to_timespec(timeval_to_nsec(tv[0])), nsec_to_timespec(timeval_to_nsec(tv[1]))]
    return utimensat(dirfd, path, (&ts[0]) as unsafe::Pointer as &[Timespec; 2], 0)
}

//x:linkname time cmd/vendor/golang.org/x/sys/unix.Time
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

//x:linkname utime cmd/vendor/golang.org/x/sys/unix.Utime
export function utime(path: string, buf: &Utimbuf) -> Error {
    if buf == nil {
        return utimes(path, nil)
    }
    let tv: [Timeval] = [Timeval { sec: buf.actime }, Timeval { sec: buf.modtime }]
    return utimes(path, tv)
}

//x:linkname utimes_inner cmd/vendor/golang.org/x/sys/unix.utimes
function utimes_inner(path: string, tv: &[Timeval; 2]) -> Error {
    if tv == nil {
        return utimensat(AT_FDCWD, path, nil, 0)
    }
    let mutable ts: [Timespec] = [nsec_to_timespec(timeval_to_nsec(tv[0])), nsec_to_timespec(timeval_to_nsec(tv[1]))]
    return utimensat(AT_FDCWD, path, (&ts[0]) as unsafe::Pointer as &[Timespec; 2], 0)
}

export function (r: &PtraceRegs).pc() -> uint64 {
    return r.era
}

export function (mutable r: &PtraceRegs).set_pc(era: uint64) {
    r.era = era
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

//x:linkname pause cmd/vendor/golang.org/x/sys/unix.Pause
export function pause() -> Error {
    let (_, err) = ppoll_inner(nil, 0, nil, nil)
    return err
}

//x:linkname renameat cmd/vendor/golang.org/x/sys/unix.Renameat
export function renameat(olddirfd: integer, oldpath: string, newdirfd: integer, newpath: string) -> Error {
    return renameat2(olddirfd, oldpath, newdirfd, newpath, 0)
}

//x:linkname kexec_file_load cmd/vendor/golang.org/x/sys/unix.KexecFileLoad
export function kexec_file_load(kernel_fd: integer, initrd_fd: integer, cmdline: string, flags: integer) -> Error {
    let mutable cmdline_len = cmdline.length()
    if cmdline_len > 0 {
        cmdline_len += 1
    }
    return kexec_file_load_inner(kernel_fd, initrd_fd, cmdline_len, cmdline, flags)
}

export const SYS_FSTATAT = SYS_NEWFSTATAT
