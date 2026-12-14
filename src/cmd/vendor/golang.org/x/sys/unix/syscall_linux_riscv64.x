// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build riscv64 && linux

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/sys/unix/syscall_linux_riscv64.go
module unix

import unsafe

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

//go:linkname lchown golang.org/x/sys/unix.Lchown
export function lchown(path: string, uid: integer, gid: integer) -> Error {
    return fchownat(AT_FDCWD, path, uid, gid, AT_SYMLINK_NOFOLLOW)
}

//go:linkname lstat golang.org/x/sys/unix.Lstat
export function lstat(path: string, stat: &Stat_t) -> Error {
    return fstatat(AT_FDCWD, path, stat, AT_SYMLINK_NOFOLLOW)
}

//go:linkname ustat golang.org/x/sys/unix.Ustat
export function ustat(dev: integer, ubuf: &Ustat_t) -> Error {
    return ENOSYS
}

//go:linkname set_timespec golang.org/x/sys/unix.setTimespec
function set_timespec(sec: int64, nsec: int64) -> Timespec {
    return Timespec { sec: sec, nsec: nsec }
}

//go:linkname set_timeval golang.org/x/sys/unix.setTimeval
function set_timeval(sec: int64, usec: int64) -> Timeval {
    return Timeval { sec: sec, usec: usec }
}

//go:linkname futimesat_inner golang.org/x/sys/unix.futimesat
function futimesat_inner(dirfd: integer, path: string, tv: &[Timeval; 2]) -> Error {
    if tv == nil {
        return utimensat(dirfd, path, nil, 0)
    }
    let mutable ts: [Timespec] = [nsec_to_timespec(timeval_to_nsec(tv[0])), nsec_to_timespec(timeval_to_nsec(tv[1]))]
    return utimensat(dirfd, path, (&ts[0]) as unsafe::Pointer as &[Timespec; 2], 0)
}

//go:linkname time golang.org/x/sys/unix.Time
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

//go:linkname utime golang.org/x/sys/unix.Utime
export function utime(path: string, buf: &Utimbuf) -> Error {
    if buf == nil {
        return utimes(path, nil)
    }
    let tv: [Timeval] = [Timeval { sec: buf.actime }, Timeval { sec: buf.modtime }]
    return utimes(path, tv)
}

//go:linkname utimes_inner golang.org/x/sys/unix.utimes
function utimes_inner(path: string, tv: &[Timeval; 2]) -> Error {
    if tv == nil {
        return utimensat(AT_FDCWD, path, nil, 0)
    }
    let mutable ts: [Timespec] = [nsec_to_timespec(timeval_to_nsec(tv[0])), nsec_to_timespec(timeval_to_nsec(tv[1]))]
    return utimensat(AT_FDCWD, path, (&ts[0]) as unsafe::Pointer as &[Timespec; 2], 0)
}

export function (r: &PtraceRegs).pc_inner() -> uint64 {
    return r.pc
}

export function (mutable r: &PtraceRegs).set_pc(pc: uint64) {
    r.pc = pc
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

//go:linkname pause golang.org/x/sys/unix.Pause
export function pause() -> Error {
    let (_, err) = ppoll_inner(nil, 0, nil, nil)
    return err
}

//go:linkname renameat golang.org/x/sys/unix.Renameat
export function renameat(olddirfd: integer, oldpath: string, newdirfd: integer, newpath: string) -> Error {
    return renameat2(olddirfd, oldpath, newdirfd, newpath, 0)
}

//go:linkname kexec_file_load golang.org/x/sys/unix.KexecFileLoad
export function kexec_file_load(kernel_fd: integer, initrd_fd: integer, cmdline: string, flags: integer) -> Error {
    let mutable cmdline_len = cmdline.length()
    if cmdline_len > 0 {
        cmdline_len += 1
    }
    return kexec_file_load_inner(kernel_fd, initrd_fd, cmdline_len, cmdline, flags)
}

//go:linkname riscvhw_probe golang.org/x/sys/unix.RISCVHWProbe
export function riscvhw_probe(pairs: [RISCVHWProbePairs], set: &CPUSet, flags: uint) -> Error {
    let mutable set_size: uintptr = 0
    if set != nil {
        set_size = unsafe::sizeof(*set) as uintptr
    }
    return riscv_hw_probe(pairs, set_size, set, flags)
}

export const SYS_FSTATAT = SYS_NEWFSTATAT
