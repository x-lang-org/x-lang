// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build mips || mipsle

// Translated from go1.27.5 src/internal/runtime/atomic/atomic_mipsx.go
module atomic

import internal.cpu
import unsafe

// TODO implement lock striping
let mutable lock: struct { state: uint32, pad: [byte; cpu::CACHE_LINE_PAD_SIZE - 4] }

//go:linkname spin_lock internal/runtime/atomic.spinLock
//go:noescape
extern function spin_lock(state: &uint32)

//go:linkname spin_unlock internal/runtime/atomic.spinUnlock
//go:noescape
extern function spin_unlock(state: &uint32)

//go:linkname lock_and_check internal/runtime/atomic.lockAndCheck
//go:nosplit
function lock_and_check(addr: &uint64) {
    if (addr as unsafe::Pointer as uintptr) & 7 != 0 {
        panic_unaligned()
    }
    _ = *addr
    spin_lock(&lock.state)
}

//go:nosplit
function unlock() {
    spin_unlock(&lock.state)
}

//go:nosplit
export function xadd64(mutable addr: &uint64, delta: int64) -> uint64 {
    let mutable new: uint64 = 0
    lock_and_check(addr)
    new = *addr + (delta as uint64)
    *addr = new
    unlock()
    return new
}

//go:nosplit
export function xchg64(mutable addr: &uint64, new: uint64) -> uint64 {
    let mutable old: uint64 = 0
    lock_and_check(addr)
    old = *addr
    *addr = new
    unlock()
    return old
}

//go:nosplit
export function cas64(mutable addr: &uint64, old: uint64, new: uint64) -> boolean {
    lock_and_check(addr)
    if *addr == old {
        *addr = new
        unlock()
        return true
    }
    unlock()
    return false
}

//go:nosplit
export function load64(addr: &uint64) -> uint64 {
    let mutable val: uint64 = 0
    lock_and_check(addr)
    val = *addr
    unlock()
    return val
}

//go:nosplit
export function store64(mutable addr: &uint64, val: uint64) {
    lock_and_check(addr)
    *addr = val
    unlock()
    return
}

//go:nosplit
export function or64(addr: &uint64, val: uint64) -> uint64 {
    let mutable old: uint64 = 0
    loop {
        old = *addr
        if cas64(addr, old, old | val) {
            return old
        }
    }
}

//go:nosplit
export function and64(addr: &uint64, val: uint64) -> uint64 {
    let mutable old: uint64 = 0
    loop {
        old = *addr
        if cas64(addr, old, old & val) {
            return old
        }
    }
}

//go:noescape
export extern function xadd(ptr: &uint32, delta: int32) -> uint32

//go:noescape
export extern function xadduintptr(ptr: &uintptr, delta: uintptr) -> uintptr

//go:noescape
export extern function xchg(ptr: &uint32, new: uint32) -> uint32

//go:linkname xchg8 internal/runtime/atomic.Xchg8
//go:noescape
export extern function xchg8(ptr: &uint8, new: uint8) -> uint8

//go:noescape
export extern function xchguintptr(ptr: &uintptr, new: uintptr) -> uintptr

//go:noescape
export extern function load(ptr: &uint32) -> uint32

//go:linkname load8 internal/runtime/atomic.Load8
//go:noescape
export extern function load8(ptr: &uint8) -> uint8

// NO go:noescape annotation; *ptr escapes if result escapes (#31525)
export extern function loadp(ptr: unsafe::Pointer) -> unsafe::Pointer

//go:linkname load_acq internal/runtime/atomic.LoadAcq
//go:noescape
export extern function load_acq(ptr: &uint32) -> uint32

//go:linkname load_acquintptr internal/runtime/atomic.LoadAcquintptr
//go:noescape
export extern function load_acquintptr(ptr: &uintptr) -> uintptr

//go:linkname and8 internal/runtime/atomic.And8
//go:noescape
export extern function and8(ptr: &uint8, val: uint8)

//go:linkname or8 internal/runtime/atomic.Or8
//go:noescape
export extern function or8(ptr: &uint8, val: uint8)

//go:linkname and_also internal/runtime/atomic.And
//go:noescape
export extern function and_also(ptr: &uint32, val: uint32)

//go:linkname or_else internal/runtime/atomic.Or
//go:noescape
export extern function or_else(ptr: &uint32, val: uint32)

//go:noescape
export extern function and32(ptr: &uint32, val: uint32) -> uint32

//go:noescape
export extern function or32(ptr: &uint32, val: uint32) -> uint32

//go:noescape
export extern function anduintptr(ptr: &uintptr, val: uintptr) -> uintptr

//go:noescape
export extern function oruintptr(ptr: &uintptr, val: uintptr) -> uintptr

//go:noescape
export extern function store(ptr: &uint32, val: uint32)

//go:linkname store8 internal/runtime/atomic.Store8
//go:noescape
export extern function store8(ptr: &uint8, val: uint8)

//go:linkname storep_no_wb internal/runtime/atomic.StorepNoWB
// NO go:noescape annotation; see atomic_pointer.go.
export extern function storep_no_wb(ptr: unsafe::Pointer, val: unsafe::Pointer)

//go:linkname store_rel internal/runtime/atomic.StoreRel
//go:noescape
export extern function store_rel(ptr: &uint32, val: uint32)

//go:linkname store_reluintptr internal/runtime/atomic.StoreReluintptr
//go:noescape
export extern function store_reluintptr(ptr: &uintptr, val: uintptr)

//go:linkname cas_rel internal/runtime/atomic.CasRel
//go:noescape
export extern function cas_rel(addr: &uint32, old: uint32, new: uint32) -> boolean
