// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build plan9 || wasm

// Translated from go1.27.5 src/runtime/mem_sbrk.go
module runtime

import unsafe

const IS_SBRK_PLATFORM = true

const MEM_DEBUG = false

let mutable bloc: uintptr

//go:linkname bloc_max runtime.blocMax
let mutable bloc_max: uintptr

let mutable memlock: Mutex

struct MemHdr {
    next: MemHdrPtr,
    size: uintptr,
}

//go:linkname mem_freelist runtime.memFreelist
let mutable mem_freelist: MemHdrPtr

type MemHdrPtr = uintptr

function (p: MemHdrPtr).ptr() -> &MemHdr {
    return p as unsafe::Pointer as &MemHdr
}

function (mutable p: &MemHdrPtr).set(x: &MemHdr) {
    *p = x as unsafe::Pointer as MemHdrPtr
}

//go:linkname mem_alloc runtime.memAlloc
// mem_alloc allocates n bytes from the brk reservation, or if it's full,
// the system.
// memlock must be held.
// memAlloc must be called on the system stack, otherwise a stack growth
// could cause us to call back into it. Since memlock is held, that could
// lead to a self-deadlock.
//go:systemstack
function mem_alloc(n: uintptr) -> unsafe::Pointer {
    {
        let p = mem_alloc_no_grow(n)
        if p != nil {
            return p
        }
    }
    return sbrk(n)
}

//go:linkname mem_alloc_no_grow runtime.memAllocNoGrow
// mem_alloc_no_grow attempts to allocate n bytes from the existing brk.
// memlock must be held.
// memAlloc must be called on the system stack, otherwise a stack growth
// could cause us to call back into it. Since memlock is held, that could
// lead to a self-deadlock.
//go:systemstack
function mem_alloc_no_grow(mutable n: uintptr) -> unsafe::Pointer {
    n = mem_round(n)
    let mutable prevp: &MemHdr = nil
    {
        let mutable p = mem_freelist.ptr()
        while p != nil {
            if p.size >= n {
                if p.size == n {
                    if prevp != nil {
                        prevp.next = p.next
                    } else {
                        mem_freelist = p.next
                    }
                } else {
                    p.size -= n
                    p = add(p as unsafe::Pointer, p.size) as &MemHdr
                }
                *p = MemHdr {}
                return p as unsafe::Pointer
            }
            prevp = p
            p = p.next.ptr()
        }
    }
    return nil
}

//go:linkname mem_free runtime.memFree
// mem_free makes [ap, ap+n) available for reallocation by memAlloc.
// memlock must be held.
// memAlloc must be called on the system stack, otherwise a stack growth
// could cause us to call back into it. Since memlock is held, that could
// lead to a self-deadlock.
//go:systemstack
function mem_free(ap: unsafe::Pointer, mutable n: uintptr) {
    n = mem_round(n)
    memclr_no_heap_pointers(ap, n)
    let mutable bp = ap as &MemHdr
    bp.size = n
    let bpn = ap as uintptr
    if mem_freelist == 0 {
        bp.next = 0
        mem_freelist.set(bp)
        return
    }
    let mutable p = mem_freelist.ptr()
    if bpn < p as unsafe::Pointer as uintptr {
        mem_freelist.set(bp)
        if bpn + bp.size == p as unsafe::Pointer as uintptr {
            bp.size += p.size
            bp.next = p.next
            *p = MemHdr {}
        } else {
            bp.next.set(p)
        }
        return
    }
    while p.next != 0 {
        if bpn > p as unsafe::Pointer as uintptr and bpn < p.next as unsafe::Pointer as uintptr {
            break
        }
        p = p.next.ptr()
    }
    if bpn + bp.size == p.next as unsafe::Pointer as uintptr {
        bp.size += p.next.ptr().size
        bp.next = p.next.ptr().next
        *p.next.ptr() = MemHdr {}
    } else {
        bp.next = p.next
    }
    if (p as unsafe::Pointer as uintptr) + p.size == bpn {
        p.size += bp.size
        p.next = bp.next
        *bp = MemHdr {}
    } else {
        p.next.set(bp)
    }
}

