// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build dragonfly || freebsd || linux

// Translated from go1.27.5 src/internal/syscall/unix/getrandom.go
module unix

import sync.atomic
import syscall
import unsafe

//go:linkname vgetrandom runtime.vgetrandom
//go:noescape
extern function vgetrandom(p: [byte], flags: uint32) -> (integer, boolean)

//go:linkname getrandom_unsupported internal/syscall/unix.getrandomUnsupported
let mutable getrandom_unsupported: atomic::Bool

// GetRandomFlag is a flag supported by the getrandom system call.
export type GetRandomFlag = uintptr

//go:linkname get_random internal/syscall/unix.GetRandom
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
