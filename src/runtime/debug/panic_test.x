// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build aix || darwin || dragonfly || freebsd || linux || netbsd || openbsd
// TODO: test on Windows?

// Translated from go1.27.5 src/runtime/debug/panic_test.go
module debug_test

import runtime
import runtime.debug
import syscall
import testing
import unsafe

export function test_panic_on_fault(mutable t: &testing::T) {
    if runtime::GOARCH == "s390x" {
        t.common.skip("s390x fault addresses are missing the low order bits")
    }
    if runtime::GOOS == "ios" {
        t.common.skip("iOS doesn't provide fault addresses")
    }
    if runtime::GOOS == "netbsd" and runtime::GOARCH == "arm" {
        t.common.skip("netbsd-arm doesn't provide fault address (golang.org/issue/45026)")
    }
    let (mutable m, err) = syscall::mmap(-1, 0, 0x1000, syscall::PROT_READ, syscall::MAP_SHARED | syscall::MAP_ANON)
    if err != nil {
        t.common.fatalf("can't map anonymous memory: %s", err)
    }
    defer syscall::munmap(m)
    let old = debug::set_panic_on_fault(true)
    defer debug::set_panic_on_fault(old)
    const LOW_BITS = 0x3e7
    defer function() {
        let r = recover()
        if r == nil {
            t.common.fatalf("write did not fault")
        }
        interface Addressable {
            function addr() -> uintptr
        }
        let (a, ok) = try_as<Addressable>(r)
        if not ok {
            t.common.fatalf("fault does not contain address")
        }
        let want = (&m[LOW_BITS]) as unsafe::Pointer as uintptr
        let got = a.addr()
        if got != want {
            t.common.fatalf("fault address %x, want %x", got, want)
        }
    }()
    m[LOW_BITS] = 1
}
