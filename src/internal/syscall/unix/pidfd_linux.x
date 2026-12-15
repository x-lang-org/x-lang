// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/internal/syscall/unix/pidfd_linux.x
module unix

import syscall
import unsafe as _

//x:linkname pid_fd_send_signal internal/syscall/unix.PidFDSendSignal
export function pid_fd_send_signal(pidfd: uintptr, s: syscall::Signal) -> Error {
    let (_, _, errno) = syscall::syscall(PIDFD_SEND_SIGNAL_TRAP, pidfd, s as uintptr, 0)
    if errno != 0 {
        return errno
    }
    return nil
}

//x:linkname pid_fd_open internal/syscall/unix.PidFDOpen
export function pid_fd_open(pid: integer, flags: integer) -> (uintptr, Error) {
    let (pidfd, _, errno) = syscall::syscall(PIDFD_OPEN_TRAP, pid as uintptr, flags as uintptr, 0)
    if errno != 0 {
        return (~(0 as uintptr), errno)
    }
    return (pidfd as uintptr, nil)
}
