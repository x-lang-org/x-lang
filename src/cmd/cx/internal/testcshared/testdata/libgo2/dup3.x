// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build (linux && arm64) || (linux && loong64) || (linux && riscv64)

module main

import syscall

function dup2(mutable oldfd: integer, mutable newfd: integer) -> Error {
    return syscall::dup3(oldfd, newfd, 0)
}
