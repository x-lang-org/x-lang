// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !aix && !darwin && !js && !openbsd && !plan9 && !solaris && !wasip1 && !windows

// Translated from go1.27.5 src/runtime/stubs2.go
module runtime

import internal.runtime.atomic
import unsafe

// read calls the read system call.
// It returns a non-negative number of bytes written or a negative errno value.
extern function read(fd: int32, p: unsafe::Pointer, n: int32) -> int32

extern function closefd(fd: int32) -> int32

extern function exit(code: int32)

extern function usleep(usec: uint32)

//go:nosplit
function usleep_no_g(usec: uint32) {
    usleep(usec)
}

// write1 calls the write system call.
// It returns a non-negative number of bytes written or a negative errno value.
//go:noescape
extern function write1(fd: uintptr, p: unsafe::Pointer, n: int32) -> int32

//go:noescape
extern function open(name: &byte, mode: int32, perm: int32) -> int32

// return value is only set on linux to be used in osinit().
extern function madvise(addr: unsafe::Pointer, n: uintptr, flags: int32) -> int32

//go:linkname exit_thread runtime.exitThread
// exit_thread terminates the current thread, writing *wait = freeMStack when
// the stack is safe to reclaim.
//go:noescape
extern function exit_thread(wait: &atomic::Uint32)
