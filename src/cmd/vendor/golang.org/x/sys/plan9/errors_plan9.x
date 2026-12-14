// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/sys/plan9/errors_plan9.go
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

//go:linkname einval golang.org/x/sys/plan9.EINVAL
export let einval = syscall_pkg::new_error("bad arg in system call")

//go:linkname enotdir golang.org/x/sys/plan9.ENOTDIR
export let enotdir = syscall_pkg::new_error("not a directory")

//go:linkname eisdir golang.org/x/sys/plan9.EISDIR
export let eisdir = syscall_pkg::new_error("file is a directory")

//go:linkname enoent golang.org/x/sys/plan9.ENOENT
export let enoent = syscall_pkg::new_error("file does not exist")

//go:linkname eexist golang.org/x/sys/plan9.EEXIST
export let eexist = syscall_pkg::new_error("file already exists")

//go:linkname emfile golang.org/x/sys/plan9.EMFILE
export let emfile = syscall_pkg::new_error("no free file descriptors")

//go:linkname eio golang.org/x/sys/plan9.EIO
export let eio = syscall_pkg::new_error("i/o error")

//go:linkname enametoolong golang.org/x/sys/plan9.ENAMETOOLONG
export let enametoolong = syscall_pkg::new_error("file name too long")

//go:linkname eintr golang.org/x/sys/plan9.EINTR
export let eintr = syscall_pkg::new_error("interrupted")

//go:linkname eperm golang.org/x/sys/plan9.EPERM
export let eperm = syscall_pkg::new_error("permission denied")

//go:linkname ebusy golang.org/x/sys/plan9.EBUSY
export let ebusy = syscall_pkg::new_error("no free devices")

//go:linkname etimedout golang.org/x/sys/plan9.ETIMEDOUT
export let etimedout = syscall_pkg::new_error("connection timed out")

//go:linkname eplan9 golang.org/x/sys/plan9.EPLAN9
export let eplan9 = syscall_pkg::new_error("not supported by plan 9")

//go:linkname eacces golang.org/x/sys/plan9.EACCES
// The following errors do not correspond to any
// Plan 9 system messages. Invented to support
// what package os and others expect.
export let eacces = syscall_pkg::new_error("access permission denied")

//go:linkname eafnosupport golang.org/x/sys/plan9.EAFNOSUPPORT
export let eafnosupport = syscall_pkg::new_error("address family not supported by protocol")
