// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Linux system call wrappers that provide POSIX semantics through the
// corresponding cx->libc (nptl) wrappers for various system calls.
//x:build linux

// X 0.0.3 — src/runtime/cx/linux.x
module cx

import unsafe

//x:cx_import_static _cx_libc_setegid
//x:linkname cx_libc_setegid _cx_libc_setegid
//x:linkname cx_libc_setegid_inner syscall.cx_libc_setegid
let mutable cx_libc_setegid: byte

let cx_libc_setegid_inner = (&cx_libc_setegid) as unsafe::Pointer

//x:cx_import_static _cx_libc_seteuid
//x:linkname cx_libc_seteuid _cx_libc_seteuid
//x:linkname cx_libc_seteuid_inner syscall.cx_libc_seteuid
let mutable cx_libc_seteuid: byte

let cx_libc_seteuid_inner = (&cx_libc_seteuid) as unsafe::Pointer

//x:cx_import_static _cx_libc_setregid
//x:linkname cx_libc_setregid _cx_libc_setregid
//x:linkname cx_libc_setregid_inner syscall.cx_libc_setregid
let mutable cx_libc_setregid: byte

let cx_libc_setregid_inner = (&cx_libc_setregid) as unsafe::Pointer

//x:cx_import_static _cx_libc_setresgid
//x:linkname cx_libc_setresgid _cx_libc_setresgid
//x:linkname cx_libc_setresgid_inner syscall.cx_libc_setresgid
let mutable cx_libc_setresgid: byte

let cx_libc_setresgid_inner = (&cx_libc_setresgid) as unsafe::Pointer

//x:cx_import_static _cx_libc_setresuid
//x:linkname cx_libc_setresuid _cx_libc_setresuid
//x:linkname cx_libc_setresuid_inner syscall.cx_libc_setresuid
let mutable cx_libc_setresuid: byte

let cx_libc_setresuid_inner = (&cx_libc_setresuid) as unsafe::Pointer

//x:cx_import_static _cx_libc_setreuid
//x:linkname cx_libc_setreuid _cx_libc_setreuid
//x:linkname cx_libc_setreuid_inner syscall.cx_libc_setreuid
let mutable cx_libc_setreuid: byte

let cx_libc_setreuid_inner = (&cx_libc_setreuid) as unsafe::Pointer

//x:cx_import_static _cx_libc_setgroups
//x:linkname cx_libc_setgroups _cx_libc_setgroups
//x:linkname cx_libc_setgroups_inner syscall.cx_libc_setgroups
let mutable cx_libc_setgroups: byte

let cx_libc_setgroups_inner = (&cx_libc_setgroups) as unsafe::Pointer

//x:cx_import_static _cx_libc_setgid
//x:linkname cx_libc_setgid _cx_libc_setgid
//x:linkname cx_libc_setgid_inner syscall.cx_libc_setgid
let mutable cx_libc_setgid: byte

let cx_libc_setgid_inner = (&cx_libc_setgid) as unsafe::Pointer

//x:cx_import_static _cx_libc_setuid
//x:linkname cx_libc_setuid _cx_libc_setuid
//x:linkname cx_libc_setuid_inner syscall.cx_libc_setuid
let mutable cx_libc_setuid: byte

let cx_libc_setuid_inner = (&cx_libc_setuid) as unsafe::Pointer
