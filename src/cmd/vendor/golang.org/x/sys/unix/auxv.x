// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build go1.21 && (aix || darwin || dragonfly || freebsd || linux || netbsd || openbsd || solaris || zos)

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/sys/unix/auxv.go
module unix

import syscall
import unsafe

//go:linkname runtime_get_auxv runtime.getAuxv
extern function runtime_get_auxv() -> [uintptr]

//go:linkname auxv golang.org/x/sys/unix.Auxv
// auxv returns the ELF auxiliary vector as a sequence of key/value pairs.
// The returned slice is always a fresh copy, owned by the caller.
// It returns an error on non-ELF platforms, or if the auxiliary vector cannot be accessed,
// which happens in some locked-down environments and build modes.
export function auxv() -> ([[uintptr; 2]], Error) {
    let vec = runtime_get_auxv()
    let vec_len = vec.length()
    if vec_len == 0 {
        return (nil, syscall::ENOENT)
    }
    if vec_len % 2 != 0 {
        return (nil, syscall::EINVAL)
    }
    let mutable result = ([uintptr])::with_length(vec_len)
    result.copy_from(vec)
    return (unsafe::slice((&result[0]) as unsafe::Pointer as &[uintptr; 2], vec_len / 2), nil)
}
