// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build darwin || dragonfly || freebsd || (linux && !arm64 && !loong64 && !riscv64) || netbsd || openbsd

module main

import syscall

function dup2(mutable oldfd: integer, mutable newfd: integer) -> Error {
    return syscall::dup2(oldfd, newfd)
}
