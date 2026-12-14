// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build illumos

// Translated from go1.27.5 src/syscall/syscall_illumos.go
module syscall

import unsafe

// F_DUP2_FD_CLOEXEC has different values on Solaris and Illumos.
export const F_DUP2_FD_CLOEXEC = 0x24

let mutable proc_flock: LibcFunc

//go:linkname flock syscall.Flock
export function flock(fd: integer, how: integer) -> Error {
    let (_, _, errno) = sysvicall6((&proc_flock) as unsafe::Pointer as uintptr, 2, fd as uintptr, how as uintptr, 0, 0, 0, 0)
    if errno != 0 {
        return errno
    }
    return nil
}

//go:cgo_import_dynamic libc_flock flock "libc.so"
//go:linkname proc_flock libc_flock
