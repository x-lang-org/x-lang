// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//
//go:build linux

// Translated from go1.27.5 src/bytes/boundary_test.go
module bytes_test

import bytes as .
import syscall
import testing

// dangerous_slice returns a slice which is immediately
// preceded and followed by a faulting page.
function dangerous_slice(mutable t: &testing::T) -> [byte] {
    let pagesize = syscall::getpagesize()
    let (b, mutable err) = syscall::mmap(0, 0, 3 * pagesize, syscall::PROT_READ | syscall::PROT_WRITE, syscall::MAP_ANONYMOUS | syscall::MAP_PRIVATE)
    if err != nil {
        t.common.fatalf("mmap failed %s", err)
    }
    err = syscall::mprotect(b[..<pagesize], syscall::PROT_NONE)
    if err != nil {
        t.common.fatalf("mprotect low failed %s\n", err)
    }
    err = syscall::mprotect(b[2 * pagesize..], syscall::PROT_NONE)
    if err != nil {
        t.common.fatalf("mprotect high failed %s\n", err)
    }
    return b[pagesize..<2 * pagesize]
}

export function test_equal_near_page_boundary(mutable t: &testing::T) {
    t.parallel()
    let mutable b = dangerous_slice(t)
    for i in 0..<b.length() {
        b[i] = 'A'
    }
    {
        let mutable i = 0
        while i <= b.length() {
            equal(b[..<i], b[b.length() - i..])
            equal(b[b.length() - i..], b[..<i])
            i += 1
        }
    }
}

export function test_index_byte_near_page_boundary(mutable t: &testing::T) {
    t.parallel()
    let b = dangerous_slice(t)
    for i in 0..<b.length() {
        let idx = index_byte(b[i..], 1)
        if idx != -1 {
            t.common.fatalf("IndexByte(b[%d:])=%d, want -1\n", i, idx)
        }
    }
}

export function test_index_near_page_boundary(mutable t: &testing::T) {
    t.parallel()
    let mutable q = dangerous_slice(t)
    if q.length() > 64 {
        q = q[q.length() - 64..]
    }
    let mutable b = dangerous_slice(t)
    if b.length() > 256 {
        b = b[b.length() - 256..]
    }
    {
        let mutable j = 1
        while j < q.length() {
            q[j - 1] = 1
            for i in 0..<b.length() {
                let idx = index(b[i..], q[..<j])
                if idx != -1 {
                    t.common.fatalf("Index(b[%d:], q[:%d])=%d, want -1\n", i, j, idx)
                }
            }
            q[j - 1] = 0
            j += 1
        }
    }
    q[q.length() - 1] = 1
    {
        let mutable j = 0
        while j < q.length() {
            for i in 0..<b.length() {
                let idx = index(b[i..], q[j..])
                if idx != -1 {
                    t.common.fatalf("Index(b[%d:], q[%d:])=%d, want -1\n", i, j, idx)
                }
            }
            j += 1
        }
    }
    q[q.length() - 1] = 0
}

export function test_count_near_page_boundary(mutable t: &testing::T) {
    t.parallel()
    let b = dangerous_slice(t)
    for i in 0..<b.length() {
        let mutable c = count(b[i..], [1])
        if c != 0 {
            t.common.fatalf("Count(b[%d:], {1})=%d, want 0\n", i, c)
        }
        c = count(b[..<i], [0])
        if c != i {
            t.common.fatalf("Count(b[:%d], {0})=%d, want %d\n", i, c, i)
        }
    }
}
