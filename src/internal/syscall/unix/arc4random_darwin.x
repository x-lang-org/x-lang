// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/syscall/unix/arc4random_darwin.go
module unix

import internal.abi
import unsafe

extern function libc_arc4random_buf_trampoline()

//go:linkname arc4_random internal/syscall/unix.ARC4Random
// arc4_random calls the macOS arc4random_buf(3) function.
export function arc4_random(p: [byte]) {
    if p.length() == 0 {
        return
    }
    syscall_syscall(abi::func_pcabi0(libc_arc4random_buf_trampoline), unsafe::slice_data(p) as unsafe::Pointer as uintptr, p.length() as uintptr, 0)
}

//go:cgo_import_dynamic libc_arc4random_buf arc4random_buf "/usr/lib/libSystem.B.dylib"
