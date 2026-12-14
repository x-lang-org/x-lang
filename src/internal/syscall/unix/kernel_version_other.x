// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !freebsd && !linux && !solaris

// Translated from go1.27.5 src/internal/syscall/unix/kernel_version_other.go
module unix

import unsafe as _

//go:linkname kernel_version internal/syscall/unix.KernelVersion
export function kernel_version() -> (integer, integer) {
    return (0, 0)
}
