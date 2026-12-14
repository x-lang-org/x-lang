// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build linux && (ppc64 || ppc64le)

// Translated from go1.27.5 src/syscall/syscall_linux_ppc64x.go
module syscall

import unsafe as _

const SYS_SETGROUPS_inner = SYS_SETGROUPS

const SYS_CLONE3 = 435

const SYS_FACCESSAT2 = 439

const SYS_FCHMODAT2 = 452

//go:linkname set_timespec syscall.setTimespec
function set_timespec(sec: int64, nsec: int64) -> Timespec {
    return Timespec { sec: sec, nsec: nsec }
}

//go:linkname set_timeval syscall.setTimeval
function set_timeval(sec: int64, usec: int64) -> Timeval {
    return Timeval { sec: sec, usec: usec }
}

export function (r: &PtraceRegs).pc() -> uint64 {
    return r.nip
}

export function (mutable r: &PtraceRegs).set_pc(pc: uint64) {
    r.nip = pc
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

//go:linkname sync_file_range syscall.SyncFileRange
export function sync_file_range(fd: integer, off: int64, n: int64, flags: integer) -> Error {
    return sync_file_range2(fd, flags, off, n)
}
