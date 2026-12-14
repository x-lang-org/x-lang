// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/sync/atomic/value.go
module atomic

import unsafe

// A Value provides an atomic load and store of a consistently typed value.
// The zero value for a Value returns nil from `Value.load`.
// Once `Value.store` has been called, a Value must not be copied.
// A Value must not be copied after first use.
export struct Value {
    v: any,
}

// EfaceWords is interface{} internal representation.
struct EfaceWords {
    typ: unsafe::Pointer,
    data: unsafe::Pointer,
}

// Value.load returns the value set by the most recent Store.
// It returns nil if there has been no call to Store for this Value.
export function (v: &Value).load() -> any {
    let mutable val: any = nil
    let mutable vp = v as unsafe::Pointer as &EfaceWords
    let typ = load_pointer(&vp.typ)
    if typ == nil or typ == (&first_store_in_progress) as unsafe::Pointer {
        return nil
    }
    let data = load_pointer(&vp.data)
    let mutable vlp = (&val) as unsafe::Pointer as &EfaceWords
    vlp.typ = typ
    vlp.data = data
    return val
}

//go:linkname first_store_in_progress sync/atomic.firstStoreInProgress
let mutable first_store_in_progress: byte

// Value.store sets the value of the `Value` v to val.
// All calls to Store for a given Value must use values of the same concrete type.
// Store of an inconsistent type panics, as does Store(nil).
export function (v: &Value).store(mutable val: any) {
    if val == nil {
        panic("sync/atomic: store of nil value into Value")
    }
    let mutable vp = v as unsafe::Pointer as &EfaceWords
    let vlp = (&val) as unsafe::Pointer as &EfaceWords
    loop {
        let typ = load_pointer(&vp.typ)
        if typ == nil {
            runtime_proc_pin()
            if not compare_and_swap_pointer(&vp.typ, nil, (&first_store_in_progress) as unsafe::Pointer) {
                runtime_proc_unpin()
                continue
            }
            store_pointer(&vp.data, vlp.data)
            store_pointer(&vp.typ, vlp.typ)
            runtime_proc_unpin()
            return
        }
        if typ == (&first_store_in_progress) as unsafe::Pointer {
            continue
        }
        if typ != vlp.typ {
            panic("sync/atomic: store of inconsistently typed value into Value")
        }
        store_pointer(&vp.data, vlp.data)
        return
    }
}

// Value.swap stores new into Value and returns the previous value. It returns nil if
// the Value is empty.
// All calls to Swap for a given Value must use values of the same concrete
// type. Swap of an inconsistent type panics, as does Swap(nil).
export function (v: &Value).swap(mutable new: any) -> any {
    let mutable old: any = nil
    if new == nil {
        panic("sync/atomic: swap of nil value into Value")
    }
    let mutable vp = v as unsafe::Pointer as &EfaceWords
    let np = (&new) as unsafe::Pointer as &EfaceWords
    loop {
        let typ = load_pointer(&vp.typ)
        if typ == nil {
            runtime_proc_pin()
            if not compare_and_swap_pointer(&vp.typ, nil, (&first_store_in_progress) as unsafe::Pointer) {
                runtime_proc_unpin()
                continue
            }
            store_pointer(&vp.data, np.data)
            store_pointer(&vp.typ, np.typ)
            runtime_proc_unpin()
            return nil
        }
        if typ == (&first_store_in_progress) as unsafe::Pointer {
            continue
        }
        if typ != np.typ {
            panic("sync/atomic: swap of inconsistently typed value into Value")
        }
        let mutable op = (&old) as unsafe::Pointer as &EfaceWords
        (op.typ, op.data) = (np.typ, swap_pointer(&vp.data, np.data))
        return old
    }
}

// Value.compare_and_swap executes the compare-and-swap operation for the `Value`.
// All calls to CompareAndSwap for a given Value must use values of the same
// concrete type. CompareAndSwap of an inconsistent type panics, as does
// CompareAndSwap(old, nil).
export function (v: &Value).compare_and_swap(mutable old: any, mutable new: any) -> boolean {
    if new == nil {
        panic("sync/atomic: compare and swap of nil value into Value")
    }
    let mutable vp = v as unsafe::Pointer as &EfaceWords
    let np = (&new) as unsafe::Pointer as &EfaceWords
    let op = (&old) as unsafe::Pointer as &EfaceWords
    if op.typ != nil and np.typ != op.typ {
        panic("sync/atomic: compare and swap of inconsistently typed values")
    }
    loop {
        let typ = load_pointer(&vp.typ)
        if typ == nil {
            if old != nil {
                return false
            }
            runtime_proc_pin()
            if not compare_and_swap_pointer(&vp.typ, nil, (&first_store_in_progress) as unsafe::Pointer) {
                runtime_proc_unpin()
                continue
            }
            store_pointer(&vp.data, np.data)
            store_pointer(&vp.typ, np.typ)
            runtime_proc_unpin()
            return true
        }
        if typ == (&first_store_in_progress) as unsafe::Pointer {
            continue
        }
        if typ != np.typ {
            panic("sync/atomic: compare and swap of inconsistently typed value into Value")
        }
        let data = load_pointer(&vp.data)
        let mutable i: any = nil
        ((&i) as unsafe::Pointer as &EfaceWords).typ = typ
        ((&i) as unsafe::Pointer as &EfaceWords).data = data
        if i != old {
            return false
        }
        return compare_and_swap_pointer(&vp.data, data, np.data)
    }
}

//go:linkname runtime_proc_pin sync/atomic.runtime_procPin
// Disable/enable preemption, implemented in runtime.
extern function runtime_proc_pin() -> integer

//go:linkname runtime_proc_unpin sync/atomic.runtime_procUnpin
extern function runtime_proc_unpin()
