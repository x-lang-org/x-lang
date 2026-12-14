// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build aix || darwin || dragonfly || freebsd || linux || netbsd || openbsd

// Translated from go1.27.5 src/internal/poll/iovec_unix.go
module poll

import syscall
import unsafe as _

//go:linkname new_iovec_with_base internal/poll.newIovecWithBase
function new_iovec_with_base(base: &byte) -> syscall::Iovec {
    return syscall::Iovec { base: base }
}
