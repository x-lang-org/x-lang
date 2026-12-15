// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build darwin || freebsd || linux || netbsd || openbsd

// X 0.0.3 — src/cmd/go/internal/toolchain/umask_unix.x
module toolchain

import io.fs
import syscall

// sys_write_bits determines which bits to OR into the mode to make a directory writable.
// It must be called when there are no other file system operations happening.
function sys_write_bits() -> fs::FileMode {
    let m = syscall::umask(0o777)
    syscall::umask(m)
    if m & 0o22 == 0o22 {
        return 0o700
    }
    if m & 0o2 == 0o2 {
        return 0o770
    }
    return 0o777
}
