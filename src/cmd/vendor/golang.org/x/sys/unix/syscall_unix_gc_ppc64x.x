// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build linux && (ppc64le || ppc64) && gc

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/sys/unix/syscall_unix_gc_ppc64x.go
module unix

import syscall

export function syscall(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr, syscall::Errno) {
    return syscall::syscall(trap, a1, a2, a3)
}

export function syscall6(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, syscall::Errno) {
    return syscall::syscall6(trap, a1, a2, a3, a4, a5, a6)
}

export function raw_syscall(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr, syscall::Errno) {
    return syscall::raw_syscall(trap, a1, a2, a3)
}

export function raw_syscall6(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, syscall::Errno) {
    return syscall::raw_syscall6(trap, a1, a2, a3, a4, a5, a6)
}
