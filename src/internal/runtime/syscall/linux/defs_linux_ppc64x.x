// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build linux && (ppc64 || ppc64le)

// Translated from go1.27.5 src/internal/runtime/syscall/linux/defs_linux_ppc64x.go
module linux

export const SYS_CLOSE = 6

export const SYS_FCNTL = 55

export const SYS_MPROTECT = 125

export const SYS_PRCTL = 171

export const SYS_EPOLL_CTL = 237

export const SYS_EPOLL_PWAIT = 303

export const SYS_EPOLL_CREATE1 = 315

export const SYS_EPOLL_PWAIT2 = 441

export const SYS_EVENTFD2 = 314

export const SYS_OPENAT = 286

export const SYS_PREAD64 = 179

export const SYS_READ = 3

export const SYS_UNAME = 122

export const EFD_NONBLOCK = 0x800

export const O_LARGEFILE = 0x0

export struct EpollEvent {
    export events: uint32,
    pad_cgo_0: uint32,
    export data: uint64,
}
