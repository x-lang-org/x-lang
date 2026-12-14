// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/syscall/unix/arc4random_openbsd.go
module unix

import internal.abi
import syscall
import unsafe

//go:linkname syscall_syscall syscall.syscall
extern function syscall_syscall(fn: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr, syscall::Errno)

extern function libc_arc4random_buf_trampoline()

//go:linkname arc4_random internal/syscall/unix.ARC4Random
export function arc4_random(p: [byte]) {
    syscall_syscall(abi::func_pcabi0(libc_arc4random_buf_trampoline), unsafe::slice_data(p) as unsafe::Pointer as uintptr, p.length() as uintptr, 0)
}

//go:cgo_import_dynamic libc_arc4random_buf arc4random_buf "libc.so"
