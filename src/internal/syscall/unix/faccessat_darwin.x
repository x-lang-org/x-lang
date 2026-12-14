// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/syscall/unix/faccessat_darwin.go
module unix

import internal.abi
import syscall
import unsafe

extern function libc_faccessat_trampoline()

function faccessat(dirfd: integer, path: string, mode: uint32, flags: integer) -> Error {
    let (p, err) = syscall::byte_ptr_from_string(path)
    if err != nil {
        return err
    }
    let (_, _, errno) = syscall_syscall6(abi::func_pcabi0(libc_faccessat_trampoline), dirfd as uintptr, p as unsafe::Pointer as uintptr, mode as uintptr, flags as uintptr, 0, 0)
    if errno != 0 {
        return errno
    }
    return nil
}

//go:cgo_import_dynamic libc_faccessat faccessat "/usr/lib/libSystem.B.dylib"
