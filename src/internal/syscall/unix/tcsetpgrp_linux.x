// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/syscall/unix/tcsetpgrp_linux.go
module unix

import syscall
import unsafe

//go:linkname tcsetpgrp internal/syscall/unix.Tcsetpgrp
export function tcsetpgrp(fd: integer, mutable pgid: int32) -> Error {
    let (_, _, errno) = syscall::syscall6(syscall::SYS_IOCTL, fd as uintptr, syscall::TIOCSPGRP as uintptr, (&pgid) as unsafe::Pointer as uintptr, 0, 0, 0)
    if errno != 0 {
        return errno
    }
    return nil
}
