// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix

// Translated from go1.27.5 src/internal/runtime/gc/scan/mem_unix_test.go
module scan_test

import internal.runtime.gc
import syscall
import testing
import unsafe

//go:linkname make_mem internal/runtime/gc/scan.makeMem
function make_mem(t: testing::TB, n_pages: integer) -> ([uintptr], () -> unit) {
    let (mem, err) = syscall::mmap(-1, 0, (gc::PAGE_SIZE * n_pages) as integer, syscall::PROT_READ | syscall::PROT_WRITE, syscall::MAP_PRIVATE | syscall::MAP_ANON)
    if err != nil {
        t.fatalf("mmap failed: %s", err)
    }
    let free = function() {
        syscall::munmap(mem)
    }
    return (unsafe::slice(unsafe::slice_data(mem) as unsafe::Pointer as &uintptr, mem.length() / 8), free)
}
