// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/mem.go
module runtime

import unsafe

//go:linkname sys_alloc runtime.sysAlloc
// sys_alloc transitions an OS-chosen region of memory from None to Ready.
// More specifically, it obtains a large chunk of zeroed memory from the
// operating system, typically on the order of a hundred kilobytes
// or a megabyte. This memory is always immediately available for use.
// sysStat must be non-nil.
// Don't split the stack as this function may be invoked without a valid G,
// which prevents us from allocating more stack.
//go:nosplit
function sys_alloc(n: uintptr, mutable sys_stat: &SysMemStat, vma_name: string) -> unsafe::Pointer {
    sys_stat.add(n as int64)
    gc_controller.mapped_ready.add(n as int64)
    let p = sys_alloc_os(n, vma_name)
    if ASANENABLED {
        lsanregisterrootregion(p, n)
    }
    return p
}

//go:linkname sys_unused runtime.sysUnused
// sys_unused transitions a memory region from Ready to Prepared. It notifies the
// operating system that the physical pages backing this memory region are no
// longer needed and can be reused for other purposes. The contents of a
// sysUnused memory region are considered forfeit and the region must not be
// accessed again until sysUsed is called.
function sys_unused(v: unsafe::Pointer, n: uintptr) {
    gc_controller.mapped_ready.add(-(n as int64))
    sys_unused_os(v, n)
}

//go:linkname need_zero_after_sys_unused runtime.needZeroAfterSysUnused
// need_zero_after_sys_unused reports whether memory returned by sysUnused must be
// zeroed for use.
function need_zero_after_sys_unused() -> boolean {
    return need_zero_after_sys_unused_os()
}

//go:linkname sys_used runtime.sysUsed
// sys_used transitions a memory region from Prepared to Ready. It notifies the
// operating system that the memory region is needed and ensures that the region
// may be safely accessed. This is typically a no-op on systems that don't have
// an explicit commit step and hard over-commit limits, but is critical on
// Windows, for example.
// This operation is idempotent for memory already in the Prepared state, so
// it is safe to refer, with v and n, to a range of memory that includes both
// Prepared and Ready memory. However, the caller must provide the exact amount
// of Prepared memory for accounting purposes.
function sys_used(v: unsafe::Pointer, n: uintptr, prepared: uintptr) {
    gc_controller.mapped_ready.add(prepared as int64)
    sys_used_os(v, n)
}

//go:linkname sys_huge_page runtime.sysHugePage
// sys_huge_page does not transition memory regions, but instead provides a
// hint to the OS that it would be more efficient to back this memory region
// with pages of a larger size transparently.
function sys_huge_page(v: unsafe::Pointer, n: uintptr) {
    sys_huge_page_os(v, n)
}

//go:linkname sys_no_huge_page runtime.sysNoHugePage
// sys_no_huge_page does not transition memory regions, but instead provides a
// hint to the OS that it would be less efficient to back this memory region
// with pages of a larger size transparently.
function sys_no_huge_page(v: unsafe::Pointer, n: uintptr) {
    sys_no_huge_page_os(v, n)
}

//go:linkname sys_huge_page_collapse runtime.sysHugePageCollapse
// sys_huge_page_collapse attempts to immediately back the provided memory region
// with huge pages. It is best-effort and may fail silently.
function sys_huge_page_collapse(v: unsafe::Pointer, n: uintptr) {
    sys_huge_page_collapse_os(v, n)
}

//go:linkname sys_free runtime.sysFree
// sys_free transitions a memory region from Ready to None. Therefore, it
// returns memory unconditionally.
// sysStat must be non-nil.
// The size and start address must exactly match the size and returned address
// from the original sysAlloc/sysReserve/sysReserveAligned call. That is,
// sysFree cannot be used to free a subset of a memory region.
// Don't split the stack as this function may be invoked without a valid G,
// which prevents us from allocating more stack.
//go:nosplit
function sys_free(v: unsafe::Pointer, n: uintptr, mutable sys_stat: &SysMemStat) {
    if ASANENABLED {
        lsanunregisterrootregion(v, n)
    }
    sys_stat.add(-(n as int64))
    gc_controller.mapped_ready.add(-(n as int64))
    sys_free_os(v, n)
}

