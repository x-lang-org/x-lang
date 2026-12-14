// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package atomic provides low-level atomic memory primitives
// useful for implementing synchronization algorithms.
//
// These functions require great care to be used correctly.
// Except for special, low-level applications, synchronization is better
// done with channels or the facilities of the [sync] package.
// Share memory by communicating;
// don't communicate by sharing memory.
//
// The swap operation, implemented by the SwapT functions, is the atomic
// equivalent of:
//
//	old = *addr
//	*addr = new
//	return old
//
// The compare-and-swap operation, implemented by the CompareAndSwapT
// functions, is the atomic equivalent of:
//
//	if *addr == old {
//		*addr = new
//		return true
//	}
//	return false
//
// The add operation, implemented by the AddT functions, is the atomic
// equivalent of:
//
//	*addr += delta
//	return *addr
//
// The load and store operations, implemented by the LoadT and StoreT
// functions, are the atomic equivalents of "return *addr" and
// "*addr = val".
//
// In the terminology of [the Go memory model], if the effect of
// an atomic operation A is observed by atomic operation B,
// then A “synchronizes before” B.
// Additionally, all the atomic operations executed in a program
// behave as though executed in some sequentially consistent order.
// This definition provides the same semantics as
// C++'s sequentially consistent atomics and Java's volatile variables.
//
// Only a few integer sizes are supported: on many architectures,
// atomic operations on non-word-sized integers are inefficient or
// infeasible. For example, a [Bool] may be larger than a built-in bool.
//
// [the Go memory model]: https://go.dev/ref/mem

// Translated from go1.27.5 src/sync/atomic/doc.go
module atomic

import unsafe

// swap_int32 atomically stores new into *addr and returns the previous *addr value.
// Consider using the more ergonomic and less error-prone `Int32.swap` instead.
//go:noescape
export extern function swap_int32(addr: &int32, new: int32) -> int32

// swap_uint32 atomically stores new into *addr and returns the previous *addr value.
// Consider using the more ergonomic and less error-prone `Uint32.swap` instead.
//go:noescape
export extern function swap_uint32(addr: &uint32, new: uint32) -> uint32

// swap_uintptr atomically stores new into *addr and returns the previous *addr value.
// Consider using the more ergonomic and less error-prone `Uintptr.swap` instead.
//go:noescape
//go:linknamestd SwapUintptr
export extern function swap_uintptr(addr: &uintptr, new: uintptr) -> uintptr

// swap_pointer atomically stores new into *addr and returns the previous *addr value.
// Consider using the more ergonomic and less error-prone `Pointer.swap` instead.
export extern function swap_pointer(addr: &unsafe::Pointer, new: unsafe::Pointer) -> unsafe::Pointer

// compare_and_swap_int32 executes the compare-and-swap operation for an int32 value.
// Consider using the more ergonomic and less error-prone `Int32.compare_and_swap` instead.
//go:noescape
export extern function compare_and_swap_int32(addr: &int32, old: int32, new: int32) -> boolean

// compare_and_swap_uint32 executes the compare-and-swap operation for a uint32 value.
// Consider using the more ergonomic and less error-prone `Uint32.compare_and_swap` instead.
//go:noescape
export extern function compare_and_swap_uint32(addr: &uint32, old: uint32, new: uint32) -> boolean

// compare_and_swap_uintptr executes the compare-and-swap operation for a uintptr value.
// Consider using the more ergonomic and less error-prone `Uintptr.compare_and_swap` instead.
//go:noescape
//go:linknamestd CompareAndSwapUintptr
export extern function compare_and_swap_uintptr(addr: &uintptr, old: uintptr, new: uintptr) -> boolean

// compare_and_swap_pointer executes the compare-and-swap operation for a unsafe.Pointer value.
// Consider using the more ergonomic and less error-prone `Pointer.compare_and_swap` instead.
export extern function compare_and_swap_pointer(addr: &unsafe::Pointer, old: unsafe::Pointer, new: unsafe::Pointer) -> boolean

// add_int32 atomically adds delta to *addr and returns the new value.
// Consider using the more ergonomic and less error-prone `Int32.add` instead.
//go:noescape
export extern function add_int32(addr: &int32, delta: int32) -> int32

