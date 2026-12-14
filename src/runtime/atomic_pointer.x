// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/atomic_pointer.go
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
//go:linkname atomicwb runtime.atomicwb
//go:nosplit
function atomicwb(ptr: &unsafe::Pointer, new: unsafe::Pointer) {
    let slot = ptr as unsafe::Pointer as &uintptr
    let mutable buf = getg().m.p.ptr().wb_buf.get2()
    buf[0] = *slot
    buf[1] = new as uintptr
}

// atomicstorep performs *ptr = new atomically and invokes a write barrier.
//go:nosplit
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
//go:nosplit
//go:linkname atomic_store_pointer internal/runtime/atomic.storePointer
function atomic_store_pointer(ptr: &unsafe::Pointer, new: unsafe::Pointer) {
    atomicstorep(ptr as unsafe::Pointer, new)
}

// atomic_cas_pointer is the implementation of internal/runtime/atomic.UnsafePointer.CompareAndSwap
// (like CompareAndSwapNoWB but with the write barrier).
//go:nosplit
//go:linkname atomic_cas_pointer internal/runtime/atomic.casPointer
function atomic_cas_pointer(ptr: &unsafe::Pointer, old: unsafe::Pointer, new: unsafe::Pointer) -> boolean {
    if write_barrier.enabled {
        atomicwb(ptr, new)
    }
    if goexperiment::CGO_CHECK2 {
        cgo_check_ptr_write(ptr, new)
    }
    return atomic::casp1(ptr, old, new)
}

//go:linkname sync_atomic_store_uintptr sync/atomic.StoreUintptr
extern function sync_atomic_store_uintptr(ptr: &uintptr, new: uintptr)

//go:linkname sync_atomic_store_pointer sync/atomic.StorePointer
//go:nosplit
function sync_atomic_store_pointer(ptr: &unsafe::Pointer, new: unsafe::Pointer) {
    if write_barrier.enabled {
        atomicwb(ptr, new)
    }
    if goexperiment::CGO_CHECK2 {
        cgo_check_ptr_write(ptr, new)
    }
    sync_atomic_store_uintptr(ptr as unsafe::Pointer as &uintptr, new as uintptr)
}

//go:linkname sync_atomic_swap_uintptr sync/atomic.SwapUintptr
extern function sync_atomic_swap_uintptr(ptr: &uintptr, new: uintptr) -> uintptr

//go:linkname sync_atomic_swap_pointer sync/atomic.SwapPointer
//go:nosplit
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

//go:linkname sync_atomic_compare_and_swap_uintptr sync/atomic.CompareAndSwapUintptr
extern function sync_atomic_compare_and_swap_uintptr(ptr: &uintptr, old: uintptr, new: uintptr) -> boolean

//go:linkname sync_atomic_compare_and_swap_pointer sync/atomic.CompareAndSwapPointer
//go:nosplit
function sync_atomic_compare_and_swap_pointer(ptr: &unsafe::Pointer, old: unsafe::Pointer, new: unsafe::Pointer) -> boolean {
    if write_barrier.enabled {
        atomicwb(ptr, new)
    }
    if goexperiment::CGO_CHECK2 {
        cgo_check_ptr_write(ptr, new)
    }
    return sync_atomic_compare_and_swap_uintptr(noescape(ptr as unsafe::Pointer) as &uintptr, old as uintptr, new as uintptr)
}
