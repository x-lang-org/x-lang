// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build aix || darwin || dragonfly || freebsd || linux || netbsd || openbsd || solaris || zos
// For Unix, get the pagesize from the runtime.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/sys/unix/pagesize_unix.go
module unix

import syscall
import unsafe as _

//go:linkname getpagesize golang.org/x/sys/unix.Getpagesize
export function getpagesize() -> integer {
    return syscall::getpagesize()
}
