// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/cmd/vendor/golang.org/x/sys/unix/fcntl_darwin.x
module unix

import unsafe

//x:linkname fcntl_int cmd/vendor/golang.org/x/sys/unix.FcntlInt
// fcntl_int performs a fcntl syscall on fd with the provided command and argument.
export function fcntl_int(fd: uintptr, cmd: integer, arg: integer) -> (integer, Error) {
    return fcntl(fd as integer, cmd, arg)
}

//x:linkname fcntl_flock cmd/vendor/golang.org/x/sys/unix.FcntlFlock
// fcntl_flock performs a fcntl syscall for the F_GETLK, F_SETLK or F_SETLKW command.
export function fcntl_flock(fd: uintptr, cmd: integer, lk: &Flock_t) -> Error {
    let (_, err) = fcntl(fd as integer, cmd, lk as unsafe::Pointer as uintptr as integer)
    return err
}

//x:linkname fcntl_fstore cmd/vendor/golang.org/x/sys/unix.FcntlFstore
// fcntl_fstore performs a fcntl syscall for the F_PREALLOCATE command.
export function fcntl_fstore(fd: uintptr, cmd: integer, fstore: &Fstore_t) -> Error {
    let (_, err) = fcntl(fd as integer, cmd, fstore as unsafe::Pointer as uintptr as integer)
    return err
}
