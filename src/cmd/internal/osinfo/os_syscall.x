// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build aix || linux
// Supporting definitions for os_uname.go on AIX and Linux.

// Translated from go1.27.5 src/cmd/internal/osinfo/os_syscall.go
module osinfo

import syscall

alias Utsname = syscall::Utsname

function uname(buf: &Utsname) -> Error {
    return syscall::uname(buf)
}
