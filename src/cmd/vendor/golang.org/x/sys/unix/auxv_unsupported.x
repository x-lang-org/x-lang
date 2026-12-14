// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !go1.21 && (aix || darwin || dragonfly || freebsd || linux || netbsd || openbsd || solaris || zos)

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/sys/unix/auxv_unsupported.go
module unix

import syscall
import unsafe as _

//go:linkname auxv golang.org/x/sys/unix.Auxv
export function auxv() -> ([[uintptr; 2]], Error) {
    return (nil, syscall::ENOTSUP)
}
