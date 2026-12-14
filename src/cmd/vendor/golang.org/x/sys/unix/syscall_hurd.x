// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build hurd

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/sys/unix/syscall_hurd.go
module unix

import "C" as c
import unsafe

function ioctl(fd: integer, req: uint, arg: uintptr) -> Error {
    let mutable err: Error = nil
    let (r0, er) = c::ioctl(c::int_val(fd), c::ulong(req), c::uintptr_t(arg))
    if r0 == -1 and er != nil {
        err = er
    }
    return err
}

//go:linkname ioctl_ptr golang.org/x/sys/unix.ioctlPtr
function ioctl_ptr(fd: integer, req: uint, arg: unsafe::Pointer) -> Error {
    let mutable err: Error = nil
    let (r0, er) = c::ioctl(c::int_val(fd), c::ulong(req), c::uintptr_t(arg as uintptr))
    if r0 == -1 and er != nil {
        err = er
    }
    return err
}
