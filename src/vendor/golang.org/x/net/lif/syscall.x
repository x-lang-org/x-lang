// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build solaris

// X 0.0.2 — src/vendor/golang.org/x/net/lif/syscall.x
module lif

import syscall
import unsafe

let mutable proc_ioctl: uintptr

extern function sysvicall6(trap: uintptr, nargs: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, syscall::Errno)

function ioctl(s: uintptr, ioc: uintptr, arg: unsafe::Pointer) -> Error {
    let (_, _, errno) = sysvicall6((&proc_ioctl) as unsafe::Pointer as uintptr, 3, s, ioc, arg as uintptr, 0, 0, 0)
    if errno != 0 {
        return errno as Error
    }
    return nil
}

//x:cgo_import_dynamic libc_ioctl ioctl "libc.so"
//x:linkname proc_ioctl libc_ioctl
