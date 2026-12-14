// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build amd64 || mips64 || mips64le || ppc64 || ppc64le || s390x

// Translated from go1.27.5 src/internal/syscall/unix/at_sysnum_newfstatat_linux.go
module unix

import syscall

const FSTATAT_TRAP: uintptr = syscall::SYS_NEWFSTATAT
