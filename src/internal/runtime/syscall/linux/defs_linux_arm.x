// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/runtime/syscall/linux/defs_linux_arm.go
module linux

export const SYS_CLOSE = 6

export const SYS_FCNTL = 55

export const SYS_MPROTECT = 125

export const SYS_PRCTL = 172

export const SYS_EPOLL_CTL = 251

export const SYS_EPOLL_PWAIT = 346

export const SYS_EPOLL_CREATE1 = 357

export const SYS_EPOLL_PWAIT2 = 441

export const SYS_EVENTFD2 = 356

export const SYS_OPENAT = 322

export const SYS_PREAD64 = 180

export const SYS_READ = 3

export const SYS_UNAME = 122

export const EFD_NONBLOCK = 0x800

export const O_LARGEFILE = 0x20000

export struct EpollEvent {
    export events: uint32,
    pad_cgo_0: uint32,
    export data: uint64,
}
