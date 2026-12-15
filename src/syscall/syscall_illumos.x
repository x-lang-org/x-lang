// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build illumos

// X 0.0.2 — src/syscall/syscall_illumos.x
module syscall

import unsafe

// F_DUP2_FD_CLOEXEC has different values on Solaris and Illumos.
export const F_DUP2_FD_CLOEXEC = 0x24

let mutable proc_flock: LibcFunc

//x:linkname flock syscall.Flock
export function flock(fd: integer, how: integer) -> Error {
    let (_, _, errno) = sysvicall6((&proc_flock) as unsafe::Pointer as uintptr, 2, fd as uintptr, how as uintptr, 0, 0, 0, 0)
    if errno != 0 {
        return errno
    }
    return nil
}

//x:cgo_import_dynamic libc_flock flock "libc.so"
//x:linkname proc_flock libc_flock
