// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build amd64 && linux && gc

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/sys/unix/syscall_linux_amd64_gc.go
module unix

import syscall as syscall_pkg
import unsafe as _

//go:linkname gettimeofday_inner golang.org/x/sys/unix.gettimeofday
//go:noescape
extern function gettimeofday_inner(tv: &Timeval) -> syscall_pkg::Errno
