// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (darwin || dragonfly || freebsd || (linux && !ppc64 && !ppc64le) || netbsd || openbsd || solaris) && gc

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/sys/unix/syscall_unix_gc.go
module unix

import syscall

export extern function syscall(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr, syscall::Errno)

export extern function syscall6(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, syscall::Errno)

export extern function raw_syscall(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr) -> (uintptr, uintptr, syscall::Errno)

export extern function raw_syscall6(trap: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr, a6: uintptr) -> (uintptr, uintptr, syscall::Errno)
