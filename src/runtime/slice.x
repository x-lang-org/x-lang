// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/runtime/slice.x
module runtime

import internal.abi
import internal.goarch
import internal.goexperiment
import internal.runtime.math
import internal.runtime.sys
import unsafe

struct Slice {
    array: unsafe::Pointer,
    len: integer,
    cap: integer,
}

// A notInHeapSlice is a slice backed by internal/runtime/sys.NotInHeap memory.
struct NotInHeapSlice {
    array: &NotInHeap,
    len: integer,
    cap: integer,
}

function panicmakeslicelen() {
    panic("makeslice: len out of range" as ErrorString)
}

function panicmakeslicecap() {
    panic("makeslice: cap out of range" as ErrorString)
}

// makeslicecopy allocates a slice of "tolen" elements of type "et",
// then copies "fromlen" elements of type "et" into that new allocation from "from".
function makeslicecopy(mutable et: &Type, tolen: integer, fromlen: integer, from: unsafe::Pointer) -> unsafe::Pointer {
    let mutable tomem: uintptr = 0
    let mutable copymem: uintptr = 0
    if tolen as uintptr > fromlen as uintptr {
        let mutable overflow: boolean = false
        (tomem, overflow) = math::mul_uintptr(et.size_, tolen as uintptr)
        if overflow or tomem > MAX_ALLOC or tolen < 0 {
            panicmakeslicelen()
        }
        copymem = et.size_ * (fromlen as uintptr)
    } else {
        tomem = et.size_ * (tolen as uintptr)
        copymem = tomem
    }
    let mutable to: unsafe::Pointer = nil
    if not et.pointers() {
        to = mallocgc(tomem, nil, false)
        if copymem < tomem {
            memclr_no_heap_pointers_inner(add(to, copymem), tomem - copymem)
        }
    } else {
        to = mallocgc(tomem, et, true)
        if copymem > 0 and write_barrier.enabled {
            bulk_barrier_pre_write_src_only(to as uintptr, from as uintptr, copymem, et)
        }
    }
    if RACEENABLED_inner {
        let callerpc = sys::get_caller_pc()
        let pc = abi::func_pcabi_internal(makeslicecopy)
        racereadrangepc(from, copymem, callerpc, pc)
    }
    if MSANENABLED {
        msanread(from, copymem)
    }
    if ASANENABLED {
        asanread(from, copymem)
    }
    memmove_inner(to, from, copymem)
    return to
}

// makeslice should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/bytedance/sonic
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname makeslice runtime.makeslice
function makeslice(et: &Type, len: integer, cap: integer) -> unsafe::Pointer {
    let (mem, overflow) = math::mul_uintptr(et.size_, cap as uintptr)
    if overflow or mem > MAX_ALLOC or len < 0 or len > cap {
        let (mem, overflow) = math::mul_uintptr(et.size_, len as uintptr)
        if overflow or mem > MAX_ALLOC or len < 0 {
            panicmakeslicelen()
        }
        panicmakeslicecap()
    }
    return mallocgc(mem, et, true)
}

function makeslice64(et: &Type, len64: int64, cap64: int64) -> unsafe::Pointer {
    let len = len64 as integer
    if len as int64 != len64 {
        panicmakeslicelen()
    }
    let cap = cap64 as integer
    if cap as int64 != cap64 {
        panicmakeslicecap()
    }
    return makeslice(et, len, cap)
}

