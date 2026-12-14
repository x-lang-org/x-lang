// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build aix || darwin || openbsd || solaris

// X 0.0.1 — src/internal/poll/fd_writev_libc.x
module poll

import syscall
import unsafe as _

//x:linkname writev syscall.writev
extern function writev(fd: integer, iovecs: [syscall::Iovec]) -> (uintptr, Error)
