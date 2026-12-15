// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/runtime/pinner.x
module runtime

import internal.abi
import internal.runtime.atomic
import unsafe

// A Pinner is a set of Go objects each pinned to a fixed location in memory. The
// `Pinner.pin` method pins one object, while `Pinner.unpin` unpins all pinned
// objects.
// The purpose of a Pinner is two-fold.
// First, it allows C code to safely use Go pointers that have not been passed
// explicitly to the C code via a cgo call.
// For example, for safely interacting with a pointer stored inside of a struct
// whose pointer is passed to a C function.
// Second, it allows C memory to safely retain that Go pointer even after the
// cgo call returns, provided the object remains pinned.
// A Pinner arranges for its objects to be automatically unpinned some time after
// it becomes unreachable, so its referents will not leak. However, this means the
// Pinner itself must be kept alive across a cgo call, or as long as C retains a
// reference to the pinned Go pointers.
// Reusing a Pinner is safe, and in fact encouraged, to avoid the cost of
// initializing new Pinners on first use.
// The zero value of Pinner is ready to use.
export struct Pinner {
    pinner: &Pinner_inner,
}

// Pinner.pin pins a Go object, preventing it from being moved or freed by the garbage
// collector until the `Pinner.unpin` method has been called.
// A pointer to a pinned object can be directly stored in C memory or can be
// contained in Go memory passed to C functions. If the pinned object itself
// contains pointers to Go objects, these objects must be pinned separately if they
// are going to be accessed from C code.
// The argument must be a pointer of any type or an `unsafe::Pointer`.
// It's safe to call Pin on non-Go pointers, in which case Pin will do nothing.
export function (mutable p: &Pinner).pin(mutable pointer: any) {
    if p.pinner == nil {
        let mp = acquirem_inner()
        {
            let mutable pp = mp.p.ptr()
            if pp != nil {
                p.pinner = pp.pinner_cache
                pp.pinner_cache = nil
            }
        }
        releasem_inner(mp)
        if p.pinner == nil {
            p.pinner = &Pinner_inner {}
            p.pinner.refs = p.pinner.ref_store[..<0]
            set_finalizer(p.pinner, function(mutable i: &Pinner_inner) {
                if i.refs.length() != 0 {
                    i.unpin()
                    pinner_leak_panic()
                }
            })
        }
    }
    let ptr = pinner_get_ptr(&pointer)
    if set_pinned(ptr, true) {
        p.pinner.refs = p.pinner.refs.appending(ptr)
    }
}

// Pinner.unpin unpins all pinned objects of the `Pinner`.
// It's safe and encouraged to reuse a Pinner after calling Unpin.
export function (mutable p: &Pinner).unpin() {
    p.pinner.unpin()
    let mp = acquirem_inner()
    {
        let mutable pp = mp.p.ptr()
        if pp != nil and pp.pinner_cache == nil {
            pp.pinner_cache = p.pinner
            p.pinner = nil
        }
    }
    releasem_inner(mp)
}

const PINNER_SIZE = 64

const PINNER_REF_STORE_SIZE = (PINNER_SIZE - unsafe::sizeof(([unsafe::Pointer])::with_length(0))) / unsafe::sizeof(nil as unsafe::Pointer)

struct Pinner_inner {
    refs: [unsafe::Pointer],
    ref_store: [unsafe::Pointer; PINNER_REF_STORE_SIZE],
}

function (mutable p: &Pinner_inner).unpin() {
    if p == nil or p.refs == nil {
        return
    }
    for i in 0..<p.refs.length() {
        set_pinned(p.refs[i], false)
    }
    p.ref_store = ([unsafe::Pointer; PINNER_REF_STORE_SIZE])::zero()
    p.refs = p.ref_store[..<0]
}

//x:linkname pinner_get_ptr runtime.pinnerGetPtr
function pinner_get_ptr(i: &any) -> unsafe::Pointer {
    let e = eface_of(i)
    let mutable etyp = e.type
    if etyp == nil {
        panic("runtime.Pinner: argument is nil" as ErrorString)
    }
    {
        let kind = etyp.kind()
        if kind != abi::POINTER and kind != abi::UNSAFE_POINTER {
            panic(("runtime.Pinner: argument is not a pointer: " + to_r_type(etyp).string()) as ErrorString)
        }
    }
    if in_user_arena_chunk(e.data as uintptr) {
        panic("runtime.Pinner: object was allocated into an arena" as ErrorString)
    }
    return e.data
}

