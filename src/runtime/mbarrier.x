// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Garbage collector: write barriers.
//
// For the concurrent garbage collector, the Go compiler implements
// updates to pointer-valued fields that may be in heap objects by
// emitting calls to write barriers. The main write barrier for
// individual pointer writes is gcWriteBarrier and is implemented in
// assembly. This file contains write barrier entry points for bulk
// operations. See also mwbbuf.go.

// X 0.0.2 — src/runtime/mbarrier.x
module runtime

import internal.abi
import internal.goarch
import internal.goexperiment
import internal.runtime.sys
import unsafe

// typedmemmove copies a value of type typ to dst from src.
// Must be nosplit, see #16026.
// TODO: Perfect for go:nosplitrec since we can't have a safe point
// anywhere in the bulk barrier or memmove.
// typedmemmove should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/RomiChan/protobuf
// - github.com/segmentio/encoding
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname typedmemmove runtime.typedmemmove
//x:nosplit
function typedmemmove(mutable typ: &abi::Type, dst: unsafe::Pointer, src: unsafe::Pointer) {
    if dst == src {
        return
    }
    if write_barrier.enabled and typ.pointers() {
        bulk_barrier_pre_write(dst as uintptr, src as uintptr, typ.ptr_bytes, typ)
    }
    memmove_inner(dst, src, typ.size_)
    if goexperiment::CGO_CHECK2 {
        cgo_check_memmove2(typ, dst, src, 0, typ.size_)
    }
}

//x:linkname wb_zero runtime.wbZero
// wb_zero performs the write barrier operations necessary before
// zeroing a region of memory at address dst of type typ.
// Does not actually do the zeroing.
//x:nowritebarrierrec
//x:nosplit
function wb_zero(typ: &Type, dst: unsafe::Pointer) {
    bulk_barrier_pre_write(dst as uintptr, 0, typ.ptr_bytes, typ)
}

//x:linkname wb_move runtime.wbMove
// wb_move performs the write barrier operations necessary before
// copying a region of memory from src to dst of type typ.
// Does not actually do the copying.
//x:nowritebarrierrec
//x:nosplit
function wb_move(typ: &Type, dst: unsafe::Pointer, src: unsafe::Pointer) {
    bulk_barrier_pre_write(dst as uintptr, src as uintptr, typ.ptr_bytes, typ)
}

// reflect_typedmemmove is meant for package reflect,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - gitee.com/quant1x/gox
// - github.com/goccy/json
// - github.com/modern-go/reflect2
// - github.com/ugorji/go/codec
// - github.com/v2pro/plz
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname reflect_typedmemmove reflect.typedmemmove
function reflect_typedmemmove(typ: &Type, dst: unsafe::Pointer, src: unsafe::Pointer) {
    if RACEENABLED_inner {
        race_write_object_pc(typ, dst, sys::get_caller_pc(), abi::func_pcabi_internal(reflect_typedmemmove))
        race_read_object_pc(typ, src, sys::get_caller_pc(), abi::func_pcabi_internal(reflect_typedmemmove))
    }
    if MSANENABLED {
        msanwrite(dst, typ.size_)
        msanread(src, typ.size_)
    }
    if ASANENABLED {
        asanwrite(dst, typ.size_)
        asanread(src, typ.size_)
    }
    typedmemmove(typ, dst, src)
}

//x:linkname reflectlite_typedmemmove internal/reflectlite.typedmemmove
function reflectlite_typedmemmove(typ: &Type, dst: unsafe::Pointer, src: unsafe::Pointer) {
    reflect_typedmemmove(typ, dst, src)
}

//x:linkname maps_typedmemmove internal/runtime/maps.typedmemmove
function maps_typedmemmove(typ: &Type, dst: unsafe::Pointer, src: unsafe::Pointer) {
    typedmemmove(typ, dst, src)
}

// reflectcallmove is invoked by reflectcall to copy the return values
// out of the stack and into the heap, invoking the necessary write
// barriers. dst, src, and size describe the return value area to
// copy. typ describes the entire frame (not just the return values).
// typ may be nil, which indicates write barriers are not needed.
// It must be nosplit and must only call nosplit functions because the
// stack map of reflectcall is wrong.
//x:nosplit
function reflectcallmove(mutable typ: &Type, dst: unsafe::Pointer, src: unsafe::Pointer, size: uintptr, mutable regs: &abi::RegArgs) {
    if write_barrier.enabled and typ != nil and typ.pointers() and size >= goarch::PTR_SIZE {
        bulk_barrier_pre_write(dst as uintptr, src as uintptr, size, nil)
    }
    memmove_inner(dst, src, size)
    for i in 0..<regs.ints.length() {
        if regs.return_is_ptr.get(i) {
            regs.ptrs[i] = regs.ints[i] as unsafe::Pointer
        }
    }
}

