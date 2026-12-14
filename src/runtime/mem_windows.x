// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/mem_windows.go
module runtime

import unsafe

const MEM_COMMIT = 0x1000

const MEM_RESERVE = 0x2000

const MEM_DECOMMIT = 0x4000

const MEM_RELEASE = 0x8000

const PAGE_READWRITE = 0x0004

const PAGE_NOACCESS = 0x0001

const ERROR_NOT_ENOUGH_MEMORY = 8

const ERROR_COMMITMENT_LIMIT = 1455

//go:linkname sys_alloc_os runtime.sysAllocOS
// Don't split the stack as this function may be invoked without a valid G,
// which prevents us from allocating more stack.
//go:nosplit
function sys_alloc_os(n: uintptr, _: string) -> unsafe::Pointer {
    return stdcall(virtual_alloc, 0, n, MEM_COMMIT | MEM_RESERVE, PAGE_READWRITE) as unsafe::Pointer
}

//go:linkname sys_unused_os runtime.sysUnusedOS
function sys_unused_os(mutable v: unsafe::Pointer, mutable n: uintptr) {
    let r = stdcall(virtual_free, v as uintptr, n, MEM_DECOMMIT)
    if r != 0 {
        return
    }
    while n > 0 {
        let mutable small = n
        while small >= 4096 and stdcall(virtual_free, v as uintptr, small, MEM_DECOMMIT) == 0 {
            small /= 2
            small &= ~((4096 - 1) as uintptr)
        }
        if small < 4096 {
            print("runtime: VirtualFree of ", small, " bytes failed with errno=", getlasterror(), "\n")
            throw("runtime: failed to decommit pages")
        }
        v = add(v, small)
        n -= small
    }
}

//go:linkname sys_used_os runtime.sysUsedOS
function sys_used_os(mutable v: unsafe::Pointer, n: uintptr) {
    let p = stdcall(virtual_alloc, v as uintptr, n, MEM_COMMIT, PAGE_READWRITE)
    if p == v as uintptr {
        return
    }
    let mutable k = n
    while k > 0 {
        let mutable small = k
        while small >= 4096 and stdcall(virtual_alloc, v as uintptr, small, MEM_COMMIT, PAGE_READWRITE) == 0 {
            small /= 2
            small &= ~((4096 - 1) as uintptr)
        }
        if small < 4096 {
            let errno = getlasterror()
            when errno is {
                ERROR_NOT_ENOUGH_MEMORY | ERROR_COMMITMENT_LIMIT => {
                    print("runtime: VirtualAlloc of ", n, " bytes failed with errno=", errno, "\n")
                    throw("out of memory")
                }
                _ => {
                    print("runtime: VirtualAlloc of ", small, " bytes failed with errno=", errno, "\n")
                    throw("runtime: failed to commit pages")
                }
            }
        }
        v = add(v, small)
        k -= small
    }
}

//go:linkname sys_huge_page_os runtime.sysHugePageOS
function sys_huge_page_os(v: unsafe::Pointer, n: uintptr) {
}

//go:linkname sys_no_huge_page_os runtime.sysNoHugePageOS
function sys_no_huge_page_os(v: unsafe::Pointer, n: uintptr) {
}

//go:linkname sys_huge_page_collapse_os runtime.sysHugePageCollapseOS
function sys_huge_page_collapse_os(v: unsafe::Pointer, n: uintptr) {
}

//go:linkname sys_free_os runtime.sysFreeOS
// Don't split the stack as this function may be invoked without a valid G,
// which prevents us from allocating more stack.
//go:nosplit
function sys_free_os(v: unsafe::Pointer, n: uintptr) {
    let r = stdcall(virtual_free, v as uintptr, 0, MEM_RELEASE)
    if r == 0 {
        print("runtime: VirtualFree of ", n, " bytes failed with errno=", getlasterror(), "\n")
        throw("runtime: failed to release pages")
    }
}

//go:linkname sys_fault_os runtime.sysFaultOS
function sys_fault_os(v: unsafe::Pointer, n: uintptr) {
    sys_unused_os(v, n)
}

//go:linkname sys_reserve_os runtime.sysReserveOS
function sys_reserve_os(mutable v: unsafe::Pointer, n: uintptr, _: string) -> unsafe::Pointer {
    v = stdcall(virtual_alloc, v as uintptr, n, MEM_RESERVE, PAGE_READWRITE) as unsafe::Pointer
    if v != nil {
        return v
    }
    return stdcall(virtual_alloc, 0, n, MEM_RESERVE, PAGE_READWRITE) as unsafe::Pointer
}

//go:linkname sys_map_os runtime.sysMapOS
function sys_map_os(v: unsafe::Pointer, n: uintptr, _: string) {
}

//go:linkname need_zero_after_sys_unused_os runtime.needZeroAfterSysUnusedOS
function need_zero_after_sys_unused_os() -> boolean {
    return true
}
