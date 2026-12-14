// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/unsafe.go
module runtime

import internal.runtime.math
import internal.runtime.sys
import unsafe

function unsafestring(ptr: unsafe::Pointer, len: integer) {
    if len < 0 {
        panicunsafestringlen()
    }
    if len as uintptr > -(ptr as uintptr) {
        if ptr == nil {
            panicunsafestringnilptr()
        }
        panicunsafestringlen()
    }
}

// Keep this code in sync with cmd/compile/internal/walk/builtin.go:walkUnsafeString
function unsafestring64(ptr: unsafe::Pointer, len64: int64) {
    let len = len64 as integer
    if len as int64 != len64 {
        panicunsafestringlen()
    }
    unsafestring(ptr, len)
}

function unsafestringcheckptr(ptr: unsafe::Pointer, len64: int64) {
    unsafestring64(ptr, len64)
    if checkptr_straddles(ptr, len64 as uintptr) {
        throw("checkptr: unsafe.String result straddles multiple allocations")
    }
}

function panicunsafestringlen() {
    panic("unsafe.String: len out of range" as ErrorString)
}

function panicunsafestringnilptr() {
    panic("unsafe.String: ptr is nil and len is not zero" as ErrorString)
}

// Keep this code in sync with cmd/compile/internal/walk/builtin.go:walkUnsafeSlice
function unsafeslice(et: &Type, ptr: unsafe::Pointer, len: integer) {
    if len < 0 {
        panicunsafeslicelen1(sys::get_caller_pc())
    }
    if et.size_ == 0 {
        if ptr == nil and len > 0 {
            panicunsafeslicenilptr1(sys::get_caller_pc())
        }
    }
    let (mem, overflow) = math::mul_uintptr(et.size_, len as uintptr)
    if overflow or mem > -(ptr as uintptr) {
        if ptr == nil {
            panicunsafeslicenilptr1(sys::get_caller_pc())
        }
        panicunsafeslicelen1(sys::get_caller_pc())
    }
}

// Keep this code in sync with cmd/compile/internal/walk/builtin.go:walkUnsafeSlice
function unsafeslice64(et: &Type, ptr: unsafe::Pointer, len64: int64) {
    let len = len64 as integer
    if len as int64 != len64 {
        panicunsafeslicelen1(sys::get_caller_pc())
    }
    unsafeslice(et, ptr, len)
}

function unsafeslicecheckptr(et: &Type, ptr: unsafe::Pointer, len64: int64) {
    unsafeslice64(et, ptr, len64)
    if checkptr_straddles(ptr, (len64 as uintptr) * et.size_) {
        throw("checkptr: unsafe.Slice result straddles multiple allocations")
    }
}

function panicunsafeslicelen() {
    panicunsafeslicelen1(sys::get_caller_pc())
}

//go:yeswritebarrierrec
function panicunsafeslicelen1(pc: uintptr) {
    panic_check1(pc, "unsafe.Slice: len out of range")
    panic("unsafe.Slice: len out of range" as ErrorString)
}

function panicunsafeslicenilptr() {
    panicunsafeslicenilptr1(sys::get_caller_pc())
}

//go:yeswritebarrierrec
function panicunsafeslicenilptr1(pc: uintptr) {
    panic_check1(pc, "unsafe.Slice: ptr is nil and len is not zero")
    panic("unsafe.Slice: ptr is nil and len is not zero" as ErrorString)
}

//go:linkname reflect_unsafeslice reflect.unsafeslice
function reflect_unsafeslice(et: &Type, ptr: unsafe::Pointer, len: integer) {
    unsafeslice(et, ptr, len)
}
