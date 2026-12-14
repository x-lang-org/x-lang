// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix

// Translated from go1.27.5 src/runtime/nbpipe_test.go
module runtime_test

import runtime
import syscall
import testing
import unsafe

//go:linkname test_nonblocking_pipe runtime.TestNonblockingPipe
export function test_nonblocking_pipe(mutable t: &testing::T) {
    let (r, w, mutable errno) = runtime::nonblocking_pipe()
    if errno != 0 {
        t.fatal(errno as syscall::Errno)
    }
    defer runtime::close(w)
    check_is_pipe(t, r, w)
    check_nonblocking(t, r, "reader")
    check_closeonexec(t, r, "reader")
    check_nonblocking(t, w, "writer")
    check_closeonexec(t, w, "writer")
    if runtime::close(r) != 0 {
        t.fatalf("Close(%d) failed", r)
    }
    let mutable val: any = any::zero()
    (val, errno) = runtime::fcntl(r, syscall::F_GETFD, 0)
    if val != -1 {
        t.errorf("Fcntl succeeded unexpectedly")
    } else if errno as syscall::Errno != syscall::EBADF {
        t.errorf("Fcntl failed with error %v, expected %v", errno as syscall::Errno, syscall::EBADF)
    }
}

//go:linkname check_is_pipe runtime.checkIsPipe
function check_is_pipe(mutable t: &testing::T, r: int32, w: int32) {
    let mutable bw = 42 as byte
    {
        let n = runtime::write(w as uintptr, (&bw) as unsafe::Pointer, 1)
        if n != 1 {
            t.fatalf("Write(w, &b, 1) == %d, expected 1", n)
        }
    }
    let mutable br: byte = 0
    {
        let n = runtime::read(r, (&br) as unsafe::Pointer, 1)
        if n != 1 {
            t.fatalf("Read(r, &b, 1) == %d, expected 1", n)
        }
    }
    if br != bw {
        t.errorf("pipe read %d, expected %d", br, bw)
    }
}

//go:linkname check_nonblocking runtime.checkNonblocking
function check_nonblocking(mutable t: &testing::T, fd: int32, name: string) {
    t.helper()
    let (flags, errno) = runtime::fcntl(fd, syscall::F_GETFL, 0)
    if flags == -1 {
        t.errorf("fcntl(%s, F_GETFL) failed: %v", name, errno as syscall::Errno)
    } else if flags & syscall::O_NONBLOCK == 0 {
        t.errorf("O_NONBLOCK not set in %s flags %#x", name, flags)
    }
}

//go:linkname check_closeonexec runtime.checkCloseonexec
function check_closeonexec(mutable t: &testing::T, fd: int32, name: string) {
    t.helper()
    let (flags, errno) = runtime::fcntl(fd, syscall::F_GETFD, 0)
    if flags == -1 {
        t.errorf("fcntl(%s, F_GETFD) failed: %v", name, errno as syscall::Errno)
    } else if flags & syscall::FD_CLOEXEC == 0 {
        t.errorf("FD_CLOEXEC not set in %s flags %#x", name, flags)
    }
}
