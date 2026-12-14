// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/weak/pointer.go
module weak

import internal.abi
import runtime
import unsafe

// Pointer is a weak pointer to a value of type T.
// Just like regular pointers, Pointer may reference any part of an
// object, such as a field of a struct or an element of an array.
// Objects that are only pointed to by weak pointers are not considered
// reachable, and once the object becomes unreachable, `Pointer.value`
// may return nil.
// The primary use-cases for weak pointers are for implementing caches,
// canonicalization maps (like the unique package), and for tying together
// the lifetimes of separate values (for example, through a map with weak
// keys).
// Two Pointer values compare equal if and only if the pointers from which they
// were created compare equal.
// This property is maintained even after the object referenced by the pointer
// used to create a weak reference is reclaimed.
// If multiple weak pointers are made to different offsets within the same object
// (for example, pointers to different fields of the same struct), those pointers
// will not compare equal.
// In other words, weak pointers map to objects and offsets within those
// objects, not plain addresses.
// If a weak pointer is created from an object that becomes unreachable, but is
// then resurrected due to a finalizer, that weak pointer will not compare equal
// with weak pointers created after the resurrection.
// Calling `make` with a nil pointer returns a weak pointer whose `Pointer.value`
// always returns nil. The zero value of a Pointer behaves as if it were created
// by passing nil to `make` and compares equal with such pointers.
// `Pointer.value` is not guaranteed to eventually return nil.
// `Pointer.value` may return nil as soon as the object becomes
// unreachable.
// Values stored in global variables, or that can be found by tracing
// pointers from a global variable, are reachable. A function argument or
// receiver may become unreachable at the last point where the function
// mentions it. To ensure `Pointer.value` does not return nil,
// pass a pointer to the object to the `runtime::keep_alive` function after
// the last point where the object must remain reachable.
// Note that because `Pointer.value` is not guaranteed to eventually return
// nil, even after an object is no longer referenced, the runtime is allowed to
// perform a space-saving optimization that batches objects together in a single
// allocation slot. The weak pointer for an unreferenced object in such an
// allocation may never become nil if it always exists in the same batch as a
// referenced object. Typically, this batching only happens for tiny
// (on the order of 16 bytes or less) and pointer-free objects.
export struct Pointer<T> {
    _pad0: [&T; 0],
    u: unsafe::Pointer,
}

// make creates a weak pointer from a pointer to some value of type T.
export function make<T>(mutable ptr: &T) -> Pointer<T> {
    ptr = abi::escape(ptr)
    let mutable u: unsafe::Pointer = nil
    if ptr != nil {
        u = runtime_register_weak_pointer(ptr as unsafe::Pointer)
    }
    runtime::keep_alive(ptr)
    return Pointer<T> { u: u }
}

// Pointer.value returns the original pointer used to create the weak pointer.
// It returns nil if the value pointed to by the original pointer was reclaimed by
// the garbage collector.
// If a weak pointer points to an object with a finalizer, then Value will
// return nil as soon as the object's finalizer is queued for execution.
export function (p: Pointer<T>).value() -> &T {
    if p.u == nil {
        return nil
    }
    return runtime_make_strong_from_weak(p.u) as &T
}

//go:linkname runtime_register_weak_pointer weak.runtime_registerWeakPointer
extern function runtime_register_weak_pointer(_: unsafe::Pointer) -> unsafe::Pointer

//go:linkname runtime_make_strong_from_weak weak.runtime_makeStrongFromWeak
extern function runtime_make_strong_from_weak(_: unsafe::Pointer) -> unsafe::Pointer
