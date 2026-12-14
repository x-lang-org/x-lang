// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/syscall/unix/getrandom_solaris.go
module unix

import sync.atomic
import syscall
import unsafe

let mutable proc_getrandom: uintptr

//go:linkname getrandom_unsupported internal/syscall/unix.getrandomUnsupported
let mutable getrandom_unsupported: atomic::Bool

// GetRandomFlag is a flag supported by the getrandom system call.
export type GetRandomFlag = uintptr

// GRND_NONBLOCK means return EAGAIN rather than blocking.
export const GRND_NONBLOCK: GetRandomFlag = 0x0001

// GRND_RANDOM means use the /dev/random pool instead of /dev/urandom.
export const GRND_RANDOM: GetRandomFlag = 0x0002

//go:linkname get_random internal/syscall/unix.GetRandom
// get_random calls the getrandom system call.
export function get_random(mutable p: [byte], flags: GetRandomFlag) -> (integer, Error) {
    if p.length() == 0 {
        return (0, nil)
    }
    if getrandom_unsupported.load() {
        return (0, syscall::ENOSYS)
    }
    let (r1, _, errno) = syscall6((&proc_getrandom) as unsafe::Pointer as uintptr, 3, (&p[0]) as unsafe::Pointer as uintptr, p.length() as uintptr, flags as uintptr, 0, 0, 0)
    if errno != 0 {
        if errno == syscall::ENOSYS {
            getrandom_unsupported.store(true)
        }
        return (0, errno)
    }
    return (r1 as integer, nil)
}

//go:cgo_import_dynamic libc_getrandom getrandom "libc.so"
//go:linkname proc_getrandom libc_getrandom
