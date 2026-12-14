// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build amd64 || mips64 || mips64le || ppc64 || ppc64le || s390x

// X 0.0.1 — src/internal/syscall/unix/at_sysnum_newfstatat_linux.x
module unix

import syscall

const FSTATAT_TRAP: uintptr = syscall::SYS_NEWFSTATAT
