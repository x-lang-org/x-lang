// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build loong64

// Translated from go1.27.5 src/internal/runtime/atomic/atomic_loong64.go
module atomic

import internal.cpu
import unsafe

const OFFSET_LOONG64_HAS_LAMCAS = unsafe::offsetof(cpu::loong64.has_lamcas)

const OFFSET_LOONG64_HAS_DBAR_HINTS = unsafe::offsetof(cpu::loong64.has_dbar_hints)

//go:noescape
export extern function xadd(ptr: &uint32, delta: int32) -> uint32

//go:noescape
export extern function xadd64(ptr: &uint64, delta: int64) -> uint64

//go:noescape
export extern function xadduintptr(ptr: &uintptr, delta: uintptr) -> uintptr

//go:noescape
export extern function xchg8(ptr: &uint8, new: uint8) -> uint8

//go:noescape
export extern function xchg(ptr: &uint32, new: uint32) -> uint32

//go:noescape
export extern function xchg64(ptr: &uint64, new: uint64) -> uint64

//go:noescape
export extern function xchguintptr(ptr: &uintptr, new: uintptr) -> uintptr

//go:noescape
export extern function load(ptr: &uint32) -> uint32

//go:noescape
export extern function load8(ptr: &uint8) -> uint8

//go:noescape
export extern function load64(ptr: &uint64) -> uint64

// NO go:noescape annotation; *ptr escapes if result escapes (#31525)
export extern function loadp(ptr: unsafe::Pointer) -> unsafe::Pointer

//go:noescape
export extern function load_acq(ptr: &uint32) -> uint32

//go:noescape
export extern function load_acq64(ptr: &uint64) -> uint64

//go:noescape
export extern function load_acquintptr(ptr: &uintptr) -> uintptr

//go:noescape
export extern function and8(ptr: &uint8, val: uint8)

//go:noescape
export extern function and_also(ptr: &uint32, val: uint32)

//go:noescape
export extern function or8(ptr: &uint8, val: uint8)

//go:noescape
export extern function or_else(ptr: &uint32, val: uint32)

//go:noescape
export extern function and32(ptr: &uint32, val: uint32) -> uint32

//go:noescape
export extern function or32(ptr: &uint32, val: uint32) -> uint32

//go:noescape
export extern function and64(ptr: &uint64, val: uint64) -> uint64

//go:noescape
export extern function or64(ptr: &uint64, val: uint64) -> uint64

//go:noescape
export extern function anduintptr(ptr: &uintptr, val: uintptr) -> uintptr

//go:noescape
export extern function oruintptr(ptr: &uintptr, val: uintptr) -> uintptr

//go:noescape
export extern function cas64(ptr: &uint64, old: uint64, new: uint64) -> boolean

//go:noescape
export extern function cas_rel(ptr: &uint32, old: uint32, new: uint32) -> boolean

//go:noescape
export extern function store(ptr: &uint32, val: uint32)

//go:noescape
export extern function store8(ptr: &uint8, val: uint8)

//go:noescape
export extern function store64(ptr: &uint64, val: uint64)

// NO go:noescape annotation; see atomic_pointer.go.
export extern function storep_no_wb(ptr: unsafe::Pointer, val: unsafe::Pointer)

//go:noescape
export extern function store_rel(ptr: &uint32, val: uint32)

//go:noescape
export extern function store_rel64(ptr: &uint64, val: uint64)

//go:noescape
export extern function store_reluintptr(ptr: &uintptr, val: uintptr)
