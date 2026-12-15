// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build windows

// X 0.0.2 — src/cmd/vendor/golang.org/x/sys/windows/aliases.x
module windows

import syscall

export alias Signal = syscall::Signal

export alias Errno = syscall::Errno

export alias SysProcAttr = syscall::SysProcAttr
