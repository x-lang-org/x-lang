// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build mips || mipsle

// Translated from go1.27.5 src/internal/syscall/unix/sysnum_linux_mipsx.go
module unix

const GETRANDOM_TRAP: uintptr = 4353

const COPY_FILE_RANGE_TRAP: uintptr = 4360

const PIDFD_SEND_SIGNAL_TRAP: uintptr = 4424

const PIDFD_OPEN_TRAP: uintptr = 4434

const OPENAT2_TRAP: uintptr = 4437
