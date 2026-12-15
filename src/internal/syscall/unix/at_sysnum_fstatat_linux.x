// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build arm64 || riscv64

// X 0.0.3 — src/internal/syscall/unix/at_sysnum_fstatat_linux.x
module unix

import syscall

const FSTATAT_TRAP: uintptr = syscall::SYS_FSTATAT
