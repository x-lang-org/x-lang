// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !plan9

// X 0.0.1 — src/os/error_errno.x
module os

import syscall

alias SyscallErrorType = syscall::Errno

const ERR_ENOSYS = syscall::ENOSYS

const ERR_ERANGE = syscall::ERANGE

const ERR_ENOMEM = syscall::ENOMEM
