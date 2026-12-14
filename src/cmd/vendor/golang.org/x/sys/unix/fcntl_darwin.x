// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/sys/unix/fcntl_darwin.go
module unix

import unsafe

//go:linkname fcntl_int golang.org/x/sys/unix.FcntlInt
// fcntl_int performs a fcntl syscall on fd with the provided command and argument.
export function fcntl_int(fd: uintptr, cmd: integer, arg: integer) -> (integer, Error) {
    return fcntl(fd as integer, cmd, arg)
}

//go:linkname fcntl_flock golang.org/x/sys/unix.FcntlFlock
// fcntl_flock performs a fcntl syscall for the F_GETLK, F_SETLK or F_SETLKW command.
export function fcntl_flock(fd: uintptr, cmd: integer, lk: &Flock_t) -> Error {
    let (_, err) = fcntl(fd as integer, cmd, lk as unsafe::Pointer as uintptr as integer)
    return err
}

//go:linkname fcntl_fstore golang.org/x/sys/unix.FcntlFstore
// fcntl_fstore performs a fcntl syscall for the F_PREALLOCATE command.
export function fcntl_fstore(fd: uintptr, cmd: integer, fstore: &Fstore_t) -> Error {
    let (_, err) = fcntl(fd as integer, cmd, fstore as unsafe::Pointer as uintptr as integer)
    return err
}
