// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/runtime/syscall/linux/defs_linux_amd64.go
module linux

export const SYS_CLOSE = 3

export const SYS_MPROTECT = 10

export const SYS_FCNTL = 72

export const SYS_PRCTL = 157

export const SYS_EPOLL_CTL = 233

export const SYS_EPOLL_PWAIT = 281

export const SYS_EPOLL_CREATE1 = 291

export const SYS_EPOLL_PWAIT2 = 441

export const SYS_EVENTFD2 = 290

export const SYS_OPENAT = 257

export const SYS_PREAD64 = 17

export const SYS_READ = 0

export const SYS_UNAME = 63

export const EFD_NONBLOCK = 0x800

export const O_LARGEFILE = 0x0

export struct EpollEvent {
    export events: uint32,
    export data: [byte; 8],
}
