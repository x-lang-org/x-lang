// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build ppc64 || ppc64le

// Translated from go1.27.5 src/internal/syscall/unix/sysnum_linux_ppc64x.go
module unix

const GETRANDOM_TRAP: uintptr = 359

const COPY_FILE_RANGE_TRAP: uintptr = 379

const PIDFD_SEND_SIGNAL_TRAP: uintptr = 424

const PIDFD_OPEN_TRAP: uintptr = 434

const OPENAT2_TRAP: uintptr = 437
