// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !freebsd && !linux && !solaris

// X 0.0.2 — src/internal/syscall/unix/kernel_version_other.x
module unix

import unsafe as _

//x:linkname kernel_version internal/syscall/unix.KernelVersion
export function kernel_version() -> (integer, integer) {
    return (0, 0)
}
