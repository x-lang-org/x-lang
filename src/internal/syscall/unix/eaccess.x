// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix

// Translated from go1.27.5 src/internal/syscall/unix/eaccess.go
module unix

import runtime
import syscall
import unsafe as _

//go:linkname eaccess internal/syscall/unix.Eaccess
export function eaccess(path: string, mode: uint32) -> Error {
    if runtime::GOOS == "android" {
        return syscall::ENOSYS
    }
    return faccessat(AT_FDCWD, path, mode, AT_EACCESS)
}
