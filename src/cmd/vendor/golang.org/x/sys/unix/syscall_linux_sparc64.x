// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build sparc64 && linux

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/sys/unix/syscall_linux_sparc64.go
module unix

export function ioperm(from: integer, num: integer, on: integer) -> Error {
    return enosys
}

export function iopl(level: integer) -> Error {
    return enosys
}

export function time(mutable t: &Time_t) -> (Time_t, Error) {
    let mutable err: Error = nil
    let mutable tv: Timeval = any::zero()
    err = gettimeofday(&tv)
    if err != nil {
        return (0, err)
    }
    if t != nil {
        *t = time_t(tv.sec)
    }
    return (time_t(tv.sec), nil)
}

function set_timespec(sec: int64, nsec: int64) -> Timespec {
    return Timespec { sec, nsec }
}

function set_timeval(sec: int64, usec: int64) -> Timeval {
    return Timeval { sec, usec as int32 }
}

export function (r: &PtraceRegs).pc() -> uint64 {
    return r.tpc
}

export function (mutable r: &PtraceRegs).set_pc(pc: uint64) {
    r.tpc = pc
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
