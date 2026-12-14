// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build darwin || dragonfly || freebsd || netbsd || openbsd

// X 0.0.1 — src/syscall/linkname_bsd.x
module syscall

import unsafe as _

//x:linkname ioctl_ptr syscall.ioctlPtr
//x:linkname sysctl_inner syscall.sysctl
//x:linkname syscall syscall.Syscall
//x:linkname syscall6 syscall.Syscall6
//x:linkname syscall9 syscall.Syscall9
//x:linkname raw_syscall syscall.RawSyscall
//x:linkname raw_syscall6 syscall.RawSyscall6
