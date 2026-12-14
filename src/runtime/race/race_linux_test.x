// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build linux && race

// Translated from go1.27.5 src/runtime/race/race_linux_test.go
module race_test

import sync.atomic
import syscall
import testing
import unsafe

//go:linkname test_atomic_mmap runtime/race.TestAtomicMmap
export function test_atomic_mmap(mutable t: &testing::T) {
    let (mutable mem, err) = syscall::mmap(-1, 0, 1 << 20, syscall::PROT_READ | syscall::PROT_WRITE, syscall::MAP_ANON | syscall::MAP_PRIVATE)
    if err != nil {
        t.fatalf("mmap failed: %v", err)
    }
    defer syscall::munmap(mem)
    let a = (&mem[0]) as unsafe::Pointer as &uint64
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

//go:linkname test_atomic_page_boundary runtime/race.TestAtomicPageBoundary
export function test_atomic_page_boundary(mutable t: &testing::T) {
    let pagesize = syscall::getpagesize()
    let (mutable b, mutable err) = syscall::mmap(0, 0, 2 * pagesize, syscall::PROT_READ | syscall::PROT_WRITE, syscall::MAP_ANON | syscall::MAP_PRIVATE)
    if err != nil {
        t.fatalf("mmap failed %s", err)
    }
    defer syscall::munmap(b)
    err = syscall::mprotect(b[pagesize..], syscall::PROT_NONE)
    if err != nil {
        t.fatalf("mprotect high failed %s\n", err)
    }
    let a = (&b[pagesize - 4]) as unsafe::Pointer as &uint32
    atomic::store_uint32(a, 1)
    {
        let x = atomic::load_uint32(a)
        if x != 1 {
            t.fatalf("bad atomic value: %v, want 1", x)
        }
    }
    {
        let x = atomic::add_uint32(a, 1)
        if x != 2 {
            t.fatalf("bad atomic value: %v, want 2", x)
        }
    }
}
