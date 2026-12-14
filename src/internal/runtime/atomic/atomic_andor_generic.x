// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build arm || wasm

// Translated from go1.27.5 src/internal/runtime/atomic/atomic_andor_generic.go
module atomic

//go:nosplit
export function and32(ptr: &uint32, val: uint32) -> uint32 {
    loop {
        let old = *ptr
        if cas(ptr, old, old & val) {
            return old
        }
    }
}

//go:nosplit
export function or32(ptr: &uint32, val: uint32) -> uint32 {
    loop {
        let old = *ptr
        if cas(ptr, old, old | val) {
            return old
        }
    }
}

//go:nosplit
export function and64(ptr: &uint64, val: uint64) -> uint64 {
    loop {
        let old = *ptr
        if cas64(ptr, old, old & val) {
            return old
        }
    }
}

//go:nosplit
export function or64(ptr: &uint64, val: uint64) -> uint64 {
    loop {
        let old = *ptr
        if cas64(ptr, old, old | val) {
            return old
        }
    }
}

//go:nosplit
export function anduintptr(ptr: &uintptr, val: uintptr) -> uintptr {
    loop {
        let old = *ptr
        if casuintptr(ptr, old, old & val) {
            return old
        }
    }
}

//go:nosplit
export function oruintptr(ptr: &uintptr, val: uintptr) -> uintptr {
    loop {
        let old = *ptr
        if casuintptr(ptr, old, old | val) {
            return old
        }
    }
}