//x:linkname is_pinned_inner runtime.isPinned
// is_pinned_inner checks if a Go pointer is pinned.
// nosplit, because it's called from nosplit code in cgocheck.
//x:nosplit
function is_pinned_inner(ptr: unsafe::Pointer) -> boolean {
    let mutable span = span_of_heap(ptr as uintptr)
    if span == nil {
        return true
    }
    let mutable pinner_bits = span.get_pinner_bits()
    if pinner_bits == nil {
        return false
    }
    let obj_index = span.obj_index(ptr as uintptr)
    let mutable pin_state = pinner_bits.of_object(obj_index)
    keep_alive(ptr)
    return pin_state.is_pinned()
}

//x:linkname set_pinned runtime.setPinned
// set_pinned marks or unmarks a Go pointer as pinned, when the ptr is a Go pointer.
// It will be ignored while trying to pin a non-Go pointer.
// It will panic while trying to unpin a non-Go pointer,
// which should not happen in normal usage.
function set_pinned(ptr: unsafe::Pointer, pin: boolean) -> boolean {
    let mutable span = span_of_heap(ptr as uintptr)
    if span == nil {
        if not pin {
            panic("tried to unpin non-Go pointer" as ErrorString)
        }
        return false
    }
    let mp = acquirem_inner()
    span.ensure_swept()
    keep_alive(ptr)
    let obj_index = span.obj_index(ptr as uintptr)
    lock_inner(&span.speciallock)
    let mutable pinner_bits = span.get_pinner_bits()
    if pinner_bits == nil {
        pinner_bits = span.new_pinner_bits()
        span.set_pinner_bits(pinner_bits)
    }
    let mutable pin_state = pinner_bits.of_object(obj_index)
    if pin {
        if pin_state.is_pinned() {
            pin_state.set_multi_pinned(true)
            systemstack(function() {
                let offset = obj_index * span.elemsize
                span.inc_pin_counter(offset)
            })
        } else {
            pin_state.set_pinned(true)
        }
    } else {
        if pin_state.is_pinned() {
            if pin_state.is_multi_pinned() {
                let mutable exists: boolean = false
                systemstack(function() {
                    let offset = obj_index * span.elemsize
                    exists = span.dec_pin_counter(offset)
                })
                if not exists {
                    pin_state.set_multi_pinned(false)
                }
            } else {
                pin_state.set_pinned(false)
            }
        } else {
            throw("runtime.Pinner: object already unpinned")
        }
    }
    unlock_inner(&span.speciallock)
    releasem_inner(mp)
    return true
}

struct PinState {
    bytep: &uint8,
    byte_val: uint8,
    mask: uint8,
}

// nosplit, because it's called by isPinned, which is nosplit
//x:nosplit
function (v: &PinState).is_pinned() -> boolean {
    return v.byte_val & v.mask != 0
}

function (v: &PinState).is_multi_pinned() -> boolean {
    return v.byte_val & (v.mask << 1) != 0
}

function (mutable v: &PinState).set_pinned(val: boolean) {
    v.set(val, false)
}

function (mutable v: &PinState).set_multi_pinned(val: boolean) {
    v.set(val, true)
}

// PinState.set sets the pin bit of the pinState to val. If multipin is true, it
// sets/unsets the multipin bit instead.
function (v: &PinState).set(val: boolean, multipin: boolean) {
    let mutable mask = v.mask
    if multipin {
        mask <<= 1
    }
    if val {
        atomic::or8(v.bytep, mask)
    } else {
        atomic::and8(v.bytep, ~mask)
    }
}

// PinnerBits is the same type as gcBits but has different methods.
type PinnerBits = GcBits

// PinnerBits.of_object returns the pinState of the n'th object.
// nosplit, because it's called by isPinned, which is nosplit
//x:nosplit
function (p: &PinnerBits).of_object(n: uintptr) -> PinState {
    let (bytep, mask) = (p as &GcBits).bitp(n * 2)
    let byte_val = atomic::load8(bytep)
    return PinState { bytep: bytep, byte_val: byte_val, mask: mask }
}

function (s: &Mspan).pinner_bit_size() -> uintptr {
    return div_round_up((s.nelems as uintptr) * 2, 8)
}

