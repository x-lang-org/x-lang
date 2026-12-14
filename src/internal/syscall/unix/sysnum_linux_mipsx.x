// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build mips || mipsle

// X 0.0.1 — src/internal/syscall/unix/sysnum_linux_mipsx.x
module unix

const GETRANDOM_TRAP: uintptr = 4353

const COPY_FILE_RANGE_TRAP: uintptr = 4360

const PIDFD_SEND_SIGNAL_TRAP: uintptr = 4424

const PIDFD_OPEN_TRAP: uintptr = 4434

const OPENAT2_TRAP: uintptr = 4437
