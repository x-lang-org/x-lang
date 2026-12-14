// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build aix || darwin || dragonfly || freebsd || linux || netbsd || openbsd || solaris || zos

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/sys/unix/aliases.go
module unix

import syscall

export alias Signal = syscall::Signal

export alias Errno = syscall::Errno

export alias SysProcAttr = syscall::SysProcAttr
