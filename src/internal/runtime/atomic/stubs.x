// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !wasm

// X 0.0.1 — src/internal/runtime/atomic/stubs.x
module atomic

import unsafe

//x:noescape
export extern function cas(ptr: &uint32, old: uint32, new: uint32) -> boolean

//x:linkname casp1 internal/runtime/atomic.Casp1
// NO go:noescape annotation; see atomic_pointer.go.
export extern function casp1(ptr: &unsafe::Pointer, old: unsafe::Pointer, new: unsafe::Pointer) -> boolean

//x:noescape
export extern function casint32(ptr: &int32, old: int32, new: int32) -> boolean

//x:noescape
export extern function casint64(ptr: &int64, old: int64, new: int64) -> boolean

//x:noescape
export extern function casuintptr(ptr: &uintptr, old: uintptr, new: uintptr) -> boolean

//x:linkname storeint32 internal/runtime/atomic.Storeint32
//x:noescape
export extern function storeint32(ptr: &int32, new: int32)

//x:linkname storeint64 internal/runtime/atomic.Storeint64
//x:noescape
export extern function storeint64(ptr: &int64, new: int64)

//x:noescape
export extern function storeuintptr(ptr: &uintptr, new: uintptr)

//x:noescape
export extern function loaduintptr(ptr: &uintptr) -> uintptr

//x:linkname loaduint internal/runtime/atomic.Loaduint
//x:noescape
export extern function loaduint(ptr: &uint) -> uint

//x:linkname loadint32 internal/runtime/atomic.Loadint32
//x:noescape
export extern function loadint32(ptr: &int32) -> int32

//x:linkname loadint64 internal/runtime/atomic.Loadint64
//x:noescape
export extern function loadint64(ptr: &int64) -> int64

//x:linkname xaddint32 internal/runtime/atomic.Xaddint32
//x:noescape
export extern function xaddint32(ptr: &int32, delta: int32) -> int32

//x:linkname xaddint64 internal/runtime/atomic.Xaddint64
//x:noescape
export extern function xaddint64(ptr: &int64, delta: int64) -> int64

//x:linkname xchgint32 internal/runtime/atomic.Xchgint32
//x:noescape
export extern function xchgint32(ptr: &int32, new: int32) -> int32

//x:linkname xchgint64 internal/runtime/atomic.Xchgint64
//x:noescape
export extern function xchgint64(ptr: &int64, new: int64) -> int64
