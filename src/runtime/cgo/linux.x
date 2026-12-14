// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Linux system call wrappers that provide POSIX semantics through the
// corresponding cgo->libc (nptl) wrappers for various system calls.
//go:build linux

// Translated from go1.27.5 src/runtime/cgo/linux.go
module cgo

import unsafe

//go:cgo_import_static _cgo_libc_setegid
//go:linkname cgo_libc_setegid _cgo_libc_setegid
//go:linkname cgo_libc_setegid_inner syscall.cgo_libc_setegid
let mutable cgo_libc_setegid: byte

let cgo_libc_setegid_inner = (&cgo_libc_setegid) as unsafe::Pointer

//go:cgo_import_static _cgo_libc_seteuid
//go:linkname cgo_libc_seteuid _cgo_libc_seteuid
//go:linkname cgo_libc_seteuid_inner syscall.cgo_libc_seteuid
let mutable cgo_libc_seteuid: byte

let cgo_libc_seteuid_inner = (&cgo_libc_seteuid) as unsafe::Pointer

//go:cgo_import_static _cgo_libc_setregid
//go:linkname cgo_libc_setregid _cgo_libc_setregid
//go:linkname cgo_libc_setregid_inner syscall.cgo_libc_setregid
let mutable cgo_libc_setregid: byte

let cgo_libc_setregid_inner = (&cgo_libc_setregid) as unsafe::Pointer

//go:cgo_import_static _cgo_libc_setresgid
//go:linkname cgo_libc_setresgid _cgo_libc_setresgid
//go:linkname cgo_libc_setresgid_inner syscall.cgo_libc_setresgid
let mutable cgo_libc_setresgid: byte

let cgo_libc_setresgid_inner = (&cgo_libc_setresgid) as unsafe::Pointer

//go:cgo_import_static _cgo_libc_setresuid
//go:linkname cgo_libc_setresuid _cgo_libc_setresuid
//go:linkname cgo_libc_setresuid_inner syscall.cgo_libc_setresuid
let mutable cgo_libc_setresuid: byte

let cgo_libc_setresuid_inner = (&cgo_libc_setresuid) as unsafe::Pointer

//go:cgo_import_static _cgo_libc_setreuid
//go:linkname cgo_libc_setreuid _cgo_libc_setreuid
//go:linkname cgo_libc_setreuid_inner syscall.cgo_libc_setreuid
let mutable cgo_libc_setreuid: byte

let cgo_libc_setreuid_inner = (&cgo_libc_setreuid) as unsafe::Pointer

//go:cgo_import_static _cgo_libc_setgroups
//go:linkname cgo_libc_setgroups _cgo_libc_setgroups
//go:linkname cgo_libc_setgroups_inner syscall.cgo_libc_setgroups
let mutable cgo_libc_setgroups: byte

let cgo_libc_setgroups_inner = (&cgo_libc_setgroups) as unsafe::Pointer

//go:cgo_import_static _cgo_libc_setgid
//go:linkname cgo_libc_setgid _cgo_libc_setgid
//go:linkname cgo_libc_setgid_inner syscall.cgo_libc_setgid
let mutable cgo_libc_setgid: byte

let cgo_libc_setgid_inner = (&cgo_libc_setgid) as unsafe::Pointer

//go:cgo_import_static _cgo_libc_setuid
//go:linkname cgo_libc_setuid _cgo_libc_setuid
//go:linkname cgo_libc_setuid_inner syscall.cgo_libc_setuid
let mutable cgo_libc_setuid: byte

let cgo_libc_setuid_inner = (&cgo_libc_setuid) as unsafe::Pointer