// growslice allocates new backing store for a slice.
// arguments:
// oldPtr = pointer to the slice's backing array
// newLen = new length (= oldLen + num)
// oldCap = original slice's capacity.
// num = number of elements being added
// et = element type
// return values:
// newPtr = pointer to the new backing store
// newLen = same value as the argument
// newCap = capacity of the new backing store
// Requires that uint(newLen) > uint(oldCap).
// Assumes the original slice length is newLen - num
// A new backing store is allocated with space for at least newLen elements.
// Existing entries [0, oldLen) are copied over to the new backing store.
// Added entries [oldLen, newLen) are not initialized by growslice
// (although for pointer-containing element types, they are zeroed). They
// must be initialized by the caller.
// Trailing entries [newLen, newCap) are zeroed.
// growslice's odd calling convention makes the generated code that calls
// this function simpler. In particular, it accepts and returns the
// new length so that the old length is not live (does not need to be
// spilled/restored) and the new length is returned (also does not need
// to be spilled/restored).
// growslice should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/bytedance/sonic
// - github.com/chenzhuoyu/iasm
// - github.com/cloudwego/dynamicgo
// - github.com/ugorji/go/codec
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname growslice runtime.growslice
function growslice(old_ptr: unsafe::Pointer, new_len: integer, old_cap: integer, num: integer, mutable et: &Type) -> Slice {
    let old_len = new_len - num
    if RACEENABLED_inner {
        let callerpc = sys::get_caller_pc()
        racereadrangepc(old_ptr, (old_len * (et.size_ as integer)) as uintptr, callerpc, abi::func_pcabi_internal(growslice))
    }
    if MSANENABLED {
        msanread(old_ptr, (old_len * (et.size_ as integer)) as uintptr)
    }
    if ASANENABLED {
        asanread(old_ptr, (old_len * (et.size_ as integer)) as uintptr)
    }
    if new_len < 0 {
        panic("growslice: len out of range" as ErrorString)
    }
    if et.size_ == 0 {
        return Slice { array: (&zerobase) as unsafe::Pointer, len: new_len, cap: new_len }
    }
    let mutable newcap = nextslicecap(new_len, old_cap)
    let mutable overflow: boolean = false
    let mutable lenmem: uintptr = 0
    let mutable newlenmem: uintptr = 0
    let mutable capmem: uintptr = 0
    let noscan = not et.pointers()
    when {
        et.size_ == 1 => {
            lenmem = old_len as uintptr
            newlenmem = new_len as uintptr
            capmem = roundupsize(newcap as uintptr, noscan)
            overflow = newcap as uintptr > MAX_ALLOC
            newcap = capmem as integer
        }
        et.size_ == goarch::PTR_SIZE => {
            lenmem = (old_len as uintptr) * goarch::PTR_SIZE
            newlenmem = (new_len as uintptr) * goarch::PTR_SIZE
            capmem = roundupsize((newcap as uintptr) * goarch::PTR_SIZE, noscan)
            overflow = newcap as uintptr > MAX_ALLOC / goarch::PTR_SIZE
            newcap = (capmem / goarch::PTR_SIZE) as integer
        }
        is_power_of_two(et.size_) => {
            let mutable shift: uintptr = 0
            if goarch::PTR_SIZE == 8 {
                shift = (sys::trailing_zeros64(et.size_ as uint64) as uintptr) & 63
            } else {
                shift = (sys::trailing_zeros32(et.size_ as uint32) as uintptr) & 31
            }
            lenmem = (old_len as uintptr) << shift
            newlenmem = (new_len as uintptr) << shift
            capmem = roundupsize((newcap as uintptr) << shift, noscan)
            overflow = newcap as uintptr > MAX_ALLOC >> shift
            newcap = (capmem >> shift) as integer
            capmem = (newcap as uintptr) << shift
        }
        _ => {
            lenmem = (old_len as uintptr) * et.size_
            newlenmem = (new_len as uintptr) * et.size_
            (capmem, overflow) = math::mul_uintptr(et.size_, newcap as uintptr)
            capmem = roundupsize(capmem, noscan)
            newcap = (capmem / et.size_) as integer
            capmem = (newcap as uintptr) * et.size_
        }
    }
    if overflow or capmem > MAX_ALLOC {
        panic("growslice: len out of range" as ErrorString)
    }
    let mutable p: unsafe::Pointer = nil
    if not et.pointers() {
        p = mallocgc(capmem, nil, false)
        memclr_no_heap_pointers_inner(add(p, newlenmem), capmem - newlenmem)
    } else {
        p = mallocgc(capmem, et, true)
        if lenmem > 0 and write_barrier.enabled {
            bulk_barrier_pre_write_src_only(p as uintptr, old_ptr as uintptr, lenmem - et.size_ + et.ptr_bytes, et)
        }
    }
    memmove_inner(p, old_ptr, lenmem)
    return Slice { array: p, len: new_len, cap: newcap }
}

