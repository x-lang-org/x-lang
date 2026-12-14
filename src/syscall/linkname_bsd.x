// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build darwin || dragonfly || freebsd || netbsd || openbsd

// Translated from go1.27.5 src/syscall/linkname_bsd.go
module syscall

import unsafe as _

//go:linkname ioctl_ptr syscall.ioctlPtr
//go:linkname sysctl_inner syscall.sysctl
//go:linkname syscall syscall.Syscall
//go:linkname syscall6 syscall.Syscall6
//go:linkname syscall9 syscall.Syscall9
//go:linkname raw_syscall syscall.RawSyscall
//go:linkname raw_syscall6 syscall.RawSyscall6
