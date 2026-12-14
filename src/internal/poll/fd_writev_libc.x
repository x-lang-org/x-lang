// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build aix || darwin || openbsd || solaris

// Translated from go1.27.5 src/internal/poll/fd_writev_libc.go
module poll

import syscall
import unsafe as _

//go:linkname writev syscall.writev
extern function writev(fd: integer, iovecs: [syscall::Iovec]) -> (uintptr, Error)
