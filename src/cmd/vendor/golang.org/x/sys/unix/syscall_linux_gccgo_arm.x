// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build linux && gccgo && arm

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/sys/unix/syscall_linux_gccgo_arm.go
module unix

import syscall
import unsafe

function seek(fd: integer, offset: int64, whence: integer) -> (int64, syscall::Errno) {
    let mutable newoffset: int64 = 0
    let offset_low = (offset & 0xffffffff) as uint32
    let offset_high = ((offset >> 32) & 0xffffffff) as uint32
    let (_, _, err) = syscall6(sys_llseek, fd as uintptr, offset_high as uintptr, offset_low as uintptr, (&newoffset) as unsafe::Pointer as uintptr, whence as uintptr, 0)
    return (newoffset, err)
}
