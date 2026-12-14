// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix || wasm
// Package fdtest provides test helpers for working with file descriptors across exec.

// Translated from go1.27.5 src/os/exec/internal/fdtest/exists_unix.go
module fdtest

import syscall

// exists returns true if fd is a valid file descriptor.
export function exists(fd: uintptr) -> boolean {
    let mutable s = syscall::Stat_t {}
    let err = syscall::fstat(fd as integer, &s)
    return err != syscall::EBADF
}
