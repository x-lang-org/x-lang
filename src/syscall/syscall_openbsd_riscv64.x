// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/syscall/syscall_openbsd_riscv64.go
module syscall

import unsafe as _

//go:linkname set_timespec syscall.setTimespec
function set_timespec(sec: int64, nsec: int64) -> Timespec {
    return Timespec { sec: sec, nsec: nsec }
}

//go:linkname set_timeval syscall.setTimeval
function set_timeval(sec: int64, usec: int64) -> Timeval {
    return Timeval { sec: sec, usec: usec }
}

//go:linkname set_kevent syscall.SetKevent
export function set_kevent(mutable k: &Kevent_t, fd: integer, mode: integer, flags: integer) {
    k.ident = fd as uint64
    k.filter = mode as int16
    k.flags = flags as uint16
}

export function (mutable iov: &Iovec).set_len(length: integer) {
    iov.len = length as uint64
}

export function (mutable msghdr: &Msghdr).set_controllen(length: integer) {
    msghdr.controllen = length as uint32
}

export function (mutable cmsg: &Cmsghdr).set_len(length: integer) {
    cmsg.len = length as uint32
}

// RTM_LOCK only exists in OpenBSD 6.3 and earlier.
export const RTM_LOCK = 0x8

// SYS_SYSCTL_inner only exists in OpenBSD 5.8 and earlier, when it was
// was renamed to SYS_SYSCTL.
export const SYS_SYSCTL_inner = SYS_SYSCTL
