// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !aix && !darwin && !js && !openbsd && !plan9 && !solaris && !wasip1 && !windows

// X 0.0.2 — src/runtime/stubs2.x
module runtime

import internal.runtime.atomic
import unsafe

//x:linkname read_inner runtime.read
// read_inner calls the read system call.
// It returns a non-negative number of bytes written or a negative errno value.
extern function read_inner(fd: int32, p: unsafe::Pointer, n: int32) -> int32

extern function closefd(fd: int32) -> int32

extern function exit(code: int32)

//x:linkname usleep_inner runtime.usleep
extern function usleep_inner(usec: uint32)

//x:nosplit
function usleep_no_g(usec: uint32) {
    usleep_inner(usec)
}

// write1 calls the write system call.
// It returns a non-negative number of bytes written or a negative errno value.
//x:noescape
extern function write1(fd: uintptr, p: unsafe::Pointer, n: int32) -> int32

//x:linkname open_inner runtime.open
//x:noescape
extern function open_inner(name: &byte, mode: int32, perm: int32) -> int32

// return value is only set on linux to be used in osinit().
extern function madvise(addr: unsafe::Pointer, n: uintptr, flags: int32) -> int32

//x:linkname exit_thread runtime.exitThread
// exit_thread terminates the current thread, writing *wait = freeMStack when
// the stack is safe to reclaim.
//x:noescape
extern function exit_thread(wait: &atomic::Uint32)