// add_uint32 atomically adds delta to *addr and returns the new value.
// To subtract a signed positive constant value c from x, do AddUint32(&x, ^uint32(c-1)).
// In particular, to decrement x, do AddUint32(&x, ^uint32(0)).
// Consider using the more ergonomic and less error-prone `Uint32.add` instead.
//go:noescape
export extern function add_uint32(addr: &uint32, delta: uint32) -> uint32

// add_uintptr atomically adds delta to *addr and returns the new value.
// Consider using the more ergonomic and less error-prone `Uintptr.add` instead.
//go:noescape
export extern function add_uintptr(addr: &uintptr, delta: uintptr) -> uintptr

// and_int32 atomically performs a bitwise AND operation on *addr using the bitmask provided as mask
// and returns the old value.
// Consider using the more ergonomic and less error-prone `Int32.and` instead.
//go:noescape
export extern function and_int32(addr: &int32, mask: int32) -> int32

// and_uint32 atomically performs a bitwise AND operation on *addr using the bitmask provided as mask
// and returns the old value.
// Consider using the more ergonomic and less error-prone `Uint32.and` instead.
//go:noescape
export extern function and_uint32(addr: &uint32, mask: uint32) -> uint32

// and_uintptr atomically performs a bitwise AND operation on *addr using the bitmask provided as mask
// and returns the old value.
// Consider using the more ergonomic and less error-prone `Uintptr.and` instead.
//go:noescape
export extern function and_uintptr(addr: &uintptr, mask: uintptr) -> uintptr

// or_int32 atomically performs a bitwise OR operation on *addr using the bitmask provided as mask
// and returns the old value.
// Consider using the more ergonomic and less error-prone `Int32.or` instead.
//go:noescape
export extern function or_int32(addr: &int32, mask: int32) -> int32

// or_uint32 atomically performs a bitwise OR operation on *addr using the bitmask provided as mask
// and returns the old value.
// Consider using the more ergonomic and less error-prone `Uint32.or` instead.
//go:noescape
export extern function or_uint32(addr: &uint32, mask: uint32) -> uint32

// or_uintptr atomically performs a bitwise OR operation on *addr using the bitmask provided as mask
// and returns the old value.
// Consider using the more ergonomic and less error-prone `Uintptr.or` instead.
//go:noescape
export extern function or_uintptr(addr: &uintptr, mask: uintptr) -> uintptr

// load_int32 atomically loads *addr.
// Consider using the more ergonomic and less error-prone `Int32.load` instead.
//go:noescape
export extern function load_int32(addr: &int32) -> int32

// load_uint32 atomically loads *addr.
// Consider using the more ergonomic and less error-prone `Uint32.load` instead.
//go:noescape
export extern function load_uint32(addr: &uint32) -> uint32

// load_uintptr atomically loads *addr.
// Consider using the more ergonomic and less error-prone `Uintptr.load` instead.
//go:noescape
export extern function load_uintptr(addr: &uintptr) -> uintptr

// load_pointer atomically loads *addr.
// Consider using the more ergonomic and less error-prone `Pointer.load` instead.
export extern function load_pointer(addr: &unsafe::Pointer) -> unsafe::Pointer

// store_int32 atomically stores val into *addr.
// Consider using the more ergonomic and less error-prone `Int32.store` instead.
//go:noescape
export extern function store_int32(addr: &int32, val: int32)

// store_uint32 atomically stores val into *addr.
// Consider using the more ergonomic and less error-prone `Uint32.store` instead.
//go:noescape
export extern function store_uint32(addr: &uint32, val: uint32)

// store_uintptr atomically stores val into *addr.
// Consider using the more ergonomic and less error-prone `Uintptr.store` instead.
//go:noescape
//go:linknamestd StoreUintptr
export extern function store_uintptr(addr: &uintptr, val: uintptr)

// store_pointer atomically stores val into *addr.
// Consider using the more ergonomic and less error-prone `Pointer.store` instead.
export extern function store_pointer(addr: &unsafe::Pointer, val: unsafe::Pointer)
