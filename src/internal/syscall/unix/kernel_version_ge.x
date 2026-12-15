// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/internal/syscall/unix/kernel_version_ge.x
module unix

import unsafe as _

//x:linkname kernel_version_ge internal/syscall/unix.KernelVersionGE
// kernel_version_ge checks if the running kernel version
// is greater than or equal to the provided version.
export function kernel_version_ge(x: integer, y: integer) -> boolean {
    let (xx, yy) = kernel_version()
    return xx > x or (xx == x and yy >= y)
}
