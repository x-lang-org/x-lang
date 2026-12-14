// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build solaris

// Translated from go1.27.5 src/vendor/golang.org/x/net/lif/syscall.go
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

//go:cgo_import_dynamic libc_ioctl ioctl "libc.so"
//go:linkname proc_ioctl libc_ioctl
