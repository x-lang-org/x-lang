// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// TODO(neelance): implement with actual atomic operations as soon as threads are available
// See https://github.com/WebAssembly/design/issues/1073

// Translated from go1.27.5 src/internal/runtime/atomic/atomic_wasm.go
module atomic

import unsafe

//go:nosplit
//go:noinline
export function load(ptr: &uint32) -> uint32 {
    return *ptr
}

//go:nosplit
//go:noinline
export function loadp(ptr: unsafe::Pointer) -> unsafe::Pointer {
    return *(ptr as &unsafe::Pointer)
}

//go:linkname load_acq internal/runtime/atomic.LoadAcq
//go:nosplit
//go:noinline
export function load_acq(ptr: &uint32) -> uint32 {
    return *ptr
}

//go:linkname load_acq64 internal/runtime/atomic.LoadAcq64
//go:nosplit
//go:noinline
export function load_acq64(ptr: &uint64) -> uint64 {
    return *ptr
}

//go:linkname load_acquintptr internal/runtime/atomic.LoadAcquintptr
//go:nosplit
//go:noinline
export function load_acquintptr(ptr: &uintptr) -> uintptr {
    return *ptr
}

//go:linkname load8 internal/runtime/atomic.Load8
//go:nosplit
//go:noinline
export function load8(ptr: &uint8) -> uint8 {
    return *ptr
}

//go:nosplit
//go:noinline
export function load64(ptr: &uint64) -> uint64 {
    return *ptr
}

//go:nosplit
//go:noinline
export function xadd(mutable ptr: &uint32, delta: int32) -> uint32 {
    let new = *ptr + (delta as uint32)
    *ptr = new
    return new
}

//go:nosplit
//go:noinline
export function xadd64(mutable ptr: &uint64, delta: int64) -> uint64 {
    let new = *ptr + (delta as uint64)
    *ptr = new
    return new
}

//go:nosplit
//go:noinline
export function xadduintptr(mutable ptr: &uintptr, delta: uintptr) -> uintptr {
    let new = *ptr + delta
    *ptr = new
    return new
}

//go:nosplit
//go:noinline
export function xchg(mutable ptr: &uint32, new: uint32) -> uint32 {
    let old = *ptr
    *ptr = new
    return old
}

//go:linkname xchg8 internal/runtime/atomic.Xchg8
//go:nosplit
export function xchg8(addr: &uint8, v: uint8) -> uint8 {
    return go_xchg8(addr, v)
}

//go:nosplit
//go:noinline
export function xchg64(mutable ptr: &uint64, new: uint64) -> uint64 {
    let old = *ptr
    *ptr = new
    return old
}

//go:linkname xchgint32 internal/runtime/atomic.Xchgint32
//go:nosplit
//go:noinline
export function xchgint32(mutable ptr: &int32, new: int32) -> int32 {
    let old = *ptr
    *ptr = new
    return old
}

//go:linkname xchgint64 internal/runtime/atomic.Xchgint64
//go:nosplit
//go:noinline
export function xchgint64(mutable ptr: &int64, new: int64) -> int64 {
    let old = *ptr
    *ptr = new
    return old
}

//go:nosplit
//go:noinline
export function xchguintptr(mutable ptr: &uintptr, new: uintptr) -> uintptr {
    let old = *ptr
    *ptr = new
    return old
}

//go:linkname and8 internal/runtime/atomic.And8
//go:nosplit
//go:noinline
export function and8(mutable ptr: &uint8, val: uint8) {
    *ptr = *ptr & val
}

//go:linkname or8 internal/runtime/atomic.Or8
//go:nosplit
//go:noinline
export function or8(mutable ptr: &uint8, val: uint8) {
    *ptr = *ptr | val
}

//go:linkname and_also internal/runtime/atomic.And
//go:nosplit
//go:noinline
export function and_also(mutable ptr: &uint32, val: uint32) {
    *ptr = *ptr & val
}

//go:linkname or_else internal/runtime/atomic.Or
//go:nosplit
//go:noinline
export function or_else(mutable ptr: &uint32, val: uint32) {
    *ptr = *ptr | val
}

//go:nosplit
//go:noinline
export function cas64(mutable ptr: &uint64, old: uint64, new: uint64) -> boolean {
    if *ptr == old {
        *ptr = new
        return true
    }
    return false
}

//go:nosplit
//go:noinline
export function store(mutable ptr: &uint32, val: uint32) {
    *ptr = val
}