//go:linkname mem_check runtime.memCheck
// mem_check checks invariants around free list management.
// memlock must be held.
// memAlloc must be called on the system stack, otherwise a stack growth
// could cause us to call back into it. Since memlock is held, that could
// lead to a self-deadlock.
//go:systemstack
function mem_check() {
    if not MEM_DEBUG {
        return
    }
    {
        let mutable p = mem_freelist.ptr()
        while p != nil and p.next != 0 {
            if p as unsafe::Pointer as uintptr == p.next as unsafe::Pointer as uintptr {
                print("runtime: ", p as unsafe::Pointer, " == ", p.next as unsafe::Pointer, "\n")
                throw("mem: infinite loop")
            }
            if p as unsafe::Pointer as uintptr > p.next as unsafe::Pointer as uintptr {
                print("runtime: ", p as unsafe::Pointer, " > ", p.next as unsafe::Pointer, "\n")
                throw("mem: unordered list")
            }
            if (p as unsafe::Pointer as uintptr) + p.size > p.next as unsafe::Pointer as uintptr {
                print("runtime: ", p as unsafe::Pointer, "+", p.size, " > ", p.next as unsafe::Pointer, "\n")
                throw("mem: overlapping blocks")
            }
            {
                let mutable b = add(p as unsafe::Pointer, unsafe::sizeof(MemHdr {}))
                while b as uintptr < (p as unsafe::Pointer as uintptr) + p.size {
                    if *(b as &byte) != 0 {
                        print("runtime: value at addr ", b, " with offset ", (b as uintptr) - (p as unsafe::Pointer as uintptr), " in block ", p, " of size ", p.size, " is not zero\n")
                        throw("mem: uninitialised memory")
                    }
                    b = add(b, 1)
                }
            }
            p = p.next.ptr()
        }
    }
}

//go:linkname mem_round runtime.memRound
function mem_round(p: uintptr) -> uintptr {
    return align_up(p, phys_page_size)
}

//go:linkname init_bloc runtime.initBloc
function init_bloc() {
    bloc = mem_round(firstmoduledata.end)
    bloc_max = bloc
}

//go:linkname sys_alloc_os runtime.sysAllocOS
function sys_alloc_os(n: uintptr, _: string) -> unsafe::Pointer {
    let mutable p: uintptr = 0
    systemstack(function() {
        lock(&memlock)
        p = mem_alloc(n) as uintptr
        mem_check()
        unlock(&memlock)
    })
    return p as unsafe::Pointer
}

//go:linkname sys_free_os runtime.sysFreeOS
function sys_free_os(v: unsafe::Pointer, n: uintptr) {
    if v == nil {
        return
    }
    systemstack(function() {
        lock(&memlock)
        if (v as uintptr) + n == bloc {
            memclr_no_heap_pointers(v, n)
            bloc -= n
        } else {
            mem_free(v, n)
            mem_check()
        }
        unlock(&memlock)
    })
}

//go:linkname sys_unused_os runtime.sysUnusedOS
function sys_unused_os(v: unsafe::Pointer, n: uintptr) {
}

//go:linkname sys_used_os runtime.sysUsedOS
function sys_used_os(v: unsafe::Pointer, n: uintptr) {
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

//go:linkname sys_map_os runtime.sysMapOS
function sys_map_os(v: unsafe::Pointer, n: uintptr, _: string) {
}

//go:linkname sys_fault_os runtime.sysFaultOS
function sys_fault_os(v: unsafe::Pointer, n: uintptr) {
}

//go:linkname sys_reserve_os runtime.sysReserveOS
function sys_reserve_os(v: unsafe::Pointer, n: uintptr, _: string) -> unsafe::Pointer {
    let mutable p: uintptr = 0
    systemstack(function() {
        lock(&memlock)
        if v as uintptr == bloc {
            p = sbrk(n) as uintptr
        }
        if p == 0 and v == nil {
            p = mem_alloc(n) as uintptr
            mem_check()
        }
        unlock(&memlock)
    })
    return p as unsafe::Pointer
}

//go:linkname sys_reserve_aligned_sbrk runtime.sysReserveAlignedSbrk
function sys_reserve_aligned_sbrk(mutable size: uintptr, align: uintptr) -> (unsafe::Pointer, uintptr) {
    let mutable p: uintptr = 0
    systemstack(function() {
        lock(&memlock)
        {
            let base = mem_alloc_no_grow(size + align)
            if base != nil {
                let start = align_up(base as uintptr, align)
                {
                    let start_len = start - (base as uintptr)
                    if start_len > 0 {
                        mem_free(base, start_len)
                    }
                }
                let end = start + size
                {
                    let end_len = (base as uintptr) + size + align - end
                    if end_len > 0 {
                        mem_free(end as unsafe::Pointer, end_len)
                    }
                }
                mem_check()
                unlock(&memlock)
                p = start
                return
            }
        }
        p = align_up(bloc, align)
        let r = sbrk(p + size - bloc)
        if r == nil {
            (p, size) = (0, 0)
        } else {
            {
                let l = p - (r as uintptr)
                if l > 0 {
                    mem_free(r, l)
                    mem_check()
                }
            }
        }
        unlock(&memlock)
    })
    return (p as unsafe::Pointer, size)
}

//go:linkname need_zero_after_sys_unused_os runtime.needZeroAfterSysUnusedOS
function need_zero_after_sys_unused_os() -> boolean {
    return true
}
