// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build windows && race

// Translated from go1.27.5 src/runtime/race/race_windows_test.go
module race_test

import sync.atomic
import syscall
import testing
import unsafe

//go:linkname test_atomic_mmap runtime/race.TestAtomicMmap
export function test_atomic_mmap(mutable t: &testing::T) {
    let kernel32 = syscall::new_lazy_dll("kernel32.dll")
    let virtual_alloc = kernel32.new_proc("VirtualAlloc")
    let virtual_free = kernel32.new_proc("VirtualFree")
    const MEM_COMMIT = 0x00001000
    const MEM_RESERVE = 0x00002000
    const MEM_RELEASE = 0x8000
    const PAGE_READWRITE = 0x04
    let (mem, _, err) = syscall::syscall6(virtual_alloc.addr(), 4, 0, 1 << 20, MEM_COMMIT | MEM_RESERVE, PAGE_READWRITE, 0, 0)
    if err != 0 {
        t.fatalf("VirtualAlloc failed: %v", err)
    }
    defer syscall::syscall(virtual_free.addr(), 3, mem, 1 << 20, MEM_RELEASE)
    let a = mem as unsafe::Pointer as &uint64
    if *a != 0 {
        t.fatalf("bad atomic value: %v, want 0", *a)
    }
    atomic::add_uint64(a, 1)
    if *a != 1 {
        t.fatalf("bad atomic value: %v, want 1", *a)
    }
    atomic::add_uint64(a, 1)
    if *a != 2 {
        t.fatalf("bad atomic value: %v, want 2", *a)
    }
}