//go:linkname store_rel internal/runtime/atomic.StoreRel
//go:nosplit
//go:noinline
export function store_rel(mutable ptr: &uint32, val: uint32) {
    *ptr = val
}

//go:linkname store_rel64 internal/runtime/atomic.StoreRel64
//go:nosplit
//go:noinline
export function store_rel64(mutable ptr: &uint64, val: uint64) {
    *ptr = val
}

//go:linkname store_reluintptr internal/runtime/atomic.StoreReluintptr
//go:nosplit
//go:noinline
export function store_reluintptr(mutable ptr: &uintptr, val: uintptr) {
    *ptr = val
}

//go:linkname store8 internal/runtime/atomic.Store8
//go:nosplit
//go:noinline
export function store8(mutable ptr: &uint8, val: uint8) {
    *ptr = val
}

//go:nosplit
//go:noinline
export function store64(mutable ptr: &uint64, val: uint64) {
    *ptr = val
}

//go:linkname storep_no_wb internal/runtime/atomic.StorepNoWB
// storep_no_wb performs *ptr = val atomically and without a write
// barrier.
// NO go:noescape annotation; see atomic_pointer.go.
export extern function storep_no_wb(ptr: unsafe::Pointer, val: unsafe::Pointer)

//go:nosplit
//go:noinline
export function casint32(mutable ptr: &int32, old: int32, new: int32) -> boolean {
    if *ptr == old {
        *ptr = new
        return true
    }
    return false
}

//go:nosplit
//go:noinline
export function casint64(mutable ptr: &int64, old: int64, new: int64) -> boolean {
    if *ptr == old {
        *ptr = new
        return true
    }
    return false
}

//go:nosplit
//go:noinline
export function cas(mutable ptr: &uint32, old: uint32, new: uint32) -> boolean {
    if *ptr == old {
        *ptr = new
        return true
    }
    return false
}

//go:linkname casp1 internal/runtime/atomic.Casp1
//go:nosplit
//go:noinline
export function casp1(mutable ptr: &unsafe::Pointer, old: unsafe::Pointer, new: unsafe::Pointer) -> boolean {
    if *ptr == old {
        *ptr = new
        return true
    }
    return false
}

//go:nosplit
//go:noinline
export function casuintptr(mutable ptr: &uintptr, old: uintptr, new: uintptr) -> boolean {
    if *ptr == old {
        *ptr = new
        return true
    }
    return false
}

//go:linkname cas_rel internal/runtime/atomic.CasRel
//go:nosplit
//go:noinline
export function cas_rel(mutable ptr: &uint32, old: uint32, new: uint32) -> boolean {
    if *ptr == old {
        *ptr = new
        return true
    }
    return false
}

//go:linkname storeint32 internal/runtime/atomic.Storeint32
//go:nosplit
//go:noinline
export function storeint32(mutable ptr: &int32, new: int32) {
    *ptr = new
}

//go:linkname storeint64 internal/runtime/atomic.Storeint64
//go:nosplit
//go:noinline
export function storeint64(mutable ptr: &int64, new: int64) {
    *ptr = new
}

//go:nosplit
//go:noinline
export function storeuintptr(mutable ptr: &uintptr, new: uintptr) {
    *ptr = new
}

//go:nosplit
//go:noinline
export function loaduintptr(ptr: &uintptr) -> uintptr {
    return *ptr
}

//go:linkname loaduint internal/runtime/atomic.Loaduint
//go:nosplit
//go:noinline
export function loaduint(ptr: &uint) -> uint {
    return *ptr
}

//go:linkname loadint32 internal/runtime/atomic.Loadint32
//go:nosplit
//go:noinline
export function loadint32(ptr: &int32) -> int32 {
    return *ptr
}

//go:linkname loadint64 internal/runtime/atomic.Loadint64
//go:nosplit
//go:noinline
export function loadint64(ptr: &int64) -> int64 {
    return *ptr
}

//go:linkname xaddint32 internal/runtime/atomic.Xaddint32
//go:nosplit
//go:noinline
export function xaddint32(mutable ptr: &int32, delta: int32) -> int32 {
    let new = *ptr + delta
    *ptr = new
    return new
}

//go:linkname xaddint64 internal/runtime/atomic.Xaddint64
//go:nosplit
//go:noinline
export function xaddint64(mutable ptr: &int64, delta: int64) -> int64 {
    let new = *ptr + delta
    *ptr = new
    return new
}
