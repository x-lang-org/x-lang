// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build unix

// X 0.0.2 — src/internal/syscall/unix/eaccess.x
module unix

import runtime
import syscall
import unsafe as _

//x:linkname eaccess internal/syscall/unix.Eaccess
export function eaccess(path: string, mode: uint32) -> Error {
    if runtime::GOOS == "android" {
        return syscall::ENOSYS
    }
    return faccessat(AT_FDCWD, path, mode, AT_EACCESS)
}
