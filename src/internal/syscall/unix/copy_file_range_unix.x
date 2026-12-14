// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build freebsd || linux

// X 0.0.1 — src/internal/syscall/unix/copy_file_range_unix.x
module unix

import syscall
import unsafe

//x:linkname copy_file_range internal/syscall/unix.CopyFileRange
export function copy_file_range(rfd: integer, roff: &int64, wfd: integer, woff: &int64, len: integer, flags: integer) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    let (r1, _, errno) = syscall::syscall6(COPY_FILE_RANGE_TRAP, rfd as uintptr, roff as unsafe::Pointer as uintptr, wfd as uintptr, woff as unsafe::Pointer as uintptr, len as uintptr, flags as uintptr)
    n = r1 as integer
    if errno != 0 {
        err = errno
    }
    return (n, err)
}
