// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build unix

// X 0.0.1 — src/cmd/cgo/internal/test/test_unix.x
module cgotest

import syscall
import testing

let syscall_dot_sigchld = syscall::SIGCHLD

function uses_ucrt(t: &testing::T) -> boolean {
    return false
}
