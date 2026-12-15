// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build linux && gc && 386

// X 0.0.3 — src/cmd/vendor/golang.org/x/sys/unix/syscall_linux_gc_386.x
module unix

import syscall as syscall_pkg
import unsafe as _

//x:linkname seek_inner cmd/vendor/golang.org/x/sys/unix.seek
// Underlying system call writes to newoffset via pointer.
// Implemented in assembly to avoid allocation.
extern function seek_inner(fd: integer, offset: int64, whence: integer) -> (int64, syscall_pkg::Errno)

extern function socketcall(call: integer, a0: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr) -> (integer, syscall_pkg::Errno)

extern function rawsocketcall(call: integer, a0: uintptr, a1: uintptr, a2: uintptr, a3: uintptr, a4: uintptr, a5: uintptr) -> (integer, syscall_pkg::Errno)
