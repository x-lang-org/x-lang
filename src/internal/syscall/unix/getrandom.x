// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build dragonfly || freebsd || linux

// X 0.0.1 — src/internal/syscall/unix/getrandom.x
module unix

import sync.atomic
import syscall
import unsafe

//x:linkname vgetrandom runtime.vgetrandom
//x:noescape
extern function vgetrandom(p: [byte], flags: uint32) -> (integer, boolean)

//x:linkname getrandom_unsupported internal/syscall/unix.getrandomUnsupported
let mutable getrandom_unsupported: atomic::Bool

// GetRandomFlag is a flag supported by the getrandom system call.
export type GetRandomFlag = uintptr

//x:linkname get_random internal/syscall/unix.GetRandom
// get_random calls the getrandom system call.
export function get_random(p: [byte], flags: GetRandomFlag) -> (integer, Error) {
    let (ret, supported) = vgetrandom(p, flags as uint32)
    if supported {
        if ret < 0 {
            return (0, (-ret) as syscall::Errno)
        }
        return (ret, nil)
    }
    if getrandom_unsupported.load() {
        return (0, syscall::ENOSYS)
    }
    let (r1, _, errno) = syscall::syscall(GETRANDOM_TRAP, unsafe::slice_data(p) as unsafe::Pointer as uintptr, p.length() as uintptr, flags as uintptr)
    if errno != 0 {
        if errno == syscall::ENOSYS {
            getrandom_unsupported.store(true)
        }
        return (0, errno)
    }
    return (r1 as integer, nil)
}