//x:linkname growslice_no_alias runtime.growsliceNoAlias
// growslice_no_alias is like growslice but only for the case where
// we know that oldPtr is not aliased.
// In other words, the caller must know that there are no other references
// to the backing memory of the slice being grown aside from the slice header
// that will be updated with new backing memory when growsliceNoAlias
// returns, and therefore oldPtr must be the only pointer to its referent
// aside from the slice header updated by the returned slice.
// In addition, oldPtr must point to the start of the allocation and match
// the pointer that was returned by mallocgc. In particular, oldPtr must not
// be an interior pointer, such as after a reslice.
// See freegc for details.
function growslice_no_alias(old_ptr: unsafe::Pointer, new_len: integer, old_cap: integer, num: integer, mutable et: &Type) -> Slice {
    let s = growslice(old_ptr, new_len, old_cap, num, et)
    if goexperiment::RUNTIME_FREEGC and old_ptr != nil and old_ptr != s.array {
        {
            let gp = getg_inner()
            if old_ptr as uintptr < gp.stack.lo or gp.stack.hi <= old_ptr as uintptr {
                let noscan = not et.pointers()
                freegc_inner(old_ptr, (old_cap as uintptr) * et.size_, noscan)
            }
        }
    }
    return s
}

// nextslicecap computes the next appropriate slice length.
function nextslicecap(new_len: integer, old_cap: integer) -> integer {
    let mutable newcap = old_cap
    let doublecap = newcap + newcap
    if new_len > doublecap {
        return new_len
    }
    const THRESHOLD = 256
    if old_cap < THRESHOLD {
        return doublecap
    }
    loop {
        newcap += (newcap + 3 * THRESHOLD) >> 2
        if newcap as uint >= new_len as uint {
            break
        }
    }
    if newcap <= 0 {
        return new_len
    }
    return newcap
}

// reflect_growslice should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/cloudwego/dynamicgo
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//x:linkname reflect_growslice reflect.growslice
function reflect_growslice(mutable et: &Type, old: Slice, mutable num: integer) -> Slice {
    num -= old.cap - old.len
    let mutable new = growslice(old.array, old.cap + num, old.cap, num, et)
    if not et.pointers() {
        let oldcapmem = (old.cap as uintptr) * et.size_
        let newlenmem = (new.len as uintptr) * et.size_
        memclr_no_heap_pointers_inner(add(new.array, oldcapmem), newlenmem - oldcapmem)
    }
    new.len = old.len
    return new
}

//x:linkname is_power_of_two runtime.isPowerOfTwo
function is_power_of_two(x: uintptr) -> boolean {
    return x & (x - 1) == 0
}

// slicecopy is used to copy from a string or slice of pointerless elements into a slice.
function slicecopy(to_ptr: unsafe::Pointer, to_len: integer, from_ptr: unsafe::Pointer, from_len: integer, width: uintptr) -> integer {
    if from_len == 0 or to_len == 0 {
        return 0
    }
    let mutable n = from_len
    if to_len < n {
        n = to_len
    }
    if width == 0 {
        return n
    }
    let size = (n as uintptr) * width
    if RACEENABLED_inner {
        let callerpc = sys::get_caller_pc()
        let pc = abi::func_pcabi_internal(slicecopy)
        racereadrangepc(from_ptr, size, callerpc, pc)
        racewriterangepc(to_ptr, size, callerpc, pc)
    }
    if MSANENABLED {
        msanread(from_ptr, size)
        msanwrite(to_ptr, size)
    }
    if ASANENABLED {
        asanread(from_ptr, size)
        asanwrite(to_ptr, size)
    }
    if size == 1 {
        *(to_ptr as &byte) = *(from_ptr as &byte)
    } else {
        memmove_inner(to_ptr, from_ptr, size)
    }
    return n
}

//x:linkname bytealg_make_no_zero internal/bytealg.MakeNoZero
function bytealg_make_no_zero(len: integer) -> [byte] {
    if len as uintptr > MAX_ALLOC {
        panicmakeslicelen()
    }
    let cap = roundupsize(len as uintptr, true)
    return unsafe::slice(mallocgc(cap, nil, false) as &byte, cap)[..<len]
}

//x:linkname move_slice runtime.moveSlice
// move_slice copies the input slice to the heap and returns it.
// et is the element type of the slice.
function move_slice(et: &Type, mutable old: unsafe::Pointer, len: integer, cap: integer) -> (unsafe::Pointer, integer, integer) {
    if cap == 0 {
        if old != nil {
            old = (&zerobase) as unsafe::Pointer
        }
        return (old, 0, 0)
    }
    let capmem = (cap as uintptr) * et.size_
    let new = mallocgc(capmem, et, true)
    bulk_barrier_pre_write_src_only(new as uintptr, old as uintptr, capmem, et)
    memmove_inner(new, old, capmem)
    return (new, len, cap)
}

