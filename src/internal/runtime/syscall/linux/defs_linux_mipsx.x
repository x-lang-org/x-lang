// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build linux && (mips || mipsle)

// Translated from go1.27.5 src/internal/runtime/syscall/linux/defs_linux_mipsx.go
module linux

export const SYS_CLOSE = 4006

export const SYS_FCNTL = 4055

export const SYS_MPROTECT = 4125

export const SYS_PRCTL = 4192

export const SYS_EPOLL_CTL = 4249

export const SYS_EPOLL_PWAIT = 4313

export const SYS_EPOLL_CREATE1 = 4326

export const SYS_EPOLL_PWAIT2 = 4441

export const SYS_EVENTFD2 = 4325

export const SYS_OPENAT = 4288

export const SYS_PREAD64 = 4200

export const SYS_READ = 4003

export const SYS_UNAME = 4122

export const EFD_NONBLOCK = 0x80

export const O_LARGEFILE = 0x2000

export struct EpollEvent {
    export events: uint32,
    pad_cgo_0: uint32,
    export data: uint64,
}
