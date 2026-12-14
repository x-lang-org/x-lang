// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/runtime/syscall/linux/defs_linux_loong64.go
module linux

export const SYS_CLOSE = 57

export const SYS_EPOLL_CREATE1 = 20

export const SYS_EPOLL_CTL = 21

export const SYS_EPOLL_PWAIT = 22

export const SYS_FCNTL = 25

export const SYS_PRCTL = 167

export const SYS_MPROTECT = 226

export const SYS_EPOLL_PWAIT2 = 441

export const SYS_EVENTFD2 = 19

export const SYS_OPENAT = 56

export const SYS_PREAD64 = 67

export const SYS_READ = 63

export const SYS_UNAME = 160

export const EFD_NONBLOCK = 0x800

export const O_LARGEFILE = 0x0

export struct EpollEvent {
    export events: uint32,
    pad_cgo_0: uint32,
    export data: uint64,
}