//x:linkname move_slice_no_scan runtime.moveSliceNoScan
// move_slice_no_scan is like moveSlice except the element type is known to
// not have any pointers. We instead pass in the size of the element.
function move_slice_no_scan(elem_size: uintptr, mutable old: unsafe::Pointer, len: integer, cap: integer) -> (unsafe::Pointer, integer, integer) {
    if cap == 0 {
        if old != nil {
            old = (&zerobase) as unsafe::Pointer
        }
        return (old, 0, 0)
    }
    let capmem = (cap as uintptr) * elem_size
    let new = mallocgc(capmem, nil, false)
    memmove_inner(new, old, capmem)
    return (new, len, cap)
}

//x:linkname move_slice_no_cap runtime.moveSliceNoCap
// move_slice_no_cap is like moveSlice, but can pick any appropriate capacity
// for the returned slice.
// Elements between len and cap in the returned slice will be zeroed.
function move_slice_no_cap(et: &Type, mutable old: unsafe::Pointer, len: integer) -> (unsafe::Pointer, integer, integer) {
    if len == 0 {
        if old != nil {
            old = (&zerobase) as unsafe::Pointer
        }
        return (old, 0, 0)
    }
    let lenmem = (len as uintptr) * et.size_
    let capmem = roundupsize(lenmem, false)
    let cap = capmem / et.size_
    let new = mallocgc(cap * et.size_, et, true)
    bulk_barrier_pre_write_src_only(new as uintptr, old as uintptr, lenmem, et)
    memmove_inner(new, old, lenmem)
    return (new, len, cap as integer)
}

//x:linkname move_slice_no_cap_no_scan runtime.moveSliceNoCapNoScan
// move_slice_no_cap_no_scan is a combination of moveSliceNoScan and moveSliceNoCap.
function move_slice_no_cap_no_scan(elem_size: uintptr, mutable old: unsafe::Pointer, len: integer) -> (unsafe::Pointer, integer, integer) {
    if len == 0 {
        if old != nil {
            old = (&zerobase) as unsafe::Pointer
        }
        return (old, 0, 0)
    }
    let lenmem = (len as uintptr) * elem_size
    let capmem = roundupsize(lenmem, true)
    let new = mallocgc(capmem, nil, false)
    memmove_inner(new, old, lenmem)
    if capmem > lenmem {
        memclr_no_heap_pointers_inner(add(new, lenmem), capmem - lenmem)
    }
    return (new, len, (capmem / elem_size) as integer)
}

//x:linkname growslice_buf runtime.growsliceBuf
// growslice_buf is like growslice, but we can use the given buffer
// as a backing store if we want. bufPtr must be on the stack.
function growslice_buf(old_ptr: unsafe::Pointer, new_len: integer, old_cap: integer, num: integer, mutable et: &Type, buf_ptr: unsafe::Pointer, buf_len: integer) -> Slice {
    if new_len > buf_len {
        return growslice(old_ptr, new_len, old_cap, num, et)
    }
    let old_len = new_len - num
    if old_ptr != buf_ptr and old_len != 0 {
        memmove_inner(buf_ptr, old_ptr, (old_len as uintptr) * et.size_)
    }
    let new_cap = (roundupsize((new_len as uintptr) * et.size_, not et.pointers()) / et.size_) as integer
    if new_len < new_cap {
        memclr_no_heap_pointers_inner(add(buf_ptr, (new_len as uintptr) * et.size_), ((new_cap - new_len) as uintptr) * et.size_)
    }
    return Slice { array: buf_ptr, len: new_len, cap: new_cap }
}

//x:linkname growslice_buf_no_alias runtime.growsliceBufNoAlias
// growslice_buf_no_alias is a combination of growsliceBuf and growsliceNoAlias.
// bufPtr must be on the stack.
function growslice_buf_no_alias(old_ptr: unsafe::Pointer, new_len: integer, old_cap: integer, num: integer, mutable et: &Type, buf_ptr: unsafe::Pointer, buf_len: integer) -> Slice {
    let s = growslice_buf(old_ptr, new_len, old_cap, num, et, buf_ptr, buf_len)
    if goexperiment::RUNTIME_FREEGC and old_ptr != buf_ptr and old_ptr != nil and old_ptr != s.array {
        let noscan = not et.pointers()
        freegc_inner(old_ptr, (old_cap as uintptr) * et.size_, noscan)
    }
    return s
}
