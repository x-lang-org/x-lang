// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix

// Translated from go1.27.5 src/syscall/mmap_unix_test.go
module syscall_test

import syscall
import testing
import unsafe as _

//go:linkname test_mmap syscall.TestMmap
export function test_mmap(mutable t: &testing::T) {
    let (b, err) = syscall::mmap(-1, 0, syscall::getpagesize(), syscall::PROT_NONE, syscall::MAP_ANON | syscall::MAP_PRIVATE)
    if err != nil {
        t.fatalf("Mmap: %v", err)
    }
    {
        let err = syscall::munmap(b)
        if err != nil {
            t.fatalf("Munmap: %v", err)
        }
    }
}
