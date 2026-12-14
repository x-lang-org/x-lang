// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/sys/plan9/errors_plan9.go
module plan9

import syscall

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

export let einval = syscall::new_error("bad arg in system call")

export let enotdir = syscall::new_error("not a directory")

export let eisdir = syscall::new_error("file is a directory")

export let enoent = syscall::new_error("file does not exist")

export let eexist = syscall::new_error("file already exists")

export let emfile = syscall::new_error("no free file descriptors")

export let eio = syscall::new_error("i/o error")

export let enametoolong = syscall::new_error("file name too long")

export let eintr = syscall::new_error("interrupted")

export let eperm = syscall::new_error("permission denied")

export let ebusy = syscall::new_error("no free devices")

export let etimedout = syscall::new_error("connection timed out")

export let eplan9 = syscall::new_error("not supported by plan 9")

// The following errors do not correspond to any
// Plan 9 system messages. Invented to support
// what package os and others expect.
export let eacces = syscall::new_error("access permission denied")

export let eafnosupport = syscall::new_error("address family not supported by protocol")
