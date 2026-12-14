// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/syscall/unix/net_darwin.go
module unix

import internal.abi
import syscall
import unsafe

export const AI_CANONNAME = 0x2

export const AI_ALL = 0x100

export const AI_V4_MAPPED = 0x800

export const AI_MASK = 0x1407

export const EAI_ADDRFAMILY = 1

export const EAI_AGAIN = 2

export const EAI_NODATA = 7

export const EAI_NONAME = 8

export const EAI_SERVICE = 9

export const EAI_SYSTEM = 11

export const EAI_OVERFLOW = 14

export const NI_NAMEREQD = 4

export struct Addrinfo {
    export flags: int32,
    export family: int32,
    export socktype: int32,
    export protocol: int32,
    export addrlen: uint32,
    export canonname: &byte,
    export addr: &syscall::RawSockaddr,
    export next: &Addrinfo,
}

//go:cgo_import_dynamic libc_getaddrinfo getaddrinfo "/usr/lib/libSystem.B.dylib"
extern function libc_getaddrinfo_trampoline()

//go:linkname getaddrinfo internal/syscall/unix.Getaddrinfo
export function getaddrinfo(hostname: &byte, servname: &byte, hints: &Addrinfo, res: &&Addrinfo) -> (integer, Error) {
    let (gerrno, _, errno) = syscall_syscall6(abi::func_pcabi0(libc_getaddrinfo_trampoline), hostname as unsafe::Pointer as uintptr, servname as unsafe::Pointer as uintptr, hints as unsafe::Pointer as uintptr, res as unsafe::Pointer as uintptr, 0, 0)
    let mutable err: Error = nil
    if errno != 0 {
        err = errno
    }
    return (gerrno as integer, err)
}

//go:cgo_import_dynamic libc_freeaddrinfo freeaddrinfo "/usr/lib/libSystem.B.dylib"
extern function libc_freeaddrinfo_trampoline()

//go:linkname freeaddrinfo internal/syscall/unix.Freeaddrinfo
export function freeaddrinfo(ai: &Addrinfo) {
    syscall_syscall6(abi::func_pcabi0(libc_freeaddrinfo_trampoline), ai as unsafe::Pointer as uintptr, 0, 0, 0, 0, 0)
}

//go:cgo_import_dynamic libc_getnameinfo getnameinfo "/usr/lib/libSystem.B.dylib"
extern function libc_getnameinfo_trampoline()

//go:linkname getnameinfo internal/syscall/unix.Getnameinfo
export function getnameinfo(sa: &syscall::RawSockaddr, salen: integer, host: &byte, hostlen: integer, serv: &byte, servlen: integer, flags: integer) -> (integer, Error) {
    let (gerrno, _, errno) = syscall_syscall9(abi::func_pcabi0(libc_getnameinfo_trampoline), sa as unsafe::Pointer as uintptr, salen as uintptr, host as unsafe::Pointer as uintptr, hostlen as uintptr, serv as unsafe::Pointer as uintptr, servlen as uintptr, flags as uintptr, 0, 0)
    let mutable err: Error = nil
    if errno != 0 {
        err = errno
    }
    return (gerrno as integer, err)
}

//go:cgo_import_dynamic libc_gai_strerror gai_strerror "/usr/lib/libSystem.B.dylib"
extern function libc_gai_strerror_trampoline()

//go:linkname gai_strerror internal/syscall/unix.GaiStrerror
export function gai_strerror(ecode: integer) -> string {
    let (r1, _, _) = syscall_syscall(abi::func_pcabi0(libc_gai_strerror_trampoline), ecode as uintptr, 0, 0)
    return go_string(r1 as unsafe::Pointer as &byte)
}

// Implemented in the runtime package.
extern function gostring(_: &byte) -> string

//go:linkname go_string internal/syscall/unix.GoString
export function go_string(p: &byte) -> string {
    return gostring(p)
}

//go:linkname syscall_syscall syscall.syscall
extern function syscall_syscall(fn: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr, syscall::Errno)

//go:linkname syscall_syscall_ptr syscall.syscallPtr
extern function syscall_syscall_ptr(fn: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr, syscall::Errno)

//go:linkname syscall_syscall6 syscall.syscall6
extern function syscall_syscall6(fn: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, syscall::Errno)

//go:linkname syscall_syscall6_x syscall.syscall6X
extern function syscall_syscall6_x(fn: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, syscall::Errno)

//go:linkname syscall_syscall9 syscall.syscall9
extern function syscall_syscall9(fn: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr, a7: uintptr, a8: uintptr, a9: uintptr) -> (uintptr, uintptr, syscall::Errno)

export struct ResState {
    unexported: [uintptr; 69],
}

//go:cgo_import_dynamic libresolv_res_9_ninit res_9_ninit "/usr/lib/libresolv.9.dylib"
extern function libresolv_res_9_ninit_trampoline()

//go:linkname res_ninit internal/syscall/unix.ResNinit
export function res_ninit(state: &ResState) -> Error {
    let (_, _, errno) = syscall_syscall(abi::func_pcabi0(libresolv_res_9_ninit_trampoline), state as unsafe::Pointer as uintptr, 0, 0)
    if errno != 0 {
        return errno
    }
    return nil
}

//go:cgo_import_dynamic libresolv_res_9_nclose res_9_nclose "/usr/lib/libresolv.9.dylib"
extern function libresolv_res_9_nclose_trampoline()

//go:linkname res_nclose internal/syscall/unix.ResNclose
export function res_nclose(state: &ResState) {
    syscall_syscall(abi::func_pcabi0(libresolv_res_9_nclose_trampoline), state as unsafe::Pointer as uintptr, 0, 0)
}

//go:cgo_import_dynamic libresolv_res_9_nsearch res_9_nsearch "/usr/lib/libresolv.9.dylib"
extern function libresolv_res_9_nsearch_trampoline()

//go:linkname res_nsearch internal/syscall/unix.ResNsearch
export function res_nsearch(state: &ResState, dname: &byte, class_val: integer, typ: integer, ans: &byte, anslen: integer) -> (integer, Error) {
    let (r1, _, errno) = syscall_syscall6(abi::func_pcabi0(libresolv_res_9_nsearch_trampoline), state as unsafe::Pointer as uintptr, dname as unsafe::Pointer as uintptr, class_val as uintptr, typ as uintptr, ans as unsafe::Pointer as uintptr, anslen as uintptr)
    if errno != 0 {
        return (0, errno)
    }
    return (r1 as int32 as integer, nil)
}

//go:cgo_ldflag "-lresolv"
