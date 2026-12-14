// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !plan9

// Translated from go1.27.5 src/os/error_errno.go
module os

import syscall

alias SyscallErrorType = syscall::Errno

const ERR_ENOSYS = syscall::ENOSYS

const ERR_ERANGE = syscall::ERANGE

const ERR_ENOMEM = syscall::ENOMEM
