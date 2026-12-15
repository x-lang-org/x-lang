// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build amd64 && linux && gc

// X 0.0.3 — src/cmd/vendor/golang.org/x/sys/unix/syscall_linux_amd64_gc.x
module unix

import syscall as syscall_pkg
import unsafe as _

//x:linkname gettimeofday_inner cmd/vendor/golang.org/x/sys/unix.gettimeofday
//x:noescape
extern function gettimeofday_inner(tv: &Timeval) -> syscall_pkg::Errno
