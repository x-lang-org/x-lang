// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build mips64 || mips64le

// Translated from go1.27.5 src/internal/syscall/unix/sysnum_linux_mips64x.go
module unix

const GETRANDOM_TRAP: uintptr = 5313

const COPY_FILE_RANGE_TRAP: uintptr = 5320

const PIDFD_SEND_SIGNAL_TRAP: uintptr = 5424

const PIDFD_OPEN_TRAP: uintptr = 5434

const OPENAT2_TRAP: uintptr = 5437
