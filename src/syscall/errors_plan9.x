// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/syscall/errors_plan9.go
module syscall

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

//go:linkname einval syscall.EINVAL
export let einval = new_error("bad arg in system call")

//go:linkname enotdir syscall.ENOTDIR
export let enotdir = new_error("not a directory")

//go:linkname eisdir syscall.EISDIR
export let eisdir = new_error("file is a directory")

//go:linkname enoent syscall.ENOENT
export let enoent = new_error("file does not exist")

//go:linkname eexist syscall.EEXIST
export let eexist = new_error("file already exists")

//go:linkname emfile syscall.EMFILE
export let emfile = new_error("no free file descriptors")

//go:linkname eio syscall.EIO
export let eio = new_error("i/o error")

//go:linkname enametoolong syscall.ENAMETOOLONG
export let enametoolong = new_error("file name too long")

//go:linkname eintr syscall.EINTR
export let eintr = new_error("interrupted")

//go:linkname eperm syscall.EPERM
export let eperm = new_error("permission denied")

//go:linkname ebusy syscall.EBUSY
export let ebusy = new_error("no free devices")

//go:linkname etimedout syscall.ETIMEDOUT
export let etimedout = new_error("connection timed out")

//go:linkname eplan9 syscall.EPLAN9
export let eplan9 = new_error("not supported by plan 9")

//go:linkname eacces syscall.EACCES
// The following errors do not correspond to any
// Plan 9 system messages. Invented to support
// what package os and others expect.
export let eacces = new_error("access permission denied")

//go:linkname eafnosupport syscall.EAFNOSUPPORT
export let eafnosupport = new_error("address family not supported by protocol")

//go:linkname espipe syscall.ESPIPE
export let espipe = new_error("illegal seek")

export const SIGABRT = "abort" as Note

export const SIGALRM = "alarm" as Note

export const SIGHUP = "hangup" as Note

export const SIGINT = "interrupt" as Note

export const SIGKILL = "kill" as Note

export const SIGTERM = "interrupt" as Note