// Mspan.new_pinner_bits returns a pointer to 8 byte aligned bytes to be used for this
// span's pinner bits. newPinnerBits is used to mark objects that are pinned.
// They are copied when the span is swept.
function (s: &Mspan).new_pinner_bits() -> &PinnerBits {
    return new_mark_bits((s.nelems as uintptr) * 2) as &PinnerBits
}

// nosplit, because it's called by isPinned, which is nosplit
//x:nosplit
function (mutable s: &Mspan).get_pinner_bits() -> &PinnerBits {
    return atomic::loadp((&s.pinner_bits) as unsafe::Pointer) as &PinnerBits
}

function (mutable s: &Mspan).set_pinner_bits(p: &PinnerBits) {
    atomicstorep((&s.pinner_bits) as unsafe::Pointer, p as unsafe::Pointer)
}

// Mspan.refresh_pinner_bits replaces pinnerBits with a fresh copy in the arenas for the
// next GC cycle. If it does not contain any pinned objects, pinnerBits of the
// span is set to nil.
function (mutable s: &Mspan).refresh_pinner_bits() {
    let mutable p = s.get_pinner_bits()
    if p == nil {
        return
    }
    let mutable has_pins = false
    let bytes = align_up_inner(s.pinner_bit_size(), 8)
    for x in unsafe::slice((&p.x) as unsafe::Pointer as &uint64, bytes / 8) {
        if x != 0 {
            has_pins = true
            break
        }
    }
    if has_pins {
        let mutable new_pinner_bits = s.new_pinner_bits()
        memmove_inner((&new_pinner_bits.x) as unsafe::Pointer, (&p.x) as unsafe::Pointer, bytes)
        s.set_pinner_bits(new_pinner_bits)
    } else {
        s.set_pinner_bits(nil)
    }
}

// Mspan.inc_pin_counter is only called for multiple pins of the same object and records
// the _additional_ pins.
function (mutable span: &Mspan).inc_pin_counter(offset: uintptr) {
    let mutable rec: &SpecialPinCounter = nil
    let (mutable ref, exists) = span.special_find_splice_point(offset, KIND_SPECIAL_PIN_COUNTER)
    if not exists {
        lock_inner(&mheap_.speciallock)
        rec = mheap_.special_pin_counter_alloc.alloc() as &SpecialPinCounter
        unlock_inner(&mheap_.speciallock)
        rec.special.offset = offset
        rec.special.kind = KIND_SPECIAL_PIN_COUNTER
        rec.special.next = *ref
        *ref = rec as unsafe::Pointer as &Special
        span_has_specials(span)
    } else {
        rec = (*ref) as unsafe::Pointer as &SpecialPinCounter
    }
    rec.counter += 1
}

// Mspan.dec_pin_counter decreases the counter. If the counter reaches 0, the counter
// special is deleted and false is returned. Otherwise true is returned.
function (mutable span: &Mspan).dec_pin_counter(offset: uintptr) -> boolean {
    let (mutable ref, exists) = span.special_find_splice_point(offset, KIND_SPECIAL_PIN_COUNTER)
    if not exists {
        throw("runtime.Pinner: decreased non-existing pin counter")
    }
    let mutable counter = (*ref) as unsafe::Pointer as &SpecialPinCounter
    counter.counter -= 1
    if counter.counter == 0 {
        *ref = counter.special.next
        if span.specials == nil {
            span_has_no_specials(span)
        }
        lock_inner(&mheap_.speciallock)
        mheap_.special_pin_counter_alloc.free(counter as unsafe::Pointer)
        unlock_inner(&mheap_.speciallock)
        return false
    }
    return true
}

//x:linkname pinner_get_pin_counter runtime.pinnerGetPinCounter
// only for tests
function pinner_get_pin_counter(addr: unsafe::Pointer) -> &uintptr {
    let (_, mutable span, obj_index) = find_object(addr as uintptr, 0, 0)
    let offset = obj_index * span.elemsize
    let (t, exists) = span.special_find_splice_point(offset, KIND_SPECIAL_PIN_COUNTER)
    if not exists {
        return nil
    }
    let mutable counter = (*t) as unsafe::Pointer as &SpecialPinCounter
    return &counter.counter
}

//x:linkname pinner_leak_panic runtime.pinnerLeakPanic
// to be able to test that the GC panics when a pinned pointer is leaking, this
// panic function is a variable, that can be overwritten by a test.
let pinner_leak_panic = function() {
    panic("runtime.Pinner: found leaking pinned pointer; forgot to call Unpin()?" as ErrorString)
}
