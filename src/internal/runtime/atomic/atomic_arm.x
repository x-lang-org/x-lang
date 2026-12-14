// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build arm

// Translated from go1.27.5 src/internal/runtime/atomic/atomic_arm.go
module atomic

import internal.cpu
import unsafe

const OFFSET_ARM_HAS_V7_ATOMICS = unsafe::offsetof(cpu::arm.has_v7_atomics)

struct Spinlock {
    v: uint32,
}

//go:nosplit
function (mutable l: &Spinlock).lock() {
    loop {
        if cas(&l.v, 0, 1) {
            return
        }
    }
}

//go:nosplit
function (mutable l: &Spinlock).unlock() {
    store(&l.v, 0)
}

let mutable locktab: [struct { l: Spinlock, pad: [byte; 28] }; 57] = ([struct { l: Spinlock, pad: [byte; 28] }; 57])::zero()

function addr_lock(addr: &uint64) -> &Spinlock {
    return &locktab[((addr as unsafe::Pointer as uintptr) >> 3) % (locktab.length() as uintptr)].l
}

// Atomic add and return new value.
//go:nosplit
export function xadd(val: &uint32, delta: int32) -> uint32 {
    loop {
        let oval = *val
        let nval = oval + (delta as uint32)
        if cas(val, oval, nval) {
            return nval
        }
    }
}

//go:noescape
export extern function xadduintptr(ptr: &uintptr, delta: uintptr) -> uintptr

//go:nosplit
export function xchg(addr: &uint32, v: uint32) -> uint32 {
    loop {
        let old = *addr
        if cas(addr, old, v) {
            return old
        }
    }
}

//go:noescape
export extern function xchg8(addr: &uint8, v: uint8) -> uint8

//go:nosplit
export function xchguintptr(addr: &uintptr, v: uintptr) -> uintptr {
    return xchg(addr as unsafe::Pointer as &uint32, v as uint32) as uintptr
}

// Not noescape -- it installs a pointer to addr.
export extern function storep_no_wb(addr: unsafe::Pointer, v: unsafe::Pointer)

//go:noescape
export extern function store(addr: &uint32, v: uint32)

//go:noescape
export extern function store_rel(addr: &uint32, v: uint32)

//go:noescape
export extern function store_reluintptr(addr: &uintptr, v: uintptr)

//go:nosplit
function go_cas64(mutable addr: &uint64, old: uint64, new: uint64) -> boolean {
    if (addr as unsafe::Pointer as uintptr) & 7 != 0 {
        *(nil as &integer) = 0
    }
    _ = *addr
    let mutable ok: boolean = false
    addr_lock(addr).lock()
    if *addr == old {
        *addr = new
        ok = true
    }
    addr_lock(addr).unlock()
    return ok
}

//go:nosplit
function go_xadd64(mutable addr: &uint64, delta: int64) -> uint64 {
    if (addr as unsafe::Pointer as uintptr) & 7 != 0 {
        *(nil as &integer) = 0
    }
    _ = *addr
    let mutable r: uint64 = 0
    addr_lock(addr).lock()
    r = *addr + (delta as uint64)
    *addr = r
    addr_lock(addr).unlock()
    return r
}

//go:nosplit
function go_xchg64(mutable addr: &uint64, v: uint64) -> uint64 {
    if (addr as unsafe::Pointer as uintptr) & 7 != 0 {
        *(nil as &integer) = 0
    }
    _ = *addr
    let mutable r: uint64 = 0
    addr_lock(addr).lock()
    r = *addr
    *addr = v
    addr_lock(addr).unlock()
    return r
}

//go:nosplit
function go_load64(addr: &uint64) -> uint64 {
    if (addr as unsafe::Pointer as uintptr) & 7 != 0 {
        *(nil as &integer) = 0
    }
    _ = *addr
    let mutable r: uint64 = 0
    addr_lock(addr).lock()
    r = *addr
    addr_lock(addr).unlock()
    return r
}

//go:nosplit
function go_store64(mutable addr: &uint64, v: uint64) {
    if (addr as unsafe::Pointer as uintptr) & 7 != 0 {
        *(nil as &integer) = 0
    }
    _ = *addr
    addr_lock(addr).lock()
    *addr = v
    addr_lock(addr).unlock()
}

//go:noescape
export extern function or8(addr: &uint8, v: uint8)

//go:nosplit
function go_or8(addr: &uint8, v: uint8) {
    let addr32 = ((addr as unsafe::Pointer as uintptr) & ~(3 as uintptr)) as unsafe::Pointer as &uint32
    let word = (v as uint32) << (((addr as unsafe::Pointer as uintptr) & 3) * 8)
    loop {
        let old = *addr32
        if cas(addr32, old, old | word) {
            return
        }
    }
}

//go:noescape
export extern function and8(addr: &uint8, v: uint8)

//go:nosplit
function go_and8(addr: &uint8, v: uint8) {
    let addr32 = ((addr as unsafe::Pointer as uintptr) & ~(3 as uintptr)) as unsafe::Pointer as &uint32
    let mutable word = (v as uint32) << (((addr as unsafe::Pointer as uintptr) & 3) * 8)
    let mask = (0xFF as uint32) << (((addr as unsafe::Pointer as uintptr) & 3) * 8)
    word |= ~mask
    loop {
        let old = *addr32
        if cas(addr32, old, old & word) {
            return
        }
    }
}

//go:nosplit
export function or_else(addr: &uint32, v: uint32) {
    loop {
        let old = *addr
        if cas(addr, old, old | v) {
            return
        }
    }
}

//go:nosplit
export function and_also(addr: &uint32, v: uint32) {
    loop {
        let old = *addr
        if cas(addr, old, old & v) {
            return
        }
    }
}

//go:nosplit
extern function armcas(ptr: &uint32, old: uint32, new: uint32) -> boolean

//go:noescape
export extern function load(addr: &uint32) -> uint32

// NO go:noescape annotation; *addr escapes if result escapes (#31525)
export extern function loadp(addr: unsafe::Pointer) -> unsafe::Pointer

//go:noescape
export extern function load8(addr: &uint8) -> uint8

//go:noescape
export extern function load_acq(addr: &uint32) -> uint32

//go:noescape
export extern function load_acquintptr(ptr: &uintptr) -> uintptr

//go:noescape
export extern function cas64(addr: &uint64, old: uint64, new: uint64) -> boolean

//go:noescape
export extern function cas_rel(addr: &uint32, old: uint32, new: uint32) -> boolean

//go:noescape
export extern function xadd64(addr: &uint64, delta: int64) -> uint64

//go:noescape
export extern function xchg64(addr: &uint64, v: uint64) -> uint64

//go:noescape
export extern function load64(addr: &uint64) -> uint64

//go:noescape
export extern function store8(addr: &uint8, v: uint8)

//go:noescape
export extern function store64(addr: &uint64, v: uint64)
