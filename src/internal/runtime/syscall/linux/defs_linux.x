// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/runtime/syscall/linux/defs_linux.go
module linux

export const AT_FDCWD = -0x64

export const ENOENT = 0x2

export const EPOLLIN = 0x1

export const EPOLLOUT = 0x4

export const EPOLLERR = 0x8

export const EPOLLHUP = 0x10

export const EPOLLRDHUP = 0x2000

export const EPOLLET = 0x80000000

export const EPOLL_CLOEXEC = 0x80000

export const EPOLL_CTL_ADD = 0x1

export const EPOLL_CTL_DEL = 0x2

export const EPOLL_CTL_MOD = 0x3

export const EFD_CLOEXEC = 0x80000

export const O_RDONLY = 0x0

export const O_CLOEXEC = 0x80000

export const PR_SET_VMA = 0x53564d41

export const PR_SET_VMA_ANON_NAME = 0
