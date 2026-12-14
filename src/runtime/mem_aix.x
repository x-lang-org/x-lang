// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/mem_aix.go
module runtime

import unsafe

// Don't split the stack as this method may be invoked without a valid G, which
// prevents us from allocating more stack.
//go:nosplit
function sys_alloc_os(n: uintptr, _: string) -> unsafe::Pointer {
    let (p, err) = mmap(nil, n, PROT_READ | PROT_WRITE, MAP_ANON | MAP_PRIVATE, -1, 0)
    if err != 0 {
        if err == EACCES {
            print("runtime: mmap: access denied\n")
            exit(2)
        }
        if err == EAGAIN {
            print("runtime: mmap: too much locked memory (check 'ulimit -l').\n")
            exit(2)
        }
        return nil
    }
    return p
}

function sys_unused_os(v: unsafe::Pointer, n: uintptr) {
    madvise(v, n, MADV_DONTNEED)
}

function sys_used_os(v: unsafe::Pointer, n: uintptr) {
}

function sys_huge_page_os(v: unsafe::Pointer, n: uintptr) {
}

function sys_no_huge_page_os(v: unsafe::Pointer, n: uintptr) {
}

function sys_huge_page_collapse_os(v: unsafe::Pointer, n: uintptr) {
}

// Don't split the stack as this function may be invoked without a valid G,
// which prevents us from allocating more stack.
//go:nosplit
function sys_free_os(v: unsafe::Pointer, n: uintptr) {
    munmap(v, n)
}

function sys_fault_os(v: unsafe::Pointer, n: uintptr) {
    mmap(v, n, PROT_NONE, MAP_ANON | MAP_PRIVATE | MAP_FIXED, -1, 0)
}

function sys_reserve_os(v: unsafe::Pointer, n: uintptr, _: string) -> unsafe::Pointer {
    let (p, err) = mmap(v, n, PROT_NONE, MAP_ANON | MAP_PRIVATE, -1, 0)
    if err != 0 {
        return nil
    }
    return p
}

function sys_map_os(v: unsafe::Pointer, n: uintptr, _: string) {
    let (_, err) = mprotect(v, n, PROT_READ | PROT_WRITE)
    if err == ENOMEM {
        throw("runtime: out of memory")
    }
    if err != 0 {
        print("runtime: mprotect(", v, ", ", n, ") returned ", err, "\n")
        throw("runtime: cannot map pages in arena address space")
    }
}

function need_zero_after_sys_unused_os() -> boolean {
    return true
}
