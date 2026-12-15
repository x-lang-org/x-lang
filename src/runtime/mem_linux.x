// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/runtime/mem_linux.x
module runtime

import internal.runtime.atomic
import unsafe

const EACCES = 13

const EINVAL = 22

//x:linkname sys_alloc_os runtime.sysAllocOS
// Don't split the stack as this method may be invoked without a valid G, which
// prevents us from allocating more stack.
//x:nosplit
function sys_alloc_os(n: uintptr, vma_name: string) -> unsafe::Pointer {
    let (p, err) = mmap_inner(nil, n, PROT_READ | PROT_WRITE, MAP_ANON_inner | MAP_PRIVATE_inner, -1, 0)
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
    set_vma_name(p, n, vma_name)
    return p
}

//x:linkname advise_unused runtime.adviseUnused
let mutable advise_unused = MADV_FREE as uint32

const MADVISE_UNSUPPORTED = 0

//x:linkname sys_unused_os runtime.sysUnusedOS
function sys_unused_os(v: unsafe::Pointer, n: uintptr) {
    if (v as uintptr) & (phys_page_size_inner - 1) != 0 or n & (phys_page_size_inner - 1) != 0 {
        throw("unaligned sysUnused")
    }
    let mutable advise = atomic::load(&advise_unused)
    if debug.madvdontneed != 0 and advise != MADVISE_UNSUPPORTED {
        advise = MADV_DONTNEED
    }
    when advise is {
        MADV_FREE => {
            if madvise(v, n, MADV_FREE) == 0 {
                break
            }
            atomic::store(&advise_unused, MADV_DONTNEED)
            {
                if madvise(v, n, MADV_DONTNEED) == 0 {
                    break
                }
                atomic::store(&advise_unused, MADVISE_UNSUPPORTED)
            }
            {
                let (p, err) = mmap_inner(v, n, PROT_READ | PROT_WRITE, MAP_ANON_inner | MAP_FIXED_inner | MAP_PRIVATE_inner, -1, 0)
                if err == 0 and p != nil {
                    set_vma_name(p, n, "unused")
                }
            }
        }
        MADV_DONTNEED => {
            if madvise(v, n, MADV_DONTNEED) == 0 {
                break
            }
            atomic::store(&advise_unused, MADVISE_UNSUPPORTED)
            {
                let (p, err) = mmap_inner(v, n, PROT_READ | PROT_WRITE, MAP_ANON_inner | MAP_FIXED_inner | MAP_PRIVATE_inner, -1, 0)
                if err == 0 and p != nil {
                    set_vma_name(p, n, "unused")
                }
            }
        }
        MADVISE_UNSUPPORTED => {
            let (p, err) = mmap_inner(v, n, PROT_READ | PROT_WRITE, MAP_ANON_inner | MAP_FIXED_inner | MAP_PRIVATE_inner, -1, 0)
            if err == 0 and p != nil {
                set_vma_name(p, n, "unused")
            }
        }
    }
    if debug.harddecommit > 0 {
        let (p, err) = mmap_inner(v, n, PROT_NONE, MAP_ANON_inner | MAP_FIXED_inner | MAP_PRIVATE_inner, -1, 0)
        if p != v or err != 0 {
            throw("runtime: cannot disable permissions in address space")
        }
        set_vma_name(p, n, "unused")
    }
}

//x:linkname sys_used_os runtime.sysUsedOS
function sys_used_os(v: unsafe::Pointer, n: uintptr) {
    if debug.harddecommit > 0 {
        let (p, err) = mmap_inner(v, n, PROT_READ | PROT_WRITE, MAP_ANON_inner | MAP_FIXED_inner | MAP_PRIVATE_inner, -1, 0)
        if err == ENOMEM_inner {
            throw("runtime: out of memory")
        }
        if p != v or err != 0 {
            throw("runtime: cannot remap pages in address space")
        }
        set_vma_name(p, n, "used")
        return
    }
}

//x:linkname sys_huge_page_os runtime.sysHugePageOS
function sys_huge_page_os(v: unsafe::Pointer, n: uintptr) {
    if phys_huge_page_size_inner != 0 {
        let beg = align_up_inner(v as uintptr, phys_huge_page_size_inner)
        let end = align_down((v as uintptr) + n, phys_huge_page_size_inner)
        if beg < end {
            madvise(beg as unsafe::Pointer, end - beg, MADV_HUGEPAGE)
        }
    }
}

//x:linkname sys_no_huge_page_os runtime.sysNoHugePageOS
function sys_no_huge_page_os(v: unsafe::Pointer, n: uintptr) {
    if (v as uintptr) & (phys_page_size_inner - 1) != 0 {
        throw("unaligned sysNoHugePageOS")
    }
    madvise(v, n, MADV_NOHUGEPAGE)
}

//x:linkname sys_huge_page_collapse_os runtime.sysHugePageCollapseOS
function sys_huge_page_collapse_os(v: unsafe::Pointer, n: uintptr) {
    if (v as uintptr) & (phys_page_size_inner - 1) != 0 {
        throw("unaligned sysHugePageCollapseOS")
    }
    if phys_huge_page_size_inner == 0 {
        return
    }
    madvise(v, n, MADV_COLLAPSE)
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
    mprotect(v, n, PROT_NONE)
    madvise(v, n, MADV_DONTNEED)
}

//x:linkname sys_reserve_os runtime.sysReserveOS
function sys_reserve_os(v: unsafe::Pointer, n: uintptr, vma_name: string) -> unsafe::Pointer {
    let (p, err) = mmap_inner(v, n, PROT_NONE, MAP_ANON_inner | MAP_PRIVATE_inner, -1, 0)
    if err != 0 {
        return nil
    }
    set_vma_name(p, n, vma_name)
    return p
}

//x:linkname sys_map_os runtime.sysMapOS
function sys_map_os(v: unsafe::Pointer, n: uintptr, vma_name: string) {
    let (p, err) = mmap_inner(v, n, PROT_READ | PROT_WRITE, MAP_ANON_inner | MAP_FIXED_inner | MAP_PRIVATE_inner, -1, 0)
    if err == ENOMEM_inner {
        throw("runtime: out of memory")
    }
    if p != v or err != 0 {
        print("runtime: mmap(", v, ", ", n, ") returned ", p, ", ", err, "\n")
        throw("runtime: cannot map pages in arena address space")
    }
    set_vma_name(p, n, vma_name)
    if debug.disablethp != 0 {
        sys_no_huge_page_os(v, n)
    }
}

//x:linkname need_zero_after_sys_unused_os runtime.needZeroAfterSysUnusedOS
function need_zero_after_sys_unused_os() -> boolean {
    return debug.madvdontneed == 0
}
