// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !aix && !darwin && !js && !((linux && (amd64 || arm64 || loong64)) || (freebsd && amd64)) && !openbsd && !plan9 && !solaris && !windows

// X 0.0.3 — src/runtime/mmap.x
module runtime

import unsafe

//x:linkname mmap_inner runtime.mmap
// mmap_inner calls the mmap system call. It is implemented in assembly.
// We only pass the lower 32 bits of file offset to the
// assembly routine; the higher bits (if required), should be provided
// by the assembly routine as 0.
// The err result is an OS error code such as ENOMEM.
extern function mmap_inner(addr: unsafe::Pointer, n: uintptr, prot: int32, flags: int32, fd: int32, off: uint32) -> (unsafe::Pointer, integer)

//x:linkname munmap_inner runtime.munmap
// munmap_inner calls the munmap system call. It is implemented in assembly.
extern function munmap_inner(addr: unsafe::Pointer, n: uintptr)
