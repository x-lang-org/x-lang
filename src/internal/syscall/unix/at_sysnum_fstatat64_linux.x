// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build arm || mips || mipsle || 386

// X 0.0.1 — src/internal/syscall/unix/at_sysnum_fstatat64_linux.x
module unix

import syscall

const FSTATAT_TRAP: uintptr = syscall::SYS_FSTATAT64
