// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/cmd/vendor/golang.org/x/sys/plan9/errors_plan9.x
module plan9

import syscall as syscall_pkg
import unsafe as _

// Invented values to support what package os expects.
export const O_CREAT = 0x02000

export const O_APPEND = 0x00400

export const O_NOCTTY = 0x00000

export const O_NONBLOCK = 0x00000

export const O_SYNC = 0x00000

export const O_ASYNC = 0x00000

export const S_IFMT = 0x1f000

export const S_IFIFO = 0x1000

export const S_IFCHR = 0x2000

export const S_IFDIR = 0x4000

export const S_IFBLK = 0x6000

export const S_IFREG = 0x8000

export const S_IFLNK = 0xa000

export const S_IFSOCK = 0xc000

//x:linkname einval cmd/vendor/golang.org/x/sys/plan9.EINVAL
export let einval = syscall_pkg::new_error("bad arg in system call")

//x:linkname enotdir cmd/vendor/golang.org/x/sys/plan9.ENOTDIR
export let enotdir = syscall_pkg::new_error("not a directory")

//x:linkname eisdir cmd/vendor/golang.org/x/sys/plan9.EISDIR
export let eisdir = syscall_pkg::new_error("file is a directory")

//x:linkname enoent cmd/vendor/golang.org/x/sys/plan9.ENOENT
export let enoent = syscall_pkg::new_error("file does not exist")

//x:linkname eexist cmd/vendor/golang.org/x/sys/plan9.EEXIST
export let eexist = syscall_pkg::new_error("file already exists")

//x:linkname emfile cmd/vendor/golang.org/x/sys/plan9.EMFILE
export let emfile = syscall_pkg::new_error("no free file descriptors")

//x:linkname eio cmd/vendor/golang.org/x/sys/plan9.EIO
export let eio = syscall_pkg::new_error("i/o error")

//x:linkname enametoolong cmd/vendor/golang.org/x/sys/plan9.ENAMETOOLONG
export let enametoolong = syscall_pkg::new_error("file name too long")

//x:linkname eintr cmd/vendor/golang.org/x/sys/plan9.EINTR
export let eintr = syscall_pkg::new_error("interrupted")

//x:linkname eperm cmd/vendor/golang.org/x/sys/plan9.EPERM
export let eperm = syscall_pkg::new_error("permission denied")

//x:linkname ebusy cmd/vendor/golang.org/x/sys/plan9.EBUSY
export let ebusy = syscall_pkg::new_error("no free devices")

//x:linkname etimedout cmd/vendor/golang.org/x/sys/plan9.ETIMEDOUT
export let etimedout = syscall_pkg::new_error("connection timed out")

//x:linkname eplan9 cmd/vendor/golang.org/x/sys/plan9.EPLAN9
export let eplan9 = syscall_pkg::new_error("not supported by plan 9")

//x:linkname eacces cmd/vendor/golang.org/x/sys/plan9.EACCES
// The following errors do not correspond to any
// Plan 9 system messages. Invented to support
// what package os and others expect.
export let eacces = syscall_pkg::new_error("access permission denied")

//x:linkname eafnosupport cmd/vendor/golang.org/x/sys/plan9.EAFNOSUPPORT
export let eafnosupport = syscall_pkg::new_error("address family not supported by protocol")
