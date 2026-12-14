// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/syscall/syscall_darwin_amd64.go
module syscall

import internal.abi
import unsafe

//go:linkname set_timespec syscall.setTimespec
function set_timespec(sec: int64, nsec: int64) -> Timespec {
    return Timespec { sec: sec, nsec: nsec }
}

//go:linkname set_timeval syscall.setTimeval
function set_timeval(sec: int64, usec: int64) -> Timeval {
    return Timeval { sec: sec, usec: usec as int32 }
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

//go:linkname sendfile_inner syscall.sendfile
function sendfile_inner(outfd: integer, infd: integer, offset: &int64, count: integer) -> (integer, Error) {
    let mutable written: integer = 0
    let mutable err: Error = nil
    let mutable length = count as uint64
    let (_, _, e1) = syscall6_inner(abi::func_pcabi0(libc_sendfile_trampoline), infd as uintptr, outfd as uintptr, (*offset) as uintptr, (&length) as unsafe::Pointer as uintptr, 0, 0)
    written = length as integer
    if e1 != 0 {
        err = e1
    }
    return (written, err)
}

extern function libc_sendfile_trampoline()

export extern function syscall9(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr, a7: uintptr, a8: uintptr, a9: uintptr) -> (uintptr, uintptr, Errno)

//go:cgo_import_dynamic libc_sendfile sendfile "/usr/lib/libSystem.B.dylib"
