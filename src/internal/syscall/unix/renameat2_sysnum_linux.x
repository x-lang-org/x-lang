// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build linux && (loong64 || riscv64)

// X 0.0.1 — src/internal/syscall/unix/renameat2_sysnum_linux.x
module unix

import syscall

// loong64 and riscv64 only have renameat2.
// renameat2 has an extra flags parameter.
// When called with a 0 flags it is identical to renameat.
const RENAMEAT_TRAP: uintptr = syscall::SYS_RENAMEAT2
