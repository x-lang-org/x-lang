// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/internal/runtime/atomic/atomic_s390x.x
module atomic

import unsafe

//x:nosplit
//x:noinline
export function load(ptr: &uint32) -> uint32 {
    return *ptr
}

//x:nosplit
//x:noinline
export function loadp(ptr: unsafe::Pointer) -> unsafe::Pointer {
    return *(ptr as &unsafe::Pointer)
}

//x:linkname load8 internal/runtime/atomic.Load8
//x:nosplit
//x:noinline
export function load8(ptr: &uint8) -> uint8 {
    return *ptr
}

//x:nosplit
//x:noinline
export function load64(ptr: &uint64) -> uint64 {
    return *ptr
}

//x:linkname load_acq internal/runtime/atomic.LoadAcq
//x:nosplit
//x:noinline
export function load_acq(ptr: &uint32) -> uint32 {
    return *ptr
}

//x:linkname load_acq64 internal/runtime/atomic.LoadAcq64
//x:nosplit
//x:noinline
export function load_acq64(ptr: &uint64) -> uint64 {
    return *ptr
}

//x:linkname load_acquintptr internal/runtime/atomic.LoadAcquintptr
//x:nosplit
//x:noinline
export function load_acquintptr(ptr: &uintptr) -> uintptr {
    return *ptr
}

//x:noescape
export extern function store(ptr: &uint32, val: uint32)

//x:linkname store8 internal/runtime/atomic.Store8
//x:noescape
export extern function store8(ptr: &uint8, val: uint8)

//x:noescape
export extern function store64(ptr: &uint64, val: uint64)

//x:linkname storep_no_wb internal/runtime/atomic.StorepNoWB
// NO go:noescape annotation; see atomic_pointer.go.
export extern function storep_no_wb(ptr: unsafe::Pointer, val: unsafe::Pointer)

//x:linkname store_rel internal/runtime/atomic.StoreRel
//x:nosplit
//x:noinline
export function store_rel(mutable ptr: &uint32, val: uint32) {
    *ptr = val
}

//x:linkname store_rel64 internal/runtime/atomic.StoreRel64
//x:nosplit
//x:noinline
export function store_rel64(mutable ptr: &uint64, val: uint64) {
    *ptr = val
}

//x:linkname store_reluintptr internal/runtime/atomic.StoreReluintptr
//x:nosplit
//x:noinline
export function store_reluintptr(mutable ptr: &uintptr, val: uintptr) {
    *ptr = val
}

//x:linkname and8 internal/runtime/atomic.And8
//x:noescape
export extern function and8(ptr: &uint8, val: uint8)

//x:linkname or8 internal/runtime/atomic.Or8
//x:noescape
export extern function or8(ptr: &uint8, val: uint8)

//x:linkname and_also internal/runtime/atomic.And
//x:noescape
export extern function and_also(ptr: &uint32, val: uint32)

//x:linkname or_else internal/runtime/atomic.Or
//x:noescape
export extern function or_else(ptr: &uint32, val: uint32)

//x:noescape
export extern function and32(ptr: &uint32, val: uint32) -> uint32

//x:noescape
export extern function or32(ptr: &uint32, val: uint32) -> uint32

//x:noescape
export extern function and64(ptr: &uint64, val: uint64) -> uint64

//x:noescape
export extern function or64(ptr: &uint64, val: uint64) -> uint64

//x:noescape
export extern function anduintptr(ptr: &uintptr, val: uintptr) -> uintptr

//x:noescape
export extern function oruintptr(ptr: &uintptr, val: uintptr) -> uintptr

//x:noescape
export extern function xadd(ptr: &uint32, delta: int32) -> uint32

//x:noescape
export extern function xadd64(ptr: &uint64, delta: int64) -> uint64

//x:noescape
export extern function xadduintptr(ptr: &uintptr, delta: uintptr) -> uintptr

//x:noescape
export extern function xchg(ptr: &uint32, new: uint32) -> uint32

//x:linkname xchg8 internal/runtime/atomic.Xchg8
//x:nosplit
export function xchg8(addr: &uint8, v: uint8) -> uint8 {
    return go_xchg8(addr, v)
}

//x:noescape
export extern function xchg64(ptr: &uint64, new: uint64) -> uint64

//x:noescape
export extern function xchguintptr(ptr: &uintptr, new: uintptr) -> uintptr

//x:noescape
export extern function cas64(ptr: &uint64, old: uint64, new: uint64) -> boolean

//x:linkname cas_rel internal/runtime/atomic.CasRel
//x:noescape
export extern function cas_rel(ptr: &uint32, old: uint32, new: uint32) -> boolean
