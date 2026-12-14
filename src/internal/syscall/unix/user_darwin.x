// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/syscall/unix/user_darwin.go
module unix

import internal.abi
import syscall
import unsafe

//go:cgo_import_dynamic libc_getgrouplist getgrouplist "/usr/lib/libSystem.B.dylib"
extern function libc_getgrouplist_trampoline()

export function getgrouplist(name: &byte, gid: uint32, gids: &uint32, n: &int32) -> Error {
    let (_, _, errno) = syscall_syscall6(abi::func_pcabi0(libc_getgrouplist_trampoline), name as unsafe::Pointer as uintptr, gid as uintptr, gids as unsafe::Pointer as uintptr, n as unsafe::Pointer as uintptr, 0, 0)
    if errno != 0 {
        return errno
    }
    return nil
}

export const SC_GETGR_R_SIZE_MAX = 0x46

export const SC_GETPW_R_SIZE_MAX = 0x47

export struct Passwd {
    export name: &byte,
    export passwd: &byte,
    export uid: uint32,
    export gid: uint32,
    export change: int64,
    export class: &byte,
    export gecos: &byte,
    export dir: &byte,
    export shell: &byte,
    export expire: int64,
}

export struct Group {
    export name: &byte,
    export passwd: &byte,
    export gid: uint32,
    export mem: &&byte,
}

//go:cgo_import_dynamic libc_getpwnam_r getpwnam_r  "/usr/lib/libSystem.B.dylib"
extern function libc_getpwnam_r_trampoline()

export function getpwnam(name: &byte, pwd: &Passwd, buf: &byte, size: uintptr, result: &&Passwd) -> syscall::Errno {
    let (errno, _, _) = syscall_syscall6(abi::func_pcabi0(libc_getpwnam_r_trampoline), name as unsafe::Pointer as uintptr, pwd as unsafe::Pointer as uintptr, buf as unsafe::Pointer as uintptr, size, result as unsafe::Pointer as uintptr, 0)
    return errno as syscall::Errno
}

//go:cgo_import_dynamic libc_getpwuid_r getpwuid_r  "/usr/lib/libSystem.B.dylib"
extern function libc_getpwuid_r_trampoline()

export function getpwuid(uid: uint32, pwd: &Passwd, buf: &byte, size: uintptr, result: &&Passwd) -> syscall::Errno {
    let (errno, _, _) = syscall_syscall6(abi::func_pcabi0(libc_getpwuid_r_trampoline), uid as uintptr, pwd as unsafe::Pointer as uintptr, buf as unsafe::Pointer as uintptr, size, result as unsafe::Pointer as uintptr, 0)
    return errno as syscall::Errno
}

//go:cgo_import_dynamic libc_getgrnam_r getgrnam_r  "/usr/lib/libSystem.B.dylib"
extern function libc_getgrnam_r_trampoline()

export function getgrnam(name: &byte, grp: &Group, buf: &byte, size: uintptr, result: &&Group) -> syscall::Errno {
    let (errno, _, _) = syscall_syscall6(abi::func_pcabi0(libc_getgrnam_r_trampoline), name as unsafe::Pointer as uintptr, grp as unsafe::Pointer as uintptr, buf as unsafe::Pointer as uintptr, size, result as unsafe::Pointer as uintptr, 0)
    return errno as syscall::Errno
}

//go:cgo_import_dynamic libc_getgrgid_r getgrgid_r  "/usr/lib/libSystem.B.dylib"
extern function libc_getgrgid_r_trampoline()

export function getgrgid(gid: uint32, grp: &Group, buf: &byte, size: uintptr, result: &&Group) -> syscall::Errno {
    let (errno, _, _) = syscall_syscall6(abi::func_pcabi0(libc_getgrgid_r_trampoline), gid as uintptr, grp as unsafe::Pointer as uintptr, buf as unsafe::Pointer as uintptr, size, result as unsafe::Pointer as uintptr, 0)
    return errno as syscall::Errno
}

//go:cgo_import_dynamic libc_sysconf sysconf "/usr/lib/libSystem.B.dylib"
extern function libc_sysconf_trampoline()

export function sysconf(key: int32) -> int64 {
    let (val, _, errno) = syscall_syscall6_x(abi::func_pcabi0(libc_sysconf_trampoline), key as uintptr, 0, 0, 0, 0, 0)
    if errno != 0 {
        return -1
    }
    return val as int64
}
