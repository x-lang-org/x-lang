// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build ppc64 || ppc64le

// X 0.0.3 — src/internal/syscall/unix/sysnum_linux_ppc64x.x
module unix

const GETRANDOM_TRAP: uintptr = 359

const COPY_FILE_RANGE_TRAP: uintptr = 379

const PIDFD_SEND_SIGNAL_TRAP: uintptr = 424

const PIDFD_OPEN_TRAP: uintptr = 434

const OPENAT2_TRAP: uintptr = 437
