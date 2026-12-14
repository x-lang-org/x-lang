// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build darwin || dragonfly || freebsd || netbsd || openbsd

// Translated from go1.27.5 src/syscall/export_bsd_test.go
module syscall

import unsafe

//go:linkname tcgetpgrp syscall.Tcgetpgrp
export function tcgetpgrp(fd: integer) -> (int32, Error) {
    let mutable pgid: int32 = 0
    {
        let err = ioctl_ptr(fd, TIOCGPGRP, (&pgid) as unsafe::Pointer)
        if err != nil {
            return (-1, err)
        }
    }
    return (pgid, nil)
}

//go:linkname tcsetpgrp syscall.Tcsetpgrp
export function tcsetpgrp(fd: integer, mutable pgid: int32) -> Error {
    return ioctl_ptr(fd, TIOCSPGRP, (&pgid) as unsafe::Pointer)
}
