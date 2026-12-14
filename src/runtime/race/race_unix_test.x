// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build race && (darwin || freebsd || linux)

// Translated from go1.27.5 src/runtime/race/race_unix_test.go
module race_test

import sync.atomic
import syscall
import testing
import unsafe

//go:linkname test_non_go_memory runtime/race.TestNonGoMemory
// Test that race detector does not crash when accessing non-Go allocated memory (issue 9136).
export function test_non_go_memory(mutable t: &testing::T) {
    let (mutable data, err) = syscall::mmap(-1, 0, 4096, syscall::PROT_READ | syscall::PROT_WRITE, syscall::MAP_ANON | syscall::MAP_PRIVATE)
    if err != nil {
        t.fatalf("failed to mmap memory: %v", err)
    }
    defer syscall::munmap(data)
    let mutable p = (&data[0]) as unsafe::Pointer as &uint32
    atomic::add_uint32(p, 1)
    *p += 1
    if *p != 2 {
        t.fatalf("data[0] = %v, expect 2", *p)
    }
}
