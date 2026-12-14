// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !wasm

// Translated from go1.27.5 src/internal/runtime/atomic/stubs.go
module atomic

import unsafe

//go:noescape
export extern function cas(ptr: &uint32, old: uint32, new: uint32) -> boolean

// NO go:noescape annotation; see atomic_pointer.go.
export extern function casp1(ptr: &unsafe::Pointer, old: unsafe::Pointer, new: unsafe::Pointer) -> boolean

//go:noescape
export extern function casint32(ptr: &int32, old: int32, new: int32) -> boolean

//go:noescape
export extern function casint64(ptr: &int64, old: int64, new: int64) -> boolean

//go:noescape
export extern function casuintptr(ptr: &uintptr, old: uintptr, new: uintptr) -> boolean

//go:noescape
export extern function storeint32(ptr: &int32, new: int32)

//go:noescape
export extern function storeint64(ptr: &int64, new: int64)

//go:noescape
export extern function storeuintptr(ptr: &uintptr, new: uintptr)

//go:noescape
export extern function loaduintptr(ptr: &uintptr) -> uintptr

//go:noescape
export extern function loaduint(ptr: &uint) -> uint

//go:noescape
export extern function loadint32(ptr: &int32) -> int32

//go:noescape
export extern function loadint64(ptr: &int64) -> int64

//go:noescape
export extern function xaddint32(ptr: &int32, delta: int32) -> int32

//go:noescape
export extern function xaddint64(ptr: &int64, delta: int64) -> int64

//go:noescape
export extern function xchgint32(ptr: &int32, new: int32) -> int32

//go:noescape
export extern function xchgint64(ptr: &int64, new: int64) -> int64
