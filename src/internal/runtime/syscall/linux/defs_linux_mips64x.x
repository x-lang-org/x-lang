// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build linux && (mips64 || mips64le)

// Translated from go1.27.5 src/internal/runtime/syscall/linux/defs_linux_mips64x.go
module linux

export const SYS_CLOSE = 5003

export const SYS_MPROTECT = 5010

export const SYS_FCNTL = 5070

export const SYS_PRCTL = 5153

export const SYS_EPOLL_CTL = 5208

export const SYS_EPOLL_PWAIT = 5272

export const SYS_EPOLL_CREATE1 = 5285

export const SYS_EPOLL_PWAIT2 = 5441

export const SYS_EVENTFD2 = 5284

export const SYS_OPENAT = 5247

export const SYS_PREAD64 = 5016

export const SYS_READ = 5000

export const SYS_UNAME = 5061

export const EFD_NONBLOCK = 0x80

export const O_LARGEFILE = 0x0

export struct EpollEvent {
    export events: uint32,
    pad_cgo_0: uint32,
    export data: uint64,
}
