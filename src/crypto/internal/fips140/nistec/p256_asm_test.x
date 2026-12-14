// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (amd64 || arm64 || ppc64le || s390x) && !purego && (linux || darwin)

// Translated from go1.27.5 src/crypto/internal/fips140/nistec/p256_asm_test.go
module nistec

import syscall
import testing
import unsafe

// dangerous_objs allocates a pair of T one at the start of a page, another at
// the end. Any access beyond or before the page boundary should cause a fault.
function dangerous_objs<T>(t: &testing::T) -> (&T, &T) {
    let (mutable start_buf, mutable end_buf) = boundary_slices(t, unsafe::sizeof(*(&T::zero())) as integer)
    return ((&start_buf[0]) as unsafe::Pointer as &T, (&end_buf[0]) as unsafe::Pointer as &T)
}

//go:linkname boundary_slices crypto/internal/fips140/nistec.boundarySlices
// boundary_slices is a copy of [crypto/internal/cryptotest.BoundarySlices].
function boundary_slices(mutable t: &testing::T, size: integer) -> ([byte], [byte]) {
    let page_size = syscall::getpagesize()
    let need_pages = 2 + (2 * size + page_size - 1) / page_size
    let (b, err) = syscall::mmap(0, 0, need_pages * page_size, syscall::PROT_READ | syscall::PROT_WRITE, syscall::MAP_ANON | syscall::MAP_PRIVATE)
    if err != nil {
        t.fatalf("mmap failed: %v", err)
    }
    t.cleanup(function() {
        syscall::munmap(b)
    })
    {
        let err = syscall::mprotect(b[..<page_size], syscall::PROT_NONE)
        if err != nil {
            t.fatalf("mprotect low failed: %v", err)
        }
    }
    {
        let err = syscall::mprotect(b[b.length() - page_size..], syscall::PROT_NONE)
        if err != nil {
            t.fatalf("mprotect high failed: %v", err)
        }
    }
    return (b[page_size..<page_size + size].clip(), b[b.length() - page_size - size..<b.length() - page_size].clip())
}

//go:linkname test_p256_select_affine_page_boundary crypto/internal/fips140/nistec.TestP256SelectAffinePageBoundary
export function test_p256_select_affine_page_boundary(t: &testing::T) {
    let mutable out = P256AffinePoint {}
    let (begintp, endtp) = dangerous_objs<P256AffineTable>(t)
    {
        let mutable i = 0
        while i < 31 {
            p256_select_affine(&out, begintp, i)
            p256_select_affine(&out, endtp, i)
            i += 1
        }
    }
}

//go:linkname test_p256_select_page_boundary crypto/internal/fips140/nistec.TestP256SelectPageBoundary
export function test_p256_select_page_boundary(t: &testing::T) {
    let mutable out = P256Point {}
    let (begintp, endtp) = dangerous_objs<P256Table>(t)
    {
        let mutable i = 0
        while i < 15 {
            p256_select(&out, begintp, i)
            p256_select(&out, endtp, i)
            i += 1
        }
    }
}
