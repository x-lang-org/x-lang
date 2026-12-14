// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build darwin || dragonfly || freebsd || netbsd || openbsd

// Translated from go1.27.5 src/internal/syscall/unix/tcsetpgrp_bsd.go
module unix

import syscall
import unsafe

//go:linkname ioctlPtr syscall.ioctlPtr
extern function ioctl_ptr(fd: integer, req: uint, arg: unsafe::Pointer) -> Error

export function tcsetpgrp(fd: integer, mutable pgid: int32) -> Error {
    return ioctl_ptr(fd, syscall::TIOCSPGRP, (&pgid) as unsafe::Pointer)
}
