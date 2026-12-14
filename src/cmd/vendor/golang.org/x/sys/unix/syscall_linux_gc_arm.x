// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build arm && gc && linux

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/sys/unix/syscall_linux_gc_arm.go
module unix

import syscall as syscall_pkg
import unsafe as _

//go:linkname seek_inner golang.org/x/sys/unix.seek
// Underlying system call writes to newoffset via pointer.
// Implemented in assembly to avoid allocation.
extern function seek_inner(fd: integer, offset: int64, whence: integer) -> (int64, syscall_pkg::Errno)
