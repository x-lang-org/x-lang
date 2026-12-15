// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build loong64

// X 0.0.2 — src/internal/runtime/atomic/atomic_loong64.x
module atomic

import internal.cpu
import unsafe

const OFFSET_LOONG64_HAS_LAMCAS = unsafe::offsetof(cpu::loong64.has_lamcas)

const OFFSET_LOONG64_HAS_DBAR_HINTS = unsafe::offsetof(cpu::loong64.has_dbar_hints)

//x:noescape
export extern function xadd(ptr: &uint32, delta: int32) -> uint32

//x:noescape
export extern function xadd64(ptr: &uint64, delta: int64) -> uint64

//x:noescape
export extern function xadduintptr(ptr: &uintptr, delta: uintptr) -> uintptr

//x:linkname xchg8 internal/runtime/atomic.Xchg8
//x:noescape
export extern function xchg8(ptr: &uint8, new: uint8) -> uint8

//x:noescape
export extern function xchg(ptr: &uint32, new: uint32) -> uint32

//x:noescape
export extern function xchg64(ptr: &uint64, new: uint64) -> uint64

//x:noescape
export extern function xchguintptr(ptr: &uintptr, new: uintptr) -> uintptr

//x:noescape
export extern function load(ptr: &uint32) -> uint32

//x:linkname load8 internal/runtime/atomic.Load8
//x:noescape
export extern function load8(ptr: &uint8) -> uint8

//x:noescape
export extern function load64(ptr: &uint64) -> uint64

// NO go:noescape annotation; *ptr escapes if result escapes (#31525)
export extern function loadp(ptr: unsafe::Pointer) -> unsafe::Pointer

//x:linkname load_acq internal/runtime/atomic.LoadAcq
//x:noescape
export extern function load_acq(ptr: &uint32) -> uint32

//x:linkname load_acq64 internal/runtime/atomic.LoadAcq64
//x:noescape
export extern function load_acq64(ptr: &uint64) -> uint64

//x:linkname load_acquintptr internal/runtime/atomic.LoadAcquintptr
//x:noescape
export extern function load_acquintptr(ptr: &uintptr) -> uintptr

//x:linkname and8 internal/runtime/atomic.And8
//x:noescape
export extern function and8(ptr: &uint8, val: uint8)

//x:linkname and_also internal/runtime/atomic.And
//x:noescape
export extern function and_also(ptr: &uint32, val: uint32)

//x:linkname or8 internal/runtime/atomic.Or8
//x:noescape
export extern function or8(ptr: &uint8, val: uint8)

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
export extern function cas64(ptr: &uint64, old: uint64, new: uint64) -> boolean

//x:linkname cas_rel internal/runtime/atomic.CasRel
//x:noescape
export extern function cas_rel(ptr: &uint32, old: uint32, new: uint32) -> boolean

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
//x:noescape
export extern function store_rel(ptr: &uint32, val: uint32)

//x:linkname store_rel64 internal/runtime/atomic.StoreRel64
//x:noescape
export extern function store_rel64(ptr: &uint64, val: uint64)

//x:linkname store_reluintptr internal/runtime/atomic.StoreReluintptr
//x:noescape
export extern function store_reluintptr(ptr: &uintptr, val: uintptr)
