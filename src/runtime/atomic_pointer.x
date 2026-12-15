// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/runtime/atomic_pointer.x
module runtime

import internal.goexperiment
import internal.runtime.atomic
import unsafe

// atomicwb performs a write barrier before an atomic pointer write.
// The caller should guard the call with "if writeBarrier.enabled".
// atomicwb should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/bytedance/gopkg
// - github.com/songzhibin97/gkit
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname atomicwb runtime.atomicwb
//x:nosplit
function atomicwb(ptr: &unsafe::Pointer, new: unsafe::Pointer) {
    let slot = ptr as unsafe::Pointer as &uintptr
    let mutable buf = getg_inner().m.p.ptr().wb_buf.get2()
    buf[0] = *slot
    buf[1] = new as uintptr
}

// atomicstorep performs *ptr = new atomically and invokes a write barrier.
//x:nosplit
function atomicstorep(ptr: unsafe::Pointer, new: unsafe::Pointer) {
    if write_barrier.enabled {
        atomicwb(ptr as &unsafe::Pointer, new)
    }
    if goexperiment::CGO_CHECK2 {
        cgo_check_ptr_write(ptr as &unsafe::Pointer, new)
    }
    atomic::storep_no_wb(noescape(ptr), new)
}

// atomic_store_pointer is the implementation of internal/runtime/atomic.UnsafePointer.Store
// (like StoreNoWB but with the write barrier).
//x:nosplit
//x:linkname atomic_store_pointer internal/runtime/atomic.storePointer
function atomic_store_pointer(ptr: &unsafe::Pointer, new: unsafe::Pointer) {
    atomicstorep(ptr as unsafe::Pointer, new)
}

// atomic_cas_pointer is the implementation of internal/runtime/atomic.UnsafePointer.CompareAndSwap
// (like CompareAndSwapNoWB but with the write barrier).
//x:nosplit
//x:linkname atomic_cas_pointer internal/runtime/atomic.casPointer
function atomic_cas_pointer(ptr: &unsafe::Pointer, old: unsafe::Pointer, new: unsafe::Pointer) -> boolean {
    if write_barrier.enabled {
        atomicwb(ptr, new)
    }
    if goexperiment::CGO_CHECK2 {
        cgo_check_ptr_write(ptr, new)
    }
    return atomic::casp1(ptr, old, new)
}

//x:linkname sync_atomic_store_uintptr sync/atomic.StoreUintptr
extern function sync_atomic_store_uintptr(ptr: &uintptr, new: uintptr)

//x:linkname sync_atomic_store_pointer sync/atomic.StorePointer
//x:nosplit
function sync_atomic_store_pointer(ptr: &unsafe::Pointer, new: unsafe::Pointer) {
    if write_barrier.enabled {
        atomicwb(ptr, new)
    }
    if goexperiment::CGO_CHECK2 {
        cgo_check_ptr_write(ptr, new)
    }
    sync_atomic_store_uintptr(ptr as unsafe::Pointer as &uintptr, new as uintptr)
}

//x:linkname sync_atomic_swap_uintptr sync/atomic.SwapUintptr
extern function sync_atomic_swap_uintptr(ptr: &uintptr, new: uintptr) -> uintptr

//x:linkname sync_atomic_swap_pointer sync/atomic.SwapPointer
//x:nosplit
function sync_atomic_swap_pointer(ptr: &unsafe::Pointer, new: unsafe::Pointer) -> unsafe::Pointer {
    if write_barrier.enabled {
        atomicwb(ptr, new)
    }
    if goexperiment::CGO_CHECK2 {
        cgo_check_ptr_write(ptr, new)
    }
    let old = sync_atomic_swap_uintptr(noescape(ptr as unsafe::Pointer) as &uintptr, new as uintptr) as unsafe::Pointer
    return old
}

//x:linkname sync_atomic_compare_and_swap_uintptr sync/atomic.CompareAndSwapUintptr
extern function sync_atomic_compare_and_swap_uintptr(ptr: &uintptr, old: uintptr, new: uintptr) -> boolean

//x:linkname sync_atomic_compare_and_swap_pointer sync/atomic.CompareAndSwapPointer
//x:nosplit
function sync_atomic_compare_and_swap_pointer(ptr: &unsafe::Pointer, old: unsafe::Pointer, new: unsafe::Pointer) -> boolean {
    if write_barrier.enabled {
        atomicwb(ptr, new)
    }
    if goexperiment::CGO_CHECK2 {
        cgo_check_ptr_write(ptr, new)
    }
    return sync_atomic_compare_and_swap_uintptr(noescape(ptr as unsafe::Pointer) as &uintptr, old as uintptr, new as uintptr)
}
