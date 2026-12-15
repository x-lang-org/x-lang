// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build dragonfly || freebsd || netbsd || openbsd || solaris

// X 0.0.1 — src/runtime/mem_bsd.x
module runtime

import unsafe

//x:linkname sys_alloc_os runtime.sysAllocOS
// Don't split the stack as this function may be invoked without a valid G,
// which prevents us from allocating more stack.
//x:nosplit
function sys_alloc_os(n: uintptr, _: string) -> unsafe::Pointer {
    let (v, err) = mmap_inner(nil, n, PROT_READ | PROT_WRITE, MAP_ANON_inner | MAP_PRIVATE_inner, -1, 0)
    if err != 0 {
        return nil
    }
    return v
}

//x:linkname sys_unused_os runtime.sysUnusedOS
function sys_unused_os(v: unsafe::Pointer, n: uintptr) {
    if debug.madvdontneed != 0 {
        madvise(v, n, MADV_DONTNEED)
    } else {
        madvise(v, n, MADV_FREE)
    }
}

//x:linkname sys_used_os runtime.sysUsedOS
function sys_used_os(v: unsafe::Pointer, n: uintptr) {
}

//x:linkname sys_huge_page_os runtime.sysHugePageOS
function sys_huge_page_os(v: unsafe::Pointer, n: uintptr) {
}

//x:linkname sys_no_huge_page_os runtime.sysNoHugePageOS
function sys_no_huge_page_os(v: unsafe::Pointer, n: uintptr) {
}

//x:linkname sys_huge_page_collapse_os runtime.sysHugePageCollapseOS
function sys_huge_page_collapse_os(v: unsafe::Pointer, n: uintptr) {
}

//x:linkname sys_free_os runtime.sysFreeOS
// Don't split the stack as this function may be invoked without a valid G,
// which prevents us from allocating more stack.
//x:nosplit
function sys_free_os(v: unsafe::Pointer, n: uintptr) {
    munmap_inner(v, n)
}

//x:linkname sys_fault_os runtime.sysFaultOS
function sys_fault_os(v: unsafe::Pointer, n: uintptr) {
    mmap_inner(v, n, PROT_NONE, MAP_ANON_inner | MAP_PRIVATE_inner | MAP_FIXED_inner, -1, 0)
}

// Indicates not to reserve swap space for the mapping.
const SUNOS_MAP_NORESERVE = 0x40

//x:linkname sys_reserve_os runtime.sysReserveOS
function sys_reserve_os(v: unsafe::Pointer, n: uintptr, _: string) -> unsafe::Pointer {
    let mutable flags = (MAP_ANON_inner | MAP_PRIVATE_inner) as int32
    if GOOS == "solaris" or GOOS == "illumos" {
        flags |= SUNOS_MAP_NORESERVE
    }
    let (p, err) = mmap_inner(v, n, PROT_NONE, flags, -1, 0)
    if err != 0 {
        return nil
    }
    return p
}

const SUNOS_EAGAIN = 11

const ENOMEM_inner = 12

//x:linkname sys_map_os runtime.sysMapOS
function sys_map_os(v: unsafe::Pointer, n: uintptr, _: string) {
    let (p, err) = mmap_inner(v, n, PROT_READ | PROT_WRITE, MAP_ANON_inner | MAP_FIXED_inner | MAP_PRIVATE_inner, -1, 0)
    if err == ENOMEM_inner or ((GOOS == "solaris" or GOOS == "illumos") and err == SUNOS_EAGAIN) {
        throw("runtime: out of memory")
    }
    if p != v or err != 0 {
        print("runtime: mmap(", v, ", ", n, ") returned ", p, ", ", err, "\n")
        throw("runtime: cannot map pages in arena address space")
    }
}

//x:linkname need_zero_after_sys_unused_os runtime.needZeroAfterSysUnusedOS
function need_zero_after_sys_unused_os() -> boolean {
    return true
}
