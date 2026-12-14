// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/internal/syscall/unix/arandom_netbsd.x
module unix

import syscall
import unsafe

const CTL_KERN = 1

const KERN_ARND = 81

//x:linkname arandom internal/syscall/unix.Arandom
export function arandom(mutable p: [byte]) -> Error {
    let mutable mib = ([uint32; 2]) { CTL_KERN, KERN_ARND }
    let mutable n = p.length() as uintptr
    let (_, _, errno) = syscall::syscall6(syscall::SYS_SYSCTL, (&mib[0]) as unsafe::Pointer as uintptr, mib.length() as uintptr, (&p[0]) as unsafe::Pointer as uintptr, (&n) as unsafe::Pointer as uintptr, nil as unsafe::Pointer as uintptr, 0)
    if errno != 0 {
        return errno as syscall::Errno
    }
    if n != p.length() as uintptr {
        return syscall::EINVAL
    }
    return nil
}