// typedslicecopy should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/segmentio/encoding
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname typedslicecopy runtime.typedslicecopy
//x:nosplit
function typedslicecopy(typ: &Type, dst_ptr: unsafe::Pointer, dst_len: integer, src_ptr: unsafe::Pointer, src_len: integer) -> integer {
    let mutable n = dst_len
    if n > src_len {
        n = src_len
    }
    if n == 0 {
        return 0
    }
    if RACEENABLED_inner {
        let callerpc = sys::get_caller_pc()
        let pc = abi::func_pcabi_internal(slicecopy)
        racewriterangepc(dst_ptr, (n as uintptr) * typ.size_, callerpc, pc)
        racereadrangepc(src_ptr, (n as uintptr) * typ.size_, callerpc, pc)
    }
    if MSANENABLED {
        msanwrite(dst_ptr, (n as uintptr) * typ.size_)
        msanread(src_ptr, (n as uintptr) * typ.size_)
    }
    if ASANENABLED {
        asanwrite(dst_ptr, (n as uintptr) * typ.size_)
        asanread(src_ptr, (n as uintptr) * typ.size_)
    }
    if goexperiment::CGO_CHECK2 {
        cgo_check_slice_copy(typ, dst_ptr, src_ptr, n)
    }
    if dst_ptr == src_ptr {
        return n
    }
    let size = (n as uintptr) * typ.size_
    if write_barrier.enabled {
        let pwsize = size - typ.size_ + typ.ptr_bytes
        bulk_barrier_pre_write(dst_ptr as uintptr, src_ptr as uintptr, pwsize, typ)
    }
    memmove_inner(dst_ptr, src_ptr, size)
    return n
}

// reflect_typedslicecopy is meant for package reflect,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - gitee.com/quant1x/gox
// - github.com/modern-go/reflect2
// - github.com/RomiChan/protobuf
// - github.com/segmentio/encoding
// - github.com/v2pro/plz
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname reflect_typedslicecopy reflect.typedslicecopy
function reflect_typedslicecopy(mutable elem_type: &Type, dst: Slice, src: Slice) -> integer {
    if not elem_type.pointers() {
        return slicecopy(dst.array, dst.len, src.array, src.len, elem_type.size_)
    }
    return typedslicecopy(elem_type, dst.array, dst.len, src.array, src.len)
}

// typedmemclr clears the typed memory at ptr with type typ. The
// memory at ptr must already be initialized (and hence in type-safe
// state). If the memory is being initialized for the first time, see
// memclrNoHeapPointers.
// If the caller knows that typ has pointers, it can alternatively
// call memclrHasPointers.
// TODO: A "go:nosplitrec" annotation would be perfect for this.
//x:nosplit
function typedmemclr(mutable typ: &Type, ptr: unsafe::Pointer) {
    if write_barrier.enabled and typ.pointers() {
        bulk_barrier_pre_write(ptr as uintptr, 0, typ.ptr_bytes, typ)
    }
    memclr_no_heap_pointers_inner(ptr, typ.size_)
}

// reflect_typedmemclr is meant for package reflect,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/ugorji/go/codec
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname reflect_typedmemclr reflect.typedmemclr
function reflect_typedmemclr(typ: &Type, ptr: unsafe::Pointer) {
    typedmemclr(typ, ptr)
}

//x:linkname maps_typedmemclr internal/runtime/maps.typedmemclr
function maps_typedmemclr(typ: &Type, ptr: unsafe::Pointer) {
    typedmemclr(typ, ptr)
}

//x:linkname reflect_typedmemclrpartial reflect.typedmemclrpartial
function reflect_typedmemclrpartial(mutable typ: &Type, ptr: unsafe::Pointer, off: uintptr, size: uintptr) {
    if write_barrier.enabled and typ.pointers() {
        bulk_barrier_pre_write(ptr as uintptr, 0, size, nil)
    }
    memclr_no_heap_pointers_inner(ptr, size)
}

//x:linkname reflect_typedarrayclear reflect.typedarrayclear
function reflect_typedarrayclear(mutable typ: &Type, ptr: unsafe::Pointer, len: integer) {
    let size = typ.size_ * (len as uintptr)
    if write_barrier.enabled and typ.pointers() {
        bulk_barrier_pre_write(ptr as uintptr, 0, size, typ)
    }
    memclr_no_heap_pointers_inner(ptr, size)
}

// memclr_has_pointers clears n bytes of typed memory starting at ptr.
// The caller must ensure that the type of the object at ptr has
// pointers, usually by checking typ.PtrBytes. However, ptr
// does not have to point to the start of the allocation.
// memclrHasPointers should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/bytedance/sonic
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname memclr_has_pointers runtime.memclrHasPointers
//x:nosplit
function memclr_has_pointers(ptr: unsafe::Pointer, n: uintptr) {
    bulk_barrier_pre_write(ptr as uintptr, 0, n, nil)
    memclr_no_heap_pointers_inner(ptr, n)
}
