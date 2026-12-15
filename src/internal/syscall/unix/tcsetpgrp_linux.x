// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/internal/syscall/unix/tcsetpgrp_linux.x
module unix

import syscall
import unsafe

//x:linkname tcsetpgrp internal/syscall/unix.Tcsetpgrp
export function tcsetpgrp(fd: integer, mutable pgid: int32) -> Error {
    let (_, _, errno) = syscall::syscall6(syscall::SYS_IOCTL, fd as uintptr, syscall::TIOCSPGRP as uintptr, (&pgid) as unsafe::Pointer as uintptr, 0, 0, 0)
    if errno != 0 {
        return errno
    }
    return nil
}
