// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/memmove_linux_amd64_test.go
module runtime_test

import internal.asan
import os
import syscall
import testing
import unsafe

//go:linkname test_memmove_overflow runtime.TestMemmoveOverflow
// test_memmove_overflow maps 3GB of memory and calls memmove on
// the corresponding slice.
export function test_memmove_overflow(mutable t: &testing::T) {
    if asan::ENABLED {
        t.skip("appears to break asan and causes spurious failures")
    }
    t.parallel()
    let (mutable tmp, mutable err) = os::create_temp("", "go-memmovetest")
    if err != nil {
        t.fatal(err)
    }
    (_, err) = tmp.write(([byte])::with_length(65536))
    if err != nil {
        t.fatal(err)
    }
    defer os::remove(tmp.name())
    defer tmp.close()
    let (base, _, errno) = syscall::syscall6(syscall::SYS_MMAP, 0xa0 << 32, 3 << 30, syscall::PROT_READ | syscall::PROT_WRITE, syscall::MAP_PRIVATE | syscall::MAP_ANONYMOUS, ~(0 as uintptr), 0)
    if errno != 0 {
        t.skipf("could not create memory mapping: %s", errno)
    }
    syscall::syscall(syscall::SYS_MUNMAP, base, 3 << 30, 0)
    {
        let mutable off = 0 as uintptr
        while off < 3 << 30 {
            let (_, _, errno) = syscall::syscall6(syscall::SYS_MMAP, base + off, 65536, syscall::PROT_READ | syscall::PROT_WRITE, syscall::MAP_SHARED | syscall::MAP_FIXED, tmp.fd(), 0)
            if errno != 0 {
                t.skipf("could not map a page at requested 0x%x: %s", base + off, errno)
            }
            defer syscall::syscall(syscall::SYS_MUNMAP, base + off, 65536, 0)
            off += 65536
        }
    }
    let s = unsafe::slice(base as unsafe::Pointer as &byte, 3 << 30)
    let mutable n = s[1..].copy_from(s)
    if n != (3 << 30) - 1 {
        t.fatalf("copied %d bytes, expected %d", n, (3 << 30) - 1)
    }
    n = s.copy_from(s[1..])
    if n != (3 << 30) - 1 {
        t.fatalf("copied %d bytes, expected %d", n, (3 << 30) - 1)
    }
}
