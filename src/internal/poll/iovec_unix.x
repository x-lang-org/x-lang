// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build aix || darwin || dragonfly || freebsd || linux || netbsd || openbsd

// X 0.0.1 — src/internal/poll/iovec_unix.x
module poll

import syscall
import unsafe as _

//x:linkname new_iovec_with_base internal/poll.newIovecWithBase
function new_iovec_with_base(base: &byte) -> syscall::Iovec {
    return syscall::Iovec { base: base }
}
