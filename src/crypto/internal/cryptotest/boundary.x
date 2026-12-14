// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build linux || darwin

// Translated from go1.27.5 src/crypto/internal/cryptotest/boundary.go
module cryptotest

import syscall
import testing

// boundary_slices allocates a pair of slices of the given size one at the start
// of a page, another at the end. Any access beyond or before the slice
// boundaries should cause a fault.
export function boundary_slices(mutable t: &testing::T, size: integer) -> ([byte], [byte]) {
    let page_size = syscall::getpagesize()
    let need_pages = 2 + (2 * size + page_size - 1) / page_size
    let (b, err) = syscall::mmap(0, 0, need_pages * page_size, syscall::PROT_READ | syscall::PROT_WRITE, syscall::MAP_ANON | syscall::MAP_PRIVATE)
    if err != nil {
        t.common.fatalf("mmap failed: %v", err)
    }
    t.common.cleanup(function() {
        syscall::munmap(b)
    })
    {
        let err = syscall::mprotect(b[..<page_size], syscall::PROT_NONE)
        if err != nil {
            t.common.fatalf("mprotect low failed: %v", err)
        }
    }
    {
        let err = syscall::mprotect(b[b.length() - page_size..], syscall::PROT_NONE)
        if err != nil {
            t.common.fatalf("mprotect high failed: %v", err)
        }
    }
    return (b[page_size..<page_size + size].clip(), b[b.length() - page_size - size..<b.length() - page_size].clip())
}
