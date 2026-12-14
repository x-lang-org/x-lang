// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/syscall/export_linux_test.go
module syscall

import unsafe

//go:linkname raw_syscall_no_error syscall.RawSyscallNoError
export let raw_syscall_no_error = raw_syscall_no_error_inner

//go:linkname force_clone3 syscall.ForceClone3
export let force_clone3 = &force_clone3_inner

//go:linkname prlimit syscall.Prlimit
export let prlimit = prlimit_inner

export const SYS_GETEUID_inner = SYS_GETEUID_inner_2

//go:linkname tcgetpgrp syscall.Tcgetpgrp
export function tcgetpgrp(fd: integer) -> (int32, Error) {
    let mutable pgid: int32 = 0
    let (_, _, errno) = syscall6(SYS_IOCTL, fd as uintptr, TIOCGPGRP as uintptr, (&pgid) as unsafe::Pointer as uintptr, 0, 0, 0)
    if errno != 0 {
        return (-1, errno)
    }
    return (pgid, nil)
}

//go:linkname tcsetpgrp syscall.Tcsetpgrp
export function tcsetpgrp(fd: integer, mutable pgid: int32) -> Error {
    let (_, _, errno) = syscall6(SYS_IOCTL, fd as uintptr, TIOCSPGRP as uintptr, (&pgid) as unsafe::Pointer as uintptr, 0, 0, 0)
    if errno != 0 {
        return errno
    }
    return nil
}
