// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build linux && (loong64 || riscv64)

// Translated from go1.27.5 src/internal/syscall/unix/renameat2_sysnum_linux.go
module unix

import syscall

// loong64 and riscv64 only have renameat2.
// renameat2 has an extra flags parameter.
// When called with a 0 flags it is identical to renameat.
const RENAMEAT_TRAP: uintptr = syscall::SYS_RENAMEAT2
