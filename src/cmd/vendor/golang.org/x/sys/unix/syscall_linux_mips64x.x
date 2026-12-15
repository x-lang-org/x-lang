// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build linux && (mips64 || mips64le)

// X 0.0.1 — src/cmd/vendor/golang.org/x/sys/unix/syscall_linux_mips64x.x
module unix

import unsafe as _

//x:linkname select cmd/vendor/golang.org/x/sys/unix.Select
export function select(nfd: integer, r: &FdSet, w: &FdSet, e: &FdSet, timeout: &Timeval) -> (integer, Error) {
    let mutable ts: &Timespec = nil
    if timeout != nil {
        ts = &Timespec { sec: timeout.sec, nsec: timeout.usec * 1000 }
    }
    return pselect6(nfd, r, w, e, ts, nil)
}

//x:linkname time cmd/vendor/golang.org/x/sys/unix.Time
export function time(mutable t: &Time_t) -> (Time_t, Error) {
    let mutable err: Error = nil
    let mutable tv = Timeval {}
    err = gettimeofday(&tv)
    if err != nil {
        return (0, err)
    }
    if t != nil {
        *t = tv.sec as Time_t
    }
    return (tv.sec as Time_t, nil)
}

//x:linkname set_timespec cmd/vendor/golang.org/x/sys/unix.setTimespec
function set_timespec(sec: int64, nsec: int64) -> Timespec {
    return Timespec { sec: sec, nsec: nsec }
}

//x:linkname set_timeval cmd/vendor/golang.org/x/sys/unix.setTimeval
function set_timeval(sec: int64, usec: int64) -> Timeval {
    return Timeval { sec: sec, usec: usec }
}

//x:linkname ioperm cmd/vendor/golang.org/x/sys/unix.Ioperm
export function ioperm(from: integer, num: integer, on: integer) -> Error {
    return ENOSYS
}

//x:linkname iopl cmd/vendor/golang.org/x/sys/unix.Iopl
export function iopl(level: integer) -> Error {
    return ENOSYS
}

struct Stat_t_inner {
    export dev: uint32,
    export pad0: [int32; 3],
    export ino: uint64,
    export mode: uint32,
    export nlink: uint32,
    export uid: uint32,
    export gid: uint32,
    export rdev: uint32,
    export pad1: [uint32; 3],
    export size: int64,
    export atime: uint32,
    export atime_nsec: uint32,
    export mtime: uint32,
    export mtime_nsec: uint32,
    export ctime: uint32,
    export ctime_nsec: uint32,
    export blksize: uint32,
    export pad2: uint32,
    export blocks: int64,
}

//x:linkname fstat cmd/vendor/golang.org/x/sys/unix.Fstat
export function fstat(fd: integer, s: &Stat_t) -> Error {
    let mutable err: Error = nil
    let st = &Stat_t_inner {}
    err = fstat_inner(fd, st)
    fill_stat_t(s, st)
    return err
}

//x:linkname fstatat cmd/vendor/golang.org/x/sys/unix.Fstatat
export function fstatat(dirfd: integer, path: string, s: &Stat_t, flags: integer) -> Error {
    let mutable err: Error = nil
    let st = &Stat_t_inner {}
    err = fstatat_inner(dirfd, path, st, flags)
    fill_stat_t(s, st)
    return err
}

//x:linkname lstat cmd/vendor/golang.org/x/sys/unix.Lstat
export function lstat(path: string, s: &Stat_t) -> Error {
    let mutable err: Error = nil
    let st = &Stat_t_inner {}
    err = lstat_inner(path, st)
    fill_stat_t(s, st)
    return err
}

//x:linkname stat cmd/vendor/golang.org/x/sys/unix.Stat
export function stat(path: string, s: &Stat_t) -> Error {
    let mutable err: Error = nil
    let st = &Stat_t_inner {}
    err = stat_inner(path, st)
    fill_stat_t(s, st)
    return err
}

//x:linkname fill_stat_t cmd/vendor/golang.org/x/sys/unix.fillStat_t
function fill_stat_t(mutable s: &Stat_t, st: &Stat_t_inner) {
    s.dev = st.dev
    s.ino = st.ino
    s.mode = st.mode
    s.nlink = st.nlink
    s.uid = st.uid
    s.gid = st.gid
    s.rdev = st.rdev
    s.size = st.size
    s.atim = Timespec { sec: st.atime as int64, nsec: st.atime_nsec as int64 }
    s.mtim = Timespec { sec: st.mtime as int64, nsec: st.mtime_nsec as int64 }
    s.ctim = Timespec { sec: st.ctime as int64, nsec: st.ctime_nsec as int64 }
    s.blksize = st.blksize
    s.blocks = st.blocks
}

export function (r: &PtraceRegs).pc() -> uint64 {
    return r.epc
}

export function (mutable r: &PtraceRegs).set_pc(pc: uint64) {
    r.epc = pc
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