//go:linkname sys_fault runtime.sysFault
// sys_fault transitions a memory region from Ready to Reserved. It
// marks a region such that it will always fault if accessed. Used only for
// debugging the runtime.
// TODO(mknyszek): Currently it's true that all uses of sysFault transition
// memory from Ready to Reserved, but this may not be true in the future
// since on every platform the operation is much more general than that.
// If a transition from Prepared is ever introduced, create a new function
// that elides the Ready state accounting.
function sys_fault(v: unsafe::Pointer, n: uintptr) {
    gc_controller.mapped_ready.add(-(n as int64))
    sys_fault_os(v, n)
}

//go:linkname sys_reserve runtime.sysReserve
// sys_reserve transitions a memory region from None to Reserved. It reserves
// address space in such a way that it would cause a fatal fault upon access
// (either via permissions or not committing the memory). Such a reservation is
// thus never backed by physical memory.
// If the pointer passed to it is non-nil, the caller wants the reservation
// there, but sysReserve can still choose another location if that one is
// unavailable.
// sysReserve returns OS-aligned memory. If a larger alignment is required, use
// sysReservedAligned.
function sys_reserve(v: unsafe::Pointer, n: uintptr, vma_name: string) -> unsafe::Pointer {
    let p = sys_reserve_os(v, n, vma_name)
    if ASANENABLED {
        lsanregisterrootregion(p, n)
    }
    return p
}

//go:linkname sys_reserve_aligned runtime.sysReserveAligned
// sys_reserve_aligned transitions a memory region from None to Reserved.
// Semantics are equivlent to sysReserve, but the returned pointer is aligned
// to align bytes. It may reserve either n or n+align bytes, so it returns the
// size that was reserved.
function sys_reserve_aligned(v: unsafe::Pointer, size: uintptr, align: uintptr, vma_name: string) -> (unsafe::Pointer, uintptr) {
    if IS_SBRK_PLATFORM {
        if v != nil {
            throw("unexpected heap arena hint on sbrk platform")
        }
        return sys_reserve_aligned_sbrk(size, align)
    }
    let mutable retries = 0
    label 'retry:
    let mutable p = sys_reserve(v, size + align, vma_name) as uintptr
    when {
        p == 0 => {
            return (nil, 0)
        }
        p & (align - 1) == 0 => {
            return (p as unsafe::Pointer, size + align)
        }
        GOOS == "windows" => {
            sys_unreserve(p as unsafe::Pointer, size + align)
            p = align_up(p, align)
            let p2 = sys_reserve(p as unsafe::Pointer, size, vma_name)
            if p != p2 as uintptr {
                sys_unreserve(p2, size)
                {
                    retries += 1
                    if retries == 100 {
                        throw("failed to allocate aligned heap memory; too many retries")
                    }
                }
                jump 'retry
            }
            return (p2, size)
        }
        _ => {
            let p_aligned = align_up(p, align)
            let end = p_aligned + size
            let end_len = p + size + align - end
            if ASANENABLED {
                lsanunregisterrootregion(p as unsafe::Pointer, size + align)
                lsanregisterrootregion(p_aligned as unsafe::Pointer, size)
            }
            sys_free_os(p as unsafe::Pointer, p_aligned - p)
            if end_len > 0 {
                sys_free_os(end as unsafe::Pointer, end_len)
            }
            return (p_aligned as unsafe::Pointer, size)
        }
    }
}

//go:linkname sys_unreserve runtime.sysUnreserve
// sys_unreserve transitions a memory region from Reserved to None.
// The size and start address must exactly match the size and returned address
// from sysReserve/sysReserveAligned. That is, sysUnreserve cannot be used to
// unreserve a subset of a memory region.
// Don't split the stack as this function may be invoked without a valid G,
// which prevents us from allocating more stack.
//go:nosplit
function sys_unreserve(v: unsafe::Pointer, n: uintptr) {
    if ASANENABLED {
        lsanunregisterrootregion(v, n)
    }
    sys_free_os(v, n)
}

//go:linkname sys_map runtime.sysMap
// sys_map transitions a memory region from Reserved to Prepared. It ensures the
// memory region can be efficiently transitioned to Ready.
// sysStat must be non-nil.
function sys_map(v: unsafe::Pointer, n: uintptr, mutable sys_stat: &SysMemStat, vma_name: string) {
    sys_stat.add(n as int64)
    sys_map_os(v, n, vma_name)
}
