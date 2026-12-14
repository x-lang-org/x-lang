// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build freebsd || dragonfly || netbsd

// Translated from go1.27.5 src/os/executable_sysctl.go
module os

import syscall
import unsafe

//go:linkname executable_inner os.executable
function executable_inner() -> (string, Error) {
    let mutable n = 0 as uintptr
    let (_, _, mutable err) = syscall::syscall6(syscall::SYS_SYSCTL, (&executable_mib[0]) as unsafe::Pointer as uintptr, 4, 0, (&n) as unsafe::Pointer as uintptr, 0, 0)
    if err != 0 {
        return ("", err)
    }
    if n == 0 {
        return ("", nil)
    }
    let mutable buf = ([byte])::with_length(n)
    (_, _, err) = syscall::syscall6(syscall::SYS_SYSCTL, (&executable_mib[0]) as unsafe::Pointer as uintptr, 4, (&buf[0]) as unsafe::Pointer as uintptr, (&n) as unsafe::Pointer as uintptr, 0, 0)
    if err != 0 {
        return ("", err)
    }
    if n == 0 {
        return ("", nil)
    }
    return (buf[..<n - 1] as string, nil)
}
