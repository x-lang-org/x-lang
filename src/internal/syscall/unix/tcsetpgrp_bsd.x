// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build darwin || dragonfly || freebsd || netbsd || openbsd

// X 0.0.3 — src/internal/syscall/unix/tcsetpgrp_bsd.x
module unix

import syscall
import unsafe

//x:linkname ioctl_ptr syscall.ioctlPtr
extern function ioctl_ptr(fd: integer, req: uint, arg: unsafe::Pointer) -> Error

//x:linkname tcsetpgrp internal/syscall/unix.Tcsetpgrp
export function tcsetpgrp(fd: integer, mutable pgid: int32) -> Error {
    return ioctl_ptr(fd, syscall::TIOCSPGRP, (&pgid) as unsafe::Pointer)
}
